import AppKit

@main struct TaskbarTests {
    typealias Tile = (id: DockTile.ID, kind: DockTile.Kind)
    static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982), area = CGRect(x: 0, y: 0, width: 1512, height: 949)
    static let styles = BarStyle.ID.allCases.compactMap { id in BarStyle.with(id).taskbar.map { (id, $0) } }

    static func main() {
        precondition(styles.map(\.0) == [.windows11, .windows10])
        layout()
        overflow()
        drops()
        space()
        perWindow()
        clicks()
        attention()
        light()
        titles()
        clock()
        status()
        logos()
        surfaces()
        startCache()
        start()
        arrowKeys()
        letters()
        session()
        settings()
        print("Taskbar tests passed")
    }

    static func tiles(_ apps: Int, others: Int = 2) -> [Tile] {
        (0..<apps).map { ("a\($0)", .app) } + [("separator", .separator)] + (1..<max(1, others)).map { ("f\($0)", .folder) } + [("trash", .trash)]
    }

    static func make(_ id: BarStyle.ID, _ tiles: [Tile], width: CGFloat = 1512, titled: Set<String> = [], _ change: (inout BarLayout.Options) -> Void = { _ in }) -> BarLayout {
        var options = BarLayout.Options(iconSize: BarStyle.with(id).taskbar!.icon, titled: titled)
        change(&options)
        return BarLayout(tiles: tiles, screen: CGRect(x: 0, y: 0, width: width, height: 982), area: CGRect(x: 0, y: 0, width: width, height: 949),
                         edge: .bottom, style: .with(id), options: options)
    }

    /// From left to right everything that is seen touches or keeps a gap, but never overlaps, and the pointer finds it.
    static func check(_ layout: BarLayout, _ note: String) {
        let shown = (layout.slots.filter { !$0.isHidden }.map { ($0.id, $0.frame) } + layout.parts.map { ($0.part.id, $0.frame) })
            .sorted { ($0.1.minX, $0.1.width) < ($1.1.minX, $1.1.width) }
        for (a, b) in zip(shown, shown.dropFirst()) { precondition(a.1.maxX <= b.1.minX + 0.01, "\(note): \(a.0) \(a.1) overlaps \(b.0) \(b.1)") }
        for (id, frame) in shown where frame.width > 0 {
            precondition(layout.bar.insetBy(dx: -0.01, dy: -0.01).contains(frame), "\(note): \(id) \(frame) is outside")
            // Also at the lowest line of the screen, where a fast pointer comes to rest.
            let point = CGPoint(x: frame.midX, y: 0), found = layout.part(at: point)?.part.id ?? layout.slot(at: point)?.id
            precondition(found == id, "\(note): pointing at \(id) finds \(found ?? "nothing")")
        }
    }

    static func layout() {
        for (id, taskbar) in styles {
            for scale in [0.8, 1, 1.6] {
                let layout = make(id, tiles(9)) { $0.iconSize *= scale }
                check(layout, "\(id) at \(scale)")
                precondition(layout.bar.minX == 0 && layout.bar.minY == 0 && layout.bar.width == screen.width, "the whole edge, no gap")
                precondition(layout.bar.height == (taskbar.height * scale).rounded())
                precondition(layout.parts.first?.part == .start && !layout.slots.contains(where: \.isHidden))
                precondition(layout.part(at: CGPoint(x: screen.maxX, y: 0))?.part == .showDesktop, "Show Desktop fills the corner")
            }
            precondition(!make(id, tiles(9)) { $0.showsSearch = false }.parts.contains { $0.part == .search })
        }
        let eleven = make(.windows11, tiles(9))
        precondition(abs((eleven.parts[0].frame.minX + eleven.slots.last!.frame.maxX) / 2 - screen.midX) < 2, "centred, with the folders")
        // Folders and the Trash stand with the apps, not by the clock.
        for (id, _) in styles {
            let layout = make(id, tiles(5)), gap = layout.slot("f1")!.frame.minX - layout.slot("a4")!.frame.maxX
            precondition(gap > 0 && gap < layout.metrics.pitch / 2 && layout.slot("trash")!.frame.maxX < layout.parts.first { $0.part == .tray }!.frame.minX - 100, "\(id)")
        }
        precondition(eleven.parts.map(\.part).suffix(4) == [.tray, .status, .clock, .showDesktop])
        precondition(make(.windows10, tiles(5)).parts.map(\.part).filter { $0 != .battery }.suffix(6) == [.tray, .network, .volume, .clock, .notifications, .showDesktop])
        precondition(make(.windows11, tiles(9)) { $0.startsLeft = true }.parts[0].frame.minX < 12 && make(.windows10, tiles(9)).parts[0].frame.minX == 0)
        // Start opens over its button, whether that is left of the middle or far from it.
        for (id, taskbar) in styles {
            for apps in [2, 9, 22] {
                let layout = make(id, tiles(apps)), button = layout.parts[0].frame
                let left = taskbar.startLeft(620, bar: layout.bar, button: button, startsLeft: false)
                precondition(left <= button.minX && left + 620 >= button.maxX, "\(id) with \(apps) apps")
            }
        }
        // Long before it touches the clock's side, the group moves left instead.
        let wide = make(.windows11, tiles(22))
        check(wide, "wide group")
        precondition(wide.slots.last!.frame.maxX < wide.parts.first { $0.part == .tray }!.frame.minX)
        // Wherever the user's Dock was, a taskbar lies at the bottom.
        let side = BarLayout(tiles: tiles(9), screen: screen, area: area, edge: .left, style: .with(.windows11), options: .init(iconSize: Taskbar.windows11.icon))
        precondition(side.edge == .bottom && side == eleven)
        // The Dock has none of this.
        let dock = BarLayout(tiles: tiles(9), screen: screen, area: area, edge: .bottom, style: .mac)
        precondition(dock.parts.isEmpty && dock.part(at: CGPoint(x: 756, y: 30)) == nil)
    }

    static func overflow() {
        for (id, taskbar) in styles {
            for (apps, width) in [(40, 1512.0), (40, 1024), (40, 3440), (120, 1280), (12, 800)] {
                let names = Set((0..<apps).map { "a\($0)" })
                for titled in [[], names, Set(names.filter { $0.count == 3 })] {
                    let layout = make(id, tiles(apps), width: width, titled: titled), note = "\(id), \(apps) apps on \(Int(width)), \(titled.count) titled"
                    check(layout, note)
                    precondition(layout.metrics.icon == taskbar.icon, "\(note): icons keep their size")
                    precondition(layout.slots.map(\.id) == tiles(apps).map(\.id), "\(note): every tile is accounted for, in order")
                    let hidden = layout.slots.filter(\.isHidden), button = layout.parts.first { $0.part == .overflow }
                    precondition(hidden.isEmpty == (button == nil), note)
                    precondition(hidden.allSatisfy { $0.frame == button!.frame }, "\(note): previews and menus of hidden apps come from the button")
                    precondition(hidden.map(\.id) == Array(tiles(apps).prefix(apps).suffix(hidden.count)).map(\.id), "\(note): the last apps go first")
                    if hidden.isEmpty { continue }
                    let visible = layout.slots.filter { !$0.isHidden && $0.kind == .app }, free = layout.parts.first { $0.part == .tray }!.frame.minX - layout.slots.last!.frame.maxX
                    precondition(visible.count > 0 && free < visible.map(\.frame.width).max()! + layout.metrics.pitch, "\(note): \(free) points stay unused")
                }
            }
        }
        precondition(make(.windows11, tiles(40)).slots.contains(where: \.isHidden) && !make(.windows11, tiles(40), width: 3440).slots.contains(where: \.isHidden))
        // Search makes way before any app does.
        let tight = make(.windows11, tiles(24))
        precondition(tight.parts.contains { $0.part == .search && $0.isCompact } && !tight.slots.contains(where: \.isHidden))
        // Lines and spaces the user added keep their own width, on both sides.
        for (id, _) in styles {
            let mixed: [Tile] = [("a", .app), ("l", .line), ("b", .app), ("s", .spacer), ("separator", .separator), ("f", .folder), ("l2", .line), ("g", .folder), ("trash", .trash)]
            let layout = make(id, mixed)
            check(layout, "\(id) with lines")
            for name in ["l", "l2", "s"] { precondition(layout.slot(name)!.frame.width > 8 && layout.slot(name)!.frame.width < layout.metrics.pitch, name) }
            precondition(layout.slots.map(\.id) == mixed.map(\.id))
        }
        // Forty folders must not push the apps out.
        let folders = make(.windows11, tiles(10, others: 40))
        check(folders, "many folders")
        precondition(folders.slots.first { $0.id == "trash" }?.isHidden == false && folders.slots.count { $0.kind == .app && !$0.isHidden } == 10)
        precondition(OverflowPanel.columns(2) == 3 && OverflowPanel.columns(14) == 4 && OverflowPanel.columns(80) == 6)
    }

    static func drops() {
        let layout = make(.windows11, tiles(9)), y: CGFloat = 20
        precondition(layout.insertion(at: CGPoint(x: layout.slots[3].frame.minX + 2, y: y)) == 3)
        precondition(layout.insertion(at: CGPoint(x: layout.slots[8].frame.maxX + 3, y: y)) == 9, "right after the last app")
        precondition(layout.insertion(at: CGPoint(x: 5, y: y)) == 0)
        let trash = layout.slots.last!
        precondition(layout.insertion(at: CGPoint(x: trash.frame.minX + 1, y: y)) == layout.slots.count - 1)
        // A gap opens where the pointer is, and the parts stay.
        let point = CGPoint(x: layout.slots[4].frame.midX - 3, y: y)
        var with = tiles(9)
        with.insert(("gap", .app), at: layout.insertion(at: point))
        let open = layout.with(with)
        precondition(open.slots.count == 13 && open.parts.map(\.part) == layout.parts.map(\.part))
        // The overflow button counts for all the apps behind it.
        let full = make(.windows11, tiles(40)), button = full.parts.first { $0.part == .overflow }!.frame
        precondition(full.insertion(at: CGPoint(x: button.maxX - 1, y: y)) - full.insertion(at: CGPoint(x: button.minX + 1, y: y)) == full.slots.count(where: \.isHidden))
    }

    /// Windows end exactly where the bar begins.
    static func space() {
        for (id, taskbar) in styles {
            let layout = make(id, tiles(9))
            precondition(layout.usable(in: area).minY == taskbar.height && layout.claim.height == layout.bar.height - 1)
        }
        let dock = BarLayout(tiles: tiles(9), screen: screen, area: area, edge: .bottom, style: .mac)
        precondition(dock.claim == dock.bar && dock.usable(in: area).minY == dock.bar.maxY + 1)
    }

    static func window(_ pid: pid_t, _ number: Int, _ title: String = "", minimized: Bool = false) -> WindowInfo {
        WindowInfo(id: "\(pid):\(number)", pid: pid, windowID: CGWindowID(number), bundleID: "", appName: "App \(pid)", title: title, frame: .zero, isMinimized: minimized)
    }

    static func perWindow() {
        func pin(_ id: String) -> DockPin { DockPin(id: "pin-" + id, kind: .app, name: id, url: URL(fileURLWithPath: "/Applications/\(id).app"), bundleID: id) }
        func app(_ pid: pid_t, _ id: String) -> RunningApp { RunningApp(pid: pid, bundleID: id, url: nil, name: id) }
        let tiles = DockTiles.build(pins: [pin("atlas"), pin("brush"), pin("clay")], widgets: [], running: [app(1, "atlas"), app(3, "clay"), app(4, "delta"), app(5, "echo")],
                                    front: 1, badges: ["atlas": "3"])
        // Most recently used first: the window in front is the second one of atlas.
        let windows = [window(1, 12, "Second"), window(4, 40), window(1, 11, "First"), window(1, 13, "Third", minimized: true)]
        let all = TaskbarTiles.perWindow(tiles, windows: windows)
        precondition(all.map(\.id) == ["app:atlas#1:11", "app:atlas#1:12", "app:atlas#1:13", "app:brush", "app:clay", "app:delta#4:40", "app:echo", "separator", "trash"], "\(all.map(\.id))")
        precondition(all.map(\.name).prefix(3) == ["First", "Second", "Third"] && all[5].name == "App 4", "an untitled window goes by its app's name")
        precondition(all.map(\.isActive).prefix(3) == [false, true, false], "only the window in front is active")
        precondition(all.prefix(3).map(\.badge) == ["3", nil, nil])
        precondition(all.prefix(4).map(\.iconKey) == ["atlas", "atlas", "atlas", "brush"] && all[5].iconKey == "delta", "custom icons, menus and settings still find the app")
        precondition(TaskbarTiles.titled(all) == ["app:atlas#1:11", "app:atlas#1:12", "app:atlas#1:13", "app:delta#4:40", "app:echo"])
    }

    /// An app is known by its name, also where each of its windows has a button.
    static func attention() {
        let p = DockPreferences(store: nil), view = BarView(frame: CGRect(x: 0, y: 0, width: 1512, height: 120))
        p.apply(DockLook.original(of: .windows11))
        p.showsTitles = true
        let app = DockTiles.build(pins: [], widgets: [], running: [RunningApp(pid: 1, bundleID: "atlas", url: nil, name: "Atlas")])
        let tiles = TaskbarTiles.perWindow(app, windows: [window(1, 11, "First"), window(1, 12, "Second")])
        let layout = BarLayout(tiles: tiles.map { ($0.id, $0.kind) }, screen: screen, area: area, edge: .bottom, style: .with(p.style), options: p.barOptions(for: tiles))
        view.show(tiles, layout: layout, origin: .zero, preferences: p, trashIsFull: false, animated: false)
        view.setBouncing("app:atlas", true)
        let layers = Mirror(reflecting: view).children.first { $0.label == "layers" }!.value as! [DockTile.ID: TileLayer]
        func jumps(_ id: String) -> Bool { layers[id]!.body.animation(forKey: "bounce") != nil }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        precondition(jumps("app:atlas#1:11") && !jumps("app:atlas#1:12"), "its first window's button jumps")
        view.setBouncing("app:atlas", false)
        precondition(!jumps("app:atlas#1:11"))
    }

    /// One light in the whole bar, on what the pointer is on, whatever is open.
    static func light() {
        for (id, _) in styles {
            let p = DockPreferences(store: nil), view = BarView(frame: CGRect(x: 0, y: 0, width: 1512, height: 120))
            p.apply(DockLook.original(of: id))
            let tiles = DockTiles.build(pins: [], widgets: [], running: (1...4).map { RunningApp(pid: $0, bundleID: "app\($0)", url: nil, name: "App \($0)") })
            let layout = BarLayout(tiles: tiles.map { ($0.id, $0.kind) }, screen: screen, area: area, edge: .bottom, style: .with(id), options: p.barOptions(for: tiles))
            view.pointer = { CGPoint(x: 700, y: 600) }
            view.show(tiles, layout: layout, origin: .zero, preferences: p, trashIsFull: false, animated: false)
            let bar = view.taskbar!, start = bar.parts[.start]!.model, clock = bar.parts[.clock]!.model
            func point(_ frame: CGRect?) { view.pointer = { frame.map { CGPoint(x: $0.midX, y: $0.midY) } ?? CGPoint(x: 700, y: 600) }; view.refreshHover() }
            func part(_ part: Taskbar.Part) -> CGRect { layout.parts.first { $0.part == part }!.frame }
            var lit: String? { bar.highlight.lit }

            point(layout.slot("app:app1")!.frame)
            view.held = "app:app1"
            precondition(lit == "app:app1")
            point(layout.slot("app:app2")!.frame)
            precondition(lit == "app:app2", "\(id): the pointer wins over the app whose preview is open")
            point(nil)
            precondition(lit == "app:app1", "\(id): in the preview, its app has the light")
            point(part(.start))
            precondition(lit == nil && start.isHovered && !clock.isHovered, "\(id): also from the preview straight to Start")
            view.held = Taskbar.Part.start.id
            precondition(start.isOpen && start.isHovered)
            point(nil)
            precondition(start.isOpen && start.keepsLight && !start.isHovered, "\(id): Start keeps it while its menu is used")
            point(layout.slot("app:app3")!.frame)
            precondition(lit == "app:app3" && start.isOpen && !start.keepsLight && !start.isHovered, "\(id): and gives it up to an app")
            view.menuHeld = "app:app4"
            precondition(lit == "app:app4", "\(id): an open menu keeps its tile")
            view.menuHeld = nil
            view.held = nil
            point(nil)
            precondition(lit == nil && !start.isOpen && !start.keepsLight)
        }
    }

    static func clicks() {
        let one = window(7, 1), two = window(7, 2), away = window(7, 3, minimized: true)
        func click(_ id: String?, _ windows: [WindowInfo], front: pid_t? = nil, pinned: Bool = false, minimizes: Bool = true, behind: Bool = false) -> ClickAction? {
            .inTaskbar(window: id, windows: windows, previewed: windows.count, front: front, isPreviewPinned: pinned, minimizes: minimizes, isBehind: behind)
        }
        precondition(click("7:1", [one, two], front: 7, behind: true) == .focus("7:1"), "covered, or the desktop has the keyboard: it comes back first")
        precondition(click(nil, [one, two]) == .showPreview && click(nil, [one, two], front: 7) == .showPreview, "several windows: choose one")
        precondition(click(nil, [one, two], front: 7, pinned: true) == .closePreview)
        precondition(click(nil, [one], front: 7) == nil && click(nil, []) == nil, "one window or none is as in the Dock")
        precondition(click("7:1", [one, two], front: 7) == .minimize("7:1") && click("7:2", [one, two], front: 7) == .focus("7:2"), "only the window in front goes away")
        precondition(click("7:1", [one, two], front: 9) == .focus("7:1") && click("7:3", [away, one], front: 7) == .focus("7:3"))
        precondition(click("7:1", [one], front: 7, minimizes: false) == .focus("7:1") && click("7:9", [one]) == nil)
        // The core's rule for one window: in front it is minimized.
        precondition(ClickAction.decide(pids: [7], windows: [one], previewed: 1, front: 7, preview: .closed, minimizes: true) == .minimize("7:1"))
    }

    static func titles() {
        for (id, taskbar) in styles {
            let few = make(id, tiles(4), titled: ["a1", "a2"])
            precondition(few.slots[1].frame.width == taskbar.titles.widest && few.slots[0].frame.width == few.metrics.pitch)
            precondition(few.slots[1].icon.minX - few.slots[1].frame.minX < few.metrics.icon, "the icon stands at the left end")
            let many = make(id, tiles(12), titled: Set((0..<12).map { "a\($0)" }))
            let widths = Set(many.slots.filter { $0.kind == .app && !$0.isHidden }.map(\.frame.width))
            precondition(widths.count == 1 && widths.first! < taskbar.titles.widest && widths.first! >= taskbar.titles.narrowest, "all share the room equally")
        }
    }

    static func clock() {
        let zone = TimeZone(identifier: "UTC")!, date = Date(timeIntervalSince1970: 1_798_711_740) // 31 December 2026, 10:09
        func texts(_ id: String) -> [String] {
            [TrayClock.time(date, locale: Locale(identifier: id), zone: zone), TrayClock.date(date, locale: Locale(identifier: id), zone: zone)]
                .map { $0.replacingOccurrences(of: "\u{202F}", with: " ") }
        }
        precondition(texts("en_US") == ["10:09 AM", "12/31/2026"], "\(texts("en_US"))")
        precondition(texts("de_DE") == ["10:09", "31.12.2026"], "\(texts("de_DE"))")
        precondition(texts("en_GB") == ["10:09", "31/12/2026"], "\(texts("en_GB"))")
        precondition(TrayClock.tooltip(date, locale: Locale(identifier: "en_US"), zone: zone) == "Thursday, December 31, 2026")
        // The room for the clock holds every minute of the year, so the bar never shifts.
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        for id in ["en_US", "de_DE", "ja_JP", "he_IL", "ar_EG", "fr_CA"] {
            let locale = Locale(identifier: id), room = TrayClock.width(font: font, showsDate: true, locale: locale)
            for step in 0..<400 {
                let moment = Date(timeIntervalSince1970: 1_767_225_600 + Double(step) * 86_400 + Double(step * 61 % 1440) * 60)
                for text in [TrayClock.time(moment, locale: locale, zone: zone), TrayClock.date(moment, locale: locale, zone: zone)] {
                    let width = (text as NSString).size(withAttributes: [.font: font]).width
                    precondition(width <= room + 0.5, "\(id): \(text) needs \(width), has \(room)")
                }
            }
        }
    }

    static func status() {
        var status = TrayStatus(network: .offline, volume: .init(level: 0.5, isMuted: false), power: PowerState(percent: 9, isPluggedIn: false))
        precondition(status.networkGlyph == .offline && status.volumeGlyph == .speaker(2) && status.batteryGlyph == .battery(0.09, isCharging: false, isSaving: false))
        precondition(status.spoken == "Network: not connected, Volume: 50%, Battery: 9%")
        status.volume.isMuted = true
        status.power = PowerState(percent: 100, isPluggedIn: true)
        precondition(status.volumeGlyph == .speaker(nil) && status.batteryGlyph == .battery(1, isCharging: true, isSaving: false))
        status.power = PowerState()
        precondition(status.batteryGlyph == nil && status.lines.count == 2, "a Mac without a battery shows none")
        status.volume = .init(level: nil)
        precondition(status.volumeText == "Set on the device" && status.volumeGlyph == .speaker(3))
        status.volume = .init(level: 0)
        precondition(status.volumeGlyph == .speaker(0))
        for (network, glyph) in [(NetworkMonitor.State.wifi, WinGlyph.Kind.wifi), (.wired, .ethernet), (.other, .wifi)] {
            status.network = network
            precondition(status.networkGlyph == glyph)
        }
        // Behind ^ are apps somebody installed, not the parts of macOS or of other apps.
        // The menu bar's clock: first level up to macOS 26, in a group since 27.
        let bars = ["old": ["wifi", "clock"], "new": ["g1", "g2"], "g2": ["battery", "clock"], "deep": ["d1"], "d1": ["d2"], "d2": ["d3"], "d3": ["clock"]]
        func clock(in bar: String) -> String? { NotificationCenterPanel.find(from: bar, levels: 3, children: { bars[$0] ?? [] }, where: { $0 == "clock" }) }
        precondition(clock(in: "old") == "clock" && clock(in: "new") == "clock" && clock(in: "deep") == nil && clock(in: "none") == nil)
        precondition(TrayApp.isShown("/Applications/Lamp.app") && TrayApp.isShown("/Users/sam/Applications/Lamp.app"))
        for path in ["/System/Library/CoreServices/Dock.app", "/System/Applications/Clock.app", "/Applications/Lamp.app/Contents/Library/LoginItems/Helper.app",
                     "/Library/Printers/Ink.app", "/usr/libexec/tool"] { precondition(!TrayApp.isShown(path), path) }
    }

    /// The system's own logo only where it was put, and never a gap without it.
    static func logos() {
        TaskbarLogo.folder = nil
        precondition(TaskbarLogo.windows11.picture == nil && TaskbarLogo.windows11Dark.picture == nil && TaskbarLogo.windows10.picture == nil, "a public build has its own mark")
        // Four panes that fill the square, with a gap between them, at every size it is drawn in.
        for (mark, lean) in [(PaneMark(gap: 0.055), false), (PaneMark(gap: 0.05, lean: 0.085), true)] {
            for side in [16.0, 24, 36] {
                let path = mark.path(in: CGRect(x: 0, y: 0, width: side, height: side))
                precondition(abs(path.boundingRect.width - side) < 0.01 && abs(path.boundingRect.height - side) < 0.01)
                for (x, y) in [(0.2, 0.25), (0.8, 0.25), (0.2, 0.75), (0.8, 0.75)] { precondition(path.contains(CGPoint(x: x * side, y: y * side))) }
                precondition(!path.contains(CGPoint(x: side * 0.2, y: side * 0.5)) && path.contains(CGPoint(x: 0.3, y: 0.3)) == !lean, "straight, or leaning away")
            }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("logos-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try! Data("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 8 8\" width=\"8\" height=\"8\"><path d=\"M0 0h8v8H0z\"/></svg>".utf8).write(to: folder.appendingPathComponent("windows10.svg"))
        TaskbarLogo.folder = folder
        precondition(TaskbarLogo.windows10.picture?.isTemplate == true && TaskbarLogo.windows11.picture == nil)
    }

    /// Panels slide up from behind the bar, so nothing may shine through it.
    static func surfaces() {
        for (id, taskbar) in styles {
            for dark in [false, true] { precondition(taskbar.theme.tint(isDark: dark).opacity >= 0.7, "\(id)") }
            let style = taskbar.theme.badge("7", height: 14), many = taskbar.theme.badge("1200", height: 14)
            precondition(style.size.width == 14 && many.size.width > 14 && many.size.width < 40)
        }
    }

    /// The second time, Start has everything in its first frame.
    static func startCache() {
        let pictures = ItemPictures(side: 16, scale: 1, appearance: NSAppearance(named: .aqua)!), dark = ItemPictures(side: 16, scale: 1, appearance: NSAppearance(named: .darkAqua)!)
        let picture = ItemCell(item("Kiln")).picture
        precondition(StartCache.picture(picture, like: pictures) == nil)
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { _ in true }.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        StartCache.keep(image, for: picture, like: pictures)
        precondition(StartCache.picture(picture, like: pictures) != nil && StartCache.picture(picture, like: dark) == nil, "light and dark icons differ")
        StartCache.apps = [item("Kiln"), item("Loom")]
        let model = StartModel(pins: [], shape: Windows11Start.shape, pictures: pictures, close: {})
        precondition(model.apps.map(\.name) == ["Kiln", "Loom"], "before anything is loaded")
        StartCache.apps = []
        StartCache.files = []
    }

    static func item(_ name: String) -> FolderItem { FolderItem(url: URL(fileURLWithPath: "/Applications/\(name).app"), name: name) }

    static func model(_ shape: StartShape, close: @escaping () -> Void = {}, sessions: SessionCommand.System = .live) -> StartModel {
        let pins = (0..<8).map { DockPin(kind: .app, name: "Pin \($0)", url: URL(fileURLWithPath: "/Applications/Pin \($0).app"), bundleID: "pin.\($0)") }
        let model = StartModel(pins: pins + [DockPin(kind: .folder, name: "Folder", url: URL(fileURLWithPath: "/tmp"))], shape: shape,
                               pictures: ItemPictures(side: 16, scale: 1, appearance: NSAppearance(named: .aqua)!), close: close, sessions: sessions)
        model.take(apps: ["Atlas", "Brush", "Calendar", "Camera Roll", "Notes", "Voice Memos"].map(item))
        model.take(files: ["Canals.pdf", "Letter.txt", "Notes on boats.md"].map { RecentFile(url: URL(fileURLWithPath: "/Users/sam/" + $0), name: $0, used: Date(), type: .plainText) })
        return model
    }

    static func start() {
        var closed = 0
        let model = model(Windows11Start.shape) { closed += 1 }
        precondition(model.pinned.count == 8 && model.selected == nil, "folders are not apps, and Return does nothing until something is chosen")
        model.query = "ca"
        precondition(model.results.map(\.name) == ["Calendar", "Camera Roll", "Canals.pdf"], "\(model.results.map(\.name))")
        precondition(model.isSelected(0, 0), "Return opens the best match")
        model.query = "notes"
        precondition(model.results.map(\.name) == ["Notes", "Notes on boats.md"])
        model.query = "zzzz"
        precondition(model.results.isEmpty && model.selected == nil)
        model.query = "  "
        precondition(!model.isSearching)
        model.page = .allApps
        model.query = "x"
        // Esc goes back one step at a time.
        model.cancel(); precondition(model.query.isEmpty && model.page == .allApps && closed == 0)
        model.cancel(); precondition(model.page == .home && closed == 0)
        model.cancel(); precondition(closed == 1)
        let now = Date(), file = RecentFile(url: URL(fileURLWithPath: "/a"), name: "a", used: now.addingTimeInterval(-7200), type: .data)
        precondition(file.age(at: now, locale: Locale(identifier: "en_US")).hasPrefix("2 hr"))
        precondition(RecentFile(url: file.url, name: "a", used: now, type: .data).age(at: now) == "Just now")
        precondition(RecentFiles.isShown("/Users/sam/Papers/a.pdf") && !RecentFiles.isShown("/Users/sam/Library/Caches/a.pdf") && !RecentFiles.isShown("/Users/sam/.git/a.txt"))
    }

    static func arrowKeys() {
        let model = model(Windows11Start.shape)
        func go(_ moves: StartModel.Direction...) -> StartModel.Selection? { moves.forEach(model.move); return model.selected }
        precondition(go(.down) == .init(group: 0, index: 0))
        precondition(go(.right, .right) == .init(group: 0, index: 2) && go(.down) == .init(group: 0, index: 7), "the second row is shorter")
        precondition(go(.down) == .init(group: 1, index: 0) && go(.right) == .init(group: 1, index: 1) && go(.down) == .init(group: 1, index: 2) && go(.down) == .init(group: 1, index: 2))
        for _ in 0..<9 { model.move(.up); model.move(.left) }
        precondition(model.selected == .init(group: 0, index: 0), "never leaves the menu")
        // Windows 10: a list with tiles beside it.
        let ten = self.model(Windows10Start.shape)
        for _ in 0..<4 { ten.move(.down) }
        precondition(ten.selected == .init(group: 1, index: 0), "from the files on to the apps")
        ten.move(.right); precondition(ten.selected == .init(group: 2, index: 0))
        ten.move(.right); ten.move(.down); precondition(ten.selected == .init(group: 2, index: 4))
        ten.move(.left); ten.move(.left); precondition(ten.selected == .init(group: 1, index: 0), "\(ten.selected!)")
        for _ in 0..<20 { ten.move(.down) }
        precondition(ten.selected == .init(group: 1, index: 5), "down stays in the list")
    }

    static func letters() {
        let apps = ["1Tool", "2Tool", "Atlas", "Écran", "Echo", "Zoom", "電卓"].map { StartItem.app(ItemCell(item($0)), key: nil) }
        let sections = StartLetters.sections(apps)
        precondition(sections.map(\.letter).prefix(3) == ["0–9", "A", "E"] && sections[2].entries.map(\.index) == [3, 4], "\(sections.map(\.letter))")
        precondition(sections.flatMap(\.entries).count == apps.count && Set(sections.map(\.letter)).count == sections.count)
    }

    static func fourCC(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }

    /// The wiring only. Nothing here locks, sleeps or restarts anything.
    static func session() {
        var done: [String] = []
        let system = SessionCommand.System(lock: { done.append("lock") }, sleep: { done.append("sleep") }, ask: { done.append("ask \($0)") })
        SessionCommand.allCases.forEach { $0.run(on: system) }
        precondition(done == ["lock", "sleep", "ask \(fourCC("rrst"))", "ask \(fourCC("rsdn"))"], "restart and shut down only ask for macOS's own dialog")
        let event = SessionCommand.event(SessionCommand.showRestartDialog)
        precondition(event.eventClass == fourCC("aevt") && event.eventID == fourCC("rrst"))
        var closed = 0
        let model = model(Windows11Start.shape, close: { closed += 1 }, sessions: system)
        precondition(model.powerMenu.items.filter { !$0.isSeparatorItem }.map(\.title) == ["Lock Screen", "Sleep", "Restart…", "Shut Down…"])
        done = []
        model.run(.sleep)
        precondition(done == ["sleep"] && closed == 1, "Start closes first")
        precondition(ShowDesktop.send != nil, "macOS still has the call behind Show Desktop")
        precondition(!StartShortcut().isOn && !DockPreferences(store: nil).startShortcut, "off until the user turns it on")
    }

    static func settings() {
        let name = "BetterDockTaskbarTests.\(ProcessInfo.processInfo.processIdentifier)", store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        let preferences = DockPreferences(store: store)
        precondition(preferences.style == .mac, "the Dock is the default")
        preferences.style = .windows11
        preferences.iconSize = 80
        preferences.edgeGap = 20
        let again = DockPreferences(store: store), options = again.barOptions(for: [])
        precondition(again.style == .windows11 && options.iconSize == Taskbar.windows11.icon && options.edgeGap == nil, "the Dock's size and distance stay the Dock's")
        // The gallery changes to a taskbar and back without touching the Dock's size or side.
        again.edge = .left
        again.apply(DockLook())
        precondition(again.style == .mac && again.barOptions(for: []).iconSize == 80 && again.edge == .left)
        for (id, _) in styles {
            again.apply(DockLook.original(of: id))
            precondition(again.style == id && !again.isUnsaved && again.runningMark == .line && again.edge == .left)
        }
        store.set(Data("\"hologram\"".utf8), forKey: "dock.style")
        precondition(DockPreferences(store: store).style == .mac, "a style from another version falls back to the Dock")
    }
}
