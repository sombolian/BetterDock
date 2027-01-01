import Foundation
import IOKit.ps

/// The Mac's battery as macOS reports it.
struct PowerState: Equatable {
    /// nil on a Mac without a battery.
    var percent: Int?
    var isCharging = false
    var isPluggedIn = true
    /// Until empty or full. nil while macOS is still working it out.
    var minutes: Int?
    var isLowPower = false

    static let hasBattery = read().percent != nil
    static let noBattery = "This Mac has no battery"

    /// The one sentence under the number.
    var summary: String {
        guard let percent else { return Self.noBattery }
        // At the very end macOS still counts minutes for something that says 100 %.
        if isPluggedIn, percent >= 100 { return "Fully charged" }
        if isCharging { return minutes.map { "\(Self.span($0)) until full" } ?? "Charging" }
        if isPluggedIn { return "Not charging" }
        return minutes.map { "\(Self.span($0)) left" } ?? "Working out the time left"
    }

    /// The same in two or three words, for the card.
    var brief: String {
        guard let percent else { return Self.noBattery }
        if isPluggedIn, percent >= 100 { return "Charged" }
        if isCharging { return minutes.map { "\(Self.span($0)) to full" } ?? "Charging" }
        if isPluggedIn { return "Plugged in" }
        return minutes.map { "\(Self.span($0)) left" } ?? "On battery"
    }

    static func span(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    static func read() -> PowerState {
        var state = PowerState(isLowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return state }
        for source in sources {
            guard let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let level = data[kIOPSCurrentCapacityKey] as? Int, let maximum = data[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            state.percent = min(100, max(0, Int((Double(level) * 100 / Double(maximum)).rounded())))
            state.isCharging = data[kIOPSIsChargingKey] as? Bool ?? false
            state.isPluggedIn = data[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let left = data[state.isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1
            state.minutes = left > 0 && (state.isCharging || !state.isPluggedIn) ? left : nil
        }
        return state
    }
}

/// Follows the battery through macOS's own notification. Never asks by itself.
final class BatteryMonitor: LiveSource {
    static let shared = BatteryMonitor()
    @Published private(set) var state = PowerState.read()
    private var source: CFRunLoopSource?
    private var token: NSObjectProtocol?

    override func start() {
        refresh()
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            context.map { Unmanaged<BatteryMonitor>.fromOpaque($0).takeUnretainedValue().refresh() }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        token = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) {
            [weak self] _ in self?.refresh()
        }
    }

    override func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        token.map(NotificationCenter.default.removeObserver)
        token = nil
    }

    #if DEBUG
    func pretend(_ state: PowerState) { self.state = state }
    #endif

    private func refresh() {
        let new = PowerState.read()
        if new != state { state = new }
    }
}
