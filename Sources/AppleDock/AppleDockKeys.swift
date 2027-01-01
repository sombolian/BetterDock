import AppKit

/// The only Apple Dock preferences BetterDock ever touches. Pinned apps and
/// everything else in that domain are read at most, never written.
/// The names and coding of these types are the recovery file's format. Older
/// versions wrote more keys, and an update must still be able to restore them.
enum AppleDockKey: String, CaseIterable, Codable {
    case autohide
    case delay = "autohide-delay"
    case transition = "autohide-time-modifier"
    case orientation
    case magnification
    case largeSize = "largesize"
    case effect = "mineffect"
    case minimizeToApp = "minimize-to-application"
    case launch = "launchanim"
    case noBouncing = "no-bouncing"

    fileprivate var managedLock: String {
        switch self {
        case .autohide, .delay, .transition: "autohide-immutable"
        case .orientation: "position-immutable"
        case .magnification: "magnify-immutable"
        case .largeSize: "magsize-immutable"
        case .effect: "mineffect-immutable"
        case .minimizeToApp: "minintoapp-immutable"
        case .launch, .noBouncing: "launchanim-immutable"
        }
    }
}

enum AppleDockValue: Codable, Equatable {
    case absent, flag(Bool), integer(Int), real(Double), text(String)

    init(_ value: Any?) throws {
        switch value {
        case nil: self = .absent
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { self = .flag(number.boolValue) }
            else if ["f", "d"].contains(String(cString: number.objCType)) { self = .real(number.doubleValue) }
            else { self = .integer(number.intValue) }
        case let string as String: self = .text(string)
        default: throw AppleDockProblem.unsupported
        }
    }

    var propertyList: Any? {
        switch self {
        case .absent: nil
        case .flag(let v): v
        case .integer(let v): v
        case .real(let v): v
        case .text(let v): v
        }
    }

    /// `defaults` and System Settings may store 1000 as either number type.
    func matches(_ other: Self) -> Bool {
        switch (self, other) {
        case (.integer(let a), .real(let b)), (.real(let b), .integer(let a)): Double(a) == b
        default: self == other
        }
    }
}

/// While a change is being written either the old or the new value can survive
/// a crash. Only a value we recognise is ours to undo.
struct AppleDockRecord: Equatable, Codable {
    var original: AppleDockValue
    var applied: AppleDockValue
    var previous: AppleDockValue?

    func owns(_ value: AppleDockValue) -> Bool {
        applied.matches(value) || previous?.matches(value) == true
    }
}

typealias AppleDockBackup = [AppleDockKey: AppleDockRecord]
typealias AppleDockValues = [AppleDockKey: AppleDockValue]

enum AppleDockProblem: LocalizedError {
    case unsupported, locked, conflict, sync, recovery

    var errorDescription: String? {
        switch self {
        case .unsupported: "An Apple Dock setting has a value BetterDock doesn’t recognise, so nothing was changed."
        case .locked: "Your organisation manages the Dock on this Mac."
        case .conflict: "The Apple Dock’s settings changed at the same moment. Try again."
        case .sync: "macOS didn’t accept the change to the Apple Dock."
        case .recovery: "BetterDock couldn’t back up the Apple Dock’s settings, so nothing was changed."
        }
    }
}

protocol AppleDockStore {
    func load() throws -> AppleDockBackup
    func save(_ backup: AppleDockBackup) throws
    func read(_ keys: Set<AppleDockKey>) throws -> AppleDockValues
    func isLocked(_ key: AppleDockKey) -> Bool
    func write(_ values: AppleDockValues, expecting: AppleDockValues) throws
    func restartDock()
}

/// Current-user values in com.apple.dock, plus the recovery file.
struct NativeAppleDockStore: AppleDockStore {
    private let domain = "com.apple.dock" as CFString

    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/BetterDock", isDirectory: true)
    }
    private var file: URL { Self.folder.appendingPathComponent("AppleDock-Recovery.plist") }

    func load() throws -> AppleDockBackup {
        do {
            return try PropertyListDecoder().decode(AppleDockBackup.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return [:]
        } catch { throw AppleDockProblem.recovery }
    }

    func save(_ backup: AppleDockBackup) throws {
        do {
            if backup.isEmpty {
                do { try FileManager.default.removeItem(at: file) } catch CocoaError.fileNoSuchFile {}
            } else {
                try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                try encoder.encode(backup).write(to: file, options: .atomic)
            }
        } catch { throw AppleDockProblem.recovery }
    }

    func read(_ keys: Set<AppleDockKey>) throws -> AppleDockValues {
        guard !keys.isEmpty else { return [:] }
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost),
              let values = CFPreferencesCopyMultiple(keys.map(\.rawValue) as CFArray, domain,
                                                     kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String: Any]
        else { throw AppleDockProblem.sync }
        return try Dictionary(uniqueKeysWithValues: keys.map { ($0, try AppleDockValue(values[$0.rawValue])) })
    }

    func isLocked(_ key: AppleDockKey) -> Bool {
        CFPreferencesAppValueIsForced(key.rawValue as CFString, domain)
            || CFPreferencesGetAppBooleanValue(key.managedLock as CFString, domain, nil)
    }

    func write(_ values: AppleDockValues, expecting: AppleDockValues) throws {
        let keys = Set(values.keys)
        // System Settings may have changed something while the backup was saved.
        guard try read(keys) == expecting else { throw AppleDockProblem.conflict }
        var set: [String: Any] = [:]
        var remove: [String] = []
        for (key, value) in values {
            if let raw = value.propertyList { set[key.rawValue] = raw } else { remove.append(key.rawValue) }
        }
        CFPreferencesSetMultiple(set as CFDictionary, remove as CFArray, domain,
                                 kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let saved = try read(keys)
        guard values.allSatisfy({ saved[$0.key]?.matches($0.value) == true }) else { throw AppleDockProblem.sync }
    }

    /// Apple's Dock reads these settings only when it starts. launchd brings
    /// it straight back.
    func restartDock() {
        if let dock = AppleDockProcess.current { kill(dock.processIdentifier, SIGTERM) }
    }
}
