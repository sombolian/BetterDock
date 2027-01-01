import SwiftUI

/// This week with today in it. Where there is less room, only today.
struct CalendarTile: View {
    @ObservedObject private var day = DayTicker.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        CardPlate { _, side in
            if look.form == .wide {
                HStack(spacing: 0) {
                    ForEach(WeekStrip.days(of: day.today), id: \.date) { item in
                        VStack(spacing: side * 0.05) {
                            Text(item.letter).font(.system(size: side * 0.145, weight: .semibold)).foregroundStyle(.secondary)
                            Text(item.number).font(.system(size: side * 0.215, weight: item.isToday ? .bold : .medium)).monospacedDigit()
                                .foregroundStyle(item.isToday ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                                .frame(width: side * 0.37, height: side * 0.37)
                                .background { if item.isToday { Circle().fill(Paint.red) } }
                        }
                        .frame(width: side * 0.385)
                    }
                }
            } else {
                VStack(spacing: -side * 0.02) {
                    Text(day.today.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(.system(size: side * 0.18, weight: .semibold)).tracking(side * 0.012).foregroundStyle(Color(rgb: 0xFF6259)).lineLimit(1)
                    Text(day.today.formatted(.dateTime.day(.defaultDigits))).font(.system(size: side * 0.46, weight: .medium)).monospacedDigit()
                }
                .fixedSize()
            }
        }
        .watches(day)
    }
}

enum WeekStrip {
    struct Item: Equatable { var date: Date; var letter: String; var number: String; var isToday: Bool }

    /// Seven days from the first one of the user's week.
    static func days(of today: Date, calendar: Calendar = .autoupdatingCurrent) -> [Item] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }.map { date in
            Item(date: date, letter: calendar.veryShortStandaloneWeekdaySymbols[calendar.component(.weekday, from: date) - 1],
                 number: "\(calendar.component(.day, from: date))", isToday: calendar.isDate(date, inSameDayAs: today))
        }
    }
}
