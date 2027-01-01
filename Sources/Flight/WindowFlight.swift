import CoreGraphics
import Foundation

/// One window on its way into its tile or out of it.
///
/// The picture always follows the user's last wish at once. The real window is
/// slower and follows behind, one checked step at a time. The flight is over
/// when both have arrived.
final class WindowFlight {
    enum Goal {
        case tile, window
        var other: Goal { self == .tile ? .window : .tile }
    }

    /// Where the real window is.
    private enum Place { case home, minimized, minimizedOffStage, offStage }

    /// What is done to the real window. Tests bring their own.
    struct Hands {
        var putAway: (_ gone: @escaping () -> Void, _ done: @escaping (RealWindow.Answer) -> Void) -> Void
        var leave: (@escaping (RealWindow.Answer) -> Void) -> Void
        var restore: (@escaping (RealWindow.Answer) -> Void) -> Void
        var minimizeAgain: (@escaping (RealWindow.Answer) -> Void) -> Void
        var comeHome: (@escaping (RealWindow.Answer) -> Void) -> Void
        var isVisibleAtHome: () -> Bool
        /// Brings the window forward. A step of its own: hiding the app while it
        /// is still coming forward would bring it back.
        var focus: (_ done: @escaping () -> Void) -> Void
        /// The way macOS does it, when ours doesn't work.
        var plainly: (Goal) -> Void
    }

    private(set) var goal: Goal
    private(set) var progress: CGFloat
    private(set) var isOver = false
    let duration: TimeInterval
    /// The picture has arrived where the real window will appear in a moment.
    var awaitsWindow: Bool { !isOver && goal == .window && progress <= 0 }
    var draw: (CGFloat) -> Void = { _ in }
    /// The picture can go.
    var onEnd: () -> Void = {}

    /// nil once it is over. They hold on to whoever holds on to this flight, and
    /// with it to a full-size picture.
    private var hands: Hands?
    private var place: Place
    private var isBusy = false
    /// The real window is out of sight, so its picture may be elsewhere.
    private var isClear = false
    private var ticks = 0
    /// How long, and for how many frames, the real window is there under the picture.
    private var waited: TimeInterval = 0
    private var framesShown = 0

    init(to goal: Goal, duration: TimeInterval, hands: Hands) {
        self.goal = goal
        self.duration = duration
        self.hands = hands
        place = goal == .tile ? .home : .minimized
        progress = goal == .tile ? 0 : 1
    }

    func start() {
        draw(progress)
        // Coming out of the tile there is nothing to cover first.
        if goal == .window { work() }
    }

    /// Another click: turn round, from wherever the picture is.
    func turn() {
        guard !isOver else { return }
        goal = goal.other
        (waited, framesShown) = (0, 0)
        if ticks >= 2 { work() }
    }

    /// Once per frame of the display.
    func tick(_ elapsed: TimeInterval) {
        guard !isOver else { return }
        ticks += 1
        // The picture has to be on screen before the window under it may go.
        if ticks == 2 { work() }
        if isClear {
            let step = CGFloat(elapsed / duration)
            progress = goal == .tile ? min(1, progress + step) : max(0, progress - step)
            draw(progress)
            work()
        }
        finishIfDone(elapsed)
    }

    // MARK: The real window

    /// Takes the next step toward the goal. One at a time.
    private func work() {
        guard !isBusy, let hands else { return }
        switch (place, goal) {
        case (.home, .window), (.minimized, .tile): break
        case (.home, .tile):
            take({ [hands] done in hands.putAway({ [weak self] in self?.isClear = true }, done) }, to: .minimized)
        case (.minimized, .window): take(hands.leave, to: .minimizedOffStage)
        case (.minimizedOffStage, .window):
            // It takes half a second at least. Finished before the picture is
            // there, the window would have to wait at the edge of the screen.
            guard progress * CGFloat(duration) <= 0.4 else { return }
            take(hands.restore, to: .offStage)
        case (.offStage, .tile): take(hands.minimizeAgain, to: .minimizedOffStage)
        case (.minimizedOffStage, .tile): take(hands.comeHome, to: .minimized)
        case (.offStage, .window):
            // Only under the picture. Otherwise there would be two for a moment.
            guard progress <= 0 else { return }
            isClear = false
            take(hands.comeHome, to: .home)
        }
    }

    private func take(_ step: (@escaping (RealWindow.Answer) -> Void) -> Void, to next: Place) {
        isBusy = true
        step { [weak self] answer in
            guard let self, !self.isOver else { return }
            self.isBusy = false
            switch answer {
            case .gone: self.end()
            case .refused: self.giveUp(from: self.place)
            case .done:
                self.place = next
                if next == .home { return self.bringForward() }
                self.isClear = true
                self.work()
            }
        }
    }

    private func bringForward() {
        guard goal == .window else { return work() }
        isBusy = true
        hands?.focus { [weak self] in
            self?.isBusy = false
            self?.work()
        }
    }

    // MARK: The end

    private func finishIfDone(_ elapsed: TimeInterval) {
        guard !isBusy, !isOver else { return }
        if goal == .tile { return place == .minimized && progress >= 1 ? end() : () }
        guard place == .home, progress <= 0 else { return }
        // Stay on top until the real window has surely been drawn.
        waited += elapsed
        framesShown = hands?.isVisibleAtHome() == true ? framesShown + 1 : 0
        if framesShown >= 3 || waited > 0.5 { end() }
    }

    private func end() {
        guard !isOver else { return }
        isOver = true
        let last = onEnd
        (hands, onEnd, draw) = (nil, {}, { _ in })
        last()
    }

    /// The picture goes, macOS does it. But first the window has to be home.
    private func giveUp(from place: Place) {
        let finish = { [weak self] in
            guard let self, !self.isOver else { return }
            let goal = self.goal, hands = self.hands
            self.end()
            hands?.plainly(goal)
        }
        guard place == .offStage || place == .minimizedOffStage else { return finish() }
        isBusy = true
        hands?.comeHome { _ in finish() }
    }

    /// BetterDock is quitting.
    func abort() { end() }
}
