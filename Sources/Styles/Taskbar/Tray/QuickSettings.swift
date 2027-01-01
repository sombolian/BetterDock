import SwiftUI

/// What macOS lets a quick setting do: be switched right here, or open its page.
private struct QuickTile: Identifiable {
    var id: String { name }
    var name: String
    var glyph: WinGlyph.Kind
    /// nil: it only opens its page.
    var isOn: Bool?
    var set: ((Bool) -> Void)?
    var page: String
}

/// Windows 11's quick settings: six tiles, the sliders, and the battery at the bottom.
struct Windows11QuickSettings: View {
    @ObservedObject private var network = NetworkMonitor.shared
    @ObservedObject private var volume = VolumeMonitor.shared
    @ObservedObject private var battery = BatteryMonitor.shared
    @State private var isWiFiOn = SystemSwitches.isWiFiOn
    @State private var brightness = SystemSwitches.brightness
    @Environment(\.closePanel) private var close
    @Environment(\.colorScheme) private var scheme

    private var isDark: Bool { scheme == .dark }
    private var fluent: Fluent { Fluent(isDark: isDark) }

    private var tiles: [QuickTile] {
        var tiles: [QuickTile] = []
        if let isWiFiOn {
            tiles.append(.init(name: "Wi-Fi", glyph: .wifi, isOn: isWiFiOn, set: { on in
                if SystemSwitches.setWiFi(on) { self.isWiFiOn = on } else { go("com.apple.wifi-settings-extension") }
            }, page: "com.apple.wifi-settings-extension"))
        } else {
            tiles.append(.init(name: "Network", glyph: .ethernet, page: "com.apple.Network-Settings.extension"))
        }
        tiles.append(.init(name: "Bluetooth", glyph: .bluetooth, page: "com.apple.BluetoothSettings"))
        tiles.append(.init(name: "Focus", glyph: .moon, page: "com.apple.Focus-Settings.extension"))
        if TrayStatusView.hasBattery { tiles.append(.init(name: "Battery saver", glyph: .battery(0.5, isCharging: false, isSaving: false), page: "com.apple.Battery-Settings.extension")) }
        tiles.append(.init(name: "Dark mode", glyph: .contrast, isOn: isDark, set: { on in
            if !SystemSwitches.setDark(on) { go("com.apple.Appearance-Settings.extension") }
        }, page: "com.apple.Appearance-Settings.extension"))
        tiles.append(.init(name: "Accessibility", glyph: .accessibility, page: "com.apple.Accessibility-Settings.extension"))
        return tiles
    }

    private func go(_ page: String) {
        close()
        SystemSwitches.open(page)
    }

