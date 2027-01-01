import SwiftUI

struct ActivityTile: View {
    @ObservedObject private var monitor = ActivityMonitor.shared
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.cardLook) private var look
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let isMemory = options.activityFace == .memory
        let now = monitor.samples.last.map { isMemory ? $0.memory : $0.cpu }
        let isDark = look.isClear || scheme == .dark
        let color = isMemory ? Color(rgb: isDark ? 0x5AC8FA : 0x0A84D6) : Color(rgb: isDark ? 0x34D37A : 0x1E9E55)
        CardPlate { _, side in
            // Empty for the first second, until there is something to compare with.
            let words = CardWords(title: now.map { "\(Int(($0 * 100).rounded()))%" } ?? " ", detail: isMemory ? "Memory" : "CPU", side: side, size: 0.27)
            let graph = LoadGraph(samples: monitor.samples, value: isMemory ? \.memory : \.cpu, color: color, lineWidth: max(1, side * 0.028), span: 300)
            if look.form == .wide {
                HStack(spacing: side * 0.1) {
                    words.frame(width: side * 0.72, alignment: .leading)
                    graph.frame(height: side * 0.56)
                }
                .padding(.leading, side * 0.2).padding(.trailing, side * 0.18)
            } else {
                words.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, side * 0.17).padding(.top, side * 0.13)
                    .background(alignment: .bottom) { graph.frame(height: side * 0.36) }
            }
        }
        .watches(monitor)
    }
}
