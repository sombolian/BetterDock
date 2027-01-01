import AppKit

/// The one countdown. It rings on time whether or not its tile can be seen, and
/// goes on after BetterDock was closed and opened again.
final class TimerCenter: LiveSource {
    static let shared = TimerCenter()

    @Published private(set) var countdown: Countdown
    /// The moment the tile shows. Moves only when the tile would look different.
    @Published private(set) var now = Date()

    private let options: WidgetOptions
    private let alert: TimerAlerting
    private var alarm: Timer?
    private var redraw: Timer?
    private var sound: NSSound?
    /// Keeps macOS from delaying the alarm of an app that has nothing on screen.
    private var activity: NSObjectProtocol?
    private static let key = "widget.countdown"

    init(options: WidgetOptions = .shared, alert: TimerAlerting = TimerAlert()) {
        self.options = options
        self.alert = alert
        let saved = options.store.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Countdown.self, from: $0) }
        countdown = saved ?? Countdown(minutes: options.timerMinutes)
        super.init()
        if let end = countdown.end, end < Date() { ring(late: end) } else { setAlarm() }
    }

    /// Called at launch. Costs nothing unless a countdown was left running.
    static func resume(from store: UserDefaults = .standard) {
        if store.data(forKey: key) != nil { _ = shared }
    }

    func choose(minutes: Int) {
        options.timerMinutes = min(Countdown.longest, max(1, minutes))
        change { $0.set(minutes: minutes) }
    }
    func toggle() { change { $0.isRunning ? $0.pause(at: Date()) : $0.start(at: Date()) } }
    func reset() { change { $0.reset() } }
    func start(minutes: Int) {
        choose(minutes: minutes)
        toggle()
    }

    private func change(_ edit: (inout Countdown) -> Void) {
        sound?.stop()
        edit(&countdown)
        if countdown.phase != .done { alert.hide() }
        options.store.set(countdown.isActive ? try? JSONEncoder().encode(countdown) : nil, forKey: Self.key)
        setAlarm()
        if isLive { tick() }
    }

    private func setAlarm() {
        alarm?.invalidate()
        activity.map(ProcessInfo.processInfo.endActivity)
        activity = nil
        guard let end = countdown.end else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "A timer is running")
        let alarm = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in self?.ring() }
        RunLoop.main.add(alarm, forMode: .common)
        self.alarm = alarm
    }

    /// - late: when it ended, if BetterDock was not running then.
    private func ring(late: Date? = nil) {
        let minutes = Int(countdown.length / 60)
        change { $0.finish() }
        alert.show(minutes: minutes, endedAt: late, again: { [weak self] in self?.start(minutes: minutes) }, stop: { [weak self] in self?.reset() })
        if late == nil { play(options.timerSound, times: 3) }
    }

    /// Rings a few times, so it is heard from the next room.
    func play(_ name: String, times: Int = 1) {
        sound?.stop()
        guard !name.isEmpty, let sound = NSSound(named: name)?.copy() as? NSSound else { return }
        self.sound = sound
        sound.play()
        guard times > 1 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + max(1, sound.duration) + 0.3) { [weak self] in
            // Resetting the timer in the meantime silences it.
            if self?.sound === sound, self?.countdown.phase == .done { self?.play(name, times: times - 1) }
        }
    }

    static let sounds = ["Glass", "Hero", "Ping", "Submarine", "Funk", "Blow", "Sosumi", "Purr"]

    #if DEBUG
    func pretend(_ countdown: Countdown) { self.countdown = countdown; now = Date() }
    #endif

    override func start() { tick() }
    override func stop() { redraw?.invalidate() }

    private func tick() {
        now = Date()
        redraw?.invalidate()
        guard let wait = countdown.nextChange(at: now) else { return }
        let redraw = Timer(timeInterval: wait, repeats: false) { [weak self] _ in self?.tick() }
        redraw.tolerance = wait > 1 ? 0.3 : 0.02
        RunLoop.main.add(redraw, forMode: .common)
        self.redraw = redraw
    }
}
