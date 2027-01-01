import Combine
import Foundation

/// Something the live card can show.
enum LiveActivity: Hashable {
    /// When nothing else goes on.
    case time
    case music, timer, power
    /// Sound goes somewhere new: headphones, a speaker.
    case sound
}

/// Decides what the live card shows: what goes on right now, and for a moment what has just happened.
/// It asks nobody. Everything comes from sources that say by themselves when they change.
final class LiveCenter: LiveSource {
    static let shared = LiveCenter()

    /// All that goes on, the most important first. Never empty.
    @Published private(set) var activities: [LiveActivity] = [.time]
    /// What has just happened. Goes by itself.
    @Published private(set) var news: LiveActivity?
    /// What the user turned to. Holds for as long as it goes on.
    @Published private var chosen: LiveActivity?

    var main: LiveActivity { chosen ?? activities[0] }
    /// The one beside it, in a bubble of its own.
    var second: LiveActivity? { Self.second(activities, main: main) }

    /// The state everything is decided by.
    struct Snapshot: Equatable {
        enum Clock { case idle, active, done }
        var track: Track?
        var isPlaying = false
        var timer = Clock.idle
        var isPluggedIn = true
        var percent: Int?
        var output = ""
        var isBuiltIn = true
    }

    static let newsTime: TimeInterval = 3.4
    private static let low = 20
    private var sinks = Set<AnyCancellable>()
    private var last: Snapshot?
    private var isPending = false
    private var end: DispatchWorkItem?
    /// Until then changes are only the sources waking up.
    private var quietUntil = Date.distantPast

    override func attach() {
        let changes: [AnyPublisher<Void, Never>] = [
            NowPlaying.shared.$playback.map { _ in }.eraseToAnyPublisher(), TimerCenter.shared.$countdown.map { _ in }.eraseToAnyPublisher(),
            BatteryMonitor.shared.$state.map { _ in }.eraseToAnyPublisher(), VolumeMonitor.shared.$state.map { _ in }.eraseToAnyPublisher()]
        Publishers.MergeMany(changes).sink { [weak self] in self?.lookSoon() }.store(in: &sinks)
    }

    override func detach() { sinks = []; last = nil; endNews() }
    override func start() { quietUntil = Date().addingTimeInterval(2); lookSoon() }
    override func stop() { endNews() }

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
        take(Snapshot(track: playback?.track, isPlaying: playback?.isPlaying == true, timer: timer, isPluggedIn: battery.isPluggedIn, percent: battery.percent,
                      output: sound.device, isBuiltIn: sound.isBuiltIn))
    }

    func take(_ new: Snapshot) {
        guard new != last else { return }
        let old = last
        last = new
        let order = Self.order(new)
        if let chosen, !order.contains(chosen) { self.chosen = nil }
        if order != activities { activities = order }
        if isLive, Date() >= quietUntil, WidgetOptions.shared.showsNews, let old, let item = Self.news(from: old, to: new) { tell(item) }
    }

    // MARK: Rules

    static func order(_ state: Snapshot) -> [LiveActivity] {
        var result: [LiveActivity] = []
        if state.timer == .done { result.append(.timer) }
        if state.isPlaying { result.append(.music) }
        if state.timer == .active { result.append(.timer) }
        // A song on hold is still there, until its player is closed.
        if state.track != nil, !state.isPlaying { result.append(.music) }
        return result + [.time]
    }

    /// Never the time: a song on hold shows that as well.
    static func second(_ activities: [LiveActivity], main: LiveActivity) -> LiveActivity? { activities.first { $0 != main && $0 != .time } }

    static func news(from old: Snapshot, to new: Snapshot) -> LiveActivity? {
        if let level = new.percent, new.isPluggedIn != old.isPluggedIn || !new.isPluggedIn && level <= low && (old.percent ?? 100) > low { return .power }
        if new.output != old.output, !old.output.isEmpty, !new.output.isEmpty, !new.isBuiltIn { return .sound }
        if new.isPlaying, new.track != nil, new.track != old.track || !old.isPlaying && old.track == nil { return .music }
        return nil
    }

    // MARK: News

    private func tell(_ item: LiveActivity) {
        news = item
        end?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.news = nil }
        end = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.newsTime, execute: work)
    }

    func endNews() {
        end?.cancel()
        end = nil
        if news != nil { news = nil }
    }

    /// The next one, or the one before.
    func turn(_ step: Int) {
        guard activities.count > 1, let index = activities.firstIndex(of: main) else { return }
        chosen = activities[((index + step) % activities.count + activities.count) % activities.count]
    }

    func turn(to activity: LiveActivity) { if activities.contains(activity) { chosen = activity } }

    #if DEBUG
    func pretend(_ activities: [LiveActivity], chosen: LiveActivity? = nil) { (self.activities, self.chosen, isPretending) = (activities, chosen, true) }
    private var isPretending = false
    #endif
}
