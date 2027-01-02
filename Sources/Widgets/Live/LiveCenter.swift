import Combine
import Foundation

/// Something the live card can show.
enum LiveActivity: Hashable {
    /// When nothing else goes on.
    case time
    case music, timer
    /// A timer of Apple's Clock or of Siri.
    case clockTimer
    /// Something that has just happened, when it is shown in a shape of its own.
    case moment
}

/// Decides what the live card shows: what goes on right now, and for a moment what has just happened.
/// It asks nobody. Everything comes from sources that say by themselves when they change.
final class LiveCenter: LiveSource {
    static let shared = LiveCenter()

    /// All that goes on, the most important first. Never empty.
    @Published private(set) var activities: [LiveActivity] = [.time]
    /// What has just happened. Goes by itself.
    @Published private(set) var shown: Shown?
    /// What the user turned to. Holds for as long as it goes on.
    @Published private var chosen: LiveActivity?

    var main: LiveActivity { chosen ?? activities[0] }
    /// The one beside it, in a bubble of its own.
    var second: LiveActivity? { Self.second(activities, main: main) }

    /// How much room the card takes.
    @Published private(set) var need = LiveNeed.time

    /// A key in the big shapes did something that needs the screen.
    let dismissed = PassthroughSubject<Void, Never>()
    /// The user moves the volume here, so there is nothing to tell.
    func expectLoudness() { loudnessCountsFrom = Date().addingTimeInterval(1.5) }

    /// A moment on its way.
    struct Shown: Equatable {
        /// Another one for each that begins anew.
        var id: Int
        var moment: LiveMoment
        var start: Date
    }

    /// The state everything is decided by.
    struct Snapshot: Equatable {
        enum Clock { case idle, active, done }
        var track: Track?
        var isPlaying = false
        var timer = Clock.idle
        var timerLength: TimeInterval = 0
        var hasClockTimer = false
        var power = PowerState()
        var output = ""
        var isBuiltIn = true
        /// nil when the output has none of its own.
        var volume: Double?
        var isMuted = false
    }

    /// As long as this every moment can be seen, also when the next one waits already.
    static let least: TimeInterval = 1.5
    /// Nobody wants to watch a queue.
    private static let longest = 3
    /// Worth a word when the battery falls to one of these.
    private static let low = [20, 10, 5]
    private var sinks = Set<AnyCancellable>()
    private var last: Snapshot?
    private var isPending = false
    private var end: DispatchWorkItem?
    private var waiting: [LiveMoment] = []
    private var count = 0
    /// The pointer is on a moment that can be clicked.
    @Published private(set) var isHeld = false
    /// New headphones bring their own volume. That is nobody's doing.
    private var loudnessCountsFrom = Date.distantPast
    /// Until then changes are only the sources waking up.
    private var quietUntil = Date.distantPast

    override func attach() {
        let changes: [AnyPublisher<Void, Never>] = [
            NowPlaying.shared.$playback.map { _ in }.eraseToAnyPublisher(), TimerCenter.shared.$countdown.map { _ in }.eraseToAnyPublisher(),
            BatteryMonitor.shared.$state.map { _ in }.eraseToAnyPublisher(), VolumeMonitor.shared.$state.map { _ in }.eraseToAnyPublisher()]
        Publishers.MergeMany(changes).sink { [weak self] in self?.lookSoon() }.store(in: &sinks)
        ClockTimers.shared.$entry.map { $0 != nil }.removeDuplicates().sink { [weak self] _ in self?.lookSoon() }.store(in: &sinks)
        ClockTimers.shared.rang = { MomentSources.shared.happened.send(.timer(length: $0)) }
        MomentSources.shared.happened.sink { [weak self] in self?.hear($0) }.store(in: &sinks)
    }

    override func detach() { sinks = []; last = nil; endMoments() }
    override func start() { quietUntil = Date().addingTimeInterval(2); lookSoon() }
    override func stop() { endMoments() }

    /// Once all sources have their new values.
    private func lookSoon() {
        guard !isPending else { return }
        isPending = true
        DispatchQueue.main.async { [weak self] in self?.look() }
    }

    private func look() {
        isPending = false
        #if DEBUG
        if isPretending { return }
        #endif
        let playback = NowPlaying.shared.playback, battery = BatteryMonitor.shared.state, sound = VolumeMonitor.shared.state
        let timer: Snapshot.Clock = switch TimerCenter.shared.countdown.phase { case .ready: .idle; case .running, .paused: .active; case .done: .done }
        take(Snapshot(track: playback?.track, isPlaying: playback?.isPlaying == true, timer: timer, timerLength: TimerCenter.shared.countdown.length,
                      hasClockTimer: ClockTimers.shared.entry != nil, power: battery,
                      output: sound.device, isBuiltIn: sound.isBuiltIn, volume: sound.level.map(Double.init), isMuted: sound.isMuted))
    }

    func take(_ new: Snapshot) {
        guard new != last else { return }
        let old = last
        last = new
        let order = Self.order(new)
        if let chosen, !order.contains(chosen) { self.chosen = nil }
        if order != activities { activities = order }
        let need = LiveNeed(order, new.track)
        if need != self.need { self.need = need }
        guard let old else { return }
        if new.output != old.output { loudnessCountsFrom = Date().addingTimeInterval(2) }
        if let moment = Self.moment(from: old, to: new), moment.kind != .volume || Date() >= loudnessCountsFrom { hear(moment) } else { update(new.power) }
    }

