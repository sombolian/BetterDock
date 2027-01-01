import AppKit

/// Which displays have a bar.
enum BarDisplays {
    struct Display: Equatable {
        /// Stays the same when a display is unplugged or moved and when the Mac restarts.
        var id: String
        var name: String
    }

    static var connected: [Display] { NSScreen.screens.map { Display(id: id(of: $0), name: $0.localizedName) } }

    static func shown(all: Bool, chosen: String) -> [NSScreen] {
        let screens = NSScreen.screens
        return indices(of: screens.map(id), all: all, chosen: chosen).map { screens[$0] }
    }

    /// While the chosen display is away, the bar is on the main one, which comes first.
    static func indices(of ids: [String], all: Bool, chosen: String) -> [Int] {
        if all { return Array(ids.indices) }
        return ids.firstIndex(of: chosen).map { [$0] } ?? (ids.isEmpty ? [] : [0])
    }

    private static func id(of screen: NSScreen) -> String {
        guard let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return "" }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
