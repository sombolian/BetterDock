import Foundation

struct WeatherPlace: Codable, Equatable, Identifiable {
    var name: String
    var region: String
    var latitude: Double
    var longitude: Double
    var id: String { "\(latitude),\(longitude)" }
}

/// A forecast by the hour and by the day. Temperatures in Celsius.
struct WeatherReport: Codable, Equatable {
    struct Moment: Codable, Equatable { var date: Date; var temperature: Double; var code: Int; var isDay: Bool }
    struct Day: Codable, Equatable { var date: Date; var low: Double; var high: Double; var code: Int }

    var loaded: Date
    var timeZone: String
    var current: Moment
    var hours: [Moment]
    var days: [Day]

    /// The measured weather while it is fresh, then the forecast for that hour.
    func moment(at date: Date) -> Moment? {
        if date < current.date.addingTimeInterval(5400) { return current }
        return hours.last { $0.date <= date && date < $0.date.addingTimeInterval(3600) }
    }

    func hours(after date: Date, count: Int) -> [Moment] { Array(hours.filter { $0.date > date }.prefix(count)) }

    func days(from date: Date, count: Int) -> [Day] {
        Array(days.filter { $0.date.addingTimeInterval(86_400) > date }.prefix(count))
    }
}

/// open-meteo.com's answers. No key, no account, nothing but the coordinates sent.
/// Free for apps without ads or subscriptions, as CC BY 4.0: the credit has to
/// stand next to the data and be a link.
enum OpenMeteo {
    static let credit = "Weather data by Open-Meteo.com"
    static let home = URL(string: "https://open-meteo.com/")
    static let privacy = "Only the city’s position is sent to Open-Meteo.com."

    enum Failure: Error { case unreadable }

    static func forecastURL(_ place: WeatherPlace) -> URL {
        // Two decimals name a town, not a house.
        url("https://api.open-meteo.com/v1/forecast", [
            "latitude": String(format: "%.2f", place.latitude), "longitude": String(format: "%.2f", place.longitude),
            "current": "temperature_2m,weather_code,is_day", "hourly": "temperature_2m,weather_code,is_day",
            "daily": "weather_code,temperature_2m_max,temperature_2m_min", "timezone": "auto", "timeformat": "unixtime", "forecast_days": "7"])
    }

    static func searchURL(_ name: String, language: String) -> URL {
        url("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "6", "language": language, "format": "json"])
    }

    private static func url(_ base: String, _ query: [String: String]) -> URL {
        var parts = URLComponents(string: base)!
        parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts.url!
    }

    private struct Forecast: Decodable {
        struct Current: Decodable { var time: Double; var temperature_2m: Double; var weather_code: Int; var is_day: Int }
        struct Hourly: Decodable { var time: [Double]; var temperature_2m: [Double?]; var weather_code: [Int?]; var is_day: [Int?] }
        struct Daily: Decodable { var time: [Double]; var weather_code: [Int?]; var temperature_2m_max: [Double?]; var temperature_2m_min: [Double?] }
        var timezone: String
        var current: Current
        var hourly: Hourly
        var daily: Daily
    }

    static func report(from data: Data, at now: Date) throws -> WeatherReport {
        let answer = try JSONDecoder().decode(Forecast.self, from: data)
        let hourly = answer.hourly, daily = answer.daily
        guard hourly.temperature_2m.count == hourly.time.count, hourly.weather_code.count == hourly.time.count,
              hourly.is_day.count == hourly.time.count, daily.weather_code.count == daily.time.count,
              daily.temperature_2m_max.count == daily.time.count, daily.temperature_2m_min.count == daily.time.count
        else { throw Failure.unreadable }
        // The last hours of a forecast can be missing. Leave them out, don't invent them.
        let hours: [WeatherReport.Moment] = hourly.time.indices.compactMap { index in
            guard let degrees = hourly.temperature_2m[index], let code = hourly.weather_code[index], let day = hourly.is_day[index] else { return nil }
            return .init(date: Date(timeIntervalSince1970: hourly.time[index]), temperature: degrees, code: code, isDay: day == 1)
        }
        let days: [WeatherReport.Day] = daily.time.indices.compactMap { index in
            guard let low = daily.temperature_2m_min[index], let high = daily.temperature_2m_max[index], let code = daily.weather_code[index] else { return nil }
            return .init(date: Date(timeIntervalSince1970: daily.time[index]), low: low, high: high, code: code)
        }
        let current = answer.current
        return WeatherReport(loaded: now, timeZone: answer.timezone,
                             current: .init(date: Date(timeIntervalSince1970: current.time), temperature: current.temperature_2m,
                                            code: current.weather_code, isDay: current.is_day == 1),
                             hours: hours, days: days)
    }

    private struct Search: Decodable {
        struct Place: Decodable { var name: String; var latitude: Double; var longitude: Double; var admin1: String?; var country: String? }
        var results: [Place]?
    }

    static func places(from data: Data) throws -> [WeatherPlace] {
        (try JSONDecoder().decode(Search.self, from: data).results ?? []).map {
            WeatherPlace(name: $0.name, region: [$0.admin1, $0.country].compactMap { $0 }.joined(separator: ", "),
                         latitude: $0.latitude, longitude: $0.longitude)
        }
    }
}

enum Temperature {
    static func text(_ celsius: Double, fahrenheit: Bool) -> String {
        let value = (fahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded()
        // No "-0°".
        return "\(Int(value))°".replacingOccurrences(of: "-", with: "−")
    }
}