    var body: some View {
        let status = TrayStatus.current
        VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(96), spacing: 12), count: 3), spacing: 0) {
                ForEach(tiles) { tile in
                    VStack(spacing: 0) {
                        plate(tile).frame(width: 96, height: 48)
                        Text(tile.name).font(.system(size: 12)).lineLimit(1).frame(height: 36).offset(y: -2)
                    }
                    .frame(height: 96, alignment: .top)
                }
            }
            .padding(.top, 24)
            if let level = status.volume.level {
                slider(status.volumeGlyph, "Volume", Double(status.volume.isMuted ? 0 : level), page: "com.apple.Sound-Settings.extension",
                       press: { volume.setMuted(!status.volume.isMuted) }) { volume.set(Float($0)) }
            }
            if let brightness {
                slider(.sun, "Brightness", Double(brightness), page: nil, press: nil) {
                    self.brightness = Float($0)
                    SystemSwitches.setBrightness(Float($0))
                }
            }
            footer(status).padding(.top, 12)
        }
        .foregroundStyle(fluent.text)
        .frame(width: 360)
        .watches(network).watches(volume).watches(battery)
    }

    @ViewBuilder private func plate(_ tile: QuickTile) -> some View {
        let isOn = tile.isOn == true, accent = Color(nsColor: WinAccent.fill(isDark: isDark)), ink = isOn ? (isDark ? Color.black : .white) : fluent.text
        HStack(spacing: 0) {
            WinButton(name: tile.name) { if let set = tile.set { set(!isOn) } else { go(tile.page) } } label: { isHovered, isPressed in
                HStack(spacing: 10) {
                    WinGlyph(kind: tile.glyph)
                    // Tiles that lead to a page say so, as in Windows.
                    if tile.set == nil { WinGlyph(kind: .chevronRight, size: 10) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(light(isOn, isHovered, isPressed))
            }
            .accessibilityValue(tile.isOn.map { $0 ? "On" : "Off" } ?? "")
            if tile.name == "Wi-Fi" {
                (isOn ? Color.black.opacity(0.15) : fluent.divider).frame(width: 1)
                WinButton(name: "Wi-Fi Settings") { go(tile.page) } label: { isHovered, isPressed in
                    WinGlyph(kind: .chevronRight, size: 10).frame(maxWidth: .infinity, maxHeight: .infinity).background(light(isOn, isHovered, isPressed))
                }
            }
        }
        .foregroundStyle(ink)
        .background(isOn ? accent : fluent.control)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Fluent.rimStyle(isDark: isDark, strong: true), lineWidth: 1).opacity(isOn ? 0.5 : 1).allowsHitTesting(false) }
    }

    private func light(_ isOn: Bool, _ isHovered: Bool, _ isPressed: Bool) -> Color {
        isOn ? (isDark ? Color.black : .white).opacity(isPressed ? 0.2 : isHovered ? 0.1 : 0) : isPressed ? fluent.subtlePressed : isHovered ? fluent.subtleHover : .clear
    }

    private func slider(_ glyph: WinGlyph.Kind, _ name: String, _ value: Double, page: String?, press: (() -> Void)?, _ change: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 0) {
            small(press == nil ? name : "Mute", glyph, 16, press)
            WinSlider(name: name, value: value, change: change).padding(.horizontal, 6)
            if let page { small("\(name) settings", .chevronRight, 12) { go(page) } } else { Color.clear.frame(width: 32) }
        }
        .padding(.horizontal, 20).frame(height: 56)
    }

    private func small(_ name: String, _ glyph: WinGlyph.Kind, _ size: CGFloat, _ action: (() -> Void)?) -> some View {
        WinButton(name: name) { action?() } label: { isHovered, isPressed in
            WinGlyph(kind: glyph, size: size).frame(width: 32, height: 32)
                .background { RoundedRectangle(cornerRadius: 4).fill(action == nil ? .clear : isPressed ? fluent.subtlePressed : isHovered ? fluent.subtleHover : .clear) }
        }
        .disabled(action == nil)
    }

    private func footer(_ status: TrayStatus) -> some View {
        HStack(spacing: 8) {
            if let glyph = status.batteryGlyph, let percent = status.power.percent {
                WinGlyph(kind: glyph)
                Text("\(percent)%").font(.system(size: 12)).monospacedDigit().help(status.power.summary)
            }
            Spacer()
            small("All settings", .gear, 16) { go("") }
        }
        .padding(.leading, 20).padding(.trailing, 12).frame(height: 47)
        .background(Color.black.opacity(isDark ? 0.12 : 0.02))
        .overlay(alignment: .top) { fluent.divider.frame(height: 1) }
    }
}

/// Windows 10 has a small flyout for each of its icons.
struct Windows10Flyout: View {
    var part: Taskbar.Part
    @ObservedObject private var network = NetworkMonitor.shared
    @ObservedObject private var volume = VolumeMonitor.shared
    @ObservedObject private var battery = BatteryMonitor.shared
    @State private var isWiFiOn = SystemSwitches.isWiFiOn
    @Environment(\.closePanel) private var close
    @Environment(\.colorScheme) private var scheme

    private var isDark: Bool { scheme == .dark }
    private var ink: Color { isDark ? .white : .black }
    private var accent: Color { Color(nsColor: Windows10.accent(isDark: isDark)) }

