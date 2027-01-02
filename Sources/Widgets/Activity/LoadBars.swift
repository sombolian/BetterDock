import AppKit
import SwiftUI

/// The last readings as a row of little columns. A new one grows at the right while the
/// others move on. Where nothing has been read yet there are dots, so that it looks
/// finished from the first second.
///
/// macOS moves the columns by itself: the app only says where they belong.
struct LoadBars: NSViewRepresentable {
    /// Between 0 and 1, oldest first.
    var values: [Double]
    /// Of the newest one. Another date means another reading.
    var date: Date?
    /// Calm, busy and very busy.
    var colors: [Color]
    var count = 14

    func makeNSView(context: Context) -> Bars { Bars(count) }
    func updateNSView(_ view: Bars, context: Context) { view.show(values, date, colors.map { NSColor($0).cgColor }, dot: NSColor(context.environment.colorScheme == .dark ? .white : .black).withAlphaComponent(0.2).cgColor) }

    static func color(_ value: Double) -> Int { value < 0.6 ? 0 : value < 0.85 ? 1 : 2 }

    final class Bars: NSView {
        /// Two more than can be seen: one that has just left, and the next one behind the right edge.
        private(set) var bars: [CALayer]
        private var shown: [Double?]
        private var date: Date?
        private var colors: [CGColor] = [], dot: CGColor?
        private let count: Int

        init(_ count: Int) {
            self.count = count
            bars = (0..<count + 2).map { _ in CALayer() }
            shown = Array(repeating: nil, count: count)
            super.init(frame: .zero)
            wantsLayer = true
            layer?.masksToBounds = true
            bars.forEach { layer?.addSublayer($0) }
        }

        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            place(animated: false)
        }

        func show(_ values: [Double], _ date: Date?, _ colors: [CGColor], dot: CGColor) {
            let last = values.suffix(count), new = Array(repeating: Double?.none, count: count - last.count) + last.map(Double?.some)
            let isNext = self.date != nil && date != self.date && Array(new.dropLast()) == Array(shown.dropFirst())
            guard new != shown || colors != self.colors || dot != self.dot || date != self.date else { return }
            (shown, self.date, self.colors, self.dot) = (new, date, colors, dot)
            let moves = isNext && window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if moves {
                // The one that left at the left is the next to come in at the right.
                let gone = bars.removeFirst()
                bars.append(gone)
                still { set(gone, at: count, nil) }
            }
            place(animated: moves)
        }

        private func still(_ act: () -> Void) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            act()
            CATransaction.commit()
        }

        private func place(animated: Bool) {
            let all = { [self] in
                for (index, bar) in bars.dropLast(animated ? 1 : 0).enumerated() { set(bar, at: index - 1, shown[safe: index - 1] ?? nil) }
            }
            guard animated else { return still(all) }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.45)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.25, 0.9, 0.35, 1))
            all()
            CATransaction.commit()
        }

        private func set(_ bar: CALayer, at index: Int, _ value: Double?) {
            let step = bounds.width / CGFloat(count), width = (step * 0.62 * 2).rounded() / 2
            // A calm processor is at a few percent. Drawn to scale that would be a row of dots.
            let height = value.map { max(width, bounds.height * pow(min(1, max(0, $0)), 0.65)) } ?? width
            bar.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            bar.cornerRadius = width / 2
            bar.position = CGPoint(x: step * (CGFloat(index) + 0.5), y: height / 2)
            bar.backgroundColor = value.map { colors[safe: LoadBars.color($0)] ?? colors.last } ?? dot
            // Older ones step back.
            bar.opacity = index < 0 || index >= count ? 0 : value == nil ? 1 : Float(0.55 + 0.45 * CGFloat(max(0, index)) / CGFloat(max(1, count - 1)))
        }
    }
}
