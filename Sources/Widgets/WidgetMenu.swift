import AppKit
import Combine

/// Which widget the settings show.
final class WidgetEditor: ObservableObject {
    static let shared = WidgetEditor()
    @Published var widget: DockWidget?
}

extension DockController {
    /// What a right-click on a widget offers: what it can do, then Edit and Remove
    /// as on a widget of macOS.
    func fill(_ menu: NSMenu, for widget: DockWidget, tile: DockTile) {
        let items = WidgetMenu.items(for: widget)
        items.forEach(menu.addItem)
        if !items.isEmpty { menu.addItem(.separator()) }
        menu.addItem(WidgetMenu.styles(preferences))
        menu.addItem(ActionItem("Edit “\(widget.title)”…") { [weak self] in self?.edit(widget) })
        menu.addItem(ActionItem(AppleMenuText.remove.text) { [weak self] in self?.remove(tile) })
    }

    func edit(_ widget: DockWidget) {
        WidgetEditor.shared.widget = widget
        openSettings("Widgets")
    }
}

enum WidgetMenu {
    /// How all widgets look.
    static func styles(_ preferences: DockPreferences) -> NSMenuItem {
        let item = NSMenuItem(title: "Widget Style", action: nil, keyEquivalent: ""), menu = NSMenu()
        for style in WidgetStyle.allCases { menu.addItem(ActionItem(style.title, isOn: preferences.widgetStyle == style) { preferences.choose(style) }) }
        item.submenu = menu
        return item
    }

    static func items(for widget: DockWidget, options: WidgetOptions = .shared) -> [NSMenuItem] {
        switch widget {
        case .live:
            return items(for: .media, options: options) + [ActionItem("Show What Happens", isOn: options.showsMoments) { options.showsMoments.toggle() }]
        case .clock:
            var items = [ActionItem("Digits", isOn: !options.hasHands) { options.hasHands = false },
                         ActionItem("Dial", isOn: options.hasHands) { options.hasHands = true }]
            if options.hasHands { items.append(ActionItem("Second Hand", isOn: options.hasSecondHand) { options.hasSecondHand.toggle() }) }
            return items
        case .calendar: return [open("Open Calendar", "com.apple.iCal")]
        case .weather:
            return [ActionItem("Celsius", isOn: !options.usesFahrenheit) { options.usesFahrenheit = false },
                    ActionItem("Fahrenheit", isOn: options.usesFahrenheit) { options.usesFahrenheit = true }]
        case .battery: return [ActionItem("Battery Settings…") { _ = NSWorkspace.shared.open(BatteryPanel.settings) }]
        case .media:
            let media = NowPlaying.shared
            guard let player = media.target else { return [] }
            var items: [NSMenuItem] = []
            if media.access == .granted {
                items = [ActionItem(media.playback?.isPlaying == true ? "Pause" : "Play") { media.send(.toggle) },
                         ActionItem("Next") { media.send(.next) }, ActionItem("Previous") { media.send(.previous) }]
            }
            return items + [open("Open \(player.name)", player.bundleID)]
        case .notes:
            guard !NotePad.shared.beginning.isEmpty else { return [] }
            return [ActionItem("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(NotePad.shared.text, forType: .string)
            }]
        case .timer:
            let timer = TimerCenter.shared
            guard timer.countdown.isActive else {
                return TimerPanel.presets.map { minutes in ActionItem("Start \(minutes) min") { timer.start(minutes: minutes) } }
            }
            return [ActionItem(timer.countdown.isRunning ? "Pause" : "Resume") { timer.toggle() }, ActionItem("Reset") { timer.reset() }]
        case .activity:
            return [ActionItem("CPU", isOn: options.activityFace == .cpu) { options.activityFace = .cpu },
                    ActionItem("Memory", isOn: options.activityFace == .memory) { options.activityFace = .memory },
                    .separator(), open("Open Activity Monitor", "com.apple.ActivityMonitor")]
        case .shortcuts: return [open("Open Shortcuts", "com.apple.shortcuts")]
        case .controls: return options.controls.map { control in ActionItem(control.title) { _ = control.perform() } }
        }
    }

    private static func open(_ title: String, _ bundleID: String) -> NSMenuItem {
        ActionItem(title) { NSWorkspace.shared.openApp(bundleID) }
    }
}

extension NSWorkspace {
    func openApp(_ bundleID: String) {
        guard let url = urlForApplication(withBundleIdentifier: bundleID) else { return NSSound.beep() }
        openApplication(at: url, configuration: .init())
    }
}
