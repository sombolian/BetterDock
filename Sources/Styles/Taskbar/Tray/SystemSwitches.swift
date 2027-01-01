import AppKit
import CoreWLAN

/// The switches and sliders of quick settings that macOS lets an app move.
enum SystemSwitches {
    private static func call<T>(_ library: String, _ name: String, as type: T.Type) -> T? {
        dlopen("/System/Library/PrivateFrameworks/\(library).framework/\(library)", RTLD_LAZY).flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: type) }
    }

    // MARK: Brightness of the built-in display

    private typealias ReadLevel = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias WriteLevel = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let readLevel = call("DisplayServices", "DisplayServicesGetBrightness", as: ReadLevel.self)
    private static let writeLevel = call("DisplayServices", "DisplayServicesSetBrightness", as: WriteLevel.self)

    private static var display: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8), count: UInt32 = 0
        guard CGGetOnlineDisplayList(8, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    /// nil when there is no display macOS can dim.
    static var brightness: Float? {
        guard let readLevel, writeLevel != nil, let display else { return nil }
        var value: Float = 0
        return readLevel(display, &value) == 0 ? min(1, max(0, value)) : nil
    }

    static func setBrightness(_ value: Float) {
        guard !TestPlacement.isTest, let writeLevel, let display else { return }
        _ = writeLevel(display, min(1, max(0, value)))
    }

    // MARK: Wi-Fi

    /// nil on a Mac without it.
    static var isWiFiOn: Bool? { CWWiFiClient.shared().interface()?.powerOn() }

    /// False when macOS doesn't allow it.
    static func setWiFi(_ on: Bool) -> Bool {
        #if DEBUG
        NSLog("BetterDock test: Wi-Fi %d", on)
        return true
        #else
        guard let interface = CWWiFiClient.shared().interface() else { return false }
        return (try? interface.setPower(on)) != nil
        #endif
    }

    // MARK: Light and dark

    /// What the switch in System Settings does.
    static func setDark(_ on: Bool) -> Bool {
        guard let set = call("SkyLight", "SLSSetAppearanceThemeLegacy", as: (@convention(c) (Bool) -> Void).self) else { return false }
        #if DEBUG
        _ = set
        NSLog("BetterDock test: dark %d", on)
        #else
        set(on)
        #endif
        return true
    }

    static func open(_ page: String) {
        guard !TestPlacement.isTest else { return }
        URL(string: "x-apple.systempreferences:" + page).map { _ = NSWorkspace.shared.open($0) }
    }
}
