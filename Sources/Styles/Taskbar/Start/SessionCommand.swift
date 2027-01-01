import AppKit
import CoreServices
import IOKit.pwr_mgt

/// The commands behind Start's power button. Restart and Shut Down only ask macOS
/// to show its own dialog, where the user confirms or lets a minute pass.
enum SessionCommand: String, CaseIterable {
    case lock, sleep, restart, shutDown

    var title: String {
        switch self {
        case .lock: "Lock Screen"
        case .sleep: "Sleep"
        case .restart: "Restart…"
        case .shutDown: "Shut Down…"
        }
    }

    var symbol: String {
        switch self {
        case .lock: "lock"
        case .sleep: "moon"
        case .restart: "arrow.clockwise"
        case .shutDown: "power"
        }
    }

    /// What each command needs done. Tests put their own in place of `system`.
    struct System {
        var lock: () -> Void
        var sleep: () -> Void
        /// Sends one of loginwindow's "show the dialog" events.
        var ask: (AEEventID) -> Void
    }

    /// kAEShowRestartDialog and kAEShowShutdownDialog. The events without "Show"
    /// in their names act at once and are never used.
    static let showRestartDialog = AEEventID(0x72727374), showShutdownDialog = AEEventID(0x7273646e)

    func run(on system: System = .live) {
        switch self {
        case .lock: system.lock()
        case .sleep: system.sleep()
        case .restart: system.ask(Self.showRestartDialog)
        case .shutDown: system.ask(Self.showShutdownDialog)
        }
    }

    static func event(_ id: AEEventID) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: id,
                               targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: "com.apple.loginwindow"),
                               returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    }
}

extension SessionCommand.System {
    #if DEBUG
    /// A build for testing never locks, sleeps or restarts the Mac it runs on.
    static let live = Self(lock: { NSLog("BetterDock test: lock") }, sleep: { NSLog("BetterDock test: sleep") },
                           ask: { NSLog("BetterDock test: ask loginwindow %u", $0) })
    #else
    static let live = Self(lock: lockScreen, sleep: sleepNow, ask: ask)
    #endif

    /// What ⌃⌘Q does. The screen saver, which locks too, stands in for it.
    static func lockScreen() {
        if let library = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY),
           let lock = dlsym(library, "SACLockScreenImmediate") {
            if unsafeBitCast(lock, to: (@convention(c) () -> Int32).self)() == 0 { return }
        }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app"), configuration: .init())
    }

    static func sleepNow() {
        let port = IOPMFindPowerManagement(mach_port_t(MACH_PORT_NULL))
        guard port != 0 else { return NSSound.beep() }
        if IOPMSleepSystem(port) != kIOReturnSuccess { NSSound.beep() }
        IOServiceClose(port)
    }

    /// The first time, macOS asks the user whether BetterDock may do this.
    static func ask(_ id: AEEventID) {
        DispatchQueue.global(qos: .userInitiated).async {
            do { _ = try SessionCommand.event(id).sendEvent(options: [.noReply, .canInteract], timeout: 60) } catch {
                DispatchQueue.main.async {
                    // Turned down earlier: only the user can change that, and only there.
                    guard (error as NSError).code == errAEEventNotPermitted,
                          let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return NSSound.beep() }
                    NSWorkspace.shared.open(page)
                }
            }
        }
    }
}

/// Moves all windows aside, and back the next time: macOS's own Show Desktop.
enum ShowDesktop {
    typealias Send = @convention(c) (CFString, Int32) -> Void
    static let send: Send? = {
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        return dlopen(path, RTLD_LAZY).flatMap { dlsym($0, "CoreDockSendNotification") }.map { unsafeBitCast($0, to: Send.self) }
    }()

    static func toggle() {
        #if DEBUG
        NSLog("BetterDock test: show desktop")
        #else
        if let send { return send("com.apple.showdesktop.awake" as CFString, 0) }
        // Mission Control, asked for the desktop.
        let options = NSWorkspace.OpenConfiguration()
        options.arguments = ["1"]
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Mission Control.app"), configuration: options)
        #endif
    }
}
