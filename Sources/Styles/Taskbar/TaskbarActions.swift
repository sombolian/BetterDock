import AppKit
import SwiftUI

/// What Start, search and the clock's side do.
extension DockController: TaskbarActions {
    /// The style in use, when it is a taskbar.
    var taskbar: Taskbar? { BarStyle.with(preferences.style).taskbar }

    func click(_ part: Taskbar.Part, in bar: BarView) {
        label.hide()
        peek.dismiss()
        // Search lives in Start, so its click closes Start as well.
        let owner = part == .search ? Taskbar.Part.start.id : part.id
        let wasOpen = popover.owner == owner
        popover.close()
        guard !wasOpen, let taskbar else { return }
        switch part {
        case .start, .search: openStart(taskbar, in: bar)
        case .showDesktop: ShowDesktop.toggle()
        case .clock: openCalendar(for: part, taskbar, in: bar)
        case .tray: open(part, TrayAppsPanel(isSquare: taskbar.theme.isSquare).environment(\.closePanel, closePanel), taskbar, in: bar)
        case .notifications:
            DispatchQueue.global(qos: .userInitiated).async { [weak self, weak bar] in
                guard !NotificationCenterPanel.open() else { return }
                // Without Accessibility there is at least the calendar.
                DispatchQueue.main.async { if let bar { self?.openCalendar(for: .notifications, taskbar, in: bar) } }
            }
        case .status, .battery, .network, .volume: open(part, taskbar.theme.status(part).environment(\.closePanel, closePanel).modifier(DrawnAsActive()), taskbar, in: bar)
        case .overflow:
            let hidden = Set(bar.layout?.slots.filter(\.isHidden).map(\.id) ?? [])
            open(part, OverflowPanel(tiles: tiles.filter { hidden.contains($0.id) }, scale: screen(of: bar).backingScaleFactor,
                                     open: { [weak self, weak bar] tile, flags in
                                         guard let self, let bar else { return }
                                         self.popover.close()
                                         self.click(tile, in: bar, flags: flags)
                                     }), taskbar, in: bar)
        }
    }

    private var closePanel: () -> Void { { [weak self] in self?.popover.close() } }

    /// The shortcut opens Start on the screen with the pointer, or on the only one that has a bar.
    func toggleStart() {
        let screen = NSScreen.containing(NSEvent.mouseLocation)
        // Not over something that fills the screen: the bar and its button are away then.
        guard let window = bars.values.first(where: { $0.screen == screen }) ?? bars.values.first, !window.isAway else { return }
        window.revealNow()
        click(.start, in: window.view)
    }

    private func openStart(_ taskbar: Taskbar, in bar: BarView) {
        guard let layout = bar.layout, let button = layout.parts.first(where: { $0.part == .start })?.frame else { return }
        let screen = screen(of: bar), theme = taskbar.theme
        let model = StartModel(pins: preferences.pins, shape: theme.startShape,
                               pictures: ItemPictures(side: 40, scale: screen.backingScaleFactor, appearance: bar.effectiveAppearance),
                               close: closePanel)
        let room = screen.visibleFrame.maxY - layout.bar.maxY - theme.startGap * 2
        let menu = theme.startMenu(model).environment(\.startRoom, room).modifier(DrawnAsActive())
        popover.show(menu, for: Taskbar.Part.start.id, from: button, edge: .bottom, on: screen, radius: nil, appearance: bar.appearance,
                     placement: .init(gap: theme.startGap, inset: theme.startGap) { width in
                         taskbar.startLeft(width, bar: layout.bar, button: button, startsLeft: self.preferences.startsLeft)
                     })
        updateHeld()
        model.load()
    }

    /// For the button that was clicked, so that its next click closes it.
    private func openCalendar(for part: Taskbar.Part, _ taskbar: Taskbar, in bar: BarView) {
        open(part, taskbar.theme.calendar().modifier(DrawnAsActive()), taskbar, in: bar, isDressed: true)
    }

    private func open(_ part: Taskbar.Part, _ content: some View, _ taskbar: Taskbar, in bar: BarView, isDressed: Bool = false) {
        guard let button = bar.layout?.parts.first(where: { $0.part == part })?.frame, let edge = bar.layout?.bar.maxX else { return }
        let theme = taskbar.theme
        popover.show(isDressed ? AnyView(content) : theme.panel(AnyView(content)), for: part.id, from: button, edge: .bottom, on: screen(of: bar), radius: nil, appearance: bar.appearance,
                     placement: .init(gap: theme.panelGap, inset: theme.panelGap) { width in
                         part == .overflow || part == .tray ? button.midX - width / 2 : edge - width
                     })
        updateHeld()
    }

