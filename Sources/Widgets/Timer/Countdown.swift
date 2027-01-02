import Foundation

/// A countdown that knows its end, not its ticks, so it is right after sleep
/// and costs nothing while nobody looks.
struct Countdown: Codable, Equatable {
    /// Minutes.
    static let longest = 180

    enum Phase: Codable, Equatable {
        case ready
        case running(until: Date)
        case paused(left: TimeInterval)
        case done
    }

    private(set) var phase = Phase.ready
    /// Seconds.
    private(set) var length: TimeInterval

    init(minutes: Int) { length = Self.seconds(minutes) }

    /// One that somebody else keeps.
    init(length: TimeInterval, phase: Phase) { (self.length, self.phase) = (length, phase) }

    /// "25 min", "90 min" or "5 sec", for a timer as a whole.
    var span: String { length < 60 ? "\(Int(length.rounded())) sec" : length.truncatingRemainder(dividingBy: 3600) < 1 ? "\(Int(length / 3600)) h" : "\(Int((length / 60).rounded())) min" }

    private static func seconds(_ minutes: Int) -> TimeInterval { TimeInterval(min(longest, max(1, minutes)) * 60) }

    var isRunning: Bool { if case .running = phase { true } else { false } }
    var isPaused: Bool { if case .paused = phase { true } else { false } }
    /// Started and not over yet.
    var isActive: Bool { isRunning || isPaused }
    var end: Date? { if case .running(let end) = phase { end } else { nil } }

    mutating func set(minutes: Int) { self = Countdown(minutes: minutes) }
    mutating func reset() { phase = .ready }
    mutating func finish() { phase = .done }

    mutating func start(at now: Date) {
        if case .paused(let left) = phase { phase = .running(until: now.addingTimeInterval(left)) }
        else if !isRunning { phase = .running(until: now.addingTimeInterval(length)) }
    }

    mutating func pause(at now: Date) { if isRunning { phase = .paused(left: left(at: now)) } }

    func left(at now: Date) -> TimeInterval {
        switch phase {
        case .ready: length
        // A clock that was set back must not make it longer than it is.
        case .running(let end): min(length, max(0, end.timeIntervalSince(now)))
        case .paused(let left): left
        case .done: 0
        }
    }

    /// Share of the time still left.
    func share(at now: Date) -> Double { left(at: now) / length }

    /// Whole seconds, rounded up: it shows 0:00 when it is over, not one second before.
    static func text(_ left: TimeInterval) -> String {
        let seconds = Int(left.rounded(.up))
        return seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// The short form for a small tile: minutes, and seconds only at the end.
    static func brief(_ left: TimeInterval) -> (value: String, unit: String) {
        let seconds = Int(left.rounded(.up))
        return seconds > 60 ? ("\((seconds + 59) / 60)", "min") : ("\(seconds)", "sec")
    }

    /// How long a tile drawn now stays right: until its number changes or its
    /// ring has moved by something one can see.
    func nextChange(at now: Date) -> TimeInterval? {
        guard isRunning else { return nil }
        let left = left(at: now)
        if left <= 61 { return max(0.05, left - (left.rounded(.up) - 1)) }
        let toMinute = left.truncatingRemainder(dividingBy: 60)
        return min(max(1, length / 180), toMinute < 0.05 ? 60 : toMinute)
    }
}
