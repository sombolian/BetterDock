import SwiftUI

/// Dark like Activity Monitor's icon in both modes: a green line needs it.
struct ActivityTile: View {
    @ObservedObject private var monitor = ActivityMonitor.shared
    @ObservedObject private var options = WidgetOptions.shared

    var body: some View {
        let isMemory = options.activityFace == .memory
        let now = monitor.samples.last.map { isMemory ? $0.memory : $0.cpu }
        let color = isMemory ? Color(rgb: 0x5AC8FA) : Color(rgb: 0x34D37A)
        IconPlate(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.06)], startPoint: .top, endPoint: .bottom)) { side in
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: side * 0.01) {
                    // Empty for the first second, until there is something to compare with.
                    Text(now.map { "\(Int(($0 * 100).rounded()))" } ?? " ")
                        .font(.system(size: side * 0.36, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                    Text(now == nil ? " " : "%").font(.system(size: side * 0.2, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
                }
                .fixedSize().padding(.top, side * 0.06)
                Text(isMemory ? "MEM" : "CPU").font(.system(size: side * 0.135, weight: .bold)).foregroundStyle(color)
                    .padding(.top, -side * 0.05)
                Spacer(minLength: 0)
            }
            .frame(width: side, height: side)
            .background(alignment: .bottom) {
                LoadGraph(samples: monitor.samples, value: isMemory ? \.memory : \.cpu, color: color, lineWidth: max(1, side * 0.03),
                          span: 300)
                    .frame(height: side * 0.42)
            }
        }
        .watches(monitor)
    }
}