    func prepareStart(for bar: BarView) {
        StartCache.prepare(preferences.pins, scale: screen(of: bar).backingScaleFactor, appearance: bar.effectiveAppearance)
    }

    // MARK: Pointer and menus

    func pointer(on part: Taskbar.Part?, in bar: BarView) {
        // Leaving a part for a tile: the tile has already said what to show.
        guard let part else { if bar.hovered == nil { label.hide() }; return }
        if part == .start || part == .search { prepareStart(for: bar) }
        guard preferences.showsNames, popover.owner != part.id, let frame = bar.layout?.parts.first(where: { $0.part == part })?.frame,
              part != .search else { return label.hide() }
        // The name is no tile's, and must not follow one.
        named = nil
        label.show(part.spokenName, above: frame, edge: .bottom, on: screen(of: bar), appearance: bar.appearance)
    }

    func showMenu(for part: Taskbar.Part, in bar: BarView) {
        label.hide()
        peek.dismiss()
        popover.close()
        guard let frame = bar.layout?.parts.first(where: { $0.part == part })?.frame else { return }
        let menu = switch part {
        case .start: startMenu()
        case .clock: menu(("Date & Time Settings…", "com.apple.Date-Time-Settings.extension"))
        case .status, .battery, .network, .volume: menu(("Wi-Fi Settings…", "com.apple.wifi-settings-extension"), ("Sound Settings…", "com.apple.Sound-Settings.extension"),
                           ("Battery Settings…", "com.apple.Battery-Settings.extension"))
        default: taskbarMenu()
        }
        menu.open(from: frame, in: bar, edge: .bottom)
        recheckHiding()
        bar.refreshHover()
    }

    private func menu(_ pages: (String, String)...) -> NSMenu {
        let menu = NSMenu()
        for (title, page) in pages {
            menu.addItem(ActionItem(title) { URL(string: "x-apple.systempreferences:" + page).map { _ = NSWorkspace.shared.open($0) } })
        }
        return menu
    }

    /// The short list of tools a right-click on Start has.
    private func startMenu() -> NSMenu {
        let menu = NSMenu()
        for (title, id) in [("System Settings", "com.apple.systempreferences"), ("Activity Monitor", "com.apple.ActivityMonitor"),
                            ("Terminal", "com.apple.Terminal"), ("Disk Utility", "com.apple.DiskUtility")] {
            menu.addItem(ActionItem(title) { Self.openApp(id) })
        }
        menu.addItem(.separator())
        for command in SessionCommand.allCases { menu.addItem(ActionItem(command.title) { command.run() }) }
        return menu
    }

    /// On the empty bar.
    func taskbarMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionItem("Show Desktop") { ShowDesktop.toggle() })
        menu.addItem(ActionItem("Activity Monitor") { Self.openApp("com.apple.ActivityMonitor") })
        menu.addItem(.separator())
        menu.addItem(ActionItem("BetterDock Settings…") { [weak self] in self?.openSettings("Appearance") })
        return menu
    }

    private static func openApp(_ id: String) {
        guard !TestPlacement.isTest, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    // MARK: Windows

    /// What a click does in a taskbar where it differs from the Dock. nil: nothing differs.
    func taskbarClick(_ tile: DockTile, isOpen: Bool, front: pid_t?, isBehind: Bool) -> ClickAction? {
        guard taskbar != nil else { return nil }
        return .inTaskbar(window: tile.window, windows: windows(of: tile), previewed: previewed(tile).count,
                          front: front,
                          isPreviewPinned: isOpen && clickedPreview == tile.id, minimizes: preferences.minimizesOnClick, isBehind: isBehind)
    }

    /// Middle click: one more window of an open app, as its own ⌘N makes it. Where
    /// that does nothing, a second instance.
    func newWindow(_ tile: DockTile) {
        guard TestPlacement.mayTouch(tile.url), let pid = tile.pids.first else { return }
        let before = Set(engine.windows(of: Set(tile.pids)).map(\.id))
        engine.activate(pid: pid) { [weak self] _ in
            DispatchQueue.global(qos: .userInitiated).async {
                let pressed = NewWindow.press(in: pid)
                guard !pressed, pid != getpid() else { return }
                DispatchQueue.main.async {
                    // Activating an app without windows has already opened one.
                    guard let self, Set(self.engine.windows(of: Set(tile.pids)).map(\.id)).subtracting(before).isEmpty else { return }
                    self.launch(tile, newInstance: true)
                }
            }
        }
    }
}

