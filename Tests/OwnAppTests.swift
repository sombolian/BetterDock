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

    /// An app that works without windows, with one that is open.
    final class Worker: BetterApp {
        var hasWindow = true, closed = 0, stayed = 0
        var outlives = true
        override var info: AppInfo { AppInfo(name: "Worker", tagline: "", howTo: "", needs: []) }
        override var staysInDock: Bool { hasWindow }
        override var outlivesItsWindows: Bool { outlives }
        override func closeOtherWindows() { closed += 1; hasWindow = false }
        override func stayedBehind() { stayed += 1 }
    }

    /// Something quits every app that is in the Dock, and the one with its settings open is among them.
    static func quitting() {
        let need = PermissionNeed(permission: .accessibility, reason: "")
        PermissionCenter.shared.simulate([need], [.accessibility: .granted])
        func quit(_ app: Worker) -> NSApplication.TerminateReply { app.applicationShouldTerminate(.shared) }
        let app = Worker()
        precondition(quit(app) == .terminateNow && app.closed == 0, "not before it is launched")
        app.pretendLaunched()
        precondition(quit(app) == .terminateCancel && app.closed == 1 && app.stayed == 1, "only the window goes")
        precondition(quit(app) == .terminateNow && app.closed == 1, "without a window a quit is a quit")
        let plain = Worker()
        plain.pretendLaunched()
        plain.outlives = false
        precondition(quit(plain) == .terminateNow && plain.closed == 0)
        // Still being set up: there is nothing to go on with.
        PermissionCenter.shared.simulate([need], [.accessibility: .missing])
        let new = Worker()
        new.pretendLaunched()
        precondition(quit(new) == .terminateNow && new.closed == 0)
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
        quitting()
        print("OwnAppTests: pass")
        withExtendedLifetime((delegate, away)) {}
    }
}
