import SwiftUI

struct ClockTile: View {
    @ObservedObject private var ticker = MinuteTicker.shared
    @ObservedObject private var options = WidgetOptions.shared

    var body: some View {
        PaperPlate { side in
            if options.isDigital { digits(side) } else {
                ClockFace(date: ticker.now, hasSecondHand: options.hasSecondHand, side: side)
            }
        }
        .watches(ticker)
    }

    /// Hours over minutes: twice as large as "10:09" on one line.
    private func digits(_ side: CGFloat) -> some View {
        let (hour, minute) = ClockText.digits(ticker.now)
        return VStack(spacing: -side * 0.13) {
            Text(hour)
            Text(minute).foregroundStyle(Paint.orange)
        }
        .font(.system(size: side * 0.46, weight: .semibold, design: .rounded)).monospacedDigit()
        .fixedSize()
    }
}
