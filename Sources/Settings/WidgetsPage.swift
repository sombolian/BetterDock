import SwiftUI

/// The widgets in the Dock, in their order, and all there are to choose from.
struct WidgetsPage: View {
    @ObservedObject var preferences: DockPreferences
    @ObservedObject private var editor = WidgetEditor.shared

    private var selected: DockWidget? {
        let shown = preferences.shownWidgets
        return editor.widget.flatMap { shown.contains($0) ? $0 : nil } ?? shown.first
    }

    var body: some View {
        let isSingle = preferences.widgetStyle == .single
        Group {
            VStack(alignment: .leading, spacing: 7) {
                Text("Style").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 16)
                HStack(spacing: 12) {
                    ForEach(WidgetStyle.allCases) { style in StyleCard(style: style, isSelected: preferences.widgetStyle == style) { preferences.choose(style) } }
                }
            }
            if let selected {
                if !isSingle {
                    SettingsGroup("In the Dock", footer: preferences.widgets.count > 1 ? "Drag to change the order." : nil) {
                        WidgetStrip(widgets: $preferences.widgets, selected: selected, style: preferences.widgetStyle) { editor.widget = $0 }
                    }
                }
                WidgetOptionsGroup(widget: selected) { toggle(selected) }.id(selected)
                if isSingle {
                    WidgetOptionsGroup(widget: .controls)
                    WidgetOptionsGroup(widget: .activity)
                } else { Text("All widgets").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 16).padding(.bottom, -11) }
            }
            if !isSingle {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                    ForEach(DockWidget.allCases) { widget in
                        WidgetCard(widget: widget, style: preferences.widgetStyle, isOn: preferences.widgets.contains(widget)) { toggle(widget) }
                    }
                }
            }
        }
        .environment(\.isInGallery, true)
        .environment(\.cardLook, CardLook(style: preferences.widgetStyle))
    }

    private func toggle(_ widget: DockWidget) {
        if preferences.widgets.contains(widget) { preferences.widgets.removeAll { $0 == widget } } else {
            preferences.widgets.append(widget)
            // Its options are where the eye goes next, such as the city of the weather.
            editor.widget = widget
        }
    }
}

/// A style with some widgets in it.
private struct StyleCard: View {
    var style: WidgetStyle
    var isSelected: Bool
    var choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 2) {
                HStack(spacing: 7) {
                    ForEach(style == .single ? [DockWidget.clock] : [.clock, .activity]) { widget in
                        let size = CardSize.size(widget, .narrow, style, side: style == .tiles ? 38 : 42)
                        WidgetTile(widget: widget).environment(\.cardLook, CardLook(form: .narrow, style: style)).frame(width: size.width, height: size.height)
                    }
                }
                .frame(height: 46).allowsHitTesting(false).accessibilityHidden(true)
                Text(style.title).font(.system(size: 12.5, weight: .medium)).padding(.top, 7)
                Text(style.summary).font(.system(size: 10.5)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2).frame(height: 27, alignment: .top)
            }
            .padding(.horizontal, 8).padding(.top, 4).frame(maxWidth: .infinity).frame(height: 116)
            .overlay { if isSelected { RoundedRectangle(cornerRadius: Glass.blockRadius, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2) } }
        }
        .buttonStyle(GlassButtonStyle(shape: RoundedRectangle(cornerRadius: Glass.blockRadius, style: .continuous), tint: nil))
        .accessibilityLabel("\(style.title). \(style.summary)").accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct WidgetCard: View {
    var widget: DockWidget
    var style: WidgetStyle
    var isOn: Bool
    var toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            VStack(spacing: 3) {
                let size = CardSize.size(widget, .wide, style, side: style == .tiles ? 43 : 50)
                WidgetTile(widget: widget).frame(width: size.width, height: size.height).frame(height: 50).allowsHitTesting(false).accessibilityHidden(true)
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
