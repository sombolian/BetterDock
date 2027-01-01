import SwiftUI

struct ClockPanel: View {
    @ObservedObject private var ticker = MinuteTicker.shared
    @ObservedObject private var options = WidgetOptions.shared

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 2) {
                Text(ClockText.time(ticker.now)).font(.system(size: 44, weight: .light)).monospacedDigit()
                Text(ticker.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity).padding(.top, 18).padding(.bottom, 14)
            ForEach(options.zones, id: \.self) { id in
                if let zone = TimeZone(identifier: id) {
                    Divider().opacity(0.7).padding(.horizontal, 18)
                    WorldClockRow(zone: zone, now: ticker.now) { options.zones.removeAll { $0 == id } }
                }
            }
            if !options.zones.isEmpty { Spacer().frame(height: 6) }
            PanelLink("Open Clock", app: "com.apple.clock")
        }
        .frame(width: 270)
        .overlay(alignment: .topTrailing) { AddCityMenu(zones: $options.zones).padding(12) }
        .watches(ticker)
    }
}

private struct WorldClockRow: View {
    var zone: TimeZone
    var now: Date
    var remove: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(ClockText.city(zone)).font(.system(size: 13, weight: .medium))
                Text(ClockText.difference(zone, at: now)).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Text(ClockText.time(now, zone: zone)).font(.system(size: 20, weight: .light)).monospacedDigit()
        }
        .padding(.horizontal, 18).frame(height: 46).contentShape(Rectangle())
        .contextMenu { Button("Remove", action: remove) }
    }
}

/// Every city macOS has a time zone for, by part of the world.
struct AddCityMenu: View {
    @Binding var zones: [String]

    var body: some View {
        Menu {
            ForEach(ClockText.regions, id: \.name) { region in
                Menu(region.name) {
                    ForEach(region.zones, id: \.identifier) { zone in
                        Button(ClockText.city(zone)) { zones.append(zone.identifier) }
                            .disabled(zones.contains(zone.identifier))
                    }
                }
            }
        } label: { Image(systemName: "plus") }
        .menuStyle(.button).buttonStyle(.borderless).menuIndicator(.hidden).fixedSize()
        .help("Add a city").accessibilityLabel("Add a city")
    }
}
