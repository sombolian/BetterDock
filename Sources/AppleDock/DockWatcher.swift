import Foundation

/// Runs the keeper, a tiny program that brings Apple's Dock back when BetterDock
/// disappears without saying goodbye. If the keeper dies, another takes over.
final class DockWatcher {
    /// It can't be kept alive. Nothing may stay hidden without it.
    var onFailure: () -> Void = {}

    private let program: URL
    private let lock: String
    private var keeper: Process?
    private var isWanted = false
    private var starts: [TimeInterval] = []

    init(program: URL = DockWatcher.bundled, lock: String = (Bundle.main.bundleIdentifier ?? "BetterDock") + ".lock") {
        self.program = program
        self.lock = lock
    }

    static var bundled: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/DockKeeper") }
    var pid: pid_t? { keeper?.isRunning == true ? keeper?.processIdentifier : nil }

    /// Answers on the main thread once the keeper is really watching.
    func start(_ done: @escaping (Bool) -> Void) {
        isWanted = true
        if pid != nil { return done(true) }
        run(done)
    }

    func stop() {
        isWanted = false
        keeper?.terminate()
        keeper = nil
    }

    private func run(_ done: @escaping (Bool) -> Void) {
        let process = Process(), pipe = Pipe()
        process.executableURL = program
        process.arguments = ["\(getpid())", lock]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        var answer: ((Bool) -> Void)? = done
        let reply: (Bool) -> Void = { worked in
            DispatchQueue.main.async {
                pipe.fileHandleForReading.readabilityHandler = nil
                answer?(worked)
                answer = nil
            }
        }
        pipe.fileHandleForReading.readabilityHandler = { reply($0.availableData.starts(with: KeeperProtocol.ready)) }
        process.terminationHandler = { [weak self] process in
            reply(false)
            DispatchQueue.main.async { self?.ended(process) }
        }
        starts.append(ProcessInfo.processInfo.systemUptime)
        do {
            try process.run()
            keeper = process
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { reply(false) }
        } catch { reply(false) }
    }

    private func ended(_ process: Process) {
        guard isWanted, process === keeper else { return }
        keeper = nil
        let now = ProcessInfo.processInfo.systemUptime
        starts.removeAll { now - $0 > 30 }
        // Killed now and then is fine. Dying again and again is not.
        guard starts.count < 6 else { return onFailure() }
        run { [weak self] worked in if !worked, self?.isWanted == true, self?.pid == nil { self?.onFailure() } }
    }
}
