import AppKit

@main struct ModelTests {
    static func app(_ name: String, _ id: String) -> DockPin {
        DockPin(id: "pin-" + name, kind: .app, name: name, url: URL(fileURLWithPath: "/Applications/\(name).app"), bundleID: id)
    }
    static func running(_ pid: pid_t, _ id: String, _ name: String = "App") -> RunningApp {
        RunningApp(pid: pid, bundleID: id, url: nil, name: name)
    }
    static func window(_ pid: pid_t, _ number: Int, minimized: Bool = false, hidden: Bool = false,
                       fullscreen: Bool = false, here: Bool = true) -> WindowInfo {
        WindowInfo(id: "\(pid):\(number)", pid: pid, windowID: CGWindowID(number), bundleID: "x", appName: "X", title: "",
                   frame: .zero, isMinimized: minimized, isHidden: hidden, isFullscreen: fullscreen, isOnCurrentSpace: here)
    }

    static func main() throws {
        grouping()
        clicks()
        launching()
        order()
        try appleLayout()
        try saving()
        layout()
        print("Model tests passed")
    }

    static func grouping() {
        let pins = [AppleLayout.finder, app("Atlas", "com.example.atlas"), app("Atlas copy", "COM.EXAMPLE.ATLAS"),
                    DockPin(id: "f", kind: .folder, name: "Papers", url: URL(fileURLWithPath: "/tmp/Papers"))]
        let tiles = DockTiles.build(
            pins: pins, widgets: [.clock],
            running: [running(1, "com.apple.finder"), running(2, "com.example.atlas"), running(3, "com.example.brush"),
                      running(4, "com.example.atlas"), running(5, ""), running(6, "")],
            recent: [4, 3, 2], front: 4, badges: ["com.example.brush": "7"])
        precondition(tiles.map(\.id) == ["app:com.apple.finder", "app:com.example.atlas", "app:com.example.brush",
                                         "app:pid:5", "app:pid:6", "separator", "widget:clock", "separator:widgets", "f", "trash"],
                     "one tile per app, in order, and apps without a bundle ID stay apart")
        let atlas = tiles[1]
        precondition(atlas.pids == [4, 2] && atlas.isActive && !tiles[2].isActive, "most recent instance first")
        precondition(tiles[2].badge == "7" && atlas.badge == nil)
        precondition(DockTiles.build(pins: pins, widgets: [], running: [])[1].isRunning == false)
    }

    static func clicks() {
        func decide(_ pids: [pid_t], _ windows: [WindowInfo], previewed: Int? = nil, front: pid_t? = nil,
                    preview: ClickAction.Preview = .closed, minimizes: Bool = true) -> ClickAction {
            ClickAction.decide(pids: pids, windows: windows, previewed: previewed ?? windows.count, front: front, preview: preview,
                               minimizes: minimizes)
        }
        precondition(decide([], []) == .launch)
        precondition(decide([7, 8], []) == .activate(7), "running without a window: reopen the recent instance")

        // One window.
        precondition(decide([7], [window(7, 1)]) == .focus("7:1"))
        precondition(decide([7], [window(7, 1)], front: 9, preview: .byHovering) == .focus("7:1"), "hovering first changes nothing")
        precondition(decide([7], [window(7, 1)], front: 7) == .minimize("7:1"))
        precondition(decide([7], [window(7, 1)], front: 7, preview: .byHovering) == .minimize("7:1"))
        precondition(decide([7], [window(7, 1, minimized: true)], front: 7) == .focus("7:1"))
        precondition(decide([7], [window(7, 1, hidden: true)], front: 7) == .focus("7:1"))
        precondition(decide([7], [window(7, 1, here: false)], front: 7) == .focus("7:1"))
        // In front and not to be minimized: something still happens.
        precondition(decide([7], [window(7, 1)], front: 7, minimizes: false) == .showPreview)
        precondition(decide([7], [window(7, 1)], front: 7, preview: .byClick, minimizes: false) == .closePreview)
        precondition(decide([7], [window(7, 1, fullscreen: true)], front: 7) == .showPreview)

        // Several windows, app not in front: always the one used last, preview or not.
        let two = [window(7, 2), window(7, 1)]
        for preview in [ClickAction.Preview.closed, .byHovering, .byClick] {
            precondition(decide([7], two, front: 9, preview: preview) == .focus("7:2"))
        }
        // In front: the window in front goes away, and the next click takes the next one.
        for preview in [ClickAction.Preview.closed, .byHovering, .byClick] {
            precondition(decide([7], two, front: 7, preview: preview) == .minimize("7:2"))
        }
        precondition(decide([7], [window(7, 2, minimized: true), window(7, 1)], front: 7) == .minimize("7:1"))
        // Whichever instances they belong to.
        precondition(decide([7, 8], [window(8, 1), window(7, 1)], front: 8) == .minimize("8:1"))
        // Not to be minimized: the preview opens, one opened by hovering stays, one opened by a click closes.
        precondition(decide([7], two, front: 7, minimizes: false) == .showPreview)
        precondition(decide([7], two, front: 7, preview: .byHovering, minimizes: false) == .showPreview)
        precondition(decide([7], two, front: 7, preview: .byClick, minimizes: false) == .closePreview)

        // Clicked again at once, before macOS and the window list know about the first click.
        func again(_ windows: [WindowInfo], _ id: WindowInfo.ID, front: pid_t? = 9, isBehind: Bool = false, minimizes: Bool = true) -> ClickAction {
            ClickAction.decide(pids: [7], windows: windows, previewed: windows.count, front: front, preview: .closed, minimizes: minimizes,
                               isBehind: isBehind, justOpened: id)
        }
        precondition(again([window(7, 1)], "7:1") == .minimize("7:1"), "the app in front is still the old one")
        precondition(again([window(7, 1)], "7:1", front: 7, isBehind: true) == .minimize("7:1"), "the order of the windows is still the old one")
        precondition(again(two, "7:1") == .minimize("7:1"), "the one that was asked for")
        precondition(again([window(7, 1, hidden: true)], "7:1") == .minimize("7:1"))
        precondition(again([window(7, 1, minimized: true)], "7:1") == .focus("7:1"), "still on its way out of the Dock")
        precondition(again([window(7, 1)], "7:1", minimizes: false) == .focus("7:1"))
        precondition(again([window(7, 1)], "7:9") == .focus("7:1"), "that window is gone")
        // And clicked again at once after it was put away: it comes back, whatever the list still says.
        for state in [window(7, 2), window(7, 2, minimized: true)] {
            let action = ClickAction.decide(pids: [7], windows: [state, window(7, 1)], previewed: 2, front: 7, preview: .closed, minimizes: true, justMinimized: "7:2")
            precondition(action == .focus("7:2"))
        }
        precondition(decide([8, 7], [window(7, 1)]) == .focus("7:1"), "a second instance without windows doesn't get in the way")

        // The window used last is minimized, another one is open.
        precondition(decide([7], [window(7, 1, minimized: true), window(7, 2)], front: 9) == .focus("7:2"))
        // All minimized, whether or not previews show such windows.
        let away = [window(7, 2, minimized: true), window(7, 1, minimized: true)]
        precondition(decide([7], away, previewed: 0, front: 7) == .focus("7:2"))
        precondition(decide([7], away, previewed: 2, front: 7) == .focus("7:2"))
        // Previews off or the app ignored: like an app with one window.
        precondition(decide([7], two, previewed: 0, front: 7) == .minimize("7:2"))
        precondition(decide([7], two, previewed: 0, front: 7, minimizes: false) == .focus("7:2"))
        // Hidden with several windows.
        precondition(decide([7], [window(7, 1, hidden: true), window(7, 2, hidden: true)], front: 9) == .focus("7:1"))
    }

