import SwiftUI

/// A share between 0 and 1 over time. The right edge is the newest sample.
struct LoadGraph: View {
    var samples: [ActivityMonitor.Sample]
    var value: KeyPath<ActivityMonitor.Sample, Double>
    var color: Color
    var lineWidth: CGFloat
    /// Seconds from the left edge to the right one.
    var span: TimeInterval

    var body: some View {
        let points = points
        ZStack {
            Curve(points: points, inset: lineWidth / 2, isClosed: true)
                .fill(LinearGradient(colors: [color.opacity(0.45), color.opacity(0.08)], startPoint: .top, endPoint: .bottom))
            Curve(points: points, inset: lineWidth / 2, isClosed: false)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .clipped()
    }

    /// In shares of the width and height, up to one point left of the edge.
    private var points: [CGPoint] {
        guard let last = samples.last?.date else { return [] }
        let first = samples.lastIndex { last.timeIntervalSince($0.date) >= span } ?? 0
        return samples[first...].map { sample in
            CGPoint(x: 1 - last.timeIntervalSince(sample.date) / span, y: 1 - min(1, max(0, sample[keyPath: value])))
        }
    }

    private struct Curve: Shape {
        var points: [CGPoint]
        var inset: CGFloat
        var isClosed: Bool

        func path(in rect: CGRect) -> Path {
            var path = Path()
            guard points.count > 1 else { return path }
            let places = points.map { CGPoint(x: $0.x * rect.width, y: inset + $0.y * (rect.height - inset * 2)) }
            path.addLines(places)
            if isClosed {
                path.addLine(to: CGPoint(x: places[places.count - 1].x, y: rect.height))
                path.addLine(to: CGPoint(x: places[0].x, y: rect.height))
                path.closeSubpath()
            }
            return path
        }
    }
}
