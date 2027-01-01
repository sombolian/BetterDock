import Foundation

/// One window from the click until everything is as the user wants it.
///
/// It may fly, or macOS moves it when that isn't possible. That takes half a
/// second too, and a click in that time counts just the same: what macOS has
/// begun can't be stopped, but when it is done the window is brought back.
final class FlightTrip {
    enum Phase { case waiting, flying, plain, over }

    struct Hands {
        /// Calls back once the pictures are there, however late. Maybe never.
        var picture: (@escaping () -> Void) -> Void
        /// Lets the picture fly. From then on the flight reports to this trip.
        var fly: (WindowFlight.Goal) -> WindowFlight
        /// The way macOS does it. Answers when it is done, with false if it couldn't.
        var plainly: (WindowFlight.Goal, @escaping (Bool) -> Void) -> Void
        /// Done, and by now wanted elsewhere.
        var again: (WindowFlight.Goal) -> Void
        /// This trip is over.
        var ended: () -> Void
        var after: (TimeInterval, @escaping () -> Void) -> Void = { DispatchQueue.main.asyncAfter(deadline: .now() + $0, execute: $1) }
    }

    /// Without a picture there is nothing to fly, and the click must not wait for
    /// it forever. But starting late looks better than flying to the wrong place.
    static let patience: TimeInterval = 0.2

    private(set) var phase = Phase.waiting
    private(set) var goal: WindowFlight.Goal
    private(set) var flight: WindowFlight?
    /// Who has the focus meanwhile. Nobody, when macOS does it.
    var turnTaking: FlightTurn?
    /// Something visible has happened. For callers that don't want to wait for the end.
    var onStart: () -> Void = {}

    /// Where it was to go at first.
    private let first: WindowFlight.Goal
    /// nil once it is over.
    private var hands: Hands?
    private var completion: ((Bool) -> Void)?

    init(to goal: WindowFlight.Goal, hands: Hands, completion: ((Bool) -> Void)? = nil) {
        (self.goal, first, self.hands, self.completion) = (goal, goal, hands, completion)
    }

    func start(flies: Bool = true) {
        guard flies else { return goPlainly() }
        if goal == .window { turnTaking?.wants(.window) }
        hands?.after(Self.patience) { [weak self] in if self?.phase == .waiting { self?.decide(hasPicture: false) } }
        hands?.picture { [weak self] in if self?.phase == .waiting { self?.decide(hasPicture: true) } }
    }

    /// Another click.
    func turn() {
        guard phase != .over else { return }
        goal = goal.other
        turnTaking?.wants(goal)
        flight?.turn()
    }

    private func decide(hasPicture: Bool) {
        // Clicked again before anything could be seen.
        guard goal == first else { return finish(true) }
        guard hasPicture, let hands else { return goPlainly() }
        phase = .flying
        flight = hands.fly(goal)
        flight?.start()
        onStart()
    }

    // MARK: What the flight reports

    /// It has landed, or it gives up and says so right after this.
    func flightEnded() {
        flight = nil
        hands?.after(0) { [weak self] in if self?.phase == .flying { self?.finish(true) } }
    }

    func goPlainly() {
        guard let hands, phase != .over else { return }
        phase = .plain
        let asked = goal
        hands.plainly(asked) { [weak self] worked in
            guard let self, self.phase == .plain else { return }
            let goal = self.goal
            self.finish(worked)
            if goal != asked { hands.again(goal) }
        }
    }

    private func finish(_ worked: Bool) {
        guard phase != .over else { return }
        phase = .over
        let (hands, completion) = (self.hands, self.completion)
        (self.hands, self.completion, onStart) = (nil, nil, {})
        hands?.ended()
        completion?(worked)
    }

    /// BetterDock is quitting.
    func abort() {
        phase = .over
        hands = nil
        flight?.abort()
        flight = nil
    }

    /// Reports now instead of at the end. Only once in any case.
    func reportEarly() {
        let completion = completion
        self.completion = nil
        completion?(true)
    }
}
