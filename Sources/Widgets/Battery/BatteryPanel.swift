import AppKit
import SwiftUI

struct BatteryPanel: View {
    static let settings = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!
    @ObservedObject private var monitor = BatteryMonitor.shared

    var body: some View {
        let state = monitor.state
        VStack(spacing: 0) {
            if let percent = state.percent {
                HStack(spacing: 16) {
                    ZStack {
                        BatteryRing(state: state, width: 7)
                        Image(systemName: "laptopcomputer").font(.system(size: 20, weight: .medium))
                    }
                    .frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(percent)%").font(.system(size: 30, weight: .regular)).monospacedDigit()
                        Text(state.summary).font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(18)
            } else {
                PanelNotice(state.summary)
            }
            VStack(spacing: 0) {
                if state.percent != nil { row("Power source", state.isPluggedIn ? "Power adapter" : "Battery") }
                row("Low Power Mode", state.isLowPower ? "On" : "Off")
            }
            .padding(.bottom, 10)
            PanelLink("Battery Settings…") { NSWorkspace.shared.open(Self.settings) }
        }
        .frame(width: 270)
        .watches(monitor)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
        .font(.system(size: 13)).padding(.horizontal, 18).frame(height: 26)
    }
}
