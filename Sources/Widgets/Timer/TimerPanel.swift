import SwiftUI

struct TimerPanel: View {
    @ObservedObject private var center = TimerCenter.shared
    @ObservedObject private var options = WidgetOptions.shared
    static let presets = [5, 10, 15, 25, 45, 60]

    var body: some View {
        let countdown = center.countdown
        VStack(spacing: 16) {
            // Only a running countdown needs a new picture every second.
            if let end = countdown.end {
                TimelineView(.periodic(from: end.addingTimeInterval(-countdown.length), by: 1)) { context in face(countdown, context.date) }
            } else { face(countdown, Date()) }
            presets
            HStack(spacing: 10) {
                Button("Reset") { center.reset() }.disabled(countdown.phase == .ready).systemGlassButton()
                Button(countdown.isRunning ? "Pause" : countdown.isPaused ? "Resume" : "Start") { center.toggle() }
                    .systemGlassProminent().keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(18)
        .frame(width: 270)
        .watches(center)
    }

    private func face(_ countdown: Countdown, _ now: Date) -> some View {
        ZStack {
            TimerRing(countdown: countdown, now: now, width: 7)
            Text(countdown.phase == .done ? "Done" : Countdown.text(countdown.left(at: now)))
                .font(.system(size: countdown.length >= 3600 ? 32 : 38, weight: .light)).monospacedDigit()
            if !countdown.isActive {
                Stepper("Minutes", value: Binding(get: { options.timerMinutes }, set: { center.choose(minutes: $0) }), in: 1...Countdown.longest)
                    .labelsHidden().controlSize(.small).offset(y: 42)
            }
        }
        .frame(width: 156, height: 156)
    }

    private var presets: some View {
        Picker("Minutes", selection: Binding(get: { options.timerMinutes }, set: { center.choose(minutes: $0) })) {
            ForEach(Self.presets, id: \.self) { Text("\($0)").tag($0) }
        }
        .pickerStyle(.segmented).labelsHidden()
        .disabled(center.countdown.isActive)
    }
}
