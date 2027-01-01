import SwiftUI
import UniformTypeIdentifiers

struct PreviewsPage: View {
    @ObservedObject var preferences: DockPreferences

    var body: some View {
        SettingsGroup {
            ToggleRow("Show window previews", $preferences.showsPreviews, detail: "Point at an app to see its windows.")
            if preferences.showsPreviews {
                SettingsDivider()
                SliderRow("Hover delay", $preferences.previewDelay, in: 0...1000, step: 50) { "\(Int($0)) ms" }
                SettingsDivider()
                ChoiceRow("Preview size", $preferences.previewSize, DockPreferences.PreviewSize.allCases.map { ($0, $0.rawValue.capitalized) })
                SettingsDivider()
                ToggleRow("Show the window at full size", $preferences.previewsFullWindow,
                          detail: "Rest on a preview to see the window where it is.")
                SettingsDivider()
                ToggleRow("Include minimized windows", $preferences.previewsMinimized)
            }
        }
        if preferences.showsPreviews {
            SettingsGroup("Ignored apps") {
                ForEach(preferences.ignoredApps, id: \.self) { id in
                    IgnoredApp(id: id) { preferences.ignoredApps.removeAll { $0 == id } }
                    SettingsDivider()
                }
                ActionRow("No previews for these apps", button: "Add app…", action: addApp)
            }
        }
        RestoreRow(preferences: preferences, settings: [\.showsPreviews, \.previewDelay, \.previewSize, \.previewsFullWindow, \.previewsMinimized])
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.prompt = "Ignore"
        guard panel.runModal() == .OK else { return }
        for id in panel.urls.compactMap({ Bundle(url: $0)?.bundleIdentifier?.lowercased() }) where !preferences.ignoredApps.contains(id) {
            preferences.ignoredApps.append(id)
        }
    }
}

private struct IgnoredApp: View {
    var id: String
    var remove: () -> Void

    private var url: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }
    private var name: String { url.map { FileManager.default.displayName(atPath: $0.path) } ?? id }

    var body: some View {
        HStack(spacing: 10) {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
            }
            Text(name).font(.system(size: 13, weight: .medium)).lineLimit(1)
            Spacer(minLength: 12)
            Button("Remove", action: remove).systemGlassButton().accessibilityLabel("Remove \(name)")
        }
        .padding(.horizontal, 16).padding(.vertical, 7)
        .frame(minHeight: Glass.rowHeight - 4)
    }
}
