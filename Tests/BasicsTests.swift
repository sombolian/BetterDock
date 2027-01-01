import AppKit

@main struct BasicsTests {
    static func main() {
        fullScreen()
        finder()
        covered()
        modifiers()
        drops()
        attention()
        bar()
        calendar()
        try! kept()
        print("Basics tests passed")
    }

    static func fullScreen() {
        let main = FullScreenWatch.Screen(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982))
        let side = FullScreenWatch.Screen(id: 2, frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080))
        func window(_ frame: CGRect) -> WindowInfo {
            WindowInfo(id: "1:1", pid: 1, windowID: 1, bundleID: "", appName: "", title: "", frame: frame)
        }
        func filled(_ screens: [FullScreenWatch.Screen], _ spaces: Set<CGDirectDisplayID> = [],
                    _ options: NSApplication.PresentationOptions = [], _ windows: [WindowInfo] = []) -> Set<CGDirectDisplayID> {
            FullScreenWatch.filled(screens: screens, fullSpaces: spaces, options: options, frontWindows: windows)
        }
        precondition(filled([main]).isEmpty)
        // A full-screen Space, on its own display only.
        precondition(filled([main], [1]) == [1])
        precondition(filled([main, side], [2]) == [2])
        precondition(filled([main], [7]).isEmpty, "a display that is gone")
        // Going full screen is announced before the Space changes.
        precondition(filled([main], [], [.fullScreen, .autoHideMenuBar]) == [1])
        precondition(filled([main], [], [.hideDock, .hideMenuBar]) == [1])
        precondition(filled([main, side], [], [.fullScreen], [window(CGRect(x: 1600, y: 50, width: 900, height: 700))]) == [2])
        precondition(filled([main, side], [], [.fullScreen]).isEmpty, "no idea which display: leave both alone")
        // A borderless game is a window as large as the screen. A zoomed one stops at the menu bar.
        precondition(filled([main], [], [], [window(main.frame)]) == [1])
        precondition(filled([main], [], [], [window(CGRect(x: 0, y: 33, width: 1512, height: 949))]).isEmpty)
        precondition(filled([main], [], [], [window(CGRect(x: 0, y: 33, width: 1512, height: 870))]).isEmpty)
        // Hiding only the menu bar is no reason to go.
        precondition(filled([main], [], [.autoHideMenuBar]).isEmpty)
        // Without a menu bar a zoomed window is as large as the screen too. A game's can't be resized.
        var bare = main
        bare.hasMenuBar = false
        var zoomed = window(main.frame)
        precondition(filled([bare], [], [], [zoomed]).isEmpty)
        zoomed.isResizable = false
        precondition(filled([bare], [], [], [zoomed]) == [1])
    }

    static func finder() {
        precondition(FinderStart.needsWindow(bundleID: "com.apple.finder", openedFiles: false))
        precondition(!FinderStart.needsWindow(bundleID: "com.apple.finder", openedFiles: true))
        precondition(!FinderStart.needsWindow(bundleID: "com.apple.Safari", openedFiles: false))
        func step(_ ready: Bool, _ window: Bool, _ asked: Int, _ time: TimeInterval, gone: Bool = false) -> FinderStart.Step {
            FinderStart.step(ready: ready, hasWindow: window, asked: asked, elapsed: time, isGone: gone)
        }
        precondition(step(false, false, 0, 0.2) == .wait)
        precondition(step(true, false, 0, 0.6) == .ask)
        precondition(step(true, false, 1, 0.9) == .wait)
        precondition(step(true, false, 1, 1.7) == .ask, "the first request came too early")
        precondition(step(true, false, 2, 3) == .wait, "never a third window")
        precondition(step(true, true, 1, 1) == .done)
        precondition(step(true, false, 2, 6.1) == .done)
        precondition(step(false, false, 0, 1, gone: true) == .done)
    }

    /// Finder is in front after a click on the desktop, its window behind another
    /// app's. A click on Finder has to show that window, not minimize it unseen.
    static func covered() {
        func window(_ pid: pid_t, _ id: CGWindowID, _ frame: CGRect) -> WindowInfo {
            WindowInfo(id: "\(pid):\(id)", pid: pid, windowID: id, bundleID: "", appName: "", title: "", frame: frame)
        }
        let mine = window(1, 10, CGRect(x: 100, y: 100, width: 800, height: 600))
        let over = CGRect(x: 0, y: 33, width: 1512, height: 870), beside = CGRect(x: 895, y: 100, width: 500, height: 600)
        func isCovered(_ order: [(id: CGWindowID, frame: CGRect)], _ others: Set<CGWindowID> = [20]) -> Bool {
            ClickAction.isCovered(mine, order: order, others: others)
        }
        precondition(isCovered([(20, over), (10, mine.frame)]))
        precondition(!isCovered([(10, mine.frame), (20, over)]), "it is the one on top")
        precondition(!isCovered([(20, beside), (10, mine.frame)]), "side by side, a few points of overlap hide nothing")
        precondition(!isCovered([(99, over), (10, mine.frame)]), "an invisible overlay is not a window")
        precondition(!isCovered([(20, CGRect(x: 100, y: 100, width: 300, height: 200)), (10, mine.frame)]), "a small window on top leaves it in view")

        func decide(_ windows: [WindowInfo], isBehind: Bool) -> ClickAction {
            ClickAction.decide(pids: [1], windows: windows, previewed: windows.count, front: 1, preview: .closed, minimizes: true, isBehind: isBehind)
        }
        precondition(decide([mine], isBehind: true) == .focus("1:10"))
        precondition(decide([mine], isBehind: false) == .minimize("1:10"))
        precondition(decide([mine, window(1, 11, over)], isBehind: true) == .focus("1:10"), "no preview first")
        precondition(decide([], isBehind: true) == .activate(1), "desktop only: Finder opens a window")
    }

    static func modifiers() {
        precondition(ClickModifier([]) == .none)
        precondition(ClickModifier(.command) == .reveal)
        precondition(ClickModifier(.option) == .hidesPrevious)
        precondition(ClickModifier([.command, .option]) == .hidesOthers)
        precondition(ClickModifier(.shift) == .newInstance)
        precondition(ClickModifier([.capsLock, .function]) == .none)
    }

    static func drops() {
        let finder: NSDragOperation = [.copy, .link, .generic, .move, .delete]
        func operation(_ kind: DockTile.Kind, _ allowed: NSDragOperation, sameDisk: Bool = true) -> NSDragOperation {
            DropRule.operation(on: kind, allowed: allowed, isSameDisk: sameDisk)
        }
        precondition(operation(.folder, finder) == .move)
        precondition(operation(.folder, finder, sameDisk: false) == .copy)
        precondition(operation(.folder, .copy) == .copy, "Option in Finder, or a file that belongs to another app: never moved")
        precondition(operation(.app, finder) == .generic && operation(.app, .copy) == .copy, "a browser only hands out copies")
        precondition(operation(.app, .move).isEmpty, "opening a file must not make its owner delete it")
        precondition(operation(.trash, finder) == .delete && operation(.trash, .copy).isEmpty)
        precondition(operation(.stack, .link) == .link && operation(.separator, finder).isEmpty)
        precondition((0.3...2).contains(SpringLoading.delay))
    }

    /// The real thing: this process, which has no tile, window or focus, asks for attention.
    static func attention() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let watch = AttentionWatch()
        var heard: [Bool] = []
        watch.onChange = { if $0 == getpid() { heard.append($1) } }
        watch.start()
        func wait(_ seconds: TimeInterval, until done: () -> Bool) {
            let end = Date().addingTimeInterval(seconds)
            while !done(), Date() < end {
                if let event = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05), inMode: .default, dequeue: true) { app.sendEvent(event) }
            }
        }
        wait(0.3) { false }
        let request = app.requestUserAttention(.criticalRequest)
        wait(3) { heard == [true] }
        app.cancelUserAttentionRequest(request)
        wait(3) { heard == [true, false] }
        precondition(heard == [true, false], "macOS no longer announces it: \(heard)")
    }

    static func pin(_ name: String, _ kind: DockPin.Kind) -> DockPin {
        DockPin(id: name, kind: kind, name: name, url: URL(fileURLWithPath: "/tmp/" + name), bundleID: kind == .app ? name : "")
    }

    /// What the bar asks for, noted down instead of done.
    final class Notes: BarActions {
        var asked = 0
        var opened: [(tile: String, copies: Bool)] = []
        var inserted: [String?] = []
        var sprung: [String] = []
        func press(_ tile: DockTile) {}
        var clicked: [String] = []
        func click(_ tile: DockTile, in bar: BarView, flags: NSEvent.ModifierFlags) { clicked.append(tile.name) }
        func newInstance(_ tile: DockTile) {}
        func showMenu(for tile: DockTile?, in bar: BarView, event: NSEvent?) {}
        func pointer(on tile: DockTile?, in bar: BarView) {}
        func drop(_ urls: [URL], on tile: DockTile, allowed: NSDragOperation) -> NSDragOperation {
            asked += 1
            return tile.kind == .folder ? DropRule.operation(on: .folder, allowed: allowed, isSameDisk: true) : []
        }
        func open(_ urls: [URL], with tile: DockTile, copies: Bool) { opened.append((tile.name, copies)) }
        func springOpen(_ tile: DockTile, in bar: BarView) { sprung.append(tile.name) }
        func insert(_ urls: [URL], before pin: String?, appSide: Bool) { inserted.append(pin) }
        func move(_ tile: DockTile, before next: DockTile?) {}
        func place(_ divider: DockPin, before pin: String?, behind: Bool) {}
        func remove(_ tile: DockTile) {}
        func canRemove(_ tile: DockTile) -> Bool { tile.pin != nil }
    }

    static func bar() {
        let pins = [AppleLayout.finder, pin("a", .app), pin("b", .app), pin("papers", .folder), pin("music", .folder)]
        let tiles = DockTiles.build(pins: pins, widgets: [.clock], running: [RunningApp(pid: 5, bundleID: "z", url: nil, name: "z")])
        precondition(tiles.map(\.name) == ["Finder", "a", "b", "z", "", "Clock", "", "papers", "music", "Trash"])
        func next(_ id: String, at index: Int) -> String? {
            let tile = tiles.first { $0.name == id }!
            return DockTiles.next(of: tile, at: index, in: tiles.filter { $0.id != tile.id })?.name
        }
        precondition(next("music", at: 4) == "papers", "in front of the widgets is in front of the first folder, not at the end")
        precondition(next("papers", at: 8) == nil, "last, before the Trash")
        precondition(next("b", at: 1) == "a" && next("z", at: 1) == "a" && next("a", at: 3) == nil)
        precondition(next("Clock", at: 5) == nil)
        precondition(DockTiles.folder(of: "/tmp/music/song.mp3", in: tiles)?.name == "music")
        precondition(DockTiles.folder(of: "/tmp/music/live/song.mp3", in: tiles) == nil)

        dragging(tiles)
    }

    /// A drag from another app, on a pasteboard of its own.
    final class Dragged: NSObject, NSDraggingInfo {
        var draggingSourceOperationMask: NSDragOperation
        var draggingLocation = NSPoint.zero
        let draggingPasteboard = NSPasteboard.withUniqueName()
        let draggingSequenceNumber: Int
        var draggingDestinationWindow: NSWindow?
        var draggedImageLocation = NSPoint.zero
        var draggedImage: NSImage?
        var draggingSource: Any?
        var draggingFormation = NSDraggingFormation.default
        var animatesToDestination = false
        var numberOfValidItemsForDrop = 1
        var springLoadingHighlight = NSSpringLoadingHighlight.none
        init(_ number: Int, _ objects: [NSPasteboardWriting], _ allowed: NSDragOperation) {
            draggingSequenceNumber = number
            draggingSourceOperationMask = allowed
            super.init()
            draggingPasteboard.writeObjects(objects)
        }
        deinit { draggingPasteboard.releaseGlobally() }
        func slideDraggedImage(to screenPoint: NSPoint) {}
        func resetSpringLoading() {}
        func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions = [], for view: NSView?, classes: [AnyClass],
                                    searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
                                    using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
    }

    /// The view on its own, in a window that is never put on screen.
    static func dragging(_ tiles: [DockTile]) {
        let area = CGRect(x: 0, y: 0, width: 1512, height: 200)
        let layout = BarLayout(tiles: tiles.map { ($0.id, $0.kind) }, screen: area, area: area, edge: .bottom, style: .mac)
        let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let view = BarView(frame: area), notes = Notes(), preferences = DockPreferences(store: nil)
        window.contentView = view
        view.actions = notes
        view.show(tiles, layout: layout, origin: .zero, preferences: preferences, trashIsFull: false, animated: false)

        func point(_ name: String, at share: CGFloat = 0.5) -> NSPoint {
            let frame = view.layout!.slot(tiles.first { $0.name == name }!.id)!.frame
            return NSPoint(x: frame.minX + frame.width * share, y: frame.midY)
        }
        func wait(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        let file = URL(fileURLWithPath: "/etc/hosts") as NSURL, shown = tiles.map(\.id)

        // Clicks as the mouse sends them. macOS numbers the quick ones: 1, 2, 3.
        func click(_ name: String, times: Int) -> Int {
            notes.clicked = []
            for number in 1...times {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    let event = NSEvent.mouseEvent(with: type, location: point(name), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                   windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: number, pressure: 1)!
                    type == .leftMouseDown ? view.mouseDown(with: event) : view.mouseUp(with: event)
                }
            }
            precondition(notes.clicked.allSatisfy { $0 == name })
            return notes.clicked.count
        }
        precondition(click("a", times: 1) == 1)
        precondition(click("a", times: 2) == 2, "the second click of a quick pair turns a window round")
        precondition(click("z", times: 5) == 5, "none is lost, however fast they come")
        precondition(click("papers", times: 2) == 1, "a double-click must not close the folder it has just opened")
        preferences.clicksWithoutWaiting = false
        precondition(click("a", times: 2) == 1, "as in Apple's Dock, when the user prefers that")
        preferences.clicksWithoutWaiting = true

        // From an app that only hands out copies, moving over the same tile.
        let mail = Dragged(1, [file], .copy)
        mail.draggingLocation = point("papers")
        for _ in 0..<30 { precondition(view.draggingUpdated(mail) == .copy) }
        precondition(notes.asked == 1, "asked once, not \(notes.asked) times")
        precondition(view.performDragOperation(mail) && notes.opened.map(\.tile) == ["papers"] && notes.opened[0].copies)
        // From Finder it moves.
        let finder = Dragged(2, [file], [.copy, .move, .generic, .link, .delete])
        finder.draggingLocation = point("papers")
        var answer = view.draggingUpdated(finder)
        for _ in 0..<50 where answer.isEmpty { wait(0.02); answer = view.draggingUpdated(finder) } // a busy pasteboard answers late
        precondition(answer == .move, "\(answer.rawValue)")
        precondition(view.performDragOperation(finder) && notes.opened.count == 2 && !notes.opened[1].copies)

        // Between two folders it is kept. In front of the clock means in front of the first folder.
        let kept = Dragged(3, [file], .copy)
        kept.draggingLocation = point("Clock", at: 0.1)
        precondition(view.draggingUpdated(kept) == .copy && view.tiles.count == tiles.count + 1, "a gap opens")
        precondition(view.performDragOperation(kept) && notes.inserted == ["papers"])
        // Nothing came of it. The bar looks as before.
        wait(0.05)
        precondition(view.tiles.map(\.id) == shown)

        // While something is dragged the bar waits, then catches up.
        precondition(view.draggingUpdated(kept) == .copy)
        view.show(Array(tiles.dropLast(2)) + tiles.suffix(1), layout: layout, origin: .zero, preferences: preferences, trashIsFull: false, animated: false)
        precondition(view.tiles.count == tiles.count + 1)
        view.draggingExited(kept)
        wait(0.05)
        precondition(view.tiles.count == tiles.count - 1 && !view.tiles.contains { $0.name == "music" })
        view.show(tiles, layout: layout, origin: .zero, preferences: preferences, trashIsFull: false, animated: false)

        // Held over a running app: once, whether or not it opens such things. Passing by does nothing.
        let text = Dragged(4, ["some words" as NSString], .copy)
        guard SpringLoading.isOn else { return }
        text.draggingLocation = point("z")
        precondition(view.draggingUpdated(text).isEmpty)
        text.draggingLocation = point("a")
        _ = view.draggingUpdated(text)
        wait(SpringLoading.delay + 0.2)
        precondition(notes.sprung.isEmpty, "only passed by, and the other one isn't running")
        text.draggingLocation = point("z")
        for _ in 0..<5 { _ = view.draggingUpdated(text); wait(SpringLoading.delay / 2) }
        precondition(notes.sprung == ["z"])
        // A folder opens too, but not from its edge, where there is room for another one beside it.
        let onEdge = Dragged(5, [file], .copy)
        onEdge.draggingLocation = point("papers", at: 0.1)
        _ = view.draggingUpdated(onEdge)
        wait(SpringLoading.delay + 0.2)
        view.draggingExited(onEdge)
        wait(0.05)
        precondition(notes.sprung == ["z"])
        let inside = Dragged(6, [file], .copy)
        inside.draggingLocation = point("papers")
        for _ in 0..<5 { _ = view.draggingUpdated(inside); wait(SpringLoading.delay / 2) }
        precondition(notes.sprung == ["z", "papers"])
        view.draggingEnded(text)
        precondition(!window.isVisible)
    }

    static func calendar() {
        // Where the private calls exist, the drawing does too, off the main thread and without a trace.
        guard dlopen("/System/Library/PrivateFrameworks/CalendarUIKit.framework/CalendarUIKit", RTLD_LAZY) != nil else { return }
        let look = NSAppearance(named: .aqua)!
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        /// The pixels alone. Containers and row ends hold whatever was in memory.
        func pixels(_ date: Date) -> [UInt8]? {
            autoreleasepool {
                guard let picture = CalendarIcon.draw(date, in: look)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
                let side = 64
                var bytes = [UInt8](repeating: 0, count: side * side * 4)
                CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
                return bytes
            }
        }
        func difference(_ a: [UInt8], _ b: [UInt8]?) -> Int { zip(a, b ?? []).map { abs(Int($0) - Int($1)) }.max() ?? 255 }
        guard let one = pixels(day) else { return }
        for _ in 0..<10 { precondition(difference(one, pixels(day)) < 8, "the same day, the same picture: \(difference(one, pixels(day)))") }
        precondition(difference(one, pixels(day.addingTimeInterval(86_400))) > 100, "another day, another picture")
    }

    /// With real folders, in a place of their own.
    static func kept() throws {
        let files = FileManager.default
        let home = files.temporaryDirectory.appendingPathComponent("BetterDockKept-\(getpid())", isDirectory: true).resolvingSymlinksInPath()
        try files.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: home) }
        func folder(_ path: String) throws -> URL {
            let url = home.appendingPathComponent(path, isDirectory: true)
            try files.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        func same(_ a: URL?, _ b: URL) -> Bool { a?.resolvingSymlinksInPath().path == b.resolvingSymlinksInPath().path }
        let work = try folder("Work"), other = try folder("Other")

        // Saved by an older version: no bookmark, and it still loads.
        let old = #"[{"kind":"folder","id":"w","name":"Work","url":"\#(work.absoluteString)","bundleID":"","look":{"view":"fan","tile":"stack","sort":"name"}}]"#
        var pins = try JSONDecoder().decode([DockPin].self, from: Data(old.utf8))
        precondition(pins[0].bookmark == nil && pins[0].look.view == .fan)
        func look() { let finding = KeptItems.look(for: pins, app: { _ in nil }); precondition(finding.gone.isEmpty); pins = finding.pins }
        look()
        precondition(pins[0].bookmark != nil && pins[0].name == "Work")
        let known = pins
        look()
        precondition(pins == known, "nothing new, nothing written")
        let again = try JSONDecoder().decode([DockPin].self, from: JSONEncoder().encode(pins))
        precondition(again == pins)

        // Renamed, then moved somewhere else and renamed again.
        let projects = home.appendingPathComponent("Projects")
        try files.moveItem(at: work, to: projects)
        look()
        precondition(same(pins[0].url, projects) && pins[0].name == "Projects" && pins[0].id == "w" && pins[0].look.view == .fan, "\(pins[0])")
        let deep = other.appendingPathComponent("עבודה")
        try files.moveItem(at: projects, to: deep)
        pins[0].name = "My own name"
        look()
        precondition(same(pins[0].url, deep) && pins[0].name == "My own name")

        // Another folder in the old place is the one the user sees there.
        // In the Trash, or deleted, it is gone. Put back, it is there again.
        let trash = try folder(".Trash")
        try files.moveItem(at: deep, to: trash.appendingPathComponent("x"))
        precondition(KeptItems.look(for: pins).gone == ["w"] && KeptItems.look(for: pins).pins == pins)
        try files.moveItem(at: trash.appendingPathComponent("x"), to: deep)
        look()
        try files.removeItem(at: deep)
        precondition(KeptItems.look(for: pins).gone == ["w"])

        // Apps are also found by name, but not in the Trash. Links and spaces are never gone.
        let app = DockPin(id: "a", kind: .app, name: "A", url: home.appendingPathComponent("A.app"), bundleID: "com.example.a")
        precondition(KeptItems.look(for: [app], app: { _ in other }).gone.isEmpty)
        precondition(KeptItems.look(for: [app], app: { _ in trash.appendingPathComponent("A.app") }).gone == ["a"])
        precondition(KeptItems.look(for: [app], app: { _ in nil }).gone == ["a"])
        precondition(KeptItems.look(for: [.divider(.line), DockPin(kind: .website, name: "W", url: URL(string: "https://example.com"))]).gone.isEmpty)

        // An app macOS doesn't know is followed like a folder. One it knows is left alone.
        var tool = DockPin(id: "t", kind: .app, name: "Tool", url: try folder("Tool.app"), bundleID: "com.example.tool")
        tool = KeptItems.look(for: [tool], app: { _ in nil }).pins[0]
        try files.moveItem(at: home.appendingPathComponent("Tool.app"), to: other.appendingPathComponent("Tool.app"))
        precondition(KeptItems.look(for: [tool], app: { _ in other }).pins == [tool])
        let moved = KeptItems.look(for: [tool], app: { _ in nil })
        precondition(same(moved.pins[0].url, other.appendingPathComponent("Tool.app")) && moved.pins[0].name == "Tool")
        precondition(KeptItems.isNews(moved, asked: [tool], gone: []) && !KeptItems.isNews(moved, asked: moved.pins, gone: []))
        precondition(KeptItems.isNews(.init(pins: [tool], gone: ["t"]), asked: [tool], gone: []) && !KeptItems.isNews(.init(pins: [tool], gone: ["t"]), asked: [tool], gone: ["t"]))

        // Items in a group are followed as well.
        let note = other.appendingPathComponent("note.txt"), renamed = other.appendingPathComponent("list.txt")
        try Data().write(to: note)
        let group = KeptItems.look(for: [DockPin(id: "g", kind: .stack, name: "G", children: [DockPin(kind: .file, name: "note.txt", url: note)])]).pins
        try files.moveItem(at: note, to: renamed)
        precondition(same(KeptItems.look(for: group).pins[0].children[0].url, renamed))

        // What the user changed while the disk was asked stays as they made it.
        var changed = known
        changed[0].name = "Changed"
        precondition(KeptItems.merge(pins, asked: known, into: changed) == changed && KeptItems.merge(pins, asked: known, into: known) == pins)
        precondition(KeptItems.merge(pins, asked: known, into: []).isEmpty)

        var tile = DockTile(id: "w", kind: .folder, name: "Work", url: work)
        func picture() -> Data? {
            TileIcons.shared.picture(for: tile, side: 48, scale: 2, trashIsFull: false, appearance: NSAppearance(named: .aqua)!)?.dataProvider?.data as Data?
        }
        let normal = picture()
        tile.isMissing = true
        precondition(picture() != nil && picture() != normal, "a question mark")

        precondition(EscapeKey.takes(53, []) && EscapeKey.takes(53, .maskNonCoalesced) && !EscapeKey.takes(53, .maskCommand) && !EscapeKey.takes(12, []))
    }
}
