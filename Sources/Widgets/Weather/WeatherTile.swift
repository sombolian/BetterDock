import SwiftUI

struct WeatherTile: View {
    @ObservedObject private var center = WeatherCenter.shared
    @ObservedObject private var options = WidgetOptions.shared
    @ObservedObject private var ticker = MinuteTicker.shared
    @Environment(\.isInGallery) private var isInGallery
    @Environment(\.cardLook) private var look

    var body: some View {
        let moment = center.report?.moment(at: ticker.now)
        CardPlate { _, side in
            // No number until there is a real one.
            let symbol = SkySymbol(code: moment?.code ?? 2, isDay: moment?.isDay ?? true)
            let degrees = moment.map { Temperature.text($0.temperature, fahrenheit: options.usesFahrenheit) }
            if look.form == .tall {
                VStack(spacing: side * 0.04) {
                    symbol.font(.system(size: side * 0.4)).frame(height: side * 0.46)
                    if let degrees { Text(degrees).font(.system(size: side * 0.32, weight: .semibold)).monospacedDigit().padding(.leading, side * 0.07) }
                }
                .fixedSize()
            } else {
                HStack(spacing: side * (look.form == .wide ? 0.13 : 0.06)) {
                    symbol.font(.system(size: side * 0.42)).frame(width: side * 0.56)
                    if let degrees { Text(degrees).font(.system(size: side * 0.39, weight: .semibold)).monospacedDigit().fixedSize() }
                    if look.form == .wide { words(moment, side) }
                }
                .padding(.horizontal, side * (look.form == .wide ? 0.16 : 0.08))
                .frame(maxWidth: .infinity, alignment: look.form == .wide ? .leading : .center)
            }
        }
        .modifier(Loads(isOn: !isInGallery, center: center))
    }

    @ViewBuilder private func words(_ moment: WeatherReport.Moment?, _ side: CGFloat) -> some View {
        if let moment {
            let today = center.report?.days(from: ticker.now, count: 1).first
            let range = today.map { "\(Temperature.text($0.low, fahrenheit: options.usesFahrenheit)) to \(Temperature.text($0.high, fahrenheit: options.usesFahrenheit))" }
            CardWords(title: Sky(code: moment.code).name(isDay: moment.isDay), detail: range, side: side, size: 0.185)
        } else {
            CardWords(title: options.place == nil ? "Weather" : options.place?.name ?? "", detail: options.place == nil ? "Choose a city" : "Loading", side: side)
        }
    }

    /// The gallery shows the weather. Only a card the user added loads it.
    private struct Loads: ViewModifier {
        var isOn: Bool
        var center: WeatherCenter
        func body(content: Content) -> some View {
            if isOn { content.watches(center).watches(MinuteTicker.shared) } else { content }
        }
    }
}
