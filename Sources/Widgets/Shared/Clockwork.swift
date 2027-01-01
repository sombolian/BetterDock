import AppKit

/// The current minute, for everything that shows a time. One timer for all.
final class MinuteTicker: LiveSource {
    static let shared = MinuteTicker()
    @Published private(set) var now = Date()
    private var timer: Timer?
    private var tokens: [NSObjectProtocol] = []

    override init() {
        super.init()
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            tokens.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                if self?.isLive == true { self?.tick() }
            })
        }
    }

    override func start() { tick() }
    override func stop() { timer?.invalidate() }

    /// One shot at a time, so it stays on the minute whatever happens to the clock.
    private func tick() {
        now = Date()
        timer?.invalidate()
        let timer = Timer(fire: Self.nextMinute(after: now), interval: 0, repeats: false) { [weak self] _ in self?.tick() }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    static func nextMinute(after date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60 + 60)
    }
}

/// Runs only for a clock with a second hand.
final class SecondTicker: LiveSource {
    static let shared = SecondTicker()
    @Published private(set) var now = Date()
    private var timer: Timer?

    override func start() {
        now = Date()
        let timer = Timer(fire: Date(timeIntervalSinceReferenceDate: now.timeIntervalSinceReferenceDate.rounded(.up)), interval: 1,
                          repeats: true) { [weak self] _ in self?.now = Date() }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    override func stop() { timer?.invalidate() }
}

/// Today's date. macOS says when a new day begins.
final class DayTicker: LiveSource {
    static let shared = DayTicker()
    @Published private(set) var today = Date()
    private var tokens: [NSObjectProtocol] = []

    override init() {
        super.init()
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange,
                     NSLocale.currentLocaleDidChangeNotification] {
            tokens.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.today = Date() })
        }
    }
    override func start() { today = Date() }
}
