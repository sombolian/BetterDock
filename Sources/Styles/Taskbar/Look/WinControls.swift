import SwiftUI

/// Something in a flyout that can be clicked and lights up under the pointer, at once.
struct WinButton<Label: View>: View {
    var name: String
    var action: () -> Void
    @ViewBuilder var label: (_ isHovered: Bool, _ isPressed: Bool) -> Label

    var body: some View { StartButton(action: action, label: label).accessibilityLabel(name) }
}

/// Windows' slider: a thin track, filled up to a round or a narrow square thumb.
struct WinSlider: View {
    var name: String
    var value: Double
    var isSquare = false
    var change: (Double) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var isHovered = false
    @State private var isDragging = false

    var body: some View {
        let isDark = scheme == .dark, accent = Color(nsColor: isSquare ? Windows10.accent(isDark: isDark) : WinAccent.fill(isDark: isDark))
        let thumb = isSquare ? CGSize(width: 8, height: 24) : CGSize(width: 20, height: 20)
        GeometryReader { space in
            let way = space.size.width - thumb.width, x = way * min(1, max(0, value))
            ZStack(alignment: .leading) {
                track(Color(white: isDark ? 1 : 0).opacity(isDark ? 0.545 : 0.447)).frame(height: isSquare ? 2 : 4)
                track(accent).frame(width: x + thumb.width / 2, height: isSquare ? 2 : 4)
                Group {
                    if isSquare { RoundedRectangle(cornerRadius: 4).fill(isHovered || isDragging ? (isDark ? .white : Color(white: 0.1)) : accent) } else {
                        Circle().fill(isDark ? Color(rgb: 0x454545) : .white).overlay { Circle().strokeBorder(Color.black.opacity(0.1), lineWidth: 1) }
                            .overlay { Circle().fill(accent).padding(isDragging ? 5.5 : isHovered ? 3 : 4) }
                    }
                }
                .frame(width: thumb.width, height: thumb.height).offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .gesture(DragGesture(minimumDistance: 0).onChanged {
                isDragging = true
                change(min(1, max(0, ($0.location.x - thumb.width / 2) / max(way, 1))))
            }.onEnded { _ in isDragging = false })
        }
        .frame(height: 32)
        .accessibilityElement().accessibilityLabel(name).accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { change(min(1, max(0, value + ($0 == .increment ? 0.05 : -0.05)))) }
    }

    private func track(_ color: Color) -> some View { RoundedRectangle(cornerRadius: isSquare ? 0 : 2).fill(color) }
}

/// A small filled triangle, as next to the months.
struct WinTriangle: Shape {
    var isUp: Bool
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines([CGPoint(x: rect.minX, y: isUp ? rect.maxY : rect.minY), CGPoint(x: rect.maxX, y: isUp ? rect.maxY : rect.minY), CGPoint(x: rect.midX, y: isUp ? rect.minY : rect.maxY)])
        path.closeSubpath()
        return path
    }
}
