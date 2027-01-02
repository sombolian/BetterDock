import SwiftUI

/// How busy the Mac is, as one round gauge.
struct ActivityTile: View {
    @ObservedObject private var monitor = ActivityMonitor.shared
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        let isMemory = options.activityFace == .memory
        CardPlate { _, side in
            LoadGauge(value: monitor.samples.last.map { isMemory ? $0.memory : $0.cpu }, isMemory: isMemory, size: side * (look.hasTiles ? 0.79 : CardText.picture))
                .offset(y: look.hasTiles ? side * 0.01 : 0)
        }
        .watches(monitor)
    }
}
