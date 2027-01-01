import AppKit

/// Hides Apple's animation where the next window ends and our bar begins.
///
/// A window that leaves behind another one of its app can't be seen on its way,
/// except for the last bit: between that window and the edge of the screen lies
/// only our bar, and the bar is glass. So for that half second a picture of the
/// strip lies there, just as it is without the leaving window.
///
/// It is taken again and again. What moves there, such as a live wallpaper, goes
/// on moving, and when the cover leaves there is no difference to see.
final class StripCover {
    /// Tests bring their own.
    struct Hands {
        /// The strip as it is now. Takes some 10 ms, and is called in the background.
        var picture: () -> CGImage?
        var show: (CGImage) -> Void
        var hide: () -> Void
        /// Nothing is left of the leaving window.
        var isGone: () -> Bool
        var ended: () -> Void = {}
        var background: (@escaping () -> Void) -> Void = { DispatchQueue.global(qos: .userInteractive).async(execute: $0) }
        var main: (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }
        var after: (TimeInterval, @escaping () -> Void) -> Void = { DispatchQueue.main.asyncAfter(deadline: .now() + $0, execute: $1) }
        var now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    }

    private static let pause: TimeInterval = 0.022
    /// Whatever happens, it doesn't stay longer than this.
    static let limit: TimeInterval = 2

    /// nil once it is over.
    private var hands: Hands?
    private var end: TimeInterval?
    private var isFinishing = false
    private var looksGone = 0
    private var isShown = false

    init(_ hands: Hands) { self.hands = hands }

    /// Shows itself as soon as there is a picture. Nobody waits for that.
    func start() {
        guard let hands, end == nil else { return }
        end = hands.now() + Self.limit
        next()
    }

    /// The window is as good as gone. Goes when it really is.
    func finish() {
        isFinishing = true
        // Never started: there is nothing to wait for.
        if end == nil { stop() }
    }

    func stop() {
        guard let hands else { return }
        self.hands = nil
        if end != nil { hands.hide() }
        hands.ended()
    }

    private func next() {
        guard let hands else { return }
        hands.background { [weak self] in
            let image = hands.picture()
            hands.main { self?.arrived(image) }
        }
    }

    private func arrived(_ image: CGImage?) {
        guard let hands, let end else { return }
        // One more round after the window has gone: until then it may still be on the glass.
        if isFinishing { looksGone = hands.isGone() ? looksGone + 1 : 0 }
        // Without a first picture everything stays as it is. A later one can be missed.
        guard image != nil || isShown, looksGone < 2, hands.now() < end else { return stop() }
        if let image { hands.show(image) }
        isShown = true
        hands.after(Self.pause) { [weak self] in self?.next() }
    }
}

/// The panel a cover lies on: above every window, below our bar and the flights.
final class StripPanel {
    static let level = Int(CGWindowLevelForKey(.dockWindow)) - 2
    private let panel = FloatingPanel(level: NSWindow.Level(StripPanel.level))
    private let picture = CALayer()

    /// - strip: in Quartz coordinates.
    init(_ strip: CGRect) {
        panel.ignoresMouseEvents = true
        panel.hasShadow = false
        // It belongs to what is on this desktop right now.
        panel.collectionBehavior = [.managed, .ignoresCycle, .fullScreenNone]
        let view = NSView()
        picture.contentsGravity = .resize
        view.layer = picture
        view.wantsLayer = true
        panel.contentView = view
        panel.setFrame(ScreenSpace.flip(strip), display: false)
    }

    func show(_ image: CGImage) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.contents = image
        CATransaction.commit()
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        panel.orderOut(nil)
        picture.contents = nil
    }
}

/// Takes the strip's picture, with every shadow that falls on it.
enum StripPicture {
    private typealias Capture = @convention(c) (Int32, UnsafePointer<CGWindowID>, Int32, UInt32, CGRect) -> Unmanaged<CFTypeRef>?

    /// Undocumented, and only tried on macOS 27. On others the tip of Apple's
    /// animation shows through the glass, which is better than a guess.
    private static let capture: Capture? = {
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27,
              let symbol = dlsym(dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY), "SLSHWCaptureWindowListInRect") else { return nil }
        return unsafeBitCast(symbol, to: Capture.self)
    }()

    /// - leaving: windows on their way out behind another one.
    static func take(_ strip: CGRect, without leaving: Set<CGWindowID>) -> CGImage? {
        guard let capture, let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let ids = windows(rows.compactMap(WindowServer.Surface.init), in: strip, without: leaving)
        guard !ids.isEmpty else { return nil }
        let fullResolution: UInt32 = 1 << 8
        guard let answer = capture(SystemCalls.connection, ids, Int32(ids.count), fullResolution, strip)?.takeRetainedValue(),
              let image = (answer as? [CGImage])?.first, CGFloat(image.width) >= strip.width, CGFloat(image.height) >= strip.height else { return nil }
        return image
    }

    /// Everything that can be seen in the strip or casts a shadow on it, front to
    /// back, down to the wallpaper. Nothing above the cover, so not our bar either.
    static func windows(_ surfaces: [WindowServer.Surface], in strip: CGRect, without leaving: Set<CGWindowID>) -> [CGWindowID] {
        surfaces.filter {
            $0.layer < StripPanel.level && $0.alpha > 0 && !leaving.contains($0.id) && $0.frame.insetBy(dx: -80, dy: -80).intersects(strip)
        }.map(\.id)
    }
}
