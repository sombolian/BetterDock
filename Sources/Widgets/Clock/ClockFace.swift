import SwiftUI

/// The dial and hands of Apple's Clock icon, showing the real time.
struct ClockFace: View {
    var date: Date
    var hasSecondHand = false
    var side: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = scheme == .dark ? Color.white : Color(white: 0.07)
        ZStack {
            Dial(ink: ink, side: side).equatable()
            Hands(date: date, ink: ink, side: side)
            if hasSecondHand { SecondHand(side: side) } else {
                Circle().fill(Paint.orange).frame(width: side * 0.045, height: side * 0.045)
            }
        }
        .frame(width: side, height: side)
    }

    /// Angles in degrees, clockwise from twelve.
    static func angles(_ date: Date, calendar: Calendar = .current) -> (hour: Double, minute: Double) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = Double(parts.minute ?? 0)
        return (Double((parts.hour ?? 0) % 12) * 30 + minute / 2, minute * 6)
    }

    /// Never changes, so it is drawn once.
    private struct Dial: View, Equatable {
        var ink: Color
        var side: CGFloat
        private static let numbers: [(String, CGFloat, CGFloat)] = [("12", 0, -0.53), ("3", 0.55, 0), ("6", 0, 0.53), ("9", -0.55, 0)]

        var body: some View {
            ZStack {
                Ticks(isHour: false).stroke(ink.opacity(0.25), style: StrokeStyle(lineWidth: side * 0.012, lineCap: .round))
                Ticks(isHour: true).stroke(ink.opacity(0.75), style: StrokeStyle(lineWidth: side * 0.016, lineCap: .round))
                ForEach(Self.numbers, id: \.0) { number, x, y in
                    Text(number).font(.system(size: side * 0.14, weight: .semibold)).foregroundStyle(ink.opacity(0.75))
                        .offset(x: x * side / 2, y: y * side / 2)
                }
            }
        }
    }

    private struct Ticks: Shape {
        var isHour: Bool

        func path(in rect: CGRect) -> Path {
            var path = Path()
            for tick in 0..<60 where (tick % 5 == 0) == isHour {
                let angle = Double(tick) * .pi / 30, x = sin(angle), y = -cos(angle)
                // The ticks follow the plate's rounded square, not a circle.
                let reach = pow(pow(abs(x), 5) + pow(abs(y), 5), -0.2) * rect.width / 2
                func point(_ share: Double) -> CGPoint { CGPoint(x: rect.midX + x * reach * share, y: rect.midY + y * reach * share) }
                path.move(to: point(0.89))
                path.addLine(to: point(isHour ? 0.7 : 0.79))
            }
            return path
        }
    }

    private struct Hands: View {
        var date: Date
        var ink: Color
        var side: CGFloat

        var body: some View {
            let angles = ClockFace.angles(date)
            ZStack {
                hand(length: 0.27).rotationEffect(.degrees(angles.hour))
                hand(length: 0.4).rotationEffect(.degrees(angles.minute))
                Circle().fill(ink).frame(width: side * 0.075, height: side * 0.075)
            }
        }

        /// A thin stem that grows into a thick hand.
        private func hand(length: CGFloat) -> some View {
            ZStack(alignment: .bottom) {
                Capsule().frame(width: side * 0.022, height: side * length)
                Capsule().frame(width: side * 0.05, height: side * (length - 0.075)).padding(.bottom, side * 0.075)
            }
            .foregroundStyle(ink)
            .frame(width: side, height: side * length, alignment: .bottom)
            .offset(y: -side * length / 2)
        }
    }
}

private struct SecondHand: View {
    var side: CGFloat
    @ObservedObject private var ticker = SecondTicker.shared

    var body: some View {
        let second = Calendar.current.component(.second, from: ticker.now)
        ZStack {
            Capsule().fill(Paint.orange).frame(width: side * 0.018, height: side * 0.5).offset(y: -side * 0.17)
            Circle().fill(Paint.orange).frame(width: side * 0.05, height: side * 0.05)
        }
        .rotationEffect(.degrees(Double(second) * 6))
        .watches(ticker)
    }
}
