import SwiftUI

/// What the status icons show: connection, volume and battery.
struct TrayStatus: Equatable {
    var network = NetworkMonitor.State.wifi
    var volume = VolumeMonitor.State()
    var power = PowerState()

    static var current: TrayStatus {
        #if DEBUG
        if let sample = TaskbarSamples.status { return sample }
        #endif
        return TrayStatus(network: NetworkMonitor.shared.state, volume: VolumeMonitor.shared.state, power: BatteryMonitor.shared.state)
    }

    var networkGlyph: WinGlyph.Kind {
        switch network {
        case .wifi, .other: .wifi
        case .wired: .ethernet
        case .offline: .offline
        }
    }

    var networkName: String {
        switch network {
        case .wifi: "Connected"
        case .wired: "Connected by cable"
        case .other: "Connected"
        case .offline: "Not connected"
        }
    }

    /// How many waves sound: none when it is silent, nil when it is muted.
    var volumeGlyph: WinGlyph.Kind {
        guard !volume.isMuted else { return .speaker(nil) }
        guard let level = volume.level else { return .speaker(3) }
        return .speaker(level == 0 ? 0 : level < 0.34 ? 1 : level < 0.67 ? 2 : 3)
    }

    var batteryGlyph: WinGlyph.Kind? {
        power.percent.map { .battery(Double($0) / 100, isCharging: power.isPluggedIn, isSaving: power.isLowPower) }
    }

    var volumeText: String { volume.isMuted ? "Muted" : volume.level.map { "\(Int(($0 * 100).rounded()))%" } ?? "Set on the device" }

    /// For the tooltip and VoiceOver.
    var lines: [String] {
        ["Network: \(networkName.lowercased())", "Volume: \(volumeText.lowercased())"] + (power.percent.map { ["Battery: \($0)%"] } ?? [])
    }
    var spoken: String { lines.joined(separator: ", ") }
}

/// One or more of the status icons, kept up to date while they can be seen.
struct TrayStatusView: View {
    enum Item { case network, volume, battery }
    @ObservedObject private var network = NetworkMonitor.shared
    @ObservedObject private var volume = VolumeMonitor.shared
    @ObservedObject private var battery = BatteryMonitor.shared
    var items: [Item] = [.network, .volume, .battery]
    var isSquare = false
    var scale: CGFloat
    static let spacing: CGFloat = 12

    var body: some View {
        let status = TrayStatus.current
        HStack(spacing: Self.spacing * scale) {
            ForEach(items, id: \.self) { item in
                switch item {
                case .network: glyph(status.networkGlyph)
                case .volume: glyph(status.volumeGlyph)
                case .battery: status.batteryGlyph.map(glyph)
                }
            }
        }
        .watches(network).watches(volume).watches(battery)
    }

    private func glyph(_ kind: WinGlyph.Kind) -> WinGlyph { WinGlyph(kind: kind, isSquare: isSquare, size: 16 * scale) }

    static var hasBattery: Bool { TrayStatus.current.power.percent != nil }
}
