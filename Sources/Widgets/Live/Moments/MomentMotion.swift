import SwiftUI

/// Every movement of a moment is a plain function of the time since it began. So it
/// looks the same on every screen, can be looked at picture by picture, and ends.
enum MomentMotion {
    /// 0 before, 1 afterwards.
    static func part(_ time: Double, from start: Double, for length: Double) -> Double { min(1, max(0, (time - start) / length)) }
    static func out(_ share: Double) -> Double { 1 - pow(1 - share, 3) }
    static func inOut(_ share: Double) -> Double { share * share * (3 - 2 * share) }

    /// From 0 to 1 and a little over it.
    /// - bounce: 0 arrives without going over, 1 would never come to rest.
    static func spring(_ time: Double, from start: Double = 0, pace: Double = 2.2, bounce: Double = 0.5) -> Double {
        let time = time - start
        guard time > 0 else { return 0 }
        let whole = 2 * Double.pi * pace, damping = 1 - min(0.95, max(0.01, bounce)), swing = whole * (1 - damping * damping).squareRoot()
        return 1 - exp(-damping * whole * time) * (cos(swing * time) + damping * whole / swing * sin(swing * time))
    }

    /// Comes, and goes again.
    static func flash(_ time: Double, from start: Double, rise: Double, fall: Double) -> Double {
        time < start + rise ? out(part(time, from: start, for: rise)) : 1 - inOut(part(time, from: start + rise, for: fall))
    }
}

/// Draws at sixty pictures a second while a moment moves, and not once after that.
struct MomentClock<Content: View>: View {
    var start: Date
    var motion: TimeInterval
    @ViewBuilder var content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// When all of it has come to rest.
    static var rest: Double { 60 }

    var body: some View {
        #if DEBUG
        if let time = MomentSamples.time { content(time) } else { clock }
        #else
        clock
        #endif
    }

    @ViewBuilder private var clock: some View {
        if reducesMotion { content(Self.rest) } else {
            TimelineView(MomentSchedule(start: start, end: start.addingTimeInterval(motion))) { content($0.date >= start.addingTimeInterval(motion) ? Self.rest : $0.date.timeIntervalSince(start)) }
        }
    }
}

#if DEBUG
/// Holds all moments still at one time, for pictures of them.
enum MomentSamples { static var time: Double? }
#endif

struct MomentSchedule: TimelineSchedule {
    var start: Date
    var end: Date

    func entries(from first: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        let step = mode == .lowFrequency ? 0.2 : 1.0 / 60
        var next: Date? = min(max(first, start), end)
        return AnyIterator {
            guard let now = next else { return nil }
            // The last one is exactly the end, where everything stands still.
            next = now >= end ? nil : min(now.addingTimeInterval(step), end)
            return now
        }
    }
}
