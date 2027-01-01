import AppKit

/// Calendar with today's date on it, as Apple's Dock shows it. The icon in the
/// app itself has no date. This is the system's own drawing, asked for the way
/// Calendar's Dock plug-in does. The calls are private: without them the plain icon stays.
final class CalendarIcon {
    static let key = "com.apple.ical"

    private var pictures: [String: NSImage] = [:]
    private var asked: Set<String> = []
    private let queue = DispatchQueue(label: "betterdock.calendar", qos: .userInitiated)

    /// nil until it is drawn, which takes a tenth of a second the first time.
    func image(in appearance: NSAppearance, then ready: @escaping () -> Void) -> NSImage? {
        let look = appearance.name.rawValue
        if let picture = pictures[look] { return picture }
        guard asked.insert(look).inserted else { return nil }
        queue.async { [weak self] in
            let picture = Self.draw(Date(), in: appearance)
            DispatchQueue.main.async {
                guard let self else { return }
                // It didn't work. The next time the bar is drawn it is tried again.
                guard let picture else { self.asked.remove(look); return }
                self.pictures[look] = picture
                ready()
            }
        }
        return nil
    }

    func forget() {
        pictures = [:]
        asked = []
    }

    static func draw(_ date: Date, in appearance: NSAppearance) -> NSImage? {
        guard dlopen("/System/Library/PrivateFrameworks/CalendarUIKit.framework/CalendarUIKit", RTLD_LAZY) != nil,
              let iconClass = NSClassFromString("ISIcon"), let blank = make(iconClass),
              let start = method("initWithDate:calendar:format:", of: iconClass, as: (@convention(c) (AnyObject, Selector, NSDate, NSCalendar, Int) -> Unmanaged<AnyObject>?).self),
              // The shorter call may answer with a placeholder while macOS is busy.
              let wrap = method("initWithISIcon:allowingPlaceholder:allowTranslucency:", of: NSImage.self,
                                as: (@convention(c) (AnyObject, Selector, AnyObject, Bool, Bool) -> Unmanaged<NSImage>?).self),
              let empty = make(NSImage.self) else { return nil }
        let weekdayAndDay = 0
        guard let icon = start.call(blank, start.name, date as NSDate, Calendar.current as NSCalendar, weekdayAndDay)?.takeRetainedValue(),
              let image = wrap.call(empty, wrap.name, icon, false, true)?.takeRetainedValue() else { return nil }
        // Drawn here, not on the main thread the first time it is shown.
        return TileIcons.render(image, side: 128, scale: 2, appearance: appearance).map { NSImage(cgImage: $0, size: NSSize(width: 128, height: 128)) }
    }

    private static func make(_ type: AnyClass) -> AnyObject? { (type as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() }

    private static func method<Call>(_ name: String, of type: AnyClass, as: Call.Type) -> (name: Selector, call: Call)? {
        let selector = NSSelectorFromString(name)
        return class_getInstanceMethod(type, selector).map { (selector, unsafeBitCast(method_getImplementation($0), to: Call.self)) }
    }
}
