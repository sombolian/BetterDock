import Foundation

/// What BetterDock and its keeper agree on.
enum KeeperProtocol {
    static let ready = Data("ready\n".utf8)

    /// Whether a BetterDock holds its lock. The system lets go of it even after a crash.
    static func isRunning(_ lock: String) -> Bool {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(lock).path
        let file = open(path, O_RDWR | O_CLOEXEC | O_NOFOLLOW)
        guard file >= 0 else { return false }
        defer { close(file) }
        guard flock(file, LOCK_EX | LOCK_NB) == 0 else { return true }
        flock(file, LOCK_UN)
        return false
    }
}
