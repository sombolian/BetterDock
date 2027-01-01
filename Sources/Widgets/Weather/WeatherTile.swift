import SwiftUI

struct WeatherTile: View {
    @ObservedObject private var center = WeatherCenter.shared
    @ObservedObject private var options = WidgetOptions.shared
    @ObservedObject private var ticker = MinuteTicker.shared
    @Environment(\.isInGallery) private var isInGallery

    var body: some View {
        let moment = center.report?.moment(at: ticker.now)
        let isDay = moment?.isDay ?? true
        let sky = moment.map { Sky(code: $0.code) } ?? .partlyCloudy
        IconPlate(LinearGradient(colors: sky.colors(isDay: isDay), startPoint: .top, endPoint: .bottom)) { side in
            if let moment {
                VStack(spacing: side * 0.01) {
                    SkySymbol(code: moment.code, isDay: moment.isDay, onSky: true).font(.system(size: side * 0.34)).frame(height: side * 0.4)
                    Text(Temperature.text(moment.temperature, fahrenheit: options.usesFahrenheit))
                        .font(.system(size: side * 0.38, weight: .medium)).monospacedDigit().foregroundStyle(.white).fixedSize()
                        // The degree sign must not push the number off centre.
                        .padding(.leading, side * 0.08)
                }
            } else {
                // No number until there is a real one.
                SkySymbol(code: 2, isDay: true, onSky: true).font(.system(size: side * 0.5))
            }
        }
        .modifier(Loads(isOn: !isInGallery, center: center))
    }

    /// The gallery shows the weather. Only a tile the user added loads it.
    private struct Loads: ViewModifier {
        var isOn: Bool
        var center: WeatherCenter
        func body(content: Content) -> some View {
            if isOn { content.watches(center).watches(MinuteTicker.shared) } else { content }
        }
    }
}

private struct GalleryKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var isInGallery: Bool {
        get { self[GalleryKey.self] }
        set { self[GalleryKey.self] = newValue }
    }
}
