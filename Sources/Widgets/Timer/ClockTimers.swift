import Foundation

/// The timers of Apple's Clock, also those one asks Siri for. macOS gives no app control
/// over them, but the Clock writes them into its settings, and macOS says when they change.
/// So nothing here ever has to ask.
final class ClockTimers: LiveSource {
    static let shared = ClockTimers()

    struct Entry: Equatable {
        var countdown: Countdown
        /// What the user called it.
        var title = ""
    }

    /// The one that ends first. nil when none is on.
    @Published private(set) var entry: Entry? { didSet { if let entry { last = entry } } }
    /// Also after it is over, for what is just fading out.
    private(set) var last: Entry?
    /// The moment the card shows. Moves only when it would look different.
    @Published private(set) var now = Date()
    /// One has just ended while it was being shown.
    var rang: (TimeInterval) -> Void = { _ in }

    static let domain = "com.apple.mobiletimerd", key = "MTTimers"
    private let store: UserDefaults?
    /// For as long as somebody wants to know.
    private var ear: Ear?
    private var redraw: Timer?

    init(store: UserDefaults? = UserDefaults(suiteName: ClockTimers.domain)) { self.store = store }

    /// Hears when another program changes its settings.
    private final class Ear: NSObject {
        private let store: UserDefaults, heard: () -> Void
        init(_ store: UserDefaults, _ heard: @escaping () -> Void) {
            (self.store, self.heard) = (store, heard)
            super.init()
            store.addObserver(self, forKeyPath: ClockTimers.key, options: [], context: nil)
        }
        deinit { store.removeObserver(self, forKeyPath: ClockTimers.key) }
        override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) { heard() }
    }

    override func attach() {
        #if DEBUG
        if TestSamples.isActive { return }
        #endif
        guard ear == nil, let store else { return }
        ear = Ear(store) { [weak self] in DispatchQueue.main.async { if self?.ear != nil { self?.look() } } }
        look()
    }

    override func detach() {
        ear = nil
        redraw?.invalidate()
        entry = nil
    }

    override func start() { tick() }
    override func stop() { redraw?.invalidate() }

    private func look() { take(Self.entry(in: store?.object(forKey: Self.key), at: Date())) }

    func take(_ new: Entry?) {
        if new != entry { entry = new }
        tick()
    }

    // MARK: Reading

    /// The first one to end, or else the paused one with the least time left.
    static func entry(in saved: Any?, at now: Date) -> Entry? {
        let list = (saved as? [String: Any])?["MTTimers"] as? [[String: Any]] ?? []
        let all = list.compactMap { ($0["$MTTimer"] as? [String: Any]).flatMap { entry($0, at: now) } }
        let running = all.filter(\.countdown.isRunning)
        return (running.isEmpty ? all : running).min { $0.countdown.left(at: now) < $1.countdown.left(at: now) }
    }

    private static func entry(_ timer: [String: Any], at now: Date) -> Entry? {
        guard let state = (timer["MTTimerState"] as? NSNumber)?.intValue, let length = (timer["MTTimerDuration"] as? NSNumber)?.doubleValue, length > 0,
              let fires = timer["MTTimerFireTime"] as? [String: Any] else { return nil }
        // The Clock's own name for the one in its window.
        let title = (timer["MTTimerTitle"] as? String).flatMap { $0 == "CURRENT_TIMER" ? nil : $0 } ?? ""
        switch state {
        case 2:
            guard let left = ((fires["$MTTimerTimeInterval"] as? [String: Any])?["MTTimerTimeInterval"] as? NSNumber)?.doubleValue, left > 0 else { return nil }
            return Entry(countdown: Countdown(length: max(length, left), phase: .paused(left: left)), title: title)
        case 3:
            guard let end = (fires["$MTTimerDate"] as? [String: Any])?["MTTimerTimeDate"] as? Date, end > now else { return nil }
            return Entry(countdown: Countdown(length: max(length, end.timeIntervalSince(now)), phase: .running(until: end)), title: title)
        default: return nil
        }
    }

    // MARK: Time

    private func tick() {
        now = Date()
        redraw?.invalidate()
        guard let countdown = entry?.countdown else { return }
        if let end = countdown.end, end <= now {
            entry = nil
            if isLive { rang(countdown.length) }
            // Another one may still be running.
            return look()
        }
        // Out of sight nobody has to draw it, and the first look later puts it right.
        guard isLive, let wait = countdown.nextChange(at: now) else { return }
        let redraw = Timer(timeInterval: wait, repeats: false) { [weak self] _ in self?.tick() }
        redraw.tolerance = wait > 1 ? 0.3 : 0.02
        RunLoop.main.add(redraw, forMode: .common)
        self.redraw = redraw
    }

    #if DEBUG
    func pretend(_ entry: Entry?) { (self.entry, now) = (entry, Date()) }
    #endif
}
