import AppKit
import SwiftUI

/// The little bars that dance while music plays. macOS moves them by itself at
/// twelve pictures a second: the app does nothing, and the graphics chip little.
struct WaveBars: NSViewRepresentable {
    var color: Color
    var isPlaying: Bool

    func makeNSView(context: Context) -> Bars { Bars() }
    func updateNSView(_ view: Bars, context: Context) { view.show(NSColor(color).cgColor, isPlaying: isPlaying) }

    final class Bars: NSView {
        private static let heights: [[CGFloat]] = [[0.3, 0.7, 0.4, 0.8, 0.3], [0.6, 1, 0.5, 0.9, 0.6], [1, 0.45, 0.9, 0.6, 1], [0.55, 0.95, 0.35, 0.75, 0.55], [0.25, 0.6, 0.85, 0.35, 0.25]]
        /// Each has its own, so that they never move as one.
        private static let paces: [TimeInterval] = [1.3, 1.1, 1.55, 1.2, 1.4]
        private static let rest: CGFloat = 0.2
        private let bars = heights.map { _ in CALayer() }
        private var isPlaying = false

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            bars.forEach { layer?.addSublayer($0) }
        }

        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let step = bounds.width / CGFloat(bars.count), width = step * 0.56
            for (index, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: width, height: bounds.height)
                bar.position = CGPoint(x: step * (CGFloat(index) + 0.5), y: bounds.midY)
                bar.cornerRadius = width / 2
            }
            CATransaction.commit()
        }

        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); move() }

        func show(_ color: CGColor, isPlaying: Bool) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            bars.forEach { $0.backgroundColor = color }
            CATransaction.commit()
            if isPlaying != self.isPlaying || bars[0].animationKeys() == nil && isPlaying { self.isPlaying = isPlaying; move() }
        }

        private func move() {
            guard window != nil else { return }
            let moves = isPlaying && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            for (index, bar) in bars.enumerated() {
                let heights = Self.heights[index]
                bar.removeAllAnimations()
                bar.setValue(isPlaying ? heights[1] : Self.rest, forKeyPath: "transform.scale.y")
                guard moves else { continue }
                let dance = CAKeyframeAnimation(keyPath: "transform.scale.y")
                dance.values = heights
                dance.duration = Self.paces[index]
                dance.repeatCount = .infinity
                dance.calculationMode = .cubic
                dance.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 15, preferred: 12)
                bar.add(dance, forKey: "dance")
            }
        }
    }
}
