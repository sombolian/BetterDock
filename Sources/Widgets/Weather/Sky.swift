import SwiftUI

/// The weather codes of the World Meteorological Organization, reduced to what
/// can be told apart in a small picture.
enum Sky: Equatable {
    case clear, partlyCloudy, cloudy, fog, drizzle, rain, heavyRain, sleet, snow, thunder

    init(code: Int) {
        self = switch code {
        case 0, 1: .clear
        case 2: .partlyCloudy
        case 45, 48: .fog
        case 51, 53, 55: .drizzle
        case 56, 57, 66, 67: .sleet
        case 61, 63, 80, 81: .rain
        case 65, 82: .heavyRain
        case 71...77, 85, 86: .snow
        case 95...99: .thunder
        default: .cloudy
        }
    }

    func name(isDay: Bool) -> String {
        switch self {
        case .clear: isDay ? "Sunny" : "Clear"
        case .partlyCloudy: "Partly cloudy"
        case .cloudy: "Cloudy"
        case .fog: "Fog"
        case .drizzle: "Drizzle"
        case .rain: "Rain"
        case .heavyRain: "Heavy rain"
        case .sleet: "Sleet"
        case .snow: "Snow"
        case .thunder: "Thunderstorms"
        }
    }

    func symbol(isDay: Bool) -> String {
        switch self {
        case .clear: isDay ? "sun.max.fill" : "moon.stars.fill"
        case .partlyCloudy: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case .cloudy: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .drizzle: "cloud.drizzle.fill"
        case .rain: "cloud.rain.fill"
        case .heavyRain: "cloud.heavyrain.fill"
        case .sleet: "cloud.sleet.fill"
        case .snow: "cloud.snow.fill"
        case .thunder: "cloud.bolt.rain.fill"
        }
    }

    /// The sky behind the picture, top to bottom.
    func colors(isDay: Bool) -> [Color] {
        guard isDay else {
            return self == .clear || self == .partlyCloudy ? [Color(rgb: 0x0B1A3E), Color(rgb: 0x34508C)] : [Color(rgb: 0x1C2536), Color(rgb: 0x46536B)]
        }
        return switch self {
        case .clear, .partlyCloudy: [Color(rgb: 0x339AFF), Color(rgb: 0x1B70D6)]
        case .cloudy, .fog, .drizzle, .snow: [Color(rgb: 0x6F8FB3), Color(rgb: 0x4A6A91)]
        default: [Color(rgb: 0x566F8E), Color(rgb: 0x34465F)]
        }
    }
}

/// A weather symbol whose cloud can be seen on light glass too.
struct SkySymbol: View {
    var code: Int
    var isDay: Bool
    var onSky = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let sky = Sky(code: code), cloud = onSky || scheme == .dark ? Color.white : Color(white: 0.58)
        let sun = Color(rgb: 0xFFC400), night = onSky || scheme == .dark ? Color(rgb: 0xE6E9F5) : Color(rgb: 0x6B75A8), wet = Color(rgb: onSky ? 0x8FD3FF : 0x3FA9F5)
        let image = Image(systemName: sky.symbol(isDay: isDay)).symbolRenderingMode(.palette)
        Group {
            switch sky {
            case .clear: image.foregroundStyle(isDay ? sun : night, isDay ? sun : night)
            case .partlyCloudy: image.foregroundStyle(cloud, isDay ? sun : night)
            case .thunder: image.foregroundStyle(cloud, sun, wet)
            case .snow, .fog, .cloudy: image.foregroundStyle(cloud, cloud.opacity(0.75))
            default: image.foregroundStyle(cloud, wet)
            }
        }
        .accessibilityLabel(sky.name(isDay: isDay))
    }
}
