import SwiftUI

enum DockSettings {
    static func pages(_ controller: DockController) -> [SettingsPage] {
        let preferences = controller.preferences
        return [
            SettingsPage("General", symbol: "gearshape") { GeneralPage(preferences: preferences, takeover: controller.takeover, tryAgain: controller.applyAppleDock) },
            SettingsPage("Appearance", symbol: "dock.rectangle") { AppearancePage(controller: controller) },
            SettingsPage("Widgets", symbol: "square.grid.2x2") { WidgetsPage(preferences: preferences) },
            SettingsPage("Folders", symbol: "folder") { FoldersPage(preferences: preferences) },
            SettingsPage("Previews", symbol: "rectangle.on.rectangle") { PreviewsPage(preferences: preferences) },
            SettingsPage("Icons", symbol: "app.gift") { IconsPage(controller: controller, icons: TileIcons.shared.custom) }
        ]
    }
}

struct GeneralPage: View {
    @ObservedObject var preferences: DockPreferences
    @ObservedObject var takeover: DockTakeover
    @ObservedObject private var login = LoginItem.shared
    @StateObject private var instantFill = InstantFill()
    var tryAgain: () -> Void

    init(preferences: DockPreferences, takeover: DockTakeover, tryAgain: @escaping () -> Void) {
        self.preferences = preferences
        self.takeover = takeover
        self.tryAgain = tryAgain
    }

    var body: some View {
        if case .failed(let reason) = takeover.state {
            SettingsGroup { ActionRow("Apple’s Dock can’t be hidden", detail: reason, button: "Try again", action: tryAgain) }
        }
        SettingsGroup {
            if BarStyle.with(preferences.style).taskbar == nil {
                ChoiceRow("Position on screen", $preferences.edge, [(.left, "Left"), (.bottom, "Bottom"), (.right, "Right")])
                SettingsDivider()
            }
            ToggleRow("Hide automatically", $preferences.autoHide)
            DisplayRow(preferences: preferences)
        }
        SettingsGroup("Apps and windows") {
            ToggleRow("Click the app in front to minimize it", $preferences.minimizesOnClick)
            SettingsDivider()
            ToggleRow("Click without waiting", $preferences.clicksWithoutWaiting,
                      detail: "Click again at any time. Animations turn round instead of finishing first.")
            SettingsDivider()
            ToggleRow("Keep windows clear of the Dock", $preferences.keepsWindowsClear,
                      detail: "Windows that fill the screen end where the Dock begins.")
            SettingsDivider()
            ToggleRow("Fill windows instantly", Binding(get: { instantFill.isOn }, set: { instantFill.set($0) }),
                      detail: instantFill.problem ?? "macOS animates Fill behind the Dock. This turns that animation off for all windows, even after BetterDock quits.")
                .onAppear { instantFill.refresh() }
            SettingsDivider()
            ToggleRow("Show open apps that aren’t kept in the Dock", $preferences.showsRunning)
        }
        SettingsGroup {
            ToggleRow("Hide Apple’s Dock while BetterDock runs", $preferences.hidesAppleDock,
                      detail: "It comes back when BetterDock quits.")
            SettingsDivider()
            ToggleRow("Open at login", Binding(get: { login.isOn }, set: { login.set($0) }),
                      detail: login.problem ?? "Apple’s Dock stays hidden after a power cut until BetterDock opens.")
        }
        RestoreRow(preferences: preferences, settings: [\.edge, \.autoHide, \.allDisplays, \.display, \.minimizesOnClick, \.clicksWithoutWaiting, \.keepsWindowsClear,
                                                        \.showsRunning, \.hidesAppleDock])
    }
}

/// There only when there is something to choose.
private struct DisplayRow: View {
    @ObservedObject var preferences: DockPreferences

    var body: some View {
        let displays = BarDisplays.connected, isAway = !preferences.display.isEmpty && !displays.contains { $0.id == preferences.display }
        if displays.count > 1 || preferences.allDisplays || isAway {
            SettingsDivider()
            ChoiceRow("Show on", choice, [("", "Main display")] + displays.map { ($0.id, $0.name) }
                + (isAway ? [(preferences.display, "A display that isn’t connected")] : []) + [("all", "Every display")])
        }
    }

    private var choice: Binding<String> {
        Binding(get: { preferences.allDisplays ? "all" : preferences.display }, set: {
            preferences.allDisplays = $0 == "all"
            if $0 != "all" { preferences.display = $0 }
        })
    }
}

/// One click back to the original, there only when something was changed.
struct RestoreRow: View {
    @ObservedObject var preferences: DockPreferences
    var settings: [PartialKeyPath<DockPreferences>]

    var body: some View {
        if !preferences.isOriginal(settings) {
            SettingsGroup { ActionRow("Back to the original settings", button: "Restore") { preferences.restore(settings) } }
        }
    }
}
