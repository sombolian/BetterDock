import SwiftUI

struct ClockTile: View {
    @ObservedObject private var ticker = MinuteTicker.shared
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        CardPlate { _, side in
            let day = ticker.now.formatted(.dateTime.day(.defaultDigits)), weekday = ticker.now.formatted(.dateTime.weekday(.abbreviated))
            if options.hasHands {
                HStack(spacing: side * 0.13) {
                    ClockFace(date: ticker.now, hasSecondHand: options.hasSecondHand, side: side * 0.9)
                    if look.form != .tall {
                        VStack(spacing: 0) {
                            Text(day).font(.system(size: side * CardText.figure, weight: .semibold)).monospacedDigit()
                            Text(weekday).font(.system(size: side * CardText.detail, weight: .medium)).foregroundStyle(.secondary)
                        }
                        .fixedSize()
                    }
                }
            } else {
                TimeWords(time: time, date: ticker.now, side: side).padding(.horizontal, side * (look.hasTiles ? 0.14 : 0))
            }
        }
        .watches(ticker)
    }

    /// Without AM and PM. Nobody has to be told that, and it would take as much room as the time.
    private var time: String {
        let parts = ClockText.digits(ticker.now)
        return parts.hour + ":" + parts.minute
    }
}

/// The time and the day, in the words of the style.
struct TimeWords: View {
    var time: String
    var date: Date
    var side: CGFloat
    @Environment(\.cardLook) private var look

    var body: some View {
        let weekday = date.formatted(.dateTime.weekday(.abbreviated)), day = date.formatted(.dateTime.day(.defaultDigits))
        if look.form == .tall {
            VStack(spacing: side * 0.03) {
                digits(0.33)
                Text("\(weekday) \(day)").font(.system(size: side * 0.19, weight: look.hasTiles ? .bold : .medium)).foregroundStyle(look.hasTiles ? AnyShapeStyle(TimeWords.red) : AnyShapeStyle(.secondary)).lineLimit(1)
            }
        } else if look.hasTiles {
            VStack(alignment: .leading, spacing: -side * 0.03) {
                Text("\(date.formatted(.dateTime.weekday(.wide))) \(day)".uppercased()).font(.system(size: side * 0.2, weight: .bold)).foregroundStyle(TimeWords.red).lineLimit(1).minimumScaleFactor(0.75)
                digits(0.54)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                digits(0.46)
                Text(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))).font(.system(size: side * 0.22, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }

    /// Of the days in Apple's calendar. Bright enough on a dark tile, and dark enough on a light one.
    static let red = Color(rgb: 0xFF453A)

    private func digits(_ size: CGFloat) -> some View {
        Text(time).font(.system(size: side * size, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
    }
}
