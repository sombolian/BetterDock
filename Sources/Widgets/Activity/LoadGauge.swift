import AppKit
import SwiftUI

/// The open ring of Apple's small round gauges, with the number in it.
struct LoadGauge: View {
    /// Between 0 and 1. nil until there is a first reading.
    var value: Double?
    var isMemory = false
    var size: CGFloat

    /// Calm, busy and very busy.
    static func level(_ value: Double) -> Int { value < 0.6 ? 0 : value < 0.85 ? 1 : 2 }

    var body: some View {
        let percent = value.map { Int(($0 * 100).rounded()) }, line = size * 0.1
        let tint = isMemory ? [Paint.blue, Paint.blue, Paint.orange] : [Paint.green, Paint.orange, Paint.red]
        ZStack {
            Arc(percent: percent ?? 0, tint: tint[Self.level(value ?? 0)], line: line)
            Text(percent.map { "\($0)" } ?? " ").font(.system(size: size * (percent == 100 ? 0.3 : 0.36), weight: .semibold, design: .rounded)).monospacedDigit()
            Text(isMemory ? "RAM" : "CPU").font(.system(size: size * 0.17, weight: .bold, design: .rounded)).foregroundStyle(.secondary).offset(y: size * 0.405)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(isMemory ? "Memory" : "CPU") \(percent ?? 0)%")
    }

    /// macOS moves the ring by itself. The app only says how far.
    struct Arc: NSViewRepresentable {
        var percent: Int
        var tint: Color
        var line: CGFloat

        func makeNSView(context: Context) -> Dial { Dial() }
        func updateNSView(_ view: Dial, context: Context) {
            view.show(percent, NSColor(tint).cgColor, track: NSColor(context.environment.colorScheme == .dark ? .white : .black).withAlphaComponent(0.15).cgColor, line: line)
        }
    }

    final class Dial: NSView {
        private(set) var track = CAShapeLayer(), arc = CAShapeLayer()
        private var line: CGFloat = 4

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            for shape in [track, arc] {
                shape.fillColor = nil
                shape.lineCap = .round
                layer?.addSublayer(shape)
            }
            arc.strokeEnd = 0
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            draw()
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            for shape in [track, arc] { shape.contentsScale = window?.backingScaleFactor ?? 2 }
        }

        func show(_ percent: Int, _ tint: CGColor, track: CGColor, line: CGFloat) {
            if line != self.line { self.line = line; draw() }
            self.track.strokeColor = track
            let end = CGFloat(min(100, max(0, percent))) / 100
            guard arc.strokeEnd != end || arc.strokeColor != tint else { return }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.5)
            CATransaction.setDisableActions(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            arc.strokeEnd = end
            arc.strokeColor = tint
            // A round end would leave a dot where there is nothing.
            arc.opacity = percent > 0 ? 1 : 0
            CATransaction.commit()
        }

        private func draw() {
            let path = CGMutablePath(), radius = (min(bounds.width, bounds.height) - line) / 2
            guard radius > 0 else { return }
            path.addArc(center: CGPoint(x: bounds.midX, y: bounds.midY), radius: radius, startAngle: .pi * 1.25, endAngle: -.pi * 0.25, clockwise: true)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for shape in [track, arc] { (shape.frame, shape.path, shape.lineWidth) = (bounds, path, line) }
            CATransaction.commit()
        }
    }
}
