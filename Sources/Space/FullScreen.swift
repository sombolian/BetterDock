import AppKit

/// Which displays are filled by something, so that the bar stays out of its way.
///
/// `NSWindow.CollectionBehavior` should keep the bar off full-screen Spaces, but
/// macOS shows an accessory app's panel there all the same.
final class FullScreenWatch {
    var onChange: (() -> Void)?
    private(set) var displays: Set<CGDirectDisplayID> = []

    private var tokens: [NSObjectProtocol] = []
    private var displaysToken: NSObjectProtocol?
    private var options: NSKeyValueObservation?
    private var recheck: DispatchWorkItem?

    func start() {
        guard tokens.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.check() })
        }
        displaysToken = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) {
            [weak self] _ in self?.check()
        }
        // Changes as soon as an app begins to go full screen, before the Space does.
        options = NSApp.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            DispatchQueue.main.async { self?.check() }
        }
        check()
    }

    func stop() {
        tokens.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        tokens = []
        displaysToken.map(NotificationCenter.default.removeObserver)
        displaysToken = nil
        options = nil
        recheck?.cancel()
        displays = []
    }

    /// A game without a Space of its own is only a window as large as the screen.
    func windowsChanged() { if !tokens.isEmpty { update() } }

    private func check() {
        update()
        // A Space reports its new state only once its animation is over.
        recheck?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.update() }
        recheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    private func update() {
        let screens = NSScreen.screens.compactMap { screen -> Screen? in
            guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { return nil }
            return Screen(id: id, frame: ScreenSpace.flip(screen.frame), hasMenuBar: screen.visibleFrame.maxY < screen.frame.maxY - 1)
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let next = Self.filled(screens: screens, fullSpaces: ManagedSpaces.fullScreenDisplays(),
                               options: NSApp.currentSystemPresentationOptions,
                               frontWindows: WindowEngine.shared.windows.filter { $0.pid == front && $0.isOnCurrentSpace && !$0.isMinimized && !$0.isHidden })
        guard next != displays else { return }
        displays = next
        onChange?()
    }

    struct Screen: Equatable {
        var id: CGDirectDisplayID
        var frame: CGRect
        /// Not when it hides by itself, and not on every display.
        var hasMenuBar = true
    }

    /// Pure, so that every case can be tested. All frames in Quartz coordinates.
    static func filled(screens: [Screen], fullSpaces: Set<CGDirectDisplayID>, options: NSApplication.PresentationOptions,
                       frontWindows: [WindowInfo]) -> Set<CGDirectDisplayID> {
        var result = fullSpaces.intersection(screens.map(\.id))
        // The window that fills a screen, menu bar included. A zoomed window doesn't,
        // unless there is no menu bar. There only a window of fixed size counts.
        for screen in screens where frontWindows.contains(where: {
            $0.frame.insetBy(dx: -1, dy: -1).contains(screen.frame) && (screen.hasMenuBar || !$0.isResizable)
        }) {
            result.insert(screen.id)
        }
        // The app in front asks for the Dock to be gone, as games and films do.
        // It means the screen its window is on, or the only one there is.
        if !options.isDisjoint(with: [.fullScreen, .hideDock, .autoHideDock]) {
            let place = frontWindows.first.flatMap { window in screens.max { area($0.frame, window.frame) < area($1.frame, window.frame) } }
            if let screen = place ?? (screens.count == 1 ? screens.first : nil) { result.insert(screen.id) }
        }
        return result
    }

    private static func area(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let common = a.intersection(b)
        return common.isNull ? 0 : common.width * common.height
    }
}

/// The window server's own list of Spaces. Private, so every step may fail; the
/// other two signs still work then.
private enum ManagedSpaces {
    private typealias Connection = @convention(c) () -> UInt32
    private typealias Copy = @convention(c) (UInt32) -> Unmanaged<CFArray>?
    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static let connection = dlsym(library, "CGSMainConnectionID").map { unsafeBitCast($0, to: Connection.self) }
    private static let copy = dlsym(library, "CGSCopyManagedDisplaySpaces").map { unsafeBitCast($0, to: Copy.self) }
    private static let fullScreenType = 4

    static func fullScreenDisplays() -> Set<CGDirectDisplayID> {
        guard let connection, let copy, let list = copy(connection())?.takeRetainedValue() as? [[String: Any]] else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)
        let active = ids.prefix(Int(count))
        var result = Set<CGDirectDisplayID>()
        for display in list {
            guard let space = display["Current Space"] as? [String: Any], space["type"] as? Int == fullScreenType,
                  let name = display["Display Identifier"] as? String else { continue }
            // "Main" stands for all displays when they share their Spaces.
            for id in active where name == "Main" || uuid(id) == name { result.insert(id) }
        }
        return result
    }

    private static func uuid(_ id: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
