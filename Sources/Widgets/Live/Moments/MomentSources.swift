import AppKit
import Carbon
import Combine
import CoreAudio

/// What happens on this Mac that the live card tells about, as far as no other widget
/// knows it already. macOS and the apps say all of it by themselves: nothing here
/// ever asks, and nothing runs while the card can't be seen.
final class MomentSources: LiveSource {
    static let shared = MomentSources()
    let happened = PassthroughSubject<LiveMoment, Never>()

    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    private var lockTokens: [NSObjectProtocol] = []
    private var sinks = Set<AnyCancellable>()
    private let microphone = MicrophoneWatch()
    private var disks = Set<URL>(), language: KeyboardLanguage?
    private var lockedAt: Date?
    /// Someone is back, and the card may not be on screen yet.
    private var owesGreeting = false
    private var offline: DispatchWorkItem?
    private var isOffline = false

    /// So long the screen has to be locked for a greeting.
    static let away: TimeInterval = 30 * 60
    /// Going from one network to the next takes a moment without any.
    static let patience: TimeInterval = 2.5

    /// A locked screen hides the card, so this can't wait for it to be seen.
    override func attach() {
        let center = DistributedNotificationCenter.default()
        lockTokens = [
            center.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.lockedAt = Date() },
            center.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.unlocked() }]
    }

    override func detach() {
        lockTokens.forEach(DistributedNotificationCenter.default().removeObserver)
        lockTokens = []
    }

    override func start() {
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ act: @escaping (MomentSources, Notification) -> Void) {
            tokens.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in self.map { act($0, note) } }))
        }
        let workspace = NSWorkspace.shared.notificationCenter, everybody = DistributedNotificationCenter.default()
        disks = Self.allDisks()
        on(workspace, NSWorkspace.didMountNotification) { source, _ in source.lookAtDisks() }
        on(workspace, NSWorkspace.didUnmountNotification) { source, _ in source.lookAtDisks() }
        // Browsers tell the Dock with this, so that its folder can bounce.
        on(everybody, .init("com.apple.DownloadFileFinished")) { source, note in
            if let path = note.object as? String, let file = Self.download(path) { source.happened.send(.download(file)) }
        }
        language = .current
        on(everybody, .init(kTISNotifySelectedKeyboardInputSourceChanged as String)) { source, _ in source.lookAtKeyboard() }
        NetworkMonitor.shared.$state.map { $0 != .offline }.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] in self?.lookAtNetwork($0) }.store(in: &sinks)
        if owesGreeting { greetSoon() }
        microphone.start { [weak self] isOn, app in self?.happened.send(.microphone(isOn, app: app)) }
    }

    override func stop() {
        tokens.forEach { $0.0.removeObserver($0.1) }
        tokens = []
        sinks = []
        offline?.cancel()
        microphone.stop()
    }

    // MARK: Files and disks

    static func download(_ path: String) -> URL? {
        guard path.hasPrefix("/"), !["download", "crdownload", "part", "partial"].contains((path as NSString).pathExtension.lowercased()) else { return nil }
        return URL(fileURLWithPath: path)
    }

    /// Without the hidden ones, such as those of simulators and Time Machine.
    private static func allDisks() -> Set<URL> {
        Set(FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: .skipHiddenVolumes) ?? [])
    }

    private func lookAtDisks() {
        let now = Self.allDisks(), old = disks
        disks = now
        if let new = now.subtracting(old).first { happened.send(.disk(new, isThere: true)) } else if let gone = old.subtracting(now).first { happened.send(.disk(gone, isThere: false)) }
    }

    // MARK: Keyboard

    private func lookAtKeyboard() {
        guard let new = KeyboardLanguage.current, new != language else { return }
        let old = language
        language = new
        if old != nil { happened.send(.language(new, before: old)) }
    }

    // MARK: Network

    func lookAtNetwork(_ isOnline: Bool) {
        offline?.cancel()
        if isOnline {
            if isOffline { happened.send(.online(true)) }
            isOffline = false
        } else if !isOffline {
            let work = DispatchWorkItem { [weak self] in self?.isOffline = true; self?.happened.send(.online(false)) }
            offline = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.patience, execute: work)
        }
    }

    // MARK: Coming back

    private func unlocked() {
        guard let since = lockedAt else { return }
        lockedAt = nil
        owesGreeting = Self.deservesGreeting(away: Date().timeIntervalSince(since))
        if owesGreeting { greetSoon() }
    }

    /// Once the desktop is there. If the card comes later, `start` asks again.
    private func greetSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
            guard let self, self.owesGreeting, self.isLive else { return }
            self.owesGreeting = false
            self.happened.send(.welcome(hour: Calendar.current.component(.hour, from: Date())))
        }
    }

    static func deservesGreeting(away: TimeInterval) -> Bool { away >= Self.away }
}

