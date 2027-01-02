import SwiftUI

struct ActivityTile: View {
    @ObservedObject private var monitor = ActivityMonitor.shared
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        let isMemory = options.activityFace == .memory
        let now = monitor.samples.last.map { isMemory ? $0.memory : $0.cpu }
        CardPlate { _, side in
            // Empty for the first second, until there is something to compare with.
            let figure = Text(now.map { "\(Int(($0 * 100).rounded()))" } ?? " ").font(.system(size: side * (look.form == .wide ? CardText.figure : 0.33), weight: .semibold)).monospacedDigit()
                + Text(now == nil ? " " : "%").font(.system(size: side * 0.22, weight: .semibold)).foregroundStyle(.secondary)
            let name = Text(isMemory ? "Memory" : "CPU").font(.system(size: side * CardText.detail, weight: .medium)).foregroundStyle(.secondary)
            let bars = LoadBars(values: monitor.samples.map { isMemory ? $0.memory : $0.cpu }, date: monitor.samples.last?.date,
                                colors: isMemory ? [Color(rgb: 0x3E9BFF), Color(rgb: 0x3E9BFF), Paint.orange] : [Paint.green, Paint.orange, Paint.red], count: look.form == .wide ? 14 : 9)
            if look.form == .wide {
                HStack(spacing: side * 0.14) {
                    VStack(alignment: .leading, spacing: 0) { figure; name }.lineLimit(1).fixedSize().frame(width: side * 0.88, alignment: .leading)
                    bars.frame(width: side * 1.3, height: side * 0.62)
                }
            } else {
                VStack(spacing: side * 0.07) {
                    figure.lineLimit(1).fixedSize()
                    bars.frame(width: side * 0.84, height: side * (look.form == .tall ? 0.36 : 0.34))
                }
            }
        }
        .watches(monitor)
    }
}
