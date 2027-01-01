import SwiftUI

struct ClockTile: View {
    @ObservedObject private var ticker = MinuteTicker.shared
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        CardPlate { _, side in
            let day = ticker.now.formatted(.dateTime.day(.defaultDigits)), weekday = ticker.now.formatted(.dateTime.weekday(.abbreviated)).uppercased()
            if options.hasHands {
                HStack(spacing: side * 0.13) {
                    ClockFace(date: ticker.now, hasSecondHand: options.hasSecondHand, side: side * 0.82)
                    if look.form != .tall {
                        VStack(spacing: 0) {
                            Text(day).font(.system(size: side * 0.34, weight: .semibold)).monospacedDigit()
                            Text(weekday).font(.system(size: side * 0.15, weight: .medium)).tracking(side * 0.012).foregroundStyle(.secondary)
                        }
                        .fixedSize()
                    }
                }
            } else {
                VStack(spacing: side * 0.035) {
                    Text(time).font(.system(size: side * (look.form == .tall ? 0.33 : 0.335), weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(day) \(weekday)").font(.system(size: side * 0.16, weight: .medium)).tracking(side * 0.02).foregroundStyle(.secondary).lineLimit(1)
                }
                .padding(.horizontal, side * 0.08)
            }
        }
        .watches(ticker)
    }

    /// Without AM and PM where there is no room for it.
    private var time: String {
        guard look.form == .tall else { return ClockText.time(ticker.now) }
        let parts = ClockText.digits(ticker.now)
        return parts.hour + ":" + parts.minute
    }
}
