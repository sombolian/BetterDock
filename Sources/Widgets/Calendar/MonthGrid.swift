import Foundation

/// The six weeks a calendar page shows.
struct MonthGrid: Equatable {
    struct Day: Equatable { var date: Date; var number: Int; var isInMonth: Bool }
    let weekdays: [String]
    let days: [Day]

    init(month date: Date, calendar: Calendar = .autoupdatingCurrent) {
        let first = calendar.dateInterval(of: .month, for: date)?.start ?? date
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let names = calendar.veryShortStandaloneWeekdaySymbols
        weekdays = (0..<7).map { names[(calendar.firstWeekday - 1 + $0) % 7] }
        days = (0..<42).compactMap { slot in
            // Counting days, not seconds: some days have 23 or 25 hours.
            calendar.date(byAdding: .day, value: slot - lead, to: first).map {
                Day(date: $0, number: calendar.component(.day, from: $0), isInMonth: calendar.isDate($0, equalTo: first, toGranularity: .month))
            }
        }
    }
}
