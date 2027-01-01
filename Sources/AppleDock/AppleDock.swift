import AppKit

enum AppleDockProcess {
    /// Only the system's own copy, only in this login session.
    static var current: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first {
            $0.bundleURL?.path == "/System/Library/CoreServices/Dock.app" && !$0.isTerminated && $0.processIdentifier > 1
        }
    }
}

/// Hides Apple's Dock while BetterDock runs and puts it back afterwards.
///
/// Every change is written to a recovery file before the first preference is
/// touched. Whoever gets there first, a normal quit, the watcher after a crash
/// or the next launch, can undo it from that file alone.
final class AppleDock {
    /// A reveal delay this long keeps it from sliding out over our bar, and
    /// without bouncing its icons don't jump up from below the screen either.
    static let hidden: AppleDockValues = [
        .autohide: .flag(true), .delay: .real(1000), .launch: .flag(false), .noBouncing: .flag(true)
    ]

    private let store: AppleDockStore
    init(store: AppleDockStore = NativeAppleDockStore()) { self.store = store }

    /// There is something of ours to undo. A recovery file that can't be read counts.
    var isHidden: Bool {
        do { return try !store.load().isEmpty } catch { return true }
    }

    /// Still as `hide` left it. ⌥⌘D and System Settings can change that any time.
    var isIntact: Bool {
        guard let values = try? store.read(Set(Self.hidden.keys)) else { return true }
        return Self.hidden.allSatisfy { values[$0.key]?.matches($0.value) == true }
    }

    func hide() throws { try apply(Self.hidden) }
    func restore() throws { try apply([:]) }

    /// One process at a time. Without this a keeper that is just restoring and a
    /// BetterDock that is just starting could undo each other's work.
    static func alone<Result>(_ work: () throws -> Result) rethrows -> Result {
        try? FileManager.default.createDirectory(at: NativeAppleDockStore.folder, withIntermediateDirectories: true)
        let file = open(NativeAppleDockStore.folder.appendingPathComponent("AppleDock.lock").path,
                        O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        defer { if file >= 0 { close(file) } }
        if file >= 0 { while flock(file, LOCK_EX) != 0 && errno == EINTR {} }
        return try work()
    }

    private func apply(_ desired: AppleDockValues) throws {
        let saved = try store.load()
        let keys = Set(saved.keys).union(desired.keys)
        guard !keys.isEmpty else { return }
        let actual = try store.read(keys)

        var prepared = saved, committed = saved
        var changes: AppleDockValues = [:], expected: AppleDockValues = [:]
        for key in keys {
            guard let now = actual[key] else { throw AppleDockProblem.sync }
            let record = saved[key]
            if let record, !record.owns(now) {
                // Someone changed this since. It is theirs now.
                committed[key] = nil
                if desired[key] == nil { continue }
            }
            let original = record.map { $0.owns(now) ? $0.original : now } ?? now
            let target = desired[key] ?? original
            committed[key] = target.matches(original) ? nil : AppleDockRecord(original: original, applied: target)
            guard !target.matches(now) else { continue }
            if store.isLocked(key) {
                if desired[key] != nil { throw AppleDockProblem.locked }
                committed[key] = record
                continue
            }
            changes[key] = target
            expected[key] = now
            prepared[key] = AppleDockRecord(original: original, applied: target, previous: now)
        }
        if !changes.isEmpty {
            if prepared != saved { try store.save(prepared) }
            try store.write(changes, expecting: expected)
            store.restartDock()
        }
        if committed != (changes.isEmpty ? saved : prepared) { try store.save(committed) }
    }
}