    // MARK: Rules

    static func order(_ state: Snapshot) -> [LiveActivity] {
        var result: [LiveActivity] = []
        if state.timer == .done { result.append(.timer) }
        if state.isPlaying { result.append(.music) }
        if state.timer == .active { result.append(.timer) }
        if state.hasClockTimer { result.append(.clockTimer) }
        // A song on hold is still there, until its player is closed.
        if state.track != nil, !state.isPlaying { result.append(.music) }
        return result + [.time]
    }

    /// Never the time: a song on hold shows that as well.
    static func second(_ activities: [LiveActivity], main: LiveActivity) -> LiveActivity? { activities.first { $0 != main && $0 != .time } }

    static func moment(from old: Snapshot, to new: Snapshot) -> LiveMoment? {
        if let now = new.power.percent, let before = old.power.percent {
            if new.power.isPluggedIn != old.power.isPluggedIn { return new.power.isPluggedIn ? .charging(new.power) : .unplugged(new.power) }
            if new.power.isPluggedIn, now >= 100, before < 100 { return .charged }
            if !new.power.isPluggedIn, low.contains(where: { now <= $0 && before > $0 }) { return .low(now) }
            if new.power.isLowPower != old.power.isLowPower { return .saving(new.power.isLowPower, percent: now) }
        }
        if new.timer == .done, old.timer != .done { return .timer(length: new.timerLength) }
        // Taking headphones off is no news.
        if new.output != old.output { return old.output.isEmpty || new.output.isEmpty || new.isBuiltIn ? nil : .output(new.output) }
        if new.isPlaying, let track = new.track, track != old.track || !old.isPlaying && old.track == nil { return .song(title: track.title, artist: track.artist) }
        if let level = new.volume, let before = old.volume, level != before || new.isMuted != old.isMuted { return .volume(level, isMuted: new.isMuted) }
        return nil
    }

    // MARK: Moments

    /// Something happened. Shows it if the user wants to see that.
    private func hear(_ moment: LiveMoment) {
        let options = WidgetOptions.shared
        // A greeting comes just when everything wakes up.
        guard isLive, options.showsMoments, !options.mutedMoments.contains(moment.kind), Date() >= quietUntil || moment.kind == .welcome else { return }
        tell(moment)
    }

    func tell(_ moment: LiveMoment) {
        guard let now = shown else { return show(moment) }
        if moment.continues(now.moment) {
            shown?.moment = moment
            return endIn(moment.length)
        }
        if moment.isAnswer || moment.kind == now.moment.kind { return show(moment) }
        waiting.removeAll { $0.kind == moment.kind }
        waiting = (waiting + [moment]).suffix(Self.longest)
        if !isHeld { endIn(max(0, Self.least - Date().timeIntervalSince(now.start))) }
    }

    /// For trying it out: at once, whatever else goes on.
    func play(_ moment: LiveMoment) {
        waiting = []
        show(moment)
    }

    private func show(_ moment: LiveMoment) {
        count += 1
        if isHeld { isHeld = false }
        shown = Shown(id: count, moment: moment, start: Date())
        endIn(waiting.isEmpty ? moment.length : Self.least)
    }

    /// The same charger, and by now macOS knows how long it will take.
    private func update(_ power: PowerState) {
        switch shown?.moment {
        case .charging(let old) where power.isPluggedIn && old != power: shown?.moment = .charging(power)
        case .unplugged(let old) where !power.isPluggedIn && old != power: shown?.moment = .unplugged(power)
        default: break
        }
    }

    private func endIn(_ time: TimeInterval) {
        end?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.waiting.isEmpty { self.endMoments() } else { self.show(self.waiting.removeFirst()) }
        }
        end = work
        DispatchQueue.main.asyncAfter(deadline: .now() + time, execute: work)
    }

    func endMoments() {
        end?.cancel()
        end = nil
        waiting = []
        if isHeld { isHeld = false }
        if shown != nil { shown = nil }
    }

    /// It waits for a click for as long as the pointer is on it, but not forever.
    /// - Returns: false if there is nothing to click.
    func hold(_ on: Bool) -> Bool {
        guard shown?.moment.action != nil else { return false }
        if isHeld != on { isHeld = on; endIn(on ? 12 : 0.7) }
        return true
    }

    /// What a click on it does. Not at once: the click was meant for what was there before.
    func takeAction(at now: Date = Date()) -> LiveMoment.Action? {
        guard let shown, let action = shown.moment.action, now.timeIntervalSince(shown.start) > 0.45 else { return nil }
        endMoments()
        return action
    }

    /// The next one, or the one before.
    func turn(_ step: Int) {
        guard activities.count > 1, let index = activities.firstIndex(of: main) else { return }
        chosen = activities[((index + step) % activities.count + activities.count) % activities.count]
    }

    func turn(to activity: LiveActivity) { if activities.contains(activity) { chosen = activity } }

    #if DEBUG
    func pretend(_ activities: [LiveActivity], chosen: LiveActivity? = nil) { (self.activities, self.chosen, isPretending, need) = (activities, chosen, true, LiveNeed(activities, NowPlaying.shared.playback?.track)) }
    func pretend(_ moment: LiveMoment?) { count += 1; shown = moment.map { Shown(id: count, moment: $0, start: Date()) }; isPretending = true }
    /// The same one with new numbers.
    func pretendMore(_ moment: LiveMoment) { shown?.moment = moment }
    private var isPretending = false
    #endif
}
