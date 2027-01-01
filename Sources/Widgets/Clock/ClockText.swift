import Foundation

/// Times and cities in words.
enum ClockText {
    static func digits(_ date: Date, locale: Locale = .autoupdatingCurrent, zone: TimeZone = .autoupdatingCurrent) -> (hour: String, minute: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        var hour = parts.hour ?? 0
        let is24 = is24(locale)
        if !is24 { hour = (hour + 11) % 12 + 1 }
        return (is24 ? String(format: "%02d", hour) : "\(hour)", String(format: "%02d", parts.minute ?? 0))
    }

    private static func is24(_ locale: Locale) -> Bool { [.zeroToTwentyThree, .oneToTwentyFour].contains(locale.hourCycle) }

    static func time(_ date: Date, zone: TimeZone = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.timeZone = zone
        return date.formatted(style)
    }

    static func hour(_ date: Date, zone: TimeZone, locale: Locale = .autoupdatingCurrent) -> String {
        if is24(locale) { return digits(date, locale: locale, zone: zone).hour }
        var style = Date.FormatStyle(locale: locale).hour()
        style.timeZone = zone
        return date.formatted(style)
    }

    /// macOS's own name of the city, such as "São Paulo".
    static func city(_ zone: TimeZone, locale: Locale = .autoupdatingCurrent) -> String {
        if zone.identifier == "UTC" || zone.identifier == "GMT" { return "UTC" }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = zone
        formatter.dateFormat = "VVV"
        return formatter.string(from: Date())
    }

    /// "Today, +7 h" as Apple's world clock says it.
    static func difference(_ zone: TimeZone, from here: TimeZone = .autoupdatingCurrent, at date: Date) -> String {
        let seconds = zone.secondsFromGMT(for: date) - here.secondsFromGMT(for: date)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = here
        let today = calendar.dateComponents([.year, .month, .day], from: date)
        calendar.timeZone = zone
        let there = calendar.dateComponents([.year, .month, .day], from: date)
        let day = there == today ? "Today" : seconds > 0 ? "Tomorrow" : "Yesterday"
        guard seconds != 0 else { return day }
        let hours = abs(seconds) / 3600, minutes = abs(seconds) % 3600 / 60
        return "\(day), \(seconds < 0 ? "−" : "+")\(hours)\(minutes == 0 ? "" : String(format: ":%02d", minutes)) h"
    }

    /// Every zone macOS knows, by part of the world.
    static let regions: [(name: String, zones: [TimeZone])] = {
        let zones = TimeZone.knownTimeZoneIdentifiers.compactMap(TimeZone.init(identifier:)).filter { $0.identifier.contains("/") }
        let groups = Dictionary(grouping: zones) { String($0.identifier.split(separator: "/")[0]) }
        return groups.filter { $0.value.count > 1 }.map { name, zones in
            (name, zones.map { ($0, city($0)) }.sorted { $0.1.localizedCompare($1.1) == .orderedAscending }.map(\.0))
        }.sorted { $0.name < $1.name }
    }()
}
