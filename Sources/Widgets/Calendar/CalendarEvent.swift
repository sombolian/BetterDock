import SwiftUI

struct CalendarEvent: Identifiable, Equatable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay = false
    var color = Color.secondary

    /// The events of each day, by the day's start. One that goes over midnight is on
    /// both days; one that ends at midnight is not on the next.
    static func byDay(_ events: [CalendarEvent], days: [Date], calendar: Calendar) -> [Date: [CalendarEvent]] {
        var result: [Date: [CalendarEvent]] = [:]
        for day in days.map(calendar.startOfDay) {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { continue }
            let here = events.filter { $0.start < next && ($0.end > day || $0.start >= day) }
            if !here.isEmpty { result[day] = here.sorted { ($0.isAllDay ? 0 : 1, $0.start, $0.title) < ($1.isAllDay ? 0 : 1, $1.start, $1.title) } }
        }
        return result
    }

    /// When it begins on a day: "09:30", "All day", or "Until 11:00" if it began earlier.
    func time(on day: Date, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        let start = calendar.startOfDay(for: day), next = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        if isAllDay || self.start <= start && end >= next { return "All day" }
        func text(_ date: Date) -> String { ClockText.time(date, zone: calendar.timeZone, locale: locale) }
        return self.start < start ? "Until \(text(end))" : text(self.start)
    }
}
