import AppKit
import SwiftUI

/// Lets the live card grow out of the bar and shrink back into it, as one shape or
/// as a stack of them, one for everything that goes on.
///
/// The shapes are plain black and their contents are drawn once at full size, so macOS
/// can move them alone, at every picture the screen can show. They spring from wherever
/// they are at that moment: nothing has to be over before the next thing begins.
final class LiveStage {
    /// The small card in the bar, and where it is.
    struct Home {
        /// On screen.
        var pill: CGRect
        /// The bar's inner edge, where the first shape stands.
        var barEdge: CGFloat
        var edge: DockEdge
        var screen: CGRect
        /// Hides or shows the small card. Only one of the two can be seen.
        var hide: (Bool) -> Void
    }

    private final class Panel: FloatingPanel {}
    /// Between the bar and the first shape, and between two shapes.
    static let gap: CGFloat = 10, between: CGFloat = 8
    private static let margin: CGFloat = 34

    /// What can be seen, the one next to the bar first. Empty when it is closed or on its way back.
    private(set) var contents: [LiveContent] = []
    private(set) var frames: [CGRect] = []
    var onScroll: (CGFloat) -> Void = { _ in }

    private var panel: Panel?
    private var root: StageView?
    private var home: Home?
    var isVisible: Bool { panel != nil }

    /// Where the shapes stand when they are big. Pure geometry.
    static func frames(_ contents: [LiveContent], home: Home) -> [CGRect] {
        let pill = home.pill, screen = home.screen.insetBy(dx: 8, dy: 8)
        guard let first = contents.first?.size else { return [] }
        var y = (home.edge == .bottom ? home.barEdge + gap : pill.midY - first.height / 2).rounded()
        var result = contents.map { content -> CGRect in
            let size = content.size
            let x = switch home.edge {
            case .bottom: pill.midX - size.width / 2
            case .left: home.barEdge + gap
            case .right: home.barEdge - gap - size.width
            }
            defer { y += size.height + between }
            return CGRect(x: min(max(x, screen.minX), screen.maxX - size.width).rounded(), y: y.rounded(), width: size.width, height: size.height)
        }
        // Too high for the place beside a bar at the side: all of them move down together.
        let over = max(0, (result.last?.maxY ?? 0) - screen.maxY)
        if home.edge != .bottom { result = result.map { $0.offsetBy(dx: 0, dy: max(-over, screen.minY - result[0].minY).rounded()) } }
        return result
    }

    func show(_ new: [LiveContent], from home: Home) {
        guard !new.isEmpty, new != contents || self.home?.pill != home.pill else { return }
        let frames = Self.frames(new, home: home), isNew = panel == nil
        // The biggest it can get, so that the window never changes while shapes move.
        let stage = Self.frames(new.contains(.hub) ? LiveContent.biggestWithHub : LiveContent.biggest, home: home).reduce(frames.reduce(home.pill) { $0.union($1) }) { $0.union($1) }.insetBy(dx: -Self.margin, dy: -Self.margin)
        if let old = self.home, old.pill != home.pill, !isNew { old.hide(false) }
        // It was on its way back, and the small card may be there again.
        if contents.isEmpty, !isNew { home.hide(true) }
        (self.home, contents, self.frames) = (home, new, frames)
        let panel = panel ?? Panel(level: .popUpMenu), root = root ?? StageView()
        if isNew {
            panel.hasShadow = false
            panel.contentView = root
            root.scrolled = { [weak self] in self?.onScroll($0) }
            (self.panel, self.root) = (panel, root)
        }
        if panel.frame != stage {
            let shift = CGSize(width: panel.frame.minX - stage.minX, height: panel.frame.minY - stage.minY)
            panel.setFrame(stage, display: false)
            if !isNew { root.shift(by: shift) }
        }
        let local = { (rect: CGRect) in rect.offsetBy(dx: -stage.minX, dy: -stage.minY) }
        root.grow(zip(new, frames).map { ($0, local($1)) }, from: local(home.pill))
        #if DEBUG
        if PanelMotion.strength < 1 { panel.ignoresMouseEvents = true; panel.alphaValue = PanelMotion.strength }
        #endif
        if isNew {
            panel.orderFrontRegardless()
            home.hide(true)
        }
    }

    /// - to: where the small card is now, if it has moved.
    func close(to now: Home? = nil, animated: Bool = true) {
        guard !contents.isEmpty, let panel, let root, let home = now ?? home else { return }
        (self.home, contents, frames) = (home, [], [])
        let gone = { [weak self] in
            // It may have been opened again on the way.
            guard let self, self.contents.isEmpty, self.panel === panel else { return }
            home.hide(false)
            panel.orderOut(nil)
            panel.contentView = nil
            (self.panel, self.root, self.home) = (nil, nil, nil)
        }
        guard animated else { return gone() }
        root.shrink(to: home.pill.offsetBy(dx: -panel.frame.minX, dy: -panel.frame.minY), arrived: { home.hide(false) }, then: gone)
    }

