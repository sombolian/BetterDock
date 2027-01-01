import Combine
import Foundation

/// Decides which Dock is on screen: ours or Apple's, both only if the user wants both.
final class DockTakeover: ObservableObject {
    enum State: Equatable {
        /// Not decided yet. Ours waits, so there are never two.
        case preparing
        case replaced
        case sideBySide
        /// Apple's Dock can't be hidden, so ours stays away. Says why.
        case failed(String)

        var showsOurs: Bool { self == .replaced || self == .sideBySide }
    }

    @Published private(set) var state = State.preparing
    /// Apple's Dock was hidden for the first time in this session.
    var onReplaced: () -> Void = {}

    private let dock: AppleDock
    private let keeper: DockWatcher
    private let queue = DispatchQueue(label: "betterdock.takeover", qos: .userInitiated)
    private var wantsReplaced = false
    private var turn = 0
    private var repairs: [TimeInterval] = []
    private let pause: TimeInterval

    init(dock: AppleDock = AppleDock(), keeper: DockWatcher = DockWatcher(), pause: TimeInterval = 1) {
        self.dock = dock
        self.keeper = keeper
        self.pause = pause
        keeper.onFailure = { [weak self] in
            guard let self, self.wantsReplaced else { return }
            self.giveUp("The helper that brings it back after a crash won’t run.")
        }
    }

    func replace() {
        wantsReplaced = true
        turn += 1
        let turn = turn
        if !state.showsOurs { state = .preparing }
        keeper.start { [weak self] isWatching in
            guard let self, self.turn == turn, self.wantsReplaced else { return }
            guard isWatching else { return self.giveUp("The helper that brings it back after a crash won’t run.") }
            self.change({ try $0.hide() }) { [weak self] problem in
                guard let self, self.turn == turn, self.wantsReplaced else { return }
                if let problem { return self.giveUp(problem) }
                self.state = .replaced
                self.onReplaced()
            }
        }
    }

    /// Both Docks, as the user asked.
    func share() {
        wantsReplaced = false
        turn += 1
        let turn = turn
        bringBack(turn) { [weak self] _ in
            self?.keeper.stop()
            self?.state = .sideBySide
        }
    }

    /// Tries for about a minute. Until Apple's Dock is back, ours stays: one Dock
    /// is right, none is not.
    private func bringBack(_ turn: Int, attempt: Int = 0, then done: @escaping (Bool) -> Void) {
        change({ try $0.restore() }) { [weak self] problem in
            guard let self, self.turn == turn else { return }
            guard problem != nil, attempt < 60 else { return done(problem == nil) }
            if self.state == .preparing { self.state = .replaced }
            DispatchQueue.main.asyncAfter(deadline: .now() + self.pause) { self.bringBack(turn, attempt: attempt + 1, then: done) }
        }
    }

    /// Before quitting. Returns once Apple's Dock is back; if that fails the keeper goes on trying.
    func end() {
        wantsReplaced = false
        turn += 1
        queue.sync {
            let isBack = AppleDock.alone { (try? dock.restore()) != nil }
            if isBack { keeper.stop() }
        }
    }

    /// ⌥⌘D and System Settings can bring Apple's Dock back. There is still only one.
    func repair() {
        guard state == .replaced else { return }
        queue.async { [weak self] in
            guard let self, !self.dock.isIntact else { return }
            DispatchQueue.main.async {
                let now = ProcessInfo.processInfo.systemUptime
                self.repairs = self.repairs.filter { now - $0 < 60 } + [now]
                guard self.state == .replaced, self.repairs.count <= 5 else { return }
                self.replace()
            }
        }
    }

    private func giveUp(_ reason: String) {
        wantsReplaced = false
        turn += 1
        bringBack(turn) { [weak self] isBack in
            self?.keeper.stop()
            self?.state = isBack ? .failed(reason) : .sideBySide
        }
    }

    private func change(_ work: @escaping (AppleDock) throws -> Void, then done: @escaping (String?) -> Void) {
        queue.async { [dock] in
            var problem: String?
            do { try AppleDock.alone { try work(dock) } } catch { problem = error.localizedDescription }
            DispatchQueue.main.async { done(problem) }
        }
    }
}
