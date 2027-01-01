import AppKit

/// BetterDock has an icon in its own bar while its settings are open. What a click
/// does to other apps from a background thread would crash it when done to itself.
@main enum OwnAppTests {
    final class Delegate: NSObject, NSApplicationDelegate {
        var reopened: [Bool] = []
        func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
            reopened.append(Thread.isMainThread)
            return false
        }
    }

    /// As AppKit describes a window that is in the Dock. Never shown.
    final class Away: NSWindow {
        override var isMiniaturized: Bool { true }
        override var isVisible: Bool { false }
        override var canBecomeMain: Bool { false }
        override var windowNumber: Int { 4711 }
    }

    static func wait(_ time: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(time)) }

    static func main() {
        let app = NSApplication.shared, delegate = Delegate()
        app.setActivationPolicy(.prohibited)
        app.delegate = delegate
        app.finishLaunching()

        var worked: [Bool] = []
        WindowEngine.shared.activate(pid: getpid()) { worked.append($0 && Thread.isMainThread) }
        wait(0.6)
        precondition(delegate.reopened == [true], "asked once, on the main thread: \(delegate.reopened)")
        precondition(worked == [true])

        precondition(!WindowActions.reopen(.current), "the event never goes to ourselves")
        wait(0.2)
        precondition(delegate.reopened.count == 1)

        let away = Away(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled, .miniaturizable], backing: .buffered, defer: true)
        precondition(OwnWindows.all.contains(away), "a window of ours that is in the Dock is still listed")
        precondition(OwnWindows.info(away).isMinimized)

        precondition(!NewWindow.press(in: getpid()), "no menu of our own is pressed from outside")
        print("OwnAppTests: pass")
        withExtendedLifetime((delegate, away)) {}
    }
}