    static func launching() {
        precondition(!LaunchRetry.isWorthIt(attempt: 0, wasRunning: false, failed: true, gotQuittingCopy: false), "cancelled means cancelled")
        precondition(LaunchRetry.isWorthIt(attempt: 0, wasRunning: true, failed: true, gotQuittingCopy: false))
        precondition(LaunchRetry.isWorthIt(attempt: 3, wasRunning: false, failed: false, gotQuittingCopy: true))
        precondition(!LaunchRetry.isWorthIt(attempt: 4, wasRunning: true, failed: true, gotQuittingCopy: true))
        precondition(!LaunchRetry.isWorthIt(attempt: 0, wasRunning: true, failed: false, gotQuittingCopy: false))
    }

    static func order() {
        let a = app("A", "a"), b = app("B", "b"), c = app("C", "c")
        let folder = DockPin(id: "f", kind: .folder, name: "F", url: URL(fileURLWithPath: "/tmp"))
        let pins = [AppleLayout.finder, a, b, folder]
        func names(_ pins: [DockPin]) -> String { pins.map(\.name).joined(separator: " ") }
        precondition(names(DockTiles.place(b, before: a.id, in: pins)) == "Finder B A F")
        precondition(names(DockTiles.place(a, before: nil, in: pins)) == "Finder B A F")
        precondition(names(DockTiles.place(c, before: nil, in: pins)) == "Finder A B C F", "apps stay before folders")
        precondition(names(DockTiles.place(c, before: folder.id, in: pins)) == "Finder A B C F")
        precondition(names(DockTiles.place(folder, before: a.id, in: pins)) == "Finder A B F")
        precondition(names(DockTiles.place(a, before: a.id, in: pins)) == names(pins))
        precondition(names(DockTiles.place(a, before: AppleLayout.finder.id, in: pins)) == "Finder A B F", "Finder stays first")
    }

