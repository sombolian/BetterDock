import AppKit
import SwiftUI

struct ActivityPanel: View {
    @ObservedObject private var monitor = ActivityMonitor.shared
    @StateObject private var top = TopApps()
    @State private var sortsByMemory = WidgetOptions.shared.activityFace == .memory

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                chart("CPU", \.cpu, Paint.green, monitor.samples.last.map { percent($0.cpu) })
                chart("Memory", \.memory, Paint.blue, monitor.samples.last.map {
                    ByteCountFormatter.string(fromByteCount: Int64($0.memory * Double(MemoryUse.total)), countStyle: .memory)
                })
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 14)
            Picker("Sort by", selection: $sortsByMemory) {
                Text("CPU").tag(false)
                Text("Memory").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 18).padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(heaviest) { app in
                    HStack(spacing: 8) {
                        Image(nsImage: NSRunningApplication(processIdentifier: app.id)?.icon ?? NSImage()).resizable().frame(width: 20, height: 20)
                        Text(app.name).lineLimit(1)
                        Spacer()
                        Text(sortsByMemory ? ByteCountFormatter.string(fromByteCount: Int64(app.memory), countStyle: .memory) : percent(app.cpu))
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.system(size: 13)).frame(height: 27)
                }
            }
            .frame(height: 135, alignment: .top).padding(.horizontal, 18).padding(.bottom, 8)
            PanelLink("Open Activity Monitor", app: "com.apple.ActivityMonitor")
        }
        .frame(width: 320)
        .watches(monitor).watches(top)
        .onAppear { monitor.isClose = true }
        .onDisappear { monitor.isClose = false }
    }

    private var heaviest: [AppUsage] {
        Array(top.apps.sorted { sortsByMemory ? $0.memory > $1.memory : ($0.cpu, $0.memory) > ($1.cpu, $1.memory) }.prefix(5))
    }

    private func percent(_ share: Double) -> String {
        let value = share * 100
        return value < 9.95 ? String(format: "%.1f%%", locale: .current, value) : "\(Int(value.rounded()))%"
    }

    private func chart(_ title: String, _ value: KeyPath<ActivityMonitor.Sample, Double>, _ color: Color, _ now: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(now ?? "–").font(.system(size: 13)).monospacedDigit().foregroundStyle(.secondary)
            }
            LoadGraph(samples: monitor.samples, value: value, color: color, lineWidth: 1.5, span: 300)
                .frame(height: 54)
                .background(Color.primary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
