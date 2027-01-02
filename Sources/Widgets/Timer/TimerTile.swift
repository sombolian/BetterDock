import SwiftUI

/// What is left, and the button that starts and stops it.
struct TimerTile: View {
    @ObservedObject private var center = TimerCenter.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        let countdown = center.countdown, text = Countdown.brief(countdown.left(at: center.now)), isDone = countdown.phase == .done
        CardPlate { size, side in
            ZStack(alignment: .topLeading) {
                let ring = TimerRing(countdown: countdown, now: center.now, width: side * 0.075)
                if look.form == .tall {
                    ring.frame(width: side * 0.7, height: side * 0.7)
                        .overlay { Text(isDone ? "0" : text.value).font(.system(size: side * 0.28, weight: .semibold)).monospacedDigit() }
                        .offset(x: side * 0.15, y: side * 0.16)
                } else {
                    let isTile = look.hasTiles, picture = isTile ? (look.form == .wide ? 0.72 : 0.62) : look.form == .wide ? 0.8 : 0.6, left = isTile ? (1 - picture) / 2 : 0.03
                    ring.frame(width: side * picture, height: side * picture).offset(x: side * left, y: side * (1 - picture) / 2)
                        .overlay(alignment: .topLeading) {
                            Image(systemName: isDone ? "bell.fill" : "timer").font(.system(size: side * 0.27, weight: .medium)).foregroundStyle(Paint.orange)
                                .frame(width: side * picture, height: side).offset(x: side * left)
                        }
                    CardWords(title: isDone ? "Done" : "\(text.value) \(text.unit)", detail: look.form == .wide ? state(countdown) : nil, side: side,
                              size: look.form == .wide ? (isTile ? 0.33 : 0.3) : isTile ? 0.29 : 0.25)
                        .monospacedDigit().frame(width: side * (look.form == .wide ? (isTile ? 1.5 : 1.1) : isTile ? 1.06 : 0.92), height: side, alignment: .leading)
                        .offset(x: side * (look.form == .wide ? (isTile ? 1.03 : 0.98) : isTile ? 0.93 : 0.75))
                }
                ForEach(CardButton.all(.timer, look.form, look.style, in: size), id: \.action) { button in
                    CardKey(button: button, plate: .round) {
                        Image(systemName: isDone ? "stop.fill" : countdown.isRunning ? "pause.fill" : "play.fill").font(.system(size: side * 0.21))
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .watches(center)
    }

    private func state(_ countdown: Countdown) -> String {
        switch countdown.phase { case .ready: "Timer"; case .running: "Running"; case .paused: "Paused"; case .done: "Time is up" }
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