extension ClickAction {
    /// As in Windows: several windows are shown at once, to choose from. A window's own
    /// button brings that window forward, or puts it away when it is in front.
    static func inTaskbar(window id: WindowInfo.ID?, windows: [WindowInfo], previewed: Int, front: pid_t?, isPreviewPinned: Bool,
                          minimizes: Bool, isBehind: Bool = false) -> ClickAction? {
        guard let id else { return previewed > 1 ? (isPreviewPinned ? .closePreview : .showPreview) : nil }
        guard let window = windows.first(where: { $0.id == id }) else { return nil }
        let isInFront = window.pid == front && !isBehind && !window.isMinimized && recent(windows)?.id == id
        return isInFront && minimizes && !window.isFullscreen ? .minimize(id) : .focus(id)
    }
}

/// The menu command behind ⌘N, found by its key, so in every language.
enum NewWindow {
    static func press(in pid: pid_t) -> Bool {
        guard pid != getpid() else { return false } // our own menu would open on this thread
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let bar: AXUIElement = value(app, kAXMenuBarAttribute) else { return false }
        let menus: [AXUIElement] = value(bar, kAXChildrenAttribute) ?? []
        // Apple's menu first, then the app's own. ⌘N is always further right.
        for menu in menus.dropFirst(2) {
            let items = (value(menu, kAXChildrenAttribute) as [AXUIElement]? ?? []).flatMap { value($0, kAXChildrenAttribute) as [AXUIElement]? ?? [] }
            if let item = items.first(where: isNew) { return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success }
        }
        return false
    }

    private static func isNew(_ item: AXUIElement) -> Bool {
        // No modifiers besides Command is 0.
        (value(item, kAXMenuItemCmdCharAttribute) as String?)?.uppercased() == "N" && (value(item, kAXMenuItemCmdModifiersAttribute) as Int?) == 0
            && (value(item, kAXEnabledAttribute) as Bool?) != false
    }

    private static func value<Value>(_ element: AXUIElement, _ name: String) -> Value? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value as? Value : nil
    }
}

private struct StartRoomKey: EnvironmentKey { static let defaultValue: CGFloat = 900 }
extension EnvironmentValues {
    /// How high Start can be on this screen.
    var startRoom: CGFloat {
        get { self[StartRoomKey.self] }
        set { self[StartRoomKey.self] = newValue }
    }
}

/// The apps a full bar has no room for.
struct OverflowPanel: View {
    var tiles: [DockTile]
    var scale: CGFloat
    var open: (DockTile, NSEvent.ModifierFlags) -> Void
    @State private var hovered: DockTile.ID?
    @Environment(\.colorScheme) private var scheme

    static func columns(_ count: Int) -> Int { min(6, max(3, Int(Double(count).squareRoot().rounded(.up)))) }

    var body: some View {
        let columns = Self.columns(tiles.count), rows = (tiles.count + columns - 1) / columns
        let grid = LazyVGrid(columns: Array(repeating: GridItem(.fixed(48), spacing: 0), count: columns), spacing: 0) {
            ForEach(tiles) { tile in
                Group {
                    if case .widget(let widget) = tile.kind { Image(systemName: widget.symbol).font(.system(size: 20)) } else if
                        let picture = TileIcons.shared.picture(for: tile, side: 30, scale: scale, trashIsFull: false,
                                                               appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)!) {
                        Image(decorative: picture, scale: scale)
                    }
                }
                .frame(width: 48, height: 48)
                .overlay(alignment: .bottom) {
                    if tile.isRunning {
                        Capsule().fill(tile.isActive ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.primary.opacity(0.55)))
                            .frame(width: tile.isActive ? 16 : 6, height: 3).padding(.bottom, 4)
                    }
                }
                .background { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(hovered == tile.id ? 0.1 : 0)).padding(2) }
                .contentShape(Rectangle())
                .onHover { hovered = $0 ? tile.id : hovered == tile.id ? nil : hovered }
                .onTapGesture { open(tile, NSApp.currentEvent?.modifierFlags ?? []) }
                .help(tile.name)
                .accessibilityElement(children: .ignore).accessibilityLabel(tile.name).accessibilityAddTraits(.isButton)
                .accessibilityAction { open(tile, []) }
            }
        }
        Group {
            // Seven rows, then it scrolls.
            if rows > 7 { ScrollView { grid }.frame(height: 48 * 7.5) } else { grid }
        }
        .frame(width: CGFloat(columns) * 48).padding(8)
    }
}
