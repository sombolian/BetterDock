import AppKit

/// Takes Esc for as long as something of ours is open that it closes.
///
/// Our panels never have the keyboard. The key is caught on its way to the app
/// in front, which must not close something of its own with it. Nothing listens
/// in between, and without Accessibility macOS simply doesn't let us.
final class EscapeKey {
    var pressed: () -> Void = {}
    var isOn = false { didSet { if isOn != oldValue { if isOn { start() } else { stop() } } } }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    deinit { stop() }

    static func takes(_ key: Int64, _ flags: CGEventFlags) -> Bool {
        key == 53 && flags.isDisjoint(with: [.maskCommand, .maskAlternate, .maskControl, .maskShift])
    }

    private func start() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue), callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let key = Unmanaged<EscapeKey>.fromOpaque(context).takeUnretainedValue()
            if type == .tapDisabledByTimeout, let tap = key.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            guard type == .keyDown, EscapeKey.takes(event.getIntegerValueField(.keyboardEventKeycode), event.flags) else {
                return Unmanaged.passUnretained(event)
            }
            DispatchQueue.main.async { [weak key] in key?.pressed() }
            return nil
        }, userInfo: context)
        guard let tap else { return }
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    private func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }
}
