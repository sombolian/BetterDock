import SwiftUI

/// Every window animation, each shown by a little window while the pointer or
/// the keyboard is on its card.
struct FlightGallery: View {
    @ObservedObject var preferences: DockPreferences
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var hovered: Int?
    @FocusState private var focused: Int?

    private let choices: [FlightShape.Effect?] = [nil] + FlightShape.Effect.allCases

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
            ForEach(choices.indices, id: \.self) { index in card(index) }
        }
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
        if reducesMotion {
            Text("Reduce Motion is on, so windows only fade.").font(.system(size: 11)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 8)
        }
    }

    private func card(_ index: Int) -> some View {
        let choice = choices[index], title = choice?.title ?? "Like macOS", isSelected = preferences.flight == choice
        let summary = choice?.summary ?? "As set in System Settings"
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous), isLit = (hovered ?? focused) == index
        return Button { preferences.flight = choice } label: {
            VStack(spacing: 4) {
                FlightSample(effect: choice ?? FlightTaste.system, edge: preferences.edge, speed: preferences.flightSpeed, plays: isLit && !reducesMotion)
                    .aspectRatio(1.4, contentMode: .fit).clipShape(shape)
                    .overlay { shape.strokeBorder(Color.primary.opacity(isLit ? 0.4 : 0.12)) }
                    .padding(3)
                    .overlay { if isSelected { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2) } }
                Text(title).font(.system(size: 11, weight: isSelected ? .semibold : .medium)).lineLimit(1)
                    .foregroundStyle(isSelected || isLit ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focused, equals: index)
        .onHover { hovered = $0 ? index : hovered == index ? nil : hovered }
        .help(summary)
        .accessibilityLabel(title).accessibilityHint(summary).accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A little window and its Dock, drawn by the same code as the real flight.
struct FlightSample: NSViewRepresentable {
    var effect: FlightShape.Effect
    var edge: DockEdge
    var speed: Double
    var plays: Bool

    func makeNSView(context: Context) -> FlightSampleView { FlightSampleView() }
    func updateNSView(_ view: FlightSampleView, context: Context) { view.show(effect, edge, speed: speed, plays: plays) }
    static func dismantleNSView(_ view: FlightSampleView, coordinator: ()) { view.stop() }
}

final class FlightSampleView: NSView {
    /// The size everything is laid out in. The card shows it smaller.
    private static let desk = CGSize(width: 560, height: 400)
    private static let icon: CGFloat = 62

    private let canvas = CALayer()
    private var drawing: FlightDrawing?
    private var shown: (effect: FlightShape.Effect, edge: DockEdge, isDark: Bool)?
    private var duration = 0.3
    private var link: CADisplayLink?
    private var started: CFTimeInterval?
    private(set) var progress: CGFloat = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspectFill
        layer?.addSublayer(canvas)
        canvas.anchorPoint = .zero
    }

    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    var isPlaying: Bool { link != nil }

    func show(_ effect: FlightShape.Effect, _ edge: DockEdge, speed: Double, plays: Bool) {
        duration = FlightTaste(speed: speed).duration(of: effect)
        show(effect, edge)
        if plays != isPlaying { plays ? play() : stop() }
    }

    private func show(_ effect: FlightShape.Effect, _ edge: DockEdge) {
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        if shown?.effect != effect || shown?.edge != edge || shown?.isDark != isDark {
            shown = (effect, edge, isDark)
            build(effect, edge, isDark)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if let shown { show(shown.effect, shown.edge) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let scale = max(bounds.width / Self.desk.width, bounds.height / Self.desk.height)
        canvas.transform = CATransform3DMakeScale(scale, scale, 1)
        CATransaction.commit()
    }

    // MARK: The desk

    private func build(_ effect: FlightShape.Effect, _ edge: DockEdge, _ isDark: Bool) {
        let desk = Self.desk, icon = Self.icon, count = 5, pitch = icon + 12
        let length = CGFloat(count) * pitch + 12, thickness = icon + 20
        let bar = switch edge {
        case .bottom: CGRect(x: (desk.width - length) / 2, y: 8, width: length, height: thickness)
        case .left: CGRect(x: 8, y: (desk.height - length) / 2, width: thickness, height: length)
        case .right: CGRect(x: desk.width - thickness - 8, y: (desk.height - length) / 2, width: thickness, height: length)
        }
        func place(_ index: Int) -> CGRect {
            let along = 6 + (CGFloat(index) + 0.5) * pitch - icon / 2, across = (thickness - icon) / 2
            return edge.isHorizontal ? CGRect(x: bar.minX + along, y: bar.minY + across, width: icon, height: icon)
                : CGRect(x: bar.minX + across, y: bar.maxY - along - icon, width: icon, height: icon)
        }
        let size = CGSize(width: 330, height: 222), target = place(edge.isHorizontal ? 3 : 2)
        let window = switch edge {
        case .bottom: CGRect(origin: CGPoint(x: 70, y: 142), size: size)
        case .left: CGRect(origin: CGPoint(x: 170, y: 110), size: size)
        case .right: CGRect(origin: CGPoint(x: 60, y: 110), size: size)
        }
        guard let picture = FlightSampleArt.window(size, scale: 1, isDark: isDark), let face = FlightSampleArt.icon(128) else { return }
        let shape = FlightShape(window: window, tile: target.insetBy(dx: icon * 0.12, dy: icon * 0.12), edge: edge, effect: effect,
                                icon: effect == .morph ? FlightIcon(frame: target, picture: face) : nil)
        let drawing = FlightDrawing(shape: shape, picture: picture), surface = CALayer()
        self.drawing = drawing
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = isDark ? LookView.evening : LookView.morning
        surface.frame = bar
        surface.cornerRadius = thickness * 0.34
        surface.cornerCurve = .continuous
        surface.backgroundColor = CGColor(gray: isDark ? 0.25 : 1, alpha: 0.55)
        let tiles = (0..<count).map { index in
            let tile = CALayer(), place = place(index)
            tile.minificationFilter = .trilinear
            if place == target {
                tile.contents = face
                tile.frame = place
            } else {
                tile.frame = place.insetBy(dx: icon * 0.1, dy: icon * 0.1)
                tile.cornerRadius = tile.frame.width * 0.225
                tile.cornerCurve = .continuous
                tile.backgroundColor = CGColor(gray: isDark ? 1 : 0, alpha: 0.16)
            }
            return tile
        }
        let bars = [surface] + tiles
        canvas.sublayers = shape.landsOnTop ? bars + [drawing.layer] : [drawing.layer] + bars
        CATransaction.commit()
        if !isPlaying { rest() }
    }

    /// Where every effect looks most like itself.
    private func rest() { move(to: shown?.effect == .morph ? 0.37 : 0.45) }

    private func move(to progress: CGFloat) {
        self.progress = progress
        drawing?.show(progress)
    }

    // MARK: Playing

    private func play() {
        guard window != nil else { return }
        started = nil
        move(to: 0)
        let link = displayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        guard let link else { return }
        link.invalidate()
        self.link = nil
        rest()
    }

    @objc private func step(_ link: CADisplayLink) {
        let start = started ?? link.targetTimestamp
        started = start
        let next = Self.progress(after: link.targetTimestamp - start, duration: duration)
        if next != progress { move(to: next) }
    }

    /// There, a moment behind the icon, back, and a moment to look at the window.
    static func progress(after time: TimeInterval, duration: TimeInterval) -> CGFloat {
        let lead = 0.12, away = 0.35, back = 0.55, round = 2 * duration + away + back
        let t = (time - lead).truncatingRemainder(dividingBy: round)
        if t < 0 { return 0 }
        if t < duration { return CGFloat(t / duration) }
        if t < duration + away { return 1 }
        return max(0, CGFloat(1 - (t - duration - away) / duration))
    }
}
