import Foundation

/// Sleeps until BetterDock is gone, for whatever reason, then brings Apple's
/// Dock back from the recovery file.
///
/// A program of its own, so that nothing that ends "BetterDock" by name ends
/// this as well. Usage: DockKeeper <pid of BetterDock> <name of its lock file>
@main
struct DockKeeper {
    static func main() {
        let arguments = CommandLine.arguments
        guard arguments.count == 3, let parent = pid_t(arguments[1]), parent > 1 else { exit(2) }
        let lock = arguments[2]
        setsid() // a closed terminal must not take the keeper along
        signal(SIGHUP, SIG_IGN)
        signal(SIGPIPE, SIG_IGN)
        guard let exit = ExitWatch(parent) else { return restore(unless: lock) }
        // BetterDock hides Apple's Dock only after reading this.
        FileHandle.standardOutput.write(KeeperProtocol.ready)
        exit.wait()
        restore(unless: lock)
    }

    /// Not right away: a new copy of BetterDock may be on its way.
    /// And not only once: preferences can be busy while a session ends.
    private static func restore(unless lock: String) {
        for _ in 0..<8 {
            usleep(150_000)
            if KeeperProtocol.isRunning(lock) { return }
        }
        for attempt in 0..<60 {
            if attempt > 0 { sleep(1) }
            let done = AppleDock.alone { () -> Bool in
                // Asked again inside the lock. A copy that starts now waits outside it.
                if KeeperProtocol.isRunning(lock) { return true }
                let dock = AppleDock()
                try? dock.restore()
                return !dock.isHidden
            }
            if done { return }
        }
    }
}

/// Waits in the kernel, without a timer.
private struct ExitWatch {
    private let queue: Int32

    /// nil when the process is already gone.
    init?(_ pid: pid_t) {
        queue = kqueue()
        var change = kevent(ident: UInt(pid), filter: Int16(EVFILT_PROC), flags: UInt16(EV_ADD | EV_ONESHOT),
                            fflags: NOTE_EXIT, data: 0, udata: nil)
        guard queue >= 0, kevent(queue, &change, 1, nil, 0, nil) == 0 else { return nil }
    }

    func wait() {
        var event = kevent()
        while kevent(queue, nil, 0, &event, 1, nil) < 0 && errno == EINTR {}
    }
}
