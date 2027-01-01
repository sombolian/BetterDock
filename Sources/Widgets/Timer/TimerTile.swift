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
                    ring.frame(width: side * 0.6, height: side * 0.6).offset(x: side * 0.19, y: side * 0.2)
                    CardWords(title: isDone ? "Done" : "\(text.value) \(text.unit)", detail: look.form == .wide ? state(countdown) : nil, side: side,
                              size: look.form == .wide ? 0.25 : 0.215)
                        .frame(width: side * (look.form == .wide ? 0.95 : 0.66), height: side, alignment: .leading)
                        .offset(x: side * (look.form == .wide ? 0.96 : 0.9))
                }
                ForEach(CardButton.all(.timer, look.form, in: size), id: \.action) { button in
                    CardKey(button: button, isKey: true) {
                        Image(systemName: isDone ? "stop.fill" : countdown.isRunning ? "pause.fill" : "play.fill").font(.system(size: side * 0.17))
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