    /// Whether a pointer there keeps it open: on a shape, between two of them, on the
    /// small card's place, or on the way from there.
    func holds(_ point: CGPoint) -> Bool {
        guard let home, let first = frames.first else { return false }
        let all = frames.reduce(first) { $0.union($1) }.insetBy(dx: -6, dy: -6)
        if all.contains(point) { return true }
        let pill = home.pill.insetBy(dx: -4, dy: -4)
        // Down to the edge of the screen, where a fast pointer comes to rest.
        let way = switch home.edge {
        case .bottom: CGRect(x: pill.minX, y: pill.minY - 60, width: pill.width, height: first.minY - pill.minY + 60)
        case .left: CGRect(x: pill.minX - 60, y: pill.minY, width: first.minX - pill.minX + 60, height: pill.height)
        case .right: CGRect(x: first.maxX, y: pill.minY, width: pill.maxX - first.maxX + 60, height: pill.height)
        }
        return way.contains(point)
    }

    func isOnShape(_ point: CGPoint) -> Bool { frames.contains { $0.contains(point) } }
}

/// All shapes of the stage.
private final class StageView: NSView {
    var scrolled: (CGFloat) -> Void = { _ in }
    /// By what they show, so that a shape stays the same one while its contents change.
    private var islands: [LiveActivity: Island] = [:]
    private var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Only the shapes take clicks. Around them everything goes to what is behind.
    override func hitTest(_ point: NSPoint) -> NSView? {
        islands.values.contains { $0.shape.frame.contains(convert(point, from: superview)) } ? super.hitTest(point) : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func scrollWheel(with event: NSEvent) {
        if event.momentumPhase.isEmpty { scrolled(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 8) }
    }

    func shift(by offset: CGSize) { islands.values.forEach { $0.shift(by: offset) } }

    /// - contents: the one next to the bar first. It lies on top, the others come out from behind it.
    func grow(_ contents: [(content: LiveContent, frame: CGRect)], from pill: CGRect) {
        let wanted = Set(contents.map(\.content.activity))
        for (activity, island) in islands where !wanted.contains(activity) {
            islands[activity] = nil
            island.vanish(into: contents.first?.frame ?? pill, reducesMotion)
        }
        for (index, item) in contents.enumerated().reversed() {
            let island = islands[item.content.activity] ?? {
                let island = Island(in: self)
                island.place(pill, radius: min(pill.width, pill.height) / 2)
                // The small card has no frame, so the shape comes out of nothing.
                if !reducesMotion { island.appear() }
                islands[item.content.activity] = island
                return island
            }()
            addSubview(island.shape, positioned: .above, relativeTo: nil)
            island.grow(to: item.frame, item.content, delay: reducesMotion ? 0 : Double(index) * 0.045, reducesMotion)
        }
    }

    /// - arrived: it is as good as back. The small card takes over while the shapes fade on top of it.
    func shrink(to pill: CGRect, arrived: @escaping () -> Void, then done: @escaping () -> Void) {
        let all = Array(islands.values)
        guard !all.isEmpty else { arrived(); return done() }
        var left = all.count
        for (index, island) in all.enumerated() {
            island.shrink(to: pill, reducesMotion, arrived: index == 0 ? arrived : {}) { left -= 1; if left == 0 { done() } }
        }
    }
}

/// One black shape with its shadow and what it shows.
private final class Island {
    let shape = NSView()
    private let shadow = CALayer()
    private var big: NSView?
    private var content: LiveContent?
    /// Counts the moves, so that only the last one's end counts.
    private var move = 0
    private var isNew = false

    init(in view: NSView) {
        shape.wantsLayer = true
        view.layer?.insertSublayer(shadow, at: 0)
        view.addSubview(shape)
        for layer in [shadow, shape.layer!] {
            layer.cornerCurve = .continuous
            layer.backgroundColor = CGColor(gray: 0.035, alpha: 1)
        }
        shape.layer?.masksToBounds = true
        shape.layer?.borderColor = CGColor(gray: 1, alpha: 0.13)
        shape.layer?.borderWidth = 1
        shadow.shadowOpacity = 0
        shadow.shadowRadius = 16
        shadow.shadowOffset = CGSize(width: 0, height: -7)
    }

    func place(_ frame: CGRect, radius: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.frame = frame
        shape.layer?.cornerRadius = radius
        shadow.frame = frame
        shadow.cornerRadius = radius
        CATransaction.commit()
    }

    func appear() {
        isNew = true
        fade(shape, from: 0, to: 1, delay: 0, 0.09)
    }

    func shift(by offset: CGSize) { place(shape.frame.offsetBy(dx: offset.width, dy: offset.height), radius: shape.layer?.cornerRadius ?? 0) }

    private func remove() {
        shape.removeFromSuperview()
        shadow.removeFromSuperlayer()
    }

