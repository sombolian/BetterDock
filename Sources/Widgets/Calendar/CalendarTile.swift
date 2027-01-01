import SwiftUI

struct CalendarTile: View {
    @ObservedObject private var day = DayTicker.shared

    var body: some View {
        PaperPlate { side in
            VStack(spacing: -side * 0.035) {
                Text(day.today.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.system(size: side * 0.21, weight: .semibold)).foregroundStyle(Paint.red)
                    .minimumScaleFactor(0.6).lineLimit(1).padding(.horizontal, side * 0.08)
                Text(day.today.formatted(.dateTime.day(.defaultDigits)))
                    .font(.system(size: side * 0.58, weight: .regular)).tracking(-side * 0.02).fixedSize()
            }
        }
        .watches(day)
    }
}
