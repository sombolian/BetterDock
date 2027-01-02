import AppKit
import Metal
import QuartzCore

@main struct AppearanceTests {
    static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982), area = CGRect(x: 0, y: 0, width: 1512, height: 949)

    static func app(_ name: String) -> DockPin {
        DockPin(id: name, kind: .app, name: name, url: URL(fileURLWithPath: "/Applications/\(name).app"), bundleID: "com.example." + name.lowercased())
    }
    static func running(_ pid: pid_t, _ name: String) -> RunningApp {
        RunningApp(pid: pid, bundleID: "com.example." + name.lowercased(), url: URL(fileURLWithPath: "/Applications/\(name).app"), name: name)
    }
    static let folder = DockPin(id: "f", kind: .folder, name: "Papers", url: URL(fileURLWithPath: "/tmp/Papers"))
    /// Finder, A, B, then C and D that are only open, a separator, a folder and the Trash.
    static func tiles(_ extra: [DockPin] = [], style: BarStyle.ID = .mac, recent: [DockPin] = []) -> [DockTile] {
        BarStyle.with(style).arrange(DockTiles.build(pins: [AppleLayout.finder, app("A"), app("B")] + extra + [folder], widgets: [.clock],
                                                     running: [running(1, "B"), running(2, "C"), running(3, "D")], recentApps: recent))
    }
    static func layout(_ tiles: [DockTile], _ edge: DockEdge, _ style: BarStyle.ID, _ options: BarLayout.Options = .init()) -> BarLayout {
        BarLayout(tiles: tiles.map { ($0.id, $0.kind) }, screen: screen, area: area, edge: edge, style: .with(style), options: options)
    }

    static func main() throws {
        layouts()
        padding()
        rearranging()
        try dividers()
        pad()
        try looks()
        switching()
        displays()
        colors()
        sweep()
        marks()
        opening()
        print("Appearance tests passed")
    }

    // MARK: Layout

    static func layouts() {
        // A taskbar has one place and sizes of its own.
        for style in BarStyle.ID.allCases { let taskbar = BarStyle.with(style).taskbar
            for edge in taskbar == nil ? DockEdge.allCases : [.bottom] { for size in taskbar.map({ [$0.icon * 0.8, $0.icon, $0.icon * 1.6] }) ?? [24.0, 53, 96] {
            let tiles = tiles([.divider(.line), .divider(.spacer)], style: style)
            let bar = layout(tiles, edge, style, .init(iconSize: size, spacing: 3, edgeGap: 7, padding: 2))
            let name = "\(style) \(edge) \(size)"
            precondition(bar.slots.map(\.id) == tiles.map(\.id).filter { taskbar == nil || $0 != DockTiles.widgetsEnd }, name)
            precondition(area.contains(bar.bar), "\(name) stays on screen")
            for slot in bar.slots {
                // Also what lets auto-hide move all of it off the screen.
                precondition(slot.icon.minX >= bar.bar.minX && slot.icon.minY >= bar.bar.minY && slot.icon.maxX <= bar.bar.maxX
                    && slot.icon.maxY <= bar.bar.maxY || !tiles.first { $0.id == slot.id }!.isInteractive, "\(name): icons are inside the bar")
                precondition(bar.slot(at: CGPoint(x: slot.frame.midX, y: slot.frame.midY))?.id == slot.id, name)
            }
            for (a, b) in zip(bar.slots, bar.slots.dropFirst()) {
                precondition(abs(edge.isHorizontal ? b.frame.minX - a.frame.maxX : a.frame.minY - b.frame.maxY) < 0.001, "\(name): no dead gap")
            }
            let free = bar.usable(in: area)
            precondition(!free.intersects(bar.bar) && free.width > 1000 && free.height > 700, "\(name): windows keep clear")
        } } }
        // A style without a gap to the edge ignores the user's.
        precondition(layout(tiles(style: .shelf), .bottom, .shelf, .init(edgeGap: 30)).bar.minY == 0)
        precondition(layout(tiles(style: .pad), .bottom, .pad, .init(edgeGap: 30)).bar.minY == 30)
        // Shelf icons stand further from the edge than the middle of the bar, on each side.
        for (edge, sign) in [(DockEdge.bottom, 1.0), (.left, 1), (.right, -1)] {
            let bar = layout(tiles(style: .shelf), edge, .shelf), icon = bar.slots[1].icon
            let rise = edge.isHorizontal ? icon.midY - bar.bar.midY : icon.midX - bar.bar.midX
            precondition(rise * sign > 1, "\(edge) \(rise)")
        }
    }

    static func padding() {
        let plain = BarStyle.mac.metrics(53)
        precondition(plain.padded(0) == plain, "nothing changes unless it was asked for")
        let wide = plain.padded(6), tight = plain.padded(-6)
        precondition(wide.thickness == plain.thickness + 12 && wide.padding == plain.padding + 6 && wide.pitch == plain.pitch)
        for metrics in [wide, tight, plain.padded(-40)] {
            let side = (metrics.thickness - metrics.icon) / 2
            precondition(side >= 3 && metrics.padding >= 3 && metrics.markInset > 0 && metrics.markInset < side, "the mark stays between icon and rim")
        }
    }

    // MARK: Rearranging

    /// The rule the bar had before it had styles, for the Mac's order.
    static func old(_ tile: DockTile, _ index: Int, _ order: [DockTile]) -> Int {
        let separator = order.firstIndex { $0.kind == .separator }!, trash = order.firstIndex { $0.kind == .trash }!
        // Widgets have a place of their own between two lines.
        let end = order.firstIndex { $0.id == DockTiles.widgetsEnd }!
        if tile.isWidget { return min(end, max(separator + 1, index)) }
        let first = order.first?.bundleID == AppIdentity.finder ? 1 : 0
        let range = tile.isAppSide ? first...max(first, separator) : (end + 1)...max(end + 1, trash)
        return min(range.upperBound, max(range.lowerBound, index))
    }

    static func rearranging() {
        let all = tiles()
        for tile in all where tile.kind != .separator && tile.kind != .trash && tile.bundleID != AppIdentity.finder {
            let order = all.filter { $0.id != tile.id }
            for index in 0...order.count {
                precondition(DockTiles.landing(tile, at: index, in: order, from: all) == old(tile, index, order), "\(tile.id) at \(index)")
            }
        }
        // An iPad's recent apps stay where they are, unless one is pulled among the others.
        let pad = tiles(style: .pad), recent = pad.first { $0.name == "C" }!, order = pad.filter { $0.id != recent.id }
        let home = pad.firstIndex(of: recent)!
        precondition(DockTiles.landing(recent, at: home + 1, in: order, from: pad) == home)
        precondition(DockTiles.landing(recent, at: 2, in: order, from: pad) == 2)
        let kept = pad.first { $0.name == "A" }!
        let end = pad.filter { $0.id != kept.id }
        precondition(end[DockTiles.landing(kept, at: 99, in: end, from: pad) - 1].name == "B", "kept apps stay among themselves")
    }

    static func dividers() throws {
        let line = DockPin.divider(.line), space = DockPin.divider(.spacer, behind: true)
        var pins = [AppleLayout.finder, app("A"), app("B"), folder]
        pins = DockTiles.place(line, before: "B", in: pins)
        pins = DockTiles.place(space, before: "f", in: pins)
        precondition(pins.map(\.name) == ["Finder", "A", "Line", "B", "Space", "Papers"])
        let back = try JSONDecoder().decode([DockPin].self, from: JSONEncoder().encode(pins))
        precondition(back == pins && back[2].isApp && !back[4].isApp)
        // One saved before lines and sides existed.
        let old = try JSONDecoder().decode(DockPin.self, from: Data(#"{"kind":"spacer","id":"s","name":"Space"}"#.utf8))
        precondition(old.isApp && old.kind == .spacer)

        let tiles = DockTiles.build(pins: pins, widgets: [], running: [])
        precondition(tiles.map(\.kind) == [.app, .app, .line, .app, .separator, .spacer, .folder, .trash])
        let moved = tiles[2], order = tiles.filter { $0.id != moved.id }
        precondition(DockTiles.landing(moved, at: 0, in: order, from: tiles) == 1, "never before Finder")
        precondition(DockTiles.landing(moved, at: 99, in: order, from: tiles) == order.count - 1, "never behind the Trash")
        for index in 1..<order.count { precondition(DockTiles.landing(moved, at: index, in: order, from: tiles) == index, "anywhere else") }
        precondition(!DockTiles.isBehind(3, in: order) && DockTiles.isBehind(4, in: order))
        // To the other side of the separator and back.
        var other = line
        other.isBehind = true
        pins = DockTiles.place(other, before: "f", in: pins)
        precondition(pins.map(\.name) == ["Finder", "A", "B", "Space", "Line", "Papers"])
    }

    // MARK: The iPad's order

    static func pad() {
        precondition(tiles(style: .pad, recent: [app("E")]).map(\.name) == ["Finder", "A", "B", "Clock", "", "Papers", "Trash", "", "C", "D", "E", "Apps"])
        precondition(tiles().map(\.id) == DockTiles.build(pins: [AppleLayout.finder, app("A"), app("B"), folder], widgets: [.clock],
                                                          running: [running(1, "B"), running(2, "C"), running(3, "D")]).map(\.id))
        // The three newest, none twice, none that is kept.
        let known = [app("E"), app("F"), app("G")]
        let next = DockTiles.recentApps(known, quit: [running(5, "F"), running(6, "A"), running(7, "H")], pins: [app("A")])
        precondition(next.map(\.name) == ["F", "H", "E"], "\(next.map(\.name))")
        precondition(DockTiles.recentApps(known, quit: [], pins: [app("F")]).map(\.name) == ["E", "G"])
    }

    // MARK: Looks

    static func looks() throws {
        // The switch of version 2.0 becomes a choice, once.
        let name = "BetterDockAppearanceTests.\(ProcessInfo.processInfo.processIdentifier)"
        let store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        store.set(Data("false".utf8), forKey: "dock.showIndicators")
        store.set(Data("64".utf8), forKey: "dock.iconSize")
        var preferences = DockPreferences(store: store)
        precondition(preferences.mark == .none && preferences.runningMark == .none && preferences.iconSize == 64)
        preferences.mark = .line
        preferences = DockPreferences(store: store)
        precondition(preferences.runningMark == .line, "the old switch has no say any more")

        // Saved looks survive a restart and a version that can't show one of them.
        preferences.apply(DockLook(material: .tinted, tint: "#112233", spacing: 9))
        preferences.save(preferences.look)
        precondition(DockPreferences(store: store).looks == preferences.looks && preferences.looks.saved[0].name == "My look")
        let book = try JSONDecoder().decode(LookBook.self, from: Data(#"""
        {"saved":[{"id":"1","name":"Far","look":{"style":"hologram"}},
                  {"id":"2","name":"Near","look":{"style":"pad","material":"plasma","hover":"lift","spacing":4,"shine":3}}],"unsaved":{"mark":"line"}}
        """#.utf8))
        precondition(book.saved.map(\.name) == ["Near"])
        precondition(book.saved[0].look == DockLook(style: .pad, spacing: 4, hover: .lift), "what is unknown takes the usual value")
        precondition(book.unsaved == DockLook(mark: .line))
        precondition(book.freeName("Near") == "Near 2")

        // Names, order and the styles' own looks.
        for style in BarStyle.ID.allCases {
            let look = DockLook.original(of: style)
            precondition(look.style == style && BarStyle.with(style).id == style && BarStyle.with(style).marks.contains(look.mark))
        }
        precondition(DockLook.macPresets[0].look == DockLook())
        let fresh = DockPreferences(store: nil)
        precondition(DockLook().matches(fresh.look) && !fresh.isUnsaved, "out of the box it is the plain Mac Dock")
    }

    static func switching() {
        let p = DockPreferences(store: nil)
        p.iconSize = 70
        p.edge = .right
        precondition(!p.isUnsaved, "size and place are not a look")
        p.roundness = 0.2
        p.hover = .glow
        precondition(p.isUnsaved)
        let mine = p.look

        p.apply(DockLook.original(of: .shelf))
        precondition(p.style == .shelf && p.iconSize == 70 && p.edge == .right && p.hover == .lift && !p.isUnsaved)
        p.apply(p.looks.unsaved!)
        precondition(p.look == mine && p.isUnsaved, "one click brings back what a preset replaced")

        // A saved look has its own size and place. Leaving it brings back the user's.
        p.apply(DockLook(iconSize: 40, edge: .left))
        precondition(p.iconSize == 40 && p.edge == .left)
        p.apply(DockLook())
        precondition(p.iconSize == 70 && p.edge == .right && p.looks.ownSize == nil && p.looks.ownEdge == nil)

        // A colour nobody sees makes no difference.
        p.tint = "#000000"
        precondition(!p.isUnsaved)
        p.material = .tinted
        precondition(p.isUnsaved)
    }

    static func displays() {
        let ids = ["main", "left", "tv"]
        precondition(BarDisplays.indices(of: ids, all: false, chosen: "") == [0])
        precondition(BarDisplays.indices(of: ids, all: false, chosen: "tv") == [2])
        precondition(BarDisplays.indices(of: ids, all: false, chosen: "unplugged") == [0], "on the main one while the chosen one is away")
        precondition(BarDisplays.indices(of: ids, all: true, chosen: "tv") == [0, 1, 2])
        precondition(BarDisplays.indices(of: [], all: false, chosen: "tv") == [])
    }

    /// Marks on a colour are white or black by how bright it is, not by the system's mode.
    static func colors() {
        func name(_ tint: String) -> NSAppearance.Name? { BarGlass.appearance(for: .tinted, tint: tint)?.name }
        precondition(name("#1B1B3A") == .darkAqua && name("#B4694A") == .darkAqua && name("#F2C14E") == .aqua && name("#FFFFFF") == .aqua)
        precondition(BarGlass.appearance(for: .glass) == nil && BarGlass.appearance(for: .clear) == nil)
    }

    // MARK: A fast pointer

    /// Across all tiles in 0.3 seconds: at every moment one tile is highlighted,
    /// the one under the pointer, and nothing moves on any other.
    static func renderer(_ view: NSView) -> CARenderer {
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(view.bounds.width), height: Int(view.bounds.height), mipmapped: false)
        shape.usage = [.renderTarget, .shaderRead]
        let renderer = CARenderer(mtlTexture: MTLCreateSystemDefaultDevice()!.makeTexture(descriptor: shape)!)
        renderer.layer = view.layer
        renderer.bounds = view.bounds
        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        return renderer
    }

    /// Another app comes to the front: two marks change, quickly and at once, and nothing else moves.
    static func marks() {
        for style in [BarStyle.ID.mac, .shelf, .windows11, .windows10] {
            let p = DockPreferences(store: nil)
            p.apply(DockLook(style: style))
            func all(front: pid_t) -> [DockTile] {
                DockTiles.build(pins: [AppleLayout.finder], widgets: [], running: [running(1, "B"), running(2, "C"), running(3, "D")], front: front)
            }
            let view = BarView(frame: CGRect(x: 0, y: 0, width: 1512, height: 200)), bar = layout(all(front: 1), .bottom, style, p.barOptions(for: all(front: 1)))
            func show(_ front: pid_t) { view.show(all(front: front), layout: bar, origin: .zero, preferences: p, trashIsFull: false, animated: true); CATransaction.flush() }
            show(1)
            // A taskbar draws its marks in a view of its own.
            let stage = Self.renderer(view.taskbar ?? view)
            defer { stage.layer = nil }
            usleep(400_000); CATransaction.flush()
            func inner<T>(_ object: Any, _ name: String) -> T { Mirror(reflecting: object).children.first { $0.label == name }!.value as! T }
            func mark(_ pid: Int) -> CALayer {
                let id = all(front: 1).first { $0.pids.first == pid_t(pid) }!.id
                guard BarStyle.with(style).taskbar != nil else { return (inner(view, "layers") as [DockTile.ID: TileLayer])[id]!.mark }
                let buttons: [DockTile.ID: TaskbarButton] = inner(view.taskbar!, "buttons")
                return inner(buttons[id]!, "mark")
            }
            let before = (mark(1).bounds.width, mark(2).bounds.width, mark(3).bounds.width)
            precondition(before.0 > before.1, "\(style): the app in front has the wider mark")
            [mark(1), mark(2), mark(3)].forEach { $0.removeAllAnimations() }
            show(2)
            precondition(mark(1).bounds.width == before.1 && mark(2).bounds.width == before.0, "\(style): the new state holds from the first moment")
            for pid in [1, 2] {
                guard let move = mark(pid).animation(forKey: "bounds") else { preconditionFailure("\(style): the mark jumps") }
                precondition(move.duration <= 0.2 && move.duration >= 0.12 && move.beginTime <= CACurrentMediaTime() + 0.001, "\(style): quick and without a wait, \(move.duration)")
            }
            precondition(mark(3).animation(forKey: "bounds") == nil, "\(style): the others stay as they are")
            // Drawn again on the way, as it happens when a badge changes: the movement goes on.
            show(2)
            precondition(mark(2).animation(forKey: "bounds") != nil && mark(2).bounds.width == before.0)
        }
    }

    /// The mark of an app that is opened appears where it belongs. It flew in from the corner of
    /// the screen once, or from where the app's icon was when it last ran.
    static func opening() {
        for style in [BarStyle.ID.mac, .shelf] { for edge in [DockEdge.bottom, .left] {
            let p = DockPreferences(store: nil)
            p.apply(DockLook(style: style))
            let pins = [AppleLayout.finder, app("A"), app("B")]
            let view = BarView(frame: CGRect(x: 0, y: 0, width: 1512, height: 900))
            var now: [DockTile] = [], bar: BarLayout!
            func show(_ running: [RunningApp], front: pid_t) {
                now = DockTiles.build(pins: pins, widgets: [], running: running, front: front)
                bar = layout(now, edge, style, p.barOptions(for: now))
                view.show(now, layout: bar, origin: .zero, preferences: p, trashIsFull: false, animated: true)
                CATransaction.flush()
            }
            func layers() -> [DockTile.ID: TileLayer] { Mirror(reflecting: view).children.first { $0.label == "layers" }!.value as! [DockTile.ID: TileLayer] }
            func check(_ name: String, _ note: String) {
                let tile = now.first { $0.name == name }!, mark = layers()[tile.id]!.mark, slot = bar.slot(tile.id)!.frame
                precondition(!mark.isHidden && (edge.isHorizontal ? abs(mark.frame.midX - slot.midX) : abs(mark.frame.midY - slot.midY)) <= 0.5, "\(style) \(edge), \(note): under its icon")
                for key in ["position", "bounds"] { precondition(mark.animation(forKey: key) == nil, "\(style) \(edge), \(note): its \(key) is animated, so it comes from somewhere else") }
                if let from = mark.animation(forKey: "appear") as? CAAnimationGroup { precondition(from.duration <= 0.3) } else if note != "a new icon" { preconditionFailure("\(style) \(edge), \(note): it is there all of a sudden") }
            }
            show([running(9, "Z")], front: 9)
            let stage = Self.renderer(view)
            defer { stage.layer = nil }
            func settle() { usleep(350_000); CATransaction.flush(); layers().values.forEach { $0.mark.removeAllAnimations() } }
            settle()
            show([running(9, "Z"), running(1, "B")], front: 1)
            check("B", "opened for the first time")
            settle()
            // Quit, and by the time it is opened again its icon is somewhere else.
            show([running(9, "Z")], front: 9)
            settle()
            show([running(9, "Z"), running(8, "Y"), running(7, "X")], front: 9)
            settle()
            show([running(9, "Z"), running(8, "Y"), running(7, "X"), running(2, "B")], front: 2)
            check("B", "opened again")
            settle()
            // One that isn't kept in the Dock brings its icon along.
            show([running(9, "Z"), running(8, "Y"), running(7, "X"), running(2, "B"), running(3, "N")], front: 3)
            check("N", "a new icon")
            settle()
            // The line in front of the folders, when there was none.
            let line = DockTiles.build(pins: pins + [DockPin(id: "f", kind: .folder, name: "Papers", url: URL(fileURLWithPath: "/tmp"))], widgets: [], running: [], front: 9)
            view.show(line, layout: layout(line, edge, style, p.barOptions(for: line)), origin: .zero, preferences: p, trashIsFull: false, animated: true)
            CATransaction.flush()
        } }
    }

    static func sweep() {
        for hover in HoverStyle.allCases {
            let p = DockPreferences(store: nil)
            p.hover = hover
            let tiles = tiles([app("E"), app("F"), app("G")]), view = BarView(frame: CGRect(x: 0, y: 0, width: 1512, height: 200))
            let bar = layout(tiles, .bottom, .mac)
            view.show(tiles, layout: bar, origin: .zero, preferences: p, trashIsFull: false, animated: false)
            // Layers only animate where something renders them. This does, without a window.
            let stage = Self.renderer(view)
            defer { stage.layer = nil }
            func inner<T>(_ name: String) -> T { Mirror(reflecting: view).children.first { $0.label == name }!.value as! T }
            let plate: CALayer = inner("plate"), stops = tiles.filter(\.isInteractive)
            for tile in stops {
                view.held = tile.id
                CATransaction.flush()
                let slot = bar.slot(tile.id)!, layers: [DockTile.ID: TileLayer] = inner("layers")
                let cards: [DockTile.ID: WidgetHost] = inner("widgets")
                for (id, card) in cards { precondition(card.isLit == (id == tile.id && hover != .none), "\(hover): a card lights up itself, and only under the pointer") }
                if tile.isWidget { precondition(plate.opacity == 0, "no plate behind a card") } else if hover == .plate || hover == .glow {
                    precondition(plate.opacity == 1 && abs(plate.frame.midX - slot.icon.midX) < 0.01, "\(hover) is on \(tile.id)")
                    precondition(plate.animationKeys()?.isEmpty ?? true, "\(hover) neither slides nor fades in")
                } else { precondition(plate.opacity == 0) }
                for (id, layer) in layers {
                    let isHere = hover == .lift && id == tile.id
                    precondition((layer.lift.dy > 0) == isHere, "\(id) while the pointer is on \(tile.id)")
                    let moving = (layer.body.animationKeys() ?? []).compactMap(layer.body.animation(forKey:))
                    precondition(moving.isEmpty || isHere, "\(hover): \(id) trails behind \(tile.id)")
                    precondition(moving.allSatisfy { $0.duration <= 0.081 })
                }
                usleep(UInt32(300_000 / stops.count))
            }
            // The test sees animations at all: a lift that has begun is one.
            if hover == .lift {
                let layers: [DockTile.ID: TileLayer] = inner("layers")
                precondition(layers.values.contains { $0.body.animationKeys()?.isEmpty == false })
            }
            view.held = nil
            CATransaction.flush()
            let fading = (plate.animationKeys() ?? []).compactMap(plate.animation(forKey:))
            precondition(plate.opacity == 0 && fading.allSatisfy { $0.duration <= 0.061 }, "gone in 0.06 seconds once the pointer left")
        }
    }
}
