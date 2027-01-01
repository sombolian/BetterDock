import AppKit

/// Tells macOS where "the Dock" is, so apps leave room for our bar by themselves.
///
/// Every app takes its usable screen area from a rectangle Apple's Dock hands
/// to the window server. While that Dock hides, the rectangle is empty and we
/// put ours there. Apps started from then on treat our bar like Apple's when
/// they zoom a window. `WindowFitter` covers the rest, and it has to:
/// - An app asks for the rectangle once. After that only a broadcast (1201)
///   changes its mind, and the window server drops that from anyone without
///   Apple's `com.apple.private.skylight.universal-owner`. The call says 0 all
///   the same.
/// - Fill and the tiles are worked out by WindowManager, for every app. It hears
///   about the Dock from Apple's Dock alone, behind an entitlement as well.
/// Apple's Dock writes its own rectangle again as soon as it is restored.
final class DockStrip {
    private typealias Get = @convention(c) (Int32, UnsafeMutablePointer<CGRect>, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
    private typealias Set = @convention(c) (Int32, CGRect, Int32, Int32) -> Int32
    private typealias Event = @convention(c) (UInt32, UnsafeMutableRawPointer?, UInt32, UnsafeMutableRawPointer?, Int32) -> Void
    private typealias Listen = @convention(c) (Int32, Event, UInt32, UnsafeMutableRawPointer?) -> Int32
    private static let rectangleChanged: UInt32 = 1201

    private let connection: Int32
    private let get: Get
    private let set: Set
    private var wanted: (rect: CGRect, orientation: Int32)?
    /// Apple's Dock has changed its strip: it may be on screen again.
    var onAppleChange: () -> Void = {}

    /// nil when this version of macOS has no such calls.
    init?() {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let main = dlsym(library, "SLSMainConnectionID"),
              let get = dlsym(library, "SLSGetDockRectWithOrientation"),
              let set = dlsym(library, "SLSSetDockRectWithOrientation") else { return nil }
        connection = unsafeBitCast(main, to: (@convention(c) () -> Int32).self)()
        self.get = unsafeBitCast(get, to: Get.self)
        self.set = unsafeBitCast(set, to: Set.self)
        if let listen = dlsym(library, "SLSRegisterConnectionNotifyProc") {
            _ = unsafeBitCast(listen, to: Listen.self)(connection, { _, _, _, context, _ in
                guard let context else { return }
                let strip = Unmanaged<DockStrip>.fromOpaque(context).takeUnretainedValue()
                // Apple's Dock announces the change just before it makes it.
                for delay in [0.02, 0.3] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { strip.assert() } }
                DispatchQueue.main.async { strip.onAppleChange() }
            }, Self.rectangleChanged, Unmanaged.passUnretained(self).toOpaque())
        }
    }

    /// - bar: in Quartz coordinates. nil stops claiming space.
    func claim(_ bar: CGRect?, edge: DockEdge, screen: CGRect) {
        guard let bar else {
            // Give the strip back, the way Apple's hidden Dock leaves it.
            if let old = wanted { wanted = nil; _ = set(connection, CGRect(x: old.rect.minX, y: screen.maxY, width: old.rect.width, height: 0), 5, 2) }
            return
        }
        let rect: CGRect, orientation: Int32
        switch edge {
        case .bottom: (rect, orientation) = (CGRect(x: bar.minX, y: bar.minY - 1, width: bar.width, height: screen.maxY - bar.minY + 1), 2)
        case .left: (rect, orientation) = (CGRect(x: screen.minX, y: bar.minY, width: bar.maxX - screen.minX + 1, height: bar.height), 3)
        case .right: (rect, orientation) = (CGRect(x: bar.minX - 1, y: bar.minY, width: screen.maxX - bar.minX + 1, height: bar.height), 4)
        }
        wanted = (rect.integral, orientation)
        assert()
    }

    private func assert() {
        guard let wanted else { return }
        var rect = CGRect.zero, reason: Int32 = 0, orientation: Int32 = 0
        guard get(connection, &rect, &reason, &orientation) == 0, rect != wanted.rect || orientation != wanted.orientation else { return }
        _ = set(connection, wanted.rect, reason, wanted.orientation)
    }
}
