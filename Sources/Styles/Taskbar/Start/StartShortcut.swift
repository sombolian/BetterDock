import AppKit
import Carbon.HIToolbox

/// ⌃Esc, which opens Start in Windows too. Off until the user turns it on.
/// macOS calls when it is pressed. Nothing listens to the keyboard.
final class StartShortcut {
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var pressed: () -> Void = {}
    private static let signature = OSType(0x42445354) // BDST

    var isOn: Bool { key != nil }

    func set(_ on: Bool, then act: @escaping () -> Void) {
        pressed = act
        guard on != isOn else { return }
        guard on else { return stop() }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard id.signature == StartShortcut.signature else { return OSStatus(eventNotHandledErr) }
            Unmanaged<StartShortcut>.fromOpaque(context).takeUnretainedValue().pressed()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if RegisterEventHotKey(UInt32(kVK_Escape), UInt32(controlKey), EventHotKeyID(signature: Self.signature, id: 1),
                               GetApplicationEventTarget(), 0, &key) != noErr { stop() }
    }

    private func stop() {
        key.map { _ = UnregisterEventHotKey($0) }
        handler.map { _ = RemoveEventHandler($0) }
        key = nil
        handler = nil
    }

    deinit { stop() }
}