    static func appleLayout() throws {
        func file(_ path: String, _ id: String? = nil, type: String = "file-tile", _ more: [String: Any] = [:]) -> [String: Any] {
            var data: [String: Any] = ["file-label": (path as NSString).lastPathComponent, "file-data": ["_CFURLString": "file://" + path]]
            data["bundle-identifier"] = id
            return ["tile-type": type, "tile-data": data.merging(more) { $1 }]
        }
        let pins = AppleLayout.pins(
            apps: [file("/Applications/Brush.app/", "com.example.brush"), ["tile-type": "small-spacer-tile", "tile-data": [String: Any]()],
                   file("/Applications/Gone.app/", "com.example.gone"), file("/Applications/Atlas.app/", "com.example.atlas"),
                   file("/Applications/Brush.app/", "com.example.brush")],
            others: [file("/Volumes/Old/Applications", type: "directory-tile"),
                     file("/Users/sam/Papers/", type: "directory-tile", ["showas": 3, "arrangement": 2, "displayas": 0])],
            exists: { !$0.path.contains("Gone") && !$0.path.contains("Volumes") })
        precondition(pins.map(\.kind) == [.app, .app, .spacer, .app, .folder, .folder])
        precondition(pins[1].name == "Brush.app" && pins[3].bundleID == "com.example.atlas")
        precondition(pins[4].url?.path == "/Applications" && pins[4].look.view == .apps)
        precondition(pins[5].look == FolderLook(view: .list, tile: .stack, sort: .dateAdded))

        // Version 1 invented a shelf, Downloads, Trash and Safari. The user's own folder survives.
        let mine = DockPin(kind: .folder, name: "Work", url: URL(fileURLWithPath: "/Users/sam/Work"))
        let old = [AppleLayout.finder, app("Safari", "com.apple.Safari"), DockPin(kind: .stack, name: "File Shelf"),
                   DockPin(kind: .folder, name: "Downloads", url: URL(fileURLWithPath: "/Users/sam/Downloads")),
                   DockPin(kind: .folder, name: "Trash", url: URL(fileURLWithPath: "/Users/sam/.Trash")), mine]
        precondition(DockPreferences.migrated(old: old, apple: pins).map(\.id) == pins.map(\.id) + [mine.id])
    }

    static func saving() throws {
        let name = "BetterDockModelTests.\(ProcessInfo.processInfo.processIdentifier)"
        let store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        let preferences = DockPreferences(store: store)
        preferences.pins = [app("Atlas", "a"), DockPin(id: "f", kind: .folder, name: "F", look: FolderLook(view: .fan))]
        preferences.edge = .left
        preferences.iconSize = 64
        let again = DockPreferences(store: store)
        precondition(again.pins == preferences.pins && again.edge == .left && again.iconSize == 64)
        // One unknown item from another version must not cost the rest.
        store.set(Data(#"[{"kind":"hologram","id":"x"},{"kind":"app","id":"y","name":"Y","bundleID":"y"}]"#.utf8), forKey: "dock.layout")
        precondition(DockPreferences(store: store).pins.map(\.id) == ["y"])
    }

    static func layout() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982), area = CGRect(x: 0, y: 0, width: 1512, height: 949)
        func make(_ apps: Int, _ edge: DockEdge = .bottom) -> BarLayout {
            var tiles: [(id: String, kind: DockTile.Kind)] = (0..<apps).map { ("a\($0)", .app) }
            tiles += [("separator", .separator), ("f", .folder), ("trash", .trash)]
            return BarLayout(tiles: tiles, screen: screen, area: area, edge: edge, style: .mac)
        }
        // Apple's own bar with 17 apps: 193.5, 5, 1125 x 73.
        let apple = make(17)
        precondition(abs(apple.bar.minX - 193.5) < 1 && abs(apple.bar.width - 1125) < 1.5, "\(apple.bar)")
        precondition(apple.bar.minY == 5 && apple.bar.height == 73)
        precondition(apple.usable(in: area).minY == 79, "Apple leaves windows everything above 79")

        for edge in DockEdge.allCases {
            let layout = make(12, edge)
            for (a, b) in zip(layout.slots, layout.slots.dropFirst()) {
                let gap = edge.isHorizontal ? b.frame.minX - a.frame.maxX : a.frame.minY - b.frame.maxY
                precondition(abs(gap) < 0.001, "no dead space between tiles")
            }
            for slot in layout.slots {
                precondition(layout.slot(at: CGPoint(x: slot.frame.midX, y: slot.frame.midY))?.id == slot.id)
            }
            precondition(area.contains(layout.bar))
        }
        // At the very edge of the screen, below the bar.
        let first = apple.slots[0]
        precondition(apple.slot(at: CGPoint(x: first.frame.midX, y: 0))?.id == first.id)
        precondition(apple.slot(at: CGPoint(x: first.frame.midX, y: apple.bar.maxY + 8)) == nil)
        precondition(apple.insertion(at: CGPoint(x: first.frame.minX + 2, y: 30)) == 0)
        precondition(apple.insertion(at: CGPoint(x: first.frame.maxX - 2, y: 30)) == 1)

        // Opening a gap under the pointer must not move the place it stands for.
        let point = CGPoint(x: apple.slots[2].frame.midX - 5, y: 30)
        var tiles = apple.slots.map { (id: $0.id, kind: $0.kind) }
        tiles.insert(("gap", .app), at: apple.insertion(at: point))
        precondition(apple.with(tiles).insertion(at: point, ignoring: "gap") == 2)

        // Far too many apps: smaller icons, still on screen.
        let crowded = make(60)
        precondition(crowded.metrics.icon < 53 && crowded.bar.width <= 1502 && crowded.bar.width > 1300)
    }
}
