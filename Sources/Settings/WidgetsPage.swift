import SwiftUI

/// The widgets in the Dock, in their order, and all there are to choose from.
struct WidgetsPage: View {
    @ObservedObject var preferences: DockPreferences
    @ObservedObject private var editor = WidgetEditor.shared

    private var selected: DockWidget? {
        editor.widget.flatMap { preferences.widgets.contains($0) ? $0 : nil } ?? preferences.widgets.first
    }

    var body: some View {
        Group {
            if let selected {
                SettingsGroup("In the Dock", footer: preferences.widgets.count > 1 ? "Drag to change the order." : nil) {
                    WidgetStrip(widgets: $preferences.widgets, selected: selected) { editor.widget = $0 }
                }
                WidgetOptionsGroup(widget: selected) { toggle(selected) }.id(selected)
                Text("All widgets").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 16).padding(.bottom, -11)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                ForEach(DockWidget.allCases) { widget in
                    WidgetCard(widget: widget, isOn: preferences.widgets.contains(widget)) { toggle(widget) }
                }
            }
        }
        .environment(\.isInGallery, true)
    }

    private func toggle(_ widget: DockWidget) {
        if preferences.widgets.contains(widget) { preferences.widgets.removeAll { $0 == widget } } else {
            preferences.widgets.append(widget)
            // Its options are where the eye goes next, such as the city of the weather.
            editor.widget = widget
        }
    }
}

private struct WidgetCard: View {
    var widget: DockWidget
    var isOn: Bool
    var toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            VStack(spacing: 3) {
                let size = CardSize.size(widget, .wide, side: 50)
                WidgetTile(widget: widget).frame(width: size.width, height: size.height).allowsHitTesting(false).accessibilityHidden(true)
                Text(widget.title).font(.system(size: 13, weight: .medium)).padding(.top, 8)
                Text(widget.summary).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, 12).frame(maxWidth: .infinity).frame(height: 126)
            .overlay(alignment: .topTrailing) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 16)).symbolRenderingMode(isOn ? .palette : .monochrome)
                    .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary), Color.accentColor)
                    .padding(10).accessibilityHidden(true)
            }
        }
        .buttonStyle(GlassButtonStyle(shape: RoundedRectangle(cornerRadius: Glass.blockRadius, style: .continuous), tint: nil))
        .disabled(!widget.isUseful && !isOn)
        .help(isOn ? "Remove from the Dock" : "Add to the Dock")
        .accessibilityLabel("\(widget.title). \(widget.summary)").accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(isOn ? "Removes it from the Dock" : "Adds it to the Dock")
    }
}
