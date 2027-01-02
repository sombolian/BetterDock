import AppKit
import IOKit.pwr_mgt
import SwiftUI

/// What the four keys of the Controls card can be.
enum CardControl: String, Codable, CaseIterable, Identifiable {
    case dark, mute, awake, desktop, missionControl, screenshot, lock, sleep
    var id: String { rawValue }

    static let standard: [CardControl] = [.dark, .mute, .awake, .desktop]

    var title: String {
        switch self {
        case .dark: "Dark Mode"
        case .mute: "Mute"
        case .awake: "Keep Awake"
        case .desktop: "Show Desktop"
        case .missionControl: "Mission Control"
        case .screenshot: "Screenshot"
        case .lock: "Lock Screen"
        case .sleep: "Sleep"
        }
    }

    var symbol: String {
        switch self {
        case .dark: "moon.fill"
        case .mute: "speaker.slash.fill"
        case .awake: "cup.and.saucer.fill"
        case .desktop: "menubar.dock.rectangle"
        case .missionControl: "rectangle.3.group"
        case .screenshot: "camera.viewfinder"
        case .lock: "lock.fill"
        case .sleep: "powersleep"
        }
    }

    /// While it is on. Each has its own, as in Control Centre, so one knows them without looking closely.
    var tint: Color {
        switch self {
        case .dark: Color(rgb: 0x6E6BF2)
        case .mute: Paint.red
        case .awake: Paint.orange
        default: Paint.blue
        }
    }

    /// Something that is on or off, and not only done once.
    var isSwitch: Bool { self == .dark || self == .mute || self == .awake }

    func isOn(_ switches: SwitchStates, _ volume: VolumeMonitor) -> Bool {
        switch self {
        case .dark: switches.isDark
        case .mute: volume.state.isMuted
        case .awake: switches.isAwake
        default: false
        }
    }

    /// False when macOS didn't take it. Then the panel opens, which names the keys.
    func perform() -> Bool {
        let switches = SwitchStates.shared
        switch self {
        case .dark: return SystemSwitches.setDark(!switches.isDark)
        case .mute:
            let volume = VolumeMonitor.shared
            guard volume.state.level != nil else { return false }
            volume.setMuted(!volume.state.isMuted)
        case .awake: switches.isAwake.toggle()
        case .desktop: ShowDesktop.toggle()
        case .missionControl: open("/System/Applications/Mission Control.app")
        case .screenshot: open("/System/Applications/Utilities/Screenshot.app")
        case .lock: SessionCommand.lock.run()
        case .sleep: SessionCommand.sleep.run()
        }
        return true
    }

    private func open(_ path: String) {
        guard !TestPlacement.isTest else { return }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
    }
}

/// Which switches are on.
final class SwitchStates: LiveSource {
    static let shared = SwitchStates()
    @Published private(set) var isDark = SwitchStates.readDark()
    /// Ends with BetterDock at the latest. macOS takes it back by itself then.
    @Published var isAwake = false { didSet { if isAwake != oldValue { hold() } } }
    private var assertion = IOPMAssertionID(0)
    private var token: NSObjectProtocol?

    private static func readDark() -> Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }

    override func start() {
        isDark = Self.readDark()
        token = DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) {
            [weak self] _ in self?.isDark = Self.readDark()
        }
    }

    override func stop() { token.map(DistributedNotificationCenter.default().removeObserver); token = nil }

    private func hold() {
        if isAwake {
            let result = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                     "Keep Awake is on in BetterDock" as CFString, &assertion)
            if result != kIOReturnSuccess { isAwake = false }
        } else if assertion != 0 {
            IOPMAssertionRelease(assertion)
            assertion = 0
        }
    }
}
