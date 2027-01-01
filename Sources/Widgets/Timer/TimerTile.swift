import SwiftUI

struct TimerTile: View {
    @ObservedObject private var center = TimerCenter.shared

    var body: some View {
        let countdown = center.countdown, text = Countdown.brief(countdown.left(at: center.now))
        PaperPlate { side in
            ZStack {
                TimerRing(countdown: countdown, now: center.now, width: side * 0.075)
                if countdown.phase == .done {
                    Image(systemName: "bell.fill").font(.system(size: side * 0.34)).foregroundStyle(Paint.orange)
                } else {
                    VStack(spacing: -side * 0.035) {
                        Text(text.value).font(.system(size: side * (text.value.count > 2 ? 0.27 : 0.34), weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text(text.unit).font(.system(size: side * 0.15, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                    }
                    .fixedSize().opacity(countdown.isPaused ? 0.45 : 1)
                }
            }
            .frame(width: side * 0.8, height: side * 0.8)
        }
        .watches(center)
    }
}

struct TimerRing: View {
    var countdown: Countdown
    var now: Date
    var width: CGFloat

    var body: some View {
        ZStack {
            Circle().inset(by: width / 2).stroke(Color.primary.opacity(0.13), lineWidth: width)
            // Full while it waits: all of the time is still there.
            Circle().inset(by: width / 2)
                .trim(from: 0, to: countdown.phase == .done ? 1 : countdown.share(at: now))
                .rotation(.degrees(-90))
                .stroke(Paint.orange.opacity(countdown.isPaused ? 0.45 : 1), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    }
}