    var body: some View {
        let status = TrayStatus.current
        VStack(alignment: .leading, spacing: 0) {
            switch part {
            case .volume: sound(status)
            case .battery:
                HStack(spacing: 14) {
                    if let glyph = status.batteryGlyph { WinGlyph(kind: glyph, isSquare: true, size: 32) }
                    Text("\(status.power.percent ?? 0)%").font(.system(size: 30, weight: .light)).monospacedDigit()
                    Text(status.power.summary).font(.system(size: 13)).foregroundStyle(ink.opacity(0.6)).lineLimit(2)
                }
                .padding(.horizontal, 16).frame(height: 84)
                link("Battery settings", "com.apple.Battery-Settings.extension")
            default:
                HStack(spacing: 16) {
                    WinGlyph(kind: status.networkGlyph, isSquare: true, size: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status.network == .wired ? "Network" : "Wi-Fi").font(.system(size: 15))
                        Text(status.networkName).font(.system(size: 13)).foregroundStyle(ink.opacity(0.6))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16).frame(height: 72).background(accent.opacity(status.network == .offline ? 0 : 0.35))
                link("Network settings", "com.apple.Network-Settings.extension")
                if let isWiFiOn {
                    WinButton(name: "Wi-Fi") {
                        if SystemSwitches.setWiFi(!isWiFiOn) { self.isWiFiOn = !isWiFiOn } else { go("com.apple.wifi-settings-extension") }
                    } label: { isHovered, _ in
                        WinGlyph(kind: .wifi, isSquare: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .overlay(alignment: .bottomLeading) { Text("Wi-Fi").font(.system(size: 12)) }
                            .padding(8).frame(width: 86, height: 64)
                            .foregroundStyle(isWiFiOn ? .white : ink)
                            .background(isWiFiOn ? Color(nsColor: Windows10.accent(isDark: false)) : ink.opacity(0.1))
                            .overlay { Rectangle().strokeBorder(ink.opacity(isHovered ? 0.4 : 0), lineWidth: 2) }
                    }
                    .accessibilityValue(isWiFiOn ? "On" : "Off").padding(4)
                }
            }
        }
        .foregroundStyle(ink)
        .frame(width: 360, alignment: .leading)
        .watches(network).watches(volume).watches(battery)
    }

    private func go(_ page: String) {
        close()
        SystemSwitches.open(page)
    }

    @ViewBuilder private func sound(_ status: TrayStatus) -> some View {
        HStack {
            Text(status.volume.device.isEmpty ? "Sound" : status.volume.device).font(.system(size: 15)).lineLimit(1)
            Spacer()
            WinButton(name: "Sound settings") { go("com.apple.Sound-Settings.extension") } label: { isHovered, _ in
                WinGlyph(kind: .chevronRight, isSquare: true, size: 12).foregroundStyle(ink.opacity(isHovered ? 1 : 0.6)).frame(width: 32, height: 32)
            }
        }
        .padding(.leading, 12).padding(.trailing, 4).frame(height: 40)
        HStack(spacing: 12) {
            WinButton(name: "Mute") { volume.setMuted(!status.volume.isMuted) } label: { isHovered, _ in
                WinGlyph(kind: status.volumeGlyph, isSquare: true, size: 24).frame(width: 40, height: 40).background(ink.opacity(isHovered ? 0.1 : 0))
            }
            if let level = status.volume.level {
                WinSlider(name: "Volume", value: Double(status.volume.isMuted ? 0 : level), isSquare: true) { volume.set(Float($0)) }
                Text("\(Int((level * 100).rounded()))").font(.system(size: 22, weight: .light)).monospacedDigit().frame(width: 42)
            } else { Text("Set on the device").font(.system(size: 13)); Spacer() }
        }
        .padding(.leading, 6).padding(.trailing, 8).frame(height: 58)
    }

    private func link(_ title: String, _ page: String) -> some View {
        WinButton(name: title) { go(page) } label: { isHovered, _ in
            Text(title).font(.system(size: 13)).foregroundStyle(isHovered ? ink.opacity(0.6) : accent).padding(.horizontal, 16).frame(height: 40)
        }
    }
}