    func grow(to frame: CGRect, _ new: LiveContent, delay: TimeInterval, _ reducesMotion: Bool) {
        for layer in [shape.layer!, shadow] { if !isNew { layer.removeAnimation(forKey: "fade") }; set(1, of: layer) }
        isNew = false
        travel(to: frame, radius: new.radius, isGrowing: true, delay: delay, reducesMotion) {}
        setShadow(0.42)
        guard new != content else { return }
        content = new
        let old = big, host = NSHostingView(rootView: LiveStageView(content: new))
        host.sizingOptions = []
        host.wantsLayer = true
        host.frame = CGRect(origin: .zero, size: frame.size)
        shape.addSubview(host)
        big = host
        fade(host, from: 0, to: 1, delay: reducesMotion ? 0 : delay + 0.07, 0.2)
        if let old { fade(old, from: 1, to: 0, delay: 0, 0.12) { old.removeFromSuperview() } }
    }

    func shrink(to pill: CGRect, _ reducesMotion: Bool, arrived: @escaping () -> Void, then done: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (reducesMotion ? 0 : 0.17)) { [weak self, move = move + 1] in
            guard let self, self.move == move else { return }
            arrived()
            self.fade(self.shape, from: 1, to: 0, delay: 0, 0.13)
        }
        if let big { fade(big, from: big.layer?.presentation()?.opacity ?? 1, to: 0, delay: 0, 0.14) }
        content = nil
        setShadow(0)
        travel(to: pill, radius: min(pill.width, pill.height) / 2, isGrowing: false, delay: 0, reducesMotion, then: done)
    }

    /// What it showed is over. It slips behind the first shape.
    func vanish(into frame: CGRect, _ reducesMotion: Bool) {
        setShadow(0)
        fade(shape, from: 1, to: 0, delay: 0, 0.16)
        travel(to: CGRect(x: shape.frame.minX, y: frame.maxY - shape.frame.height, width: shape.frame.width, height: shape.frame.height), radius: shape.layer?.cornerRadius ?? 0,
               isGrowing: false, delay: 0, reducesMotion) { self.remove() }
    }

    /// The layers have their new values at once. Springs lead there from what can be seen now.
    private func travel(to frame: CGRect, radius: CGFloat, isGrowing: Bool, delay: TimeInterval, _ reducesMotion: Bool, then done: @escaping () -> Void) {
        guard let layer = shape.layer else { return }
        let seen = layer.presentation() ?? layer
        let from = (position: seen.position, size: seen.bounds.size, radius: seen.cornerRadius), hang = layer.anchorPoint
        move += 1
        let this = move
        place(frame, radius: radius)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in if self == nil || self?.move == this { done() } }
        defer { CATransaction.commit() }
        guard !reducesMotion else { return }
        // The contents stay in the middle of the shape, as if a window opened over them.
        let hidden = CGRect(x: (frame.width - from.size.width) / 2, y: (frame.height - from.size.height) / 2, width: from.size.width, height: from.size.height)
        let centre = CGPoint(x: from.position.x + (0.5 - hang.x) * from.size.width, y: from.position.y + (0.5 - hang.y) * from.size.height)
        for (layer, bounds) in [(layer, hidden), (shadow, CGRect(origin: .zero, size: from.size))] {
            // A view's layer hangs at its corner, the shadow's at its middle.
            let start = CGPoint(x: centre.x + (layer.anchorPoint.x - 0.5) * from.size.width, y: centre.y + (layer.anchorPoint.y - 0.5) * from.size.height)
            for (key, old, new) in [("position", NSValue(point: start) as Any, NSValue(point: layer.position) as Any),
                                    ("bounds", NSValue(rect: bounds), NSValue(rect: layer.bounds)), ("cornerRadius", from.radius, radius)] {
                let spring = Self.spring(key, old, new, isGrowing)
                spring.beginTime = delay > 0 ? CACurrentMediaTime() + delay : 0
                layer.add(spring, forKey: key)
            }
        }
    }

    /// Out with a little life, back without a wobble in the bar.
    private static func spring(_ key: String, _ from: Any, _ to: Any, _ isGrowing: Bool) -> CASpringAnimation {
        let spring = CASpringAnimation(keyPath: key)
        spring.fromValue = from
        spring.toValue = to
        spring.stiffness = isGrowing ? 300 : 420
        spring.damping = isGrowing ? 25 : 38
        spring.duration = min(0.7, spring.settlingDuration)
        spring.fillMode = .backwards
        spring.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        return spring
    }

    private func fade(_ view: NSView, from: Float, to: Float, delay: TimeInterval, _ duration: TimeInterval, then done: @escaping () -> Void = {}) {
        guard let layer = view.layer else { return done() }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock(done)
        layer.opacity = to
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.toValue = to
        fade.beginTime = CACurrentMediaTime() + delay
        fade.duration = duration
        fade.fillMode = .backwards
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    private func set(_ opacity: Float, of layer: CALayer) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = opacity
        CATransaction.commit()
    }

    private func setShadow(_ opacity: Float) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(opacity > 0 ? 0.22 : 0.15)
        shadow.shadowOpacity = opacity
        // The plate under the shadow would stay behind when the shape fades.
        if opacity == 0 { shadow.opacity = 0 }
        CATransaction.commit()
    }
}
