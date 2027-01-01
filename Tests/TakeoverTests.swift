import Foundation

private final class FakeDock: AppleDockStore {
    var values: AppleDockValues = [.autohide: .flag(false)]
    var backup: AppleDockBackup = [:]
    var isManaged = false
    /// How many times putting it back fails before it works.
    var failures = 0
    struct Busy: Error {}
    /// Every state the keeper was in when the Dock was hidden.
    var onHide: () -> Void = {}

    func load() throws -> AppleDockBackup { backup }
    func save(_ new: AppleDockBackup) throws { backup = new }
    func read(_ keys: Set<AppleDockKey>) throws -> AppleDockValues { Dictionary(uniqueKeysWithValues: keys.map { ($0, values[$0] ?? .absent) }) }
    func isLocked(_ key: AppleDockKey) -> Bool { isManaged }
    func write(_ new: AppleDockValues, expecting: AppleDockValues) throws {
        if new[.autohide] == .flag(true) { onHide() } else if failures > 0 { failures -= 1; throw Busy() }
        for (key, value) in new { values[key] = value == .absent ? nil : value }
    }
    func restartDock() {}
    var isHidden: Bool { values[.autohide] == .flag(true) }
}

@main struct TakeoverTests {
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("BetterDockTakeover-\(getpid())")

    /// A stand-in for the keeper that behaves as the script says.
    static func program(_ name: String, _ script: String) -> URL {
        let url = folder.appendingPathComponent(name)
        try! ("#!/bin/sh\n" + script + "\n").write(to: url, atomically: true, encoding: .utf8)
        try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }
    @discardableResult static func wait(_ limit: Double = 5, until done: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(limit)
        while !done() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        return done()
    }

    static func main() {
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let good = program("good", "echo ready; exec sleep 60")

        // The keeper watches before anything is hidden.
        let fake = FakeDock(), keeper = DockWatcher(program: good, lock: "none")
        let takeover = DockTakeover(dock: AppleDock(store: fake), keeper: keeper)
        var watched: Bool?
        fake.onHide = { watched = keeper.pid != nil }
        precondition(takeover.state == .preparing && !takeover.state.showsOurs)
        takeover.replace()
        precondition(wait { takeover.state == .replaced } && fake.isHidden && watched == true)

        // Killed: another one takes over, and Apple's Dock stays hidden.
        let first = keeper.pid!
        kill(first, SIGKILL)
        precondition(wait { keeper.pid != nil && keeper.pid != first } && takeover.state == .replaced && fake.isHidden)

        // Brought back behind our back, as ⌥⌘D does: hidden again.
        fake.values[.autohide] = .flag(false)
        takeover.repair()
        precondition(wait { fake.isHidden } && takeover.state == .replaced)

        // Quitting restores at once and lets the keeper go.
        takeover.end()
        precondition(!fake.isHidden && fake.backup.isEmpty && wait { keeper.pid == nil })

        // No keeper, a silent one, one that dies at once: Apple's Dock stays, ours doesn't show.
        for (name, program) in [("missing", folder.appendingPathComponent("missing")), ("silent", program("silent", "exec sleep 60")),
                                ("dying", program("dying", "exit 1"))] {
            let fake = FakeDock(), keeper = DockWatcher(program: program, lock: "none")
            let takeover = DockTakeover(dock: AppleDock(store: fake), keeper: keeper)
            takeover.replace()
            let failed = wait { if case .failed = takeover.state { true } else { false } }
            precondition(failed && !fake.isHidden && !takeover.state.showsOurs, name)
            keeper.stop()
        }

        // Dies again and again after a good start: Apple's Dock comes back rather than staying hidden unguarded.
        let weak = FakeDock(), brief = DockWatcher(program: program("brief", "echo ready; sleep 0.05"), lock: "none")
        let shaky = DockTakeover(dock: AppleDock(store: weak), keeper: brief)
        shaky.replace()
        precondition(wait { if case .failed = shaky.state { true } else { false } } && wait { !weak.isHidden })

        // A managed Dock can't be hidden. Trying again after that works.
        let managed = FakeDock(), other = DockWatcher(program: good, lock: "none")
        managed.isManaged = true
        let blocked = DockTakeover(dock: AppleDock(store: managed), keeper: other)
        blocked.replace()
        precondition(wait { if case .failed = blocked.state { true } else { false } } && !managed.isHidden)
        managed.isManaged = false
        blocked.replace()
        precondition(wait { blocked.state == .replaced } && managed.isHidden)

        // Putting it back fails a few times. Until it works ours stays, so there is always one.
        for giveUp in [true, false] {
            let busy = FakeDock(), program = giveUp ? self.program("brief2", "echo ready; sleep 0.05") : good
            let takeover = DockTakeover(dock: AppleDock(store: busy), keeper: DockWatcher(program: program, lock: "none"), pause: 0.02)
            busy.failures = 5
            takeover.replace()
            precondition(wait { takeover.state == .replaced })
            if !giveUp { takeover.share() }
            let ended = wait {
                precondition(takeover.state.showsOurs || !busy.isHidden, "no Dock at all")
                if giveUp { if case .failed = takeover.state { return true } else { return false } }
                return takeover.state == .sideBySide
            }
            precondition(ended && !busy.isHidden && busy.failures == 0)
            takeover.end()
        }

        // Both, because the user wants both.
        blocked.share()
        precondition(wait { blocked.state == .sideBySide } && !managed.isHidden && blocked.state.showsOurs)
        blocked.end()
        print("Takeover tests passed")
    }
}
