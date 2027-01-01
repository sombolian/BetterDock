import SwiftUI

/// How the bar looks. Everything shows in the bar at once, and an arrow next to
/// whatever was changed brings back what it was.
struct AppearancePage: View {
    @ObservedObject var preferences: DockPreferences
    @ObservedObject var controller: DockController
    @State private var showsMore: Bool

    init(controller: DockController) {
        self.controller = controller
        preferences = controller.preferences
        // Open if there is something to see.
        let look = controller.preferences.look, original = DockLook.original(of: look.style)
        _showsMore = State(initialValue: look.spacing != original.spacing || look.padding != original.padding
            || look.roundness != original.roundness || look.edgeGap != original.edgeGap)
    }

    private var style: BarStyle { .with(preferences.style) }
    private var original: DockLook { .original(of: preferences.style) }

    var body: some View {
        LookGallery(preferences: preferences, tiles: controller.tiles)
        SettingsGroup { if let taskbar = style.taskbar { self.taskbar(taskbar) } else { shape } }
        SettingsGroup("Icons") { icons }
        SettingsGroup { dividers }
        SettingsGroup("Window animation") {
            FlightGallery(preferences: preferences)
            SettingsDivider()
            slider("Speed", \.flightSpeed, 0, -1...1, step: 0.1) { String(format: "%.1f×", pow(2, $0)) }
        }
    }

    @ViewBuilder private var shape: some View {
        if style.options.contains(.material) {
            option("Material", \.material, original.material) {
                Picker("Material", selection: $preferences.material) { ForEach(BarMaterial.allCases, id: \.self) { Text($0.title).tag($0) } }
                    .labelsHidden().pickerStyle(.menu).systemGlassButton().fixedSize()
            }
            SettingsDivider()
            if preferences.material == .tinted {
                SettingsRow("Color") { ColorPicker("Color", selection: tint, supportsOpacity: false).labelsHidden() }
                SettingsDivider()
            }
        }
        slider("Size", \.iconSize, original.iconSize ?? 53, BarStyle.iconSizes) { "\(Int($0))" }
        SettingsDivider()
        SettingsRow("Spacing and shape") {
            Button { withAnimation(.easeOut(duration: 0.16)) { showsMore.toggle() } } label: {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(showsMore ? 90 : 0)).frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(showsMore ? "Hide spacing and shape" : "Show spacing and shape")
        }
        if showsMore {
            slider("Between icons", \.spacing, original.spacing, 0...24) { "+\(Int($0))" }
            slider("Around icons", \.padding, original.padding, -6...16) { $0 > 0 ? "+\(Int($0))" : "\(Int($0))" }
            if style.options.contains(.corners) {
                slider("Corners", \.roundness, original.roundness, 0...1, step: 0.04) { "\(Int(($0 * 100).rounded())) %" }
            }
            if style.options.contains(.edgeGap) { slider("From the edge of the screen", \.edgeGap, original.edgeGap, 0...40) { "\(Int($0))" } }
        }
    }

    /// What only a taskbar has. It brings its own measures instead of those above.
    @ViewBuilder private func taskbar(_ taskbar: Taskbar) -> some View {
        slider("Size", \.taskbarScale, 1, Taskbar.scales, step: 0.05) { "\(Int(($0 * 100).rounded())) %" }
        if taskbar.centersApps {
            SettingsDivider()
            ChoiceRow("Position of the icons", $preferences.startsLeft, [(false, "Center"), (true, "Left")])
        }
        if taskbar.leading.contains(.search) {
            SettingsDivider()
            ToggleRow("Show search", $preferences.showsSearch)
        }
        SettingsDivider()
        ToggleRow("Show window titles", $preferences.showsTitles, detail: "Every window gets its own button.")
        SettingsDivider()
        ToggleRow("Open Start with ⌃Esc", $preferences.startShortcut)
    }

    @ViewBuilder private var icons: some View {
        option("Mark open apps with", \.mark, original.mark) {
            Picker("Mark open apps with", selection: $preferences.mark) { ForEach(style.marks, id: \.self) { Text($0.title).tag($0) } }
                .labelsHidden().pickerStyle(.menu).systemGlassButton().fixedSize()
        }
        // In a taskbar the button lights up.
        if style.taskbar == nil {
            SettingsDivider()
            option("Highlight under the pointer", \.hover, original.hover) {
                Picker("Highlight under the pointer", selection: $preferences.hover) { ForEach(HoverStyle.allCases, id: \.self) { Text($0.title).tag($0) } }
                    .labelsHidden().pickerStyle(.menu).systemGlassButton().fixedSize()
            }
        }
        SettingsDivider()
        ToggleRow("Show unread counts", $preferences.showsBadges)
        SettingsDivider()
        ToggleRow("Show names", $preferences.showsNames)
        SettingsDivider()
        ToggleRow("Bounce when an app opens", $preferences.bounces)
    }

    private var dividers: some View {
        SettingsRow("Spaces and lines", detail: "Drag them to their place in the bar, or off it to remove them.") {
            HStack(spacing: 8) {
                Button("Add space") { controller.place(.divider(.spacer), before: nil, behind: false) }
                Button("Add line") { controller.place(.divider(.line), before: nil, behind: false) }
            }
            .systemGlassButton()
        }
    }

    private var tint: Binding<Color> {
        Binding(get: { Color(nsColor: NSColor(hex: preferences.tint) ?? .gray) }, set: { preferences.tint = NSColor($0).hex })
    }

    // MARK: Rows

    /// A row with a way back, there only while the option is not what it was.
    private func option<Value: Equatable>(_ label: String, _ key: ReferenceWritableKeyPath<DockPreferences, Value>, _ original: Value,
                                          @ViewBuilder control: () -> some View) -> some View {
        let control = control()
        return SettingsRow(label) {
            HStack(spacing: 8) {
                if preferences[keyPath: key] != original {
                    Button { preferences[keyPath: key] = original } label: {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            .frame(width: 22, height: 22).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("Back to the default").accessibilityLabel("\(label): back to the default")
                }
                control
            }
        }
    }

    private func slider(_ label: String, _ key: ReferenceWritableKeyPath<DockPreferences, Double>, _ original: Double, _ range: ClosedRange<Double>,
                        step: Double = 1, format: @escaping (Double) -> String) -> some View {
        let value = Binding(get: { preferences[keyPath: key] }, set: { (new: Double) in
            // Rounds here, because a stepped Slider draws tick marks. The default is always one of the steps.
            let rounded = original + ((new - original) / step).rounded() * step
            preferences[keyPath: key] = min(range.upperBound, max(range.lowerBound, rounded))
        })
        let isOriginal = preferences[keyPath: key] == original
        return option(label, key, original) {
            Slider(value: value, in: range).controlSize(.small).frame(width: 150).accessibilityLabel(label)
                .accessibilityValue(isOriginal ? "Default" : format(value.wrappedValue))
            Text(isOriginal ? "Default" : format(value.wrappedValue)).font(.system(size: 12)).monospacedDigit()
                .foregroundStyle(.secondary).frame(width: 46, alignment: .trailing)
        }
    }
}

extension RunningMark {
    var title: String {
        switch self {
        case .dot: "Dot"
        case .line: "Line"
        case .none: "None"
        }
    }
}

extension HoverStyle {
    var title: String {
        switch self {
        case .plate: "Plate"
        case .glow: "Soft glow"
        case .lift: "Lift"
        case .none: "None"
        }
    }
}
