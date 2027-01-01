import SwiftUI

struct BatteryTile: View {
    @ObservedObject private var monitor = BatteryMonitor.shared

    var body: some View {
        PaperPlate { side in
            if let percent = monitor.state.percent {
                ZStack {
                    BatteryRing(state: monitor.state, width: side * 0.09)
                    Text("\(percent)").font(.system(size: side * (percent == 100 ? 0.26 : 0.33), weight: .semibold, design: .rounded)).monospacedDigit()
                }
                .frame(width: side * 0.78, height: side * 0.78)
            } else {
                Image(systemName: "powerplug.fill").font(.system(size: side * 0.42)).foregroundStyle(.secondary)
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
