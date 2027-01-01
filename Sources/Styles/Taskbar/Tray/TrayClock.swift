import SwiftUI

/// The taskbar's clock in words, as the user's region writes them.
enum TrayClock {
    static func time(_ date: Date, locale: Locale = .autoupdatingCurrent, zone: TimeZone = .autoupdatingCurrent) -> String {
        ClockText.time(date, zone: zone, locale: locale)
    }

    static func date(_ date: Date, locale: Locale = .autoupdatingCurrent, zone: TimeZone = .autoupdatingCurrent) -> String {
        var style = Date.FormatStyle(date: .numeric, time: .omitted, locale: locale)
        style.timeZone = zone
        return date.formatted(style)
    }

    static func tooltip(_ date: Date, locale: Locale = .autoupdatingCurrent, zone: TimeZone = .autoupdatingCurrent) -> String {
        var style = Date.FormatStyle(date: .complete, time: .omitted, locale: locale)
        style.timeZone = zone
        return date.formatted(style)
    }

    /// Room for the widest time and date there can be, so the bar never shifts at ten o'clock.
    /// All digits are equally wide in the fonts used here: only their number counts.
    static func width(font: NSFont, showsDate: Bool, locale: Locale = .autoupdatingCurrent) -> CGFloat {
        var calendar = Calendar(identifier: .gregorian)
        let zone = TimeZone(identifier: "UTC")!
        calendar.timeZone = zone
        let dates = [10, 22].compactMap { calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: $0, minute: 58)) }
        let texts = dates.map { time($0, locale: locale, zone: zone) } + (showsDate ? [date(dates[0], locale: locale, zone: zone)] : [])
        return texts.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max().map { ceil($0) } ?? 0
    }
}

/// Time, and under it the date. Redrawn once a minute, and only while it can be seen.
struct TrayClockView: View {
    @ObservedObject private var ticker = MinuteTicker.shared
    var font: NSFont
    var showsDate = true
    var alignment = HorizontalAlignment.trailing
    var spacing: CGFloat = 0

    private var now: Date {
        #if DEBUG
        if let sample = TaskbarSamples.now { return sample }
        #endif
        return ticker.now
    }

    var body: some View {
        VStack(alignment: alignment, spacing: spacing) {
            Text(TrayClock.time(now))
            if showsDate { Text(TrayClock.date(now)) }
        }
        .font(Font(font as CTFont)).lineLimit(1).fixedSize()
        .watches(ticker)
    }
}
