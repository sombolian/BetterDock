import SwiftUI

struct WeatherPanel: View {
    @ObservedObject private var center = WeatherCenter.shared
    @ObservedObject private var options = WidgetOptions.shared
    @ObservedObject private var ticker = MinuteTicker.shared
    @State private var isChoosing = false

    var body: some View {
        Group {
            if options.place == nil || isChoosing {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Weather for which city?").font(.system(size: 13, weight: .semibold))
                        Spacer()
                        if isChoosing { Button("Cancel") { isChoosing = false }.buttonStyle(.borderless) }
                    }
                    CitySearch { options.place = $0; isChoosing = false }
                    Text(OpenMeteo.privacy).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .padding(18)
            } else if let place = options.place {
                VStack(spacing: 0) {
                    if let report = center.report, let now = report.moment(at: ticker.now) { forecast(report, now, place) } else { waiting(place) }
                    if let url = OpenMeteo.home {
                        Link(OpenMeteo.credit, destination: url).font(.system(size: 11)).foregroundStyle(.secondary).padding(.bottom, 8)
                    }
                    PanelLink("Open Weather", app: "com.apple.weather")
                }
                // The same with and without a forecast, so nothing jumps when it arrives.
                .frame(minHeight: 440)
            }
        }
        .frame(width: 330)
        .watches(center).watches(ticker)
    }

    private func waiting(_ place: WeatherPlace) -> some View {
        Group {
            switch center.trouble {
            case .offline: PanelNotice("No internet connection. The weather for \(place.name) loads as soon as it’s back.")
            case .noAnswer: PanelNotice("Can’t load the weather for \(place.name).", button: "Try Again") { center.load() }
            case nil: ProgressView().controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func forecast(_ report: WeatherReport, _ now: WeatherReport.Moment, _ place: WeatherPlace) -> some View {
        let zone = TimeZone(identifier: report.timeZone) ?? .current
        let days = report.days(from: ticker.now, count: 7)
        return VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Button(place.name) { isChoosing = true }.buttonStyle(.plain).font(.system(size: 15, weight: .semibold)).help("Change city")
                    Text(degrees(now.temperature)).font(.system(size: 46, weight: .light))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    SkySymbol(code: now.code, isDay: now.isDay).font(.system(size: 26)).frame(height: 32)
                    Text(Sky(code: now.code).name(isDay: now.isDay)).font(.system(size: 13, weight: .medium))
                    if let today = days.first {
                        Text("\(degrees(today.low)) to \(degrees(today.high))").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 10)
            Divider().opacity(0.7).padding(.horizontal, 18)
            HStack(spacing: 0) {
                ForEach(report.hours(after: ticker.now, count: 6), id: \.date) { hour in
                    VStack(spacing: 5) {
                        Text(ClockText.hour(hour.date, zone: zone)).font(.system(size: 11)).foregroundStyle(.secondary)
                        SkySymbol(code: hour.code, isDay: hour.isDay).font(.system(size: 15)).frame(height: 20)
                        Text(degrees(hour.temperature)).font(.system(size: 13, weight: .medium)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 10)
            Divider().opacity(0.7).padding(.horizontal, 18)
            WeekForecast(days: days, today: ticker.now, zone: zone, now: now.temperature, degrees: degrees)
                .padding(.horizontal, 20).padding(.vertical, 6)
            Spacer(minLength: 0)
            if let trouble = center.trouble {
                Text("\(trouble == .offline ? "No internet connection" : "Can’t load"). Last updated \(report.loaded.formatted(date: .omitted, time: .shortened)).")
                    .font(.system(size: 11)).foregroundStyle(.secondary).padding(.bottom, 4)
            }
        }
    }

    private func degrees(_ celsius: Double) -> String { Temperature.text(celsius, fahrenheit: options.usesFahrenheit) }
}

/// One line per day. The bars share a scale, so warm days stand out.
private struct WeekForecast: View {
    var days: [WeatherReport.Day]
    var today: Date
    var zone: TimeZone
    var now: Double
    var degrees: (Double) -> String

    var body: some View {
        let low = days.map(\.low).min() ?? 0, high = days.map(\.high).max() ?? 1
        VStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.date) { index, day in
                HStack(spacing: 8) {
                    Text(index == 0 ? "Today" : name(day.date)).font(.system(size: 13, weight: .medium)).frame(width: 46, alignment: .leading)
                    SkySymbol(code: day.code, isDay: true).font(.system(size: 14)).frame(width: 26)
                    Text(degrees(day.low)).foregroundStyle(.secondary).frame(width: 32, alignment: .trailing)
                    TemperatureBar(low: day.low, high: day.high, range: low...max(high, low + 1), now: index == 0 ? now : nil)
                    Text(degrees(day.high)).frame(width: 32, alignment: .trailing)
                }
                .font(.system(size: 13)).monospacedDigit().frame(height: 27)
            }
        }
    }

    private func name(_ date: Date) -> String {
        var style = Date.FormatStyle().weekday(.abbreviated)
        style.timeZone = zone
        // Noon belongs to the day in every zone and season.
        return date.addingTimeInterval(43_200).formatted(style)
    }
}

private struct TemperatureBar: View {
    var low: Double
    var high: Double
    var range: ClosedRange<Double>
    var now: Double?

    var body: some View {
        GeometryReader { space in
            let width = space.size.width, span = range.upperBound - range.lowerBound
            let from = (low - range.lowerBound) / span * width, to = (high - range.lowerBound) / span * width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule().fill(LinearGradient(colors: [Self.color(low), Self.color(high)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(5, to - from)).offset(x: from)
                if let now {
                    Circle().fill(.white).frame(width: 5, height: 5)
                        .offset(x: min(to - 5, max(from, (now - range.lowerBound) / span * width - 2.5)))
                }
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    /// Blue for frost to red for heat, as weather maps have it.
    static func color(_ celsius: Double) -> Color {
        let stops: [(Double, (Double, Double, Double))] = [
            (-10, (0.35, 0.45, 0.95)), (0, (0.35, 0.72, 0.98)), (12, (0.36, 0.82, 0.66)), (20, (0.98, 0.80, 0.25)),
            (28, (0.98, 0.58, 0.20)), (36, (0.93, 0.26, 0.22))]
        guard let upper = stops.firstIndex(where: { $0.0 >= celsius }) else { return rgb(stops[stops.count - 1].1) }
        guard upper > 0 else { return rgb(stops[0].1) }
        let a = stops[upper - 1], b = stops[upper], part = (celsius - a.0) / (b.0 - a.0)
        return rgb((a.1.0 + (b.1.0 - a.1.0) * part, a.1.1 + (b.1.1 - a.1.1) * part, a.1.2 + (b.1.2 - a.1.2) * part))
    }

    private static func rgb(_ c: (Double, Double, Double)) -> Color { Color(.sRGB, red: c.0, green: c.1, blue: c.2) }
}
