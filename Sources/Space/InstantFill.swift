import Foundation

/// The switch "Fill windows instantly": macOS's own setting that sizes filled and
/// tiled windows in one go. Its animation runs behind our bar and nobody can stop
/// it, but a window sized in one go gets the right size before it is drawn.
///
/// This is the user's setting, for every window on the Mac. Only a click on the
/// switch changes it, and it outlives BetterDock. So the switch shows what macOS
/// has, not what we remember.
final class InstantFill: ObservableObject {
    @Published private(set) var isOn = false
    /// Why the last click changed nothing.
    @Published private(set) var problem: String?

    private let store: InstantFillStore

    init(store: InstantFillStore = NativeInstantFillStore()) {
        self.store = store
        refresh()
    }

    /// `defaults` and other apps can change it too.
    func refresh() { isOn = store.value.map(Self.isTrue) ?? false }

    func set(_ on: Bool) {
        refresh()
        problem = nil
        guard on != isOn else { return }
        do { try on ? turnOn() : turnOff() } catch { problem = error.localizedDescription }
        refresh()
    }

    private func turnOn() throws {
        guard let now = store.value else { throw InstantFillProblem.unknownValue }
        // First remember, then change: a crash in between costs nothing.
        try store.remember(now)
        do { try write(.flag(true)) } catch { try? store.remember(nil); throw error }
    }

    private func turnOff() throws {
        // Nothing remembered: BetterDock's files are gone, or it was turned on by
        // someone else. Without the key macOS animates, as it does out of the box.
        let before = store.remembered.flatMap { Self.isTrue($0) ? nil : $0 } ?? .absent
        try write(before)
        try store.remember(nil)
    }

    private func write(_ value: AppleDockValue) throws {
        guard !store.isLocked else { throw InstantFillProblem.locked }
        store.write(value)
        guard store.value == value else { throw InstantFillProblem.refused }
    }

    /// `defaults write … 1` counts for macOS as well.
    private static func isTrue(_ value: AppleDockValue) -> Bool { value == .flag(true) || value.matches(.integer(1)) }
}

enum InstantFillProblem: LocalizedError {
    case unknownValue, locked, refused, memory

    var errorDescription: String? {
        switch self {
        case .unknownValue: "This macOS setting has a value BetterDock doesn’t recognise, so nothing was changed."
        case .locked: "Your organisation manages this setting."
        case .refused: "macOS didn’t accept the change."
        case .memory: "BetterDock couldn’t remember the setting as it was, so nothing was changed."
        }
    }
}

protocol InstantFillStore: AnyObject {
    /// As macOS has it now. nil: something we don't recognise.
    var value: AppleDockValue? { get }
    var isLocked: Bool { get }
    func write(_ value: AppleDockValue)
    /// What was there before we changed it.
    var remembered: AppleDockValue? { get }
    func remember(_ value: AppleDockValue?) throws
}

/// The real setting, and a small file next to the Dock's recovery file. Both stay
/// when the app is deleted.
final class NativeInstantFillStore: InstantFillStore {
    private let key = "DisableTilingAnimations" as CFString, domain = "com.apple.WindowManager" as CFString
    private var file: URL { NativeAppleDockStore.folder.appendingPathComponent("InstantFill-Before.plist") }

    var value: AppleDockValue? {
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return try? AppleDockValue(CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost))
    }

    var isLocked: Bool { CFPreferencesAppValueIsForced(key, domain) }

    func write(_ value: AppleDockValue) {
        CFPreferencesSetValue(key, value.propertyList as CFPropertyList?, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    var remembered: AppleDockValue? { (try? Data(contentsOf: file)).flatMap { try? PropertyListDecoder().decode([AppleDockValue].self, from: $0).first } }

    func remember(_ value: AppleDockValue?) throws {
        do {
            if let value {
                try FileManager.default.createDirectory(at: NativeAppleDockStore.folder, withIntermediateDirectories: true)
                try PropertyListEncoder().encode([value]).write(to: file, options: .atomic)
            } else {
                do { try FileManager.default.removeItem(at: file) } catch CocoaError.fileNoSuchFile {}
            }
        } catch { throw InstantFillProblem.memory }
    }
}
