import Foundation

private final class FakeDock: AppleDockStore {
    var values: AppleDockValues
    var backup: AppleDockBackup = [:]
    var locked = Set<AppleDockKey>()
    var restarts = 0
    /// Simulates a crash: throws right after the write-ahead backup, or right after the write.
    var dieBeforeWrite = false, dieAfterWrite = false
    struct Crash: Error {}

    init(_ values: AppleDockValues) { self.values = values }
    func load() throws -> AppleDockBackup { backup }
    func save(_ new: AppleDockBackup) throws { if dieAfterWrite && restarts > 0 { throw Crash() }; backup = new }
    func read(_ keys: Set<AppleDockKey>) throws -> AppleDockValues {
        Dictionary(uniqueKeysWithValues: keys.map { ($0, values[$0] ?? .absent) })
    }
    func isLocked(_ key: AppleDockKey) -> Bool { locked.contains(key) }
    func write(_ new: AppleDockValues, expecting: AppleDockValues) throws {
        if dieBeforeWrite { throw Crash() }
        precondition(!backup.isEmpty, "the backup must exist before the first write")
        for (key, value) in new { values[key] = value == .absent ? nil : value }
    }
    func restartDock() { restarts += 1 }
}

@main struct AppleDockTests {
    static func main() throws {
        try roundTrip()
        try crashes()
        try userChanges()
        try managed()
        try oldRecoveryFile()
        print("Apple Dock tests passed")
    }

    static let mine: AppleDockValues = [.autohide: .flag(false), .minimizeToApp: .flag(true)]

    static func roundTrip() throws {
        let fake = FakeDock(mine)
        let dock = AppleDock(store: fake)
        try dock.hide()
        precondition(dock.isHidden)
        precondition(fake.values[.autohide] == .flag(true) && fake.values[.delay] == .real(1000))
        precondition(fake.restarts == 1)
        try dock.hide()
        precondition(fake.restarts == 1, "hiding twice must not restart the Dock again")
        try dock.restore()
        precondition(fake.values == mine, "every key must be exactly what it was, absent ones absent")
        precondition(fake.backup.isEmpty && !dock.isHidden && fake.restarts == 2)
        try dock.restore()
        precondition(fake.restarts == 2, "nothing to restore, nothing to restart")

        // Someone who already hides their Dock keeps that, delay included.
        let hidden: AppleDockValues = [.autohide: .flag(true), .delay: .real(0.2)]
        let other = FakeDock(hidden)
        try AppleDock(store: other).hide()
        try AppleDock(store: other).restore()
        precondition(other.values == hidden)
    }

    static func crashes() throws {
        let early = FakeDock(mine)
        early.dieBeforeWrite = true
        try? AppleDock(store: early).hide()
        early.dieBeforeWrite = false
        try AppleDock(store: early).restore()
        precondition(early.values == mine && early.backup.isEmpty)

        let late = FakeDock(mine)
        late.dieAfterWrite = true
        try? AppleDock(store: late).hide()
        late.dieAfterWrite = false
        try AppleDock(store: late).restore()
        precondition(late.values == mine && late.backup.isEmpty)

        // Killed while hidden, then launched again: the first originals count.
        let killed = FakeDock(mine)
        try AppleDock(store: killed).hide()
        try AppleDock(store: killed).hide()
        try AppleDock(store: killed).restore()
        precondition(killed.values == mine)
    }

    static func userChanges() throws {
        let fake = FakeDock(mine)
        try AppleDock(store: fake).hide()
        fake.values[.autohide] = .flag(false) // System Settings, while we run
        try AppleDock(store: fake).restore()
        precondition(fake.values[.autohide] == .flag(false) && fake.values[.delay] == nil)
        precondition(fake.backup.isEmpty)
    }

    static func managed() throws {
        let fake = FakeDock(mine)
        fake.locked = [.autohide]
        do { try AppleDock(store: fake).hide(); preconditionFailure("a managed Dock can't be hidden") }
        catch AppleDockProblem.locked {}
        precondition(fake.values == mine && fake.restarts == 0)
    }

    /// Written by BetterDock 1.1 itself, including keys version 2 never sets.
    static func oldRecoveryFile() throws {
        let file = """
        YnBsaXN0MDCoAQINDhYXIyRYYXV0b2hpZGXSAwQFClhvcmlnaW5hbFdhcHBsaWVk0QYHVGZsYWfRCAlSXzAI0QYL0QgMCV5hdXRvaGlkZS1\
        kZWxhedIDBA8S0RARVmFic2VudNDRExRUcmVhbNEIFSNAj0AAAAAAAFlsYXJnZXNpemXTAwQYGR0gWHByZXZpb3Vz0RobV2ludGVnZXLRCB\
        wQQNEaHtEIHxBg0Roh0QgiEFBbb3JpZW50YXRpb27SAwQlKdEmJ1R0ZXh00QgoVmJvdHRvbdEmKtEIK1RsZWZ0CBEaHygwMzg7Pj9CRUZVW\
        l1kZWhtcHmDipOWnqGjpqmrrrGzv8THzM/W2dwAAAAAAAABAQAAAAAAAAAsAAAAAAAAAAAAAAAAAAAA4Q==
        """
        let old = try PropertyListDecoder().decode(AppleDockBackup.self, from: Data(base64Encoded: file)!)
        precondition(old.count == 4)
        let fake = FakeDock([.autohide: .flag(true), .delay: .real(1000), .largeSize: .integer(96), .orientation: .text("left")])
        fake.backup = old
        try AppleDock(store: fake).hide()
        precondition(fake.values[.orientation] == .text("bottom") && fake.values[.largeSize] == .integer(64))
        try AppleDock(store: fake).restore()
        precondition(fake.values == [.autohide: .flag(false), .largeSize: .integer(64), .orientation: .text("bottom")])
        precondition(fake.backup.isEmpty)
    }
}