extension KeyboardLanguage {
    static var current: KeyboardLanguage? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        func value<Value>(_ key: CFString, as type: Value.Type) -> Value? {
            TISGetInputSourceProperty(source, key).map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() } as? Value
        }
        return KeyboardLanguage(code: value(kTISPropertyInputSourceLanguages, as: [String].self)?.first ?? "", layout: value(kTISPropertyLocalizedName, as: String.self) ?? "")
    }
}

/// Whether some app listens, and which. Core Audio tells. It hears nothing itself
/// and needs no permission for this.
private final class MicrophoneWatch {
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var told: (Bool, String?) -> Void = { _, _ in }
    private var isOn = false, app: String?
    private var later: DispatchWorkItem?
    private lazy var changed: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.lookSoon() }
    private lazy var deviceChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.follow() }

    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    private static let input = address(kAudioHardwarePropertyDefaultInputDevice), isRunning = address(kAudioDevicePropertyDeviceIsRunningSomewhere)

    func start(_ told: @escaping (Bool, String?) -> Void) {
        self.told = told
        var input = Self.input
        AudioObjectAddPropertyListenerBlock(Self.system, &input, .main, deviceChanged)
        listen(to: Self.read(Self.system, Self.input, AudioObjectID(kAudioObjectUnknown)) ?? AudioObjectID(kAudioObjectUnknown))
        // What was going on before is no news.
        (isOn, app) = (read, nil)
    }

    func stop() {
        later?.cancel()
        var input = Self.input
        AudioObjectRemovePropertyListenerBlock(Self.system, &input, .main, deviceChanged)
        listen(to: AudioObjectID(kAudioObjectUnknown))
    }

    private var read: Bool { Self.read(device, Self.isRunning, UInt32(0)) == 1 }

    private func follow() {
        listen(to: Self.read(Self.system, Self.input, AudioObjectID(kAudioObjectUnknown)) ?? AudioObjectID(kAudioObjectUnknown))
        lookSoon()
    }

    private func listen(to new: AudioObjectID) {
        guard new != device else { return }
        var address = Self.isRunning
        if device != kAudioObjectUnknown { AudioObjectRemovePropertyListenerBlock(device, &address, .main, changed) }
        if new != kAudioObjectUnknown { AudioObjectAddPropertyListenerBlock(new, &address, .main, changed) }
        device = new
    }

    /// Apps switch it on for a blink when they only look whether there is one.
    private func lookSoon() {
        later?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.look() }
        later = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    private func look() {
        let now = read
        guard now != isOn else { return }
        isOn = now
        if now { app = Self.listener() }
        told(now, app)
    }

    /// The name of the app that listens. Often it is a helper of it that does.
    private static func listener() -> String? {
        guard #available(macOS 14.2, *) else { return nil }
        var list = address(kAudioHardwarePropertyProcessObjectList), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr, size > 0 else { return nil }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &processes) == noErr else { return nil }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        for process in processes where read(process, address(kAudioProcessPropertyIsRunningInput), UInt32(0)) == 1 {
            guard let id = read(process, address(kAudioProcessPropertyPID), pid_t(0)) else { continue }
            let bundle = NSRunningApplication(processIdentifier: id)?.bundleIdentifier ?? ""
            if let name = owner(of: bundle, pid: id, in: apps.map { ($0.processIdentifier, $0.bundleIdentifier ?? "", $0.localizedName ?? "") }) { return name }
        }
        return nil
    }

    static func owner(of bundle: String, pid: pid_t, in apps: [(pid: pid_t, bundle: String, name: String)]) -> String? {
        (apps.first { $0.pid == pid } ?? apps.first { !$0.bundle.isEmpty && bundle.hasPrefix($0.bundle + ".") })?.name
    }

    private static func read<Value>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: Value) -> Value? {
        var address = address, value = initial, size = UInt32(MemoryLayout<Value>.size)
        guard object != kAudioObjectUnknown, AudioObjectHasProperty(object, &address),
              AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }
}
