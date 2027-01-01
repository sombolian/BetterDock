import SwiftUI

struct BatteryTile: View {
    @ObservedObject private var monitor = BatteryMonitor.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        let state = monitor.state, percent = state.percent.map { "\($0)" }
        CardPlate { _, side in
            if look.form == .tall {
                ZStack {
                    BatteryRing(state: state, width: side * 0.075)
                    Text(percent ?? "–").font(.system(size: side * (state.percent == 100 ? 0.25 : 0.3), weight: .semibold)).monospacedDigit()
                }
                .frame(width: side * 0.74, height: side * 0.74)
            } else {
                HStack(spacing: side * (look.form == .wide ? 0.17 : 0.11)) {
                    BatteryRing(state: state, width: side * 0.075).frame(width: side * 0.6, height: side * 0.6)
                        .overlay { Image(systemName: "laptopcomputer").font(.system(size: side * 0.19, weight: .medium)).foregroundStyle(.secondary) }
                    CardWords(title: percent.map { $0 + "%" } ?? "–", detail: look.form == .wide ? state.brief : nil, side: side, size: 0.27).fixedSize(horizontal: look.form != .wide, vertical: false)
                }
                .padding(.horizontal, side * (look.form == .wide ? 0.19 : 0.1))
                .frame(maxWidth: .infinity, alignment: look.form == .wide ? .leading : .center)
            }
        }
        .watches(monitor)
    }
}

/// Apple's battery ring: a gap with a bolt at the top while plugged in.
struct BatteryRing: View {
    var state: PowerState
    var width: CGFloat

    var body: some View {
        GeometryReader { space in
            let side = min(space.size.width, space.size.height)
            // The bolt's share of the circle.
            let gap = state.isPluggedIn ? 0.085 : 0
            let level = Double(state.percent ?? 0) / 100 * (1 - gap * 2)
            ZStack {
                arc(1 - gap * 2, gap).stroke(Color.primary.opacity(0.13), style: line)
                arc(level, gap).stroke(color, style: line)
                if state.isPluggedIn {
                    Image(systemName: "bolt.fill").font(.system(size: width * 2.1, weight: .bold)).foregroundStyle(.primary)
                        .position(x: side / 2, y: width * 0.6)
                }
            }
        }
    }

    private var line: StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round) }

    private func arc(_ share: Double, _ gap: Double) -> some Shape {
        Circle().inset(by: width / 2).trim(from: gap, to: gap + max(0.001, share)).rotation(.degrees(-90))
    }

    private var color: Color {
        if state.isLowPower { return Paint.yellow }
        return (state.percent ?? 100) <= 20 && !state.isPluggedIn ? Paint.red : Paint.green
    }
}
