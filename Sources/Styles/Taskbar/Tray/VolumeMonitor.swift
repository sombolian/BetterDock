import CoreAudio
import AudioToolbox
import Foundation

/// The volume of the output in use. Core Audio reports every change by itself.
final class VolumeMonitor: LiveSource {
    static let shared = VolumeMonitor()

    struct State: Equatable {
        /// 0…1. nil when the output has no volume of its own, such as many displays.
        var level: Float?
        var isMuted = false
        var device = ""
        /// The Mac's own speakers.
        var isBuiltIn = true
    }

    @Published private(set) var state = State()
    private var device = AudioObjectID(kAudioObjectUnknown)
    private lazy var changed: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.refresh() }
    private lazy var deviceChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.follow() }

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static let output = address(kAudioHardwarePropertyDefaultOutputDevice)
    private static let volume = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    private static let mute = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)

    override func start() {
        var output = Self.output
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &output, .main, deviceChanged)
        follow()
    }

    override func stop() {
        var output = Self.output
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &output, .main, deviceChanged)
        listen(to: AudioObjectID(kAudioObjectUnknown))
    }

    private func follow() {
        listen(to: Self.read(AudioObjectID(kAudioObjectSystemObject), Self.output, AudioObjectID(kAudioObjectUnknown)) ?? AudioObjectID(kAudioObjectUnknown))
        refresh()
    }

    private func listen(to new: AudioObjectID) {
        guard new != device else { return }
        for var address in [Self.volume, Self.mute] {
            if device != kAudioObjectUnknown { AudioObjectRemovePropertyListenerBlock(device, &address, .main, changed) }
            if new != kAudioObjectUnknown { AudioObjectAddPropertyListenerBlock(new, &address, .main, changed) }
        }
        device = new
    }

    private func refresh() {
        var next = State(level: Self.read(device, Self.volume, Float(0)), isMuted: Self.read(device, Self.mute, UInt32(0)) == 1)
        var name = Self.address(kAudioObjectPropertyName), text: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        if AudioObjectGetPropertyData(device, &name, 0, nil, &size, &text) == noErr { next.device = text?.takeRetainedValue() as String? ?? "" }
        next.isBuiltIn = Self.read(device, Self.address(kAudioDevicePropertyTransportType), UInt32(0)) == kAudioDeviceTransportTypeBuiltIn
        if next != state { state = next }
    }

    func set(_ level: Float) {
        var address = Self.volume, value = min(1, max(0, level))
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float>.size), &value)
        if state.isMuted, value > 0 { setMuted(false) }
    }

    func setMuted(_ on: Bool) {
        var address = Self.mute, value: UInt32 = on ? 1 : 0
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private static func read<Value>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: Value) -> Value? {
        var address = address, value = initial, size = UInt32(MemoryLayout<Value>.size)
        guard object != kAudioObjectUnknown, AudioObjectHasProperty(object, &address),
              AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }
}
