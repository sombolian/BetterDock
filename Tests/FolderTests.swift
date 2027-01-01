import AppKit

@main struct FolderTests {
    static func main() {
        sorting()
        reading()
        searching()
        groups()
        saving()
        renamedApps()
        filesDroppedIn()
        gridMovement()
        gridDropping()
        fan()
        panelFrame()
        closedTiles()
        print("Folder tests passed")
    }

    static func item(_ name: String, added: Double? = nil, modified: Double? = nil, created: Double? = nil, type: String = "") -> FolderItem {
        FolderItem(url: URL(fileURLWithPath: "/tmp/\(name)"), name: name, added: added.map(Date.init(timeIntervalSince1970:)),
                   modified: modified.map(Date.init(timeIntervalSince1970:)), created: created.map(Date.init(timeIntervalSince1970:)), type: type)
    }

    // MARK: Folders

    static func sorting() {
        let items = [item("Scan 10", added: 5, modified: 1, created: 3, type: "Text"), item("scan 9", added: 9, modified: 2, created: 3, type: "Image"),
                     item("Atlas", modified: 7, type: "Text")]
        func names(_ sort: FolderLook.Sort) -> [String] { FolderContents.sorted(items, by: sort).map(\.name) }
        precondition(names(.name) == ["Atlas", "scan 9", "Scan 10"], "numbers count as numbers, case does not matter")
        precondition(names(.dateAdded) == ["scan 9", "Scan 10", "Atlas"], "newest first, no date last")
        precondition(names(.dateModified) == ["Atlas", "scan 9", "Scan 10"])
        precondition(names(.dateCreated) == ["scan 9", "Scan 10", "Atlas"], "the same date falls back to the name")
        precondition(names(.kind) == ["scan 9", "Atlas", "Scan 10"], "by kind, then by name")
    }

    static func reading() {
        let files = FileManager.default, root = files.temporaryDirectory.appendingPathComponent("folder-tests-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        func make(_ path: String, folder: Bool = false) {
            let url = root.appendingPathComponent(path)
            try! files.createDirectory(at: folder ? url : url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !folder { files.createFile(atPath: url.path, contents: Data()) }
        }
        make("Docs/b.txt"); make("Docs/.hidden"); make("Docs/Sub", folder: true); make("Docs/Mini.app/Contents/x")
        let items = FolderContents.items(in: root.appendingPathComponent("Docs"), sort: .name)
        precondition(items.map(\.name) == ["b.txt", "Mini", "Sub"], "hidden files stay hidden, apps go by their name: \(items.map(\.name))")
        precondition(items.map(\.isFolder) == [false, false, true], "an app is not a folder")
        precondition(FolderContents.items(in: root.appendingPathComponent("Gone"), sort: .name).isEmpty)

        make("Apps/Beta.app/x"); make("Apps/Tools/Alpha.app/x"); make("Apps/Tools/Deep/Hidden.app/x"); make("Apps/Readme.txt"); make("More/Beta.app/x")
        // A file whose ending is hidden shows as in Finder. Dates and kinds are read only for the order that needs them.
        var hidden = root.appendingPathComponent("Docs/b.txt"), values = URLResourceValues()
        values.hasHiddenExtension = true
        try! hidden.setResourceValues(values)
        precondition(FolderContents.items(in: root.appendingPathComponent("Docs"), sort: .name).map(\.name).contains("b"))
        make("Kinds/a.txt"); make("Kinds/b.png"); make("Kinds/c.txt")
        let kinds = FolderContents.items(in: root.appendingPathComponent("Kinds"), sort: .kind)
        precondition(Set(kinds.map(\.type)).count == 2 && kinds.allSatisfy { !$0.type.isEmpty }, "\(kinds.map(\.type))")
        precondition(FolderContents.items(in: root.appendingPathComponent("Kinds"), sort: .dateModified).allSatisfy { $0.modified != nil })
        for path in ["/A/b.txt", "/A/../B/c", "/A//b", "/A/.b"] {
            precondition(ItemCell.id(URL(fileURLWithPath: path)) == URL(fileURLWithPath: path).standardizedFileURL.path, "one id per place: \(path)")
        }

        let apps = AppsCatalog.apps(in: ["Apps", "More", "Missing"].map(root.appendingPathComponent))
        precondition(apps.map(\.name) == ["Alpha", "Beta", "Beta"], "apps from every folder and one level down, nothing else")

        // The list is kept while its folders stay the same, and read again when one of them changes.
        let places = ["Apps", "More"].map(root.appendingPathComponent)
        precondition(AppsCatalog.current(places).apps.count == 3 && AppsCatalog.current(places).nested.map(\.lastPathComponent) == ["Tools"])
        make("Apps/Tools/Gamma.app/x")
        precondition(AppsCatalog.current(places).apps.map(\.name) == ["Alpha", "Beta", "Beta", "Gamma"], "a new app one level down")
        try! files.removeItem(at: root.appendingPathComponent("More/Beta.app"))
        precondition(AppsCatalog.current(places).apps.map(\.name) == ["Alpha", "Beta", "Gamma"], "an app that is gone")
        try! files.removeItem(at: root.appendingPathComponent("Apps/Tools/Gamma.app"))
        make("More/Beta.app/x")

        let group = DockPin(kind: .stack, name: "Work", children: [DockPin(kind: .folder, name: "Docs", url: root.appendingPathComponent("Docs")),
                                                                   DockPin(kind: .website, name: "example.com", url: URL(string: "https://example.com"))])
        precondition(FolderContents.items(of: group).map(\.isFolder) == [true, false], "a group keeps its own order")

        // The watcher reports a change once, and nothing before.
        var reports = 0
        let watcher = FolderWatcher([root.appendingPathComponent("Docs")]) { reports += 1 }
        RunLoop.main.run(until: Date() + 0.4)
        precondition(reports == 0)
        for index in 0..<20 { make("Docs/new \(index).txt") }
        RunLoop.main.run(until: Date() + 0.6)
        precondition(reports == 1, "one report for many changes in a row: \(reports)")
        withExtendedLifetime(watcher) {}
    }

    // MARK: Search

    static func searching() {
        let names = ["Visual Studio Code", "Vienna", "Discord", "Calculator", "Calendar", "Local Calls", "QuickTime Player", "Télé Loisirs", "Pixelmator Pro", "1Password"]
        let items = names.map { item($0) }
        func find(_ query: String) -> [String] { AppsSearch.find(query, in: items).map(\.name) }
        precondition(find("cal").prefix(3) == ["Calendar", "Calculator", "Local Calls"], "the start of the name, then of a word: \(find("cal"))")
        precondition(find("vsc") == ["Visual Studio Code"], "initials")
        precondition(find("code") == ["Visual Studio Code"], "any word")
        precondition(find("stu co") == ["Visual Studio Code"], "several words")
        precondition(find("time") == ["QuickTime Player"], "a word inside a name")
        precondition(find("tele").first == "Télé Loisirs", "accents do not matter")
        precondition(find("pxmt") == ["Pixelmator Pro"], "letters in order")
        precondition(find("cor") == ["Discord"], "scattered letters only when nothing fits better: \(find("cor"))")
        precondition(find("1pa") == ["1Password"])
        precondition(find("zzz").isEmpty && find("  ") == names, "no match, and no query")
        let used = [ItemCell.id(items[3].url): Date(), ItemCell.id(items[2].url): Date.distantPast]
        precondition(AppsSearch.find("cal", in: items, used: used).map(\.name).prefix(3) == ["Calculator", "Calendar", "Local Calls"], "the one used last, then the shortest")
        precondition(AppsSearch.find("calendar", in: items, used: used).first?.name == "Calendar", "but the full name wins")
        precondition(AppsSearch.words("QuickTime Player 7") == ["Quick", "Time", "Player", "7"])
        var renamed = item("Rechner")
        renamed.url = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        precondition(AppsSearch.find("calc", in: [renamed]).count == 1, "found by its file name in any language")
    }

    // MARK: Groups

    static func installed(_ names: String...) -> AppsArrangement.Installed { names.map { ("/" + $0, $0) } }

    static func shown(_ arrangement: AppsArrangement, _ installed: AppsArrangement.Installed) -> [String] {
        arrangement.visible(installed).map { entry in
            switch entry {
            case .app(let id): id
            case .group(let group): "\(group.name)[\(group.apps.joined(separator: " "))]"
            }
        }
    }

    static func groups() {
        let all = installed("A", "B", "C", "D")
        var order = AppsArrangement()
        precondition(shown(order, all) == ["/A", "/B", "/C", "/D"], "by name until something is moved")

        // Make.
        let group = order.combine("/D", with: "/B", named: "Tools", all)!
        precondition(shown(order, all) == ["/A", "Tools[/B /D]", "/C"], "the group stands where the app was dropped")
        order.combine("/A", with: group, named: "Ignored", all)
        precondition(shown(order, all) == ["Tools[/B /D /A]", "/C"])
        precondition(order.combine(group, with: "/C", named: "X", all) == nil, "no groups in groups")
        precondition(order.combine("/C", with: "/C", named: "X", all) == nil && order.combine("/A", with: "/B", named: "X", all) == nil)
        precondition(shown(order, all) == ["Tools[/B /D /A]", "/C"], "what cannot be done changes nothing")

        // Rename and reorder.
        order.rename(group, to: "  Work ")
        order.rename(group, to: " ")
        order.reorder("/A", in: group, before: "/D")
        order.move("/C", before: group, all)
        precondition(shown(order, all) == ["/C", "Work[/B /A /D]"])
        order.reorder("/B", in: group, before: nil)
        precondition(shown(order, all) == ["/C", "Work[/A /D /B]"])

        // An app that disappears, for example during an update, comes back to its place.
        let fewer = installed("A", "C", "D")
        precondition(shown(order, fewer) == ["/C", "Work[/A /D]"])
        precondition(shown(order, installed("C")) == ["/C"], "a group with nothing left is not shown")
        precondition(shown(order, all) == ["/C", "Work[/A /D /B]"])

        // Drag out. The last one left is no group.
        order.move("/D", before: "/C", all)
        precondition(shown(order, all) == ["/D", "/C", "Work[/A /B]"])
        order.move("/A", before: nil, all)
        precondition(shown(order, all) == ["/D", "/C", "/B", "/A"])

        // New apps: sorted in while the order is by name, at the end after that.
        precondition(shown(order, installed("A", "AA", "B", "C", "D")) == ["/D", "/C", "/B", "/A", "/AA"])
        var sorted = AppsArrangement()
        let other = sorted.combine("/D", with: "/A", named: "G", all)!
        precondition(shown(sorted, installed("A", "B", "BB", "C", "D")) == ["G[/A /D]", "/B", "/BB", "/C"])
        sorted.ungroup(other)
        precondition(shown(sorted, all) == ["/A", "/D", "/B", "/C"])
    }

    static func saving() {
        let suite = "folder-tests-\(UUID().uuidString)", defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let all = installed("A", "B", "C")
        let store = AppsArrangementStore(defaults)
        store["one"].combine("/A", with: "/B", named: "Pair", all)
        precondition(shown(AppsArrangementStore(defaults)["one"], all) == ["Pair[/B /A]", "/C"], "survives a restart")
        precondition(AppsArrangementStore(defaults)["two"] == AppsArrangement(), "every folder has its own order")
    }

    /// The user's groups and order outlive what happens to the apps and to the file they are saved in.
    static func renamedApps() {
        var order = AppsArrangement()
        let before = installed("A", "B", "C", "Studio 4")
        order.combine("/Studio 4", with: "/B", named: "Work", before)
        precondition(order.wantsBundleIDs(Set(before.map(\.id))))
        order.follow(["/A": "a", "/B": "b", "/C": "c", "/Studio 4": "studio"])
        precondition(!order.wantsBundleIDs(Set(before.map(\.id))), "asked once")

        let after = installed("A", "B", "C", "Studio 5"), found = ["/A": "a", "/B": "b", "/C": "c", "/Studio 5": "studio"]
        precondition(order.wantsBundleIDs(Set(after.map(\.id))))
        order.follow(["/A": "a", "/B": "b", "/C": "c"])
        precondition(shown(order, before) == ["/A", "Work[/B /Studio 4]", "/C"], "gone during an update: nothing is forgotten")
        order.follow(found)
        precondition(shown(order, after) == ["/A", "Work[/B /Studio 5]", "/C"], "the new version is where the old one was")
        order.follow(["/A": "a", "/B": "b", "/C": "c", "/Studio 5": "studio", "/Other/Studio 5": "studio"])
        precondition(shown(order, after) == ["/A", "Work[/B /Studio 5]", "/C"], "a second copy takes nothing away")

        let suite = "folder-tests-\(UUID().uuidString)", defaults = UserDefaults(suiteName: suite)!, key = "dock.appsViews"
        defer { defaults.removePersistentDomain(forName: suite) }
        AppsArrangementStore(defaults)["one"] = order
        precondition(AppsArrangementStore(defaults)["one"] == order)
        // As saved before bundle identifiers, with something in it from a later version.
        let old = Data(#"{"one":{"entries":[{"app":{"_0":"/C"}},{"shelf":{"_0":"new"}},{"group":{"_0":{"id":"g","name":"Work","apps":["/A","/B"]}}}]},"two":7}"#.utf8)
        defaults.set(old, forKey: key)
        let store = AppsArrangementStore(defaults)
        precondition(shown(store["one"], installed("A", "B", "C")) == ["/C", "Work[/A /B]"], "what can be read is there")
        precondition(defaults.data(forKey: key) == old, "reading changes nothing")
        store["one"].rename("g", to: "Tools")
        precondition(defaults.data(forKey: key + ".unread") == old, "the original is set aside before it is written over")
        precondition(shown(AppsArrangementStore(defaults)["one"], installed("A", "B", "C")) == ["/C", "Tools[/A /B]"])
        defaults.set(Data("junk".utf8), forKey: key)
        AppsArrangementStore(defaults)["one"] = order
        precondition(defaults.data(forKey: key + ".unread") == Data("junk".utf8))
    }

    static func filesDroppedIn() {
        let files = FileManager.default, root = files.temporaryDirectory.appendingPathComponent("folder-tests-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        let from = root.appendingPathComponent("From"), to = root.appendingPathComponent("To"), inner = from.appendingPathComponent("Inner")
        for folder in [from, to, inner] { try! files.createDirectory(at: folder, withIntermediateDirectories: true) }
        func file(_ folder: URL, _ name: String, _ text: String) -> URL { let url = folder.appendingPathComponent(name); try! Data(text.utf8).write(to: url); return url }
        func text(_ url: URL) -> String? { (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) } }
        func bring(_ urls: [URL], copies: Bool = false) -> Bool {
            var result: Bool?
            FileTransfer.bring(urls, into: to, copies: copies) { result = $0 }
            while result == nil { RunLoop.main.run(mode: .default, before: Date() + 0.01) }
            return result!
        }
        let a = file(from, "a", "1"), b = file(from, "b", "2")
        precondition(FileTransfer.accepts([a, b], into: to) && !FileTransfer.accepts([a], into: from) && !FileTransfer.accepts([], into: to))
        precondition(!FileTransfer.accepts([from], into: from) && !FileTransfer.accepts([from], into: inner), "no folder goes into itself")
        precondition(bring([a]) && text(to.appendingPathComponent("a")) == "1" && !files.fileExists(atPath: a.path), "moved on the same disk")
        precondition(bring([b], copies: true) && text(to.appendingPathComponent("b")) == "2" && text(b) == "2", "copied with Option")
        let clash = file(from, "a", "newer")
        precondition(!bring([clash]) && text(to.appendingPathComponent("a")) == "1" && text(clash) == "newer", "never overwrites")
    }

    // MARK: Grid

    static func gridMovement() {
        let grid = GridGeometry(count: 11, columns: 4, cell: CGSize(width: 100, height: 100), inset: CGSize(width: 10, height: 0))
        precondition(grid.rows == 3 && grid.size == CGSize(width: 420, height: 300))
        precondition(grid.index(from: nil, .down) == 0 && grid.index(from: nil, .up) == 10, "from nowhere to either end")
        precondition(grid.index(from: 3, .right) == 4 && grid.index(from: 4, .left) == 3, "on to the next row")
        precondition(grid.index(from: 0, .left) == 0 && grid.index(from: 10, .right) == 10)
        precondition(grid.index(from: 5, .down) == 9 && grid.index(from: 7, .down) == 10, "into a shorter last row")
        precondition(grid.index(from: 9, .down) == 9 && grid.index(from: 2, .up) == 2 && grid.index(from: 9, .up) == 5)
        precondition(grid.index(from: 20, .down) == 0, "the focused item is gone")
        precondition(GridGeometry(count: 0).index(from: nil, .down) == nil)
        for index in 0..<11 { precondition(grid.index(at: CGPoint(x: grid.frame(index).midX, y: grid.frame(index).midY)) == index) }
        precondition(grid.index(at: CGPoint(x: 5, y: 5)) == nil && grid.index(at: CGPoint(x: 390, y: 250)) == nil)
        precondition(grid.indexes(from: 120, to: 180) == 4..<8 && grid.indexes(from: -50, to: 900) == 0..<11)
        precondition(GridGeometry.columns(for: 2, cell: grid.cell, within: 900) == 2)
        precondition(GridGeometry.columns(for: 12, cell: grid.cell, within: 900) == 5)
        precondition(GridGeometry.columns(for: 500, cell: grid.cell, within: 900) == 9)
    }

    static func gridDropping() {
        let grid = GridGeometry(count: 5, columns: 5, cell: CGSize(width: 100, height: 100))
        func target(_ x: CGFloat, hole: Int?, others: Int = 4, combines: Bool = true) -> (mate: Int?, hole: Int?) {
            GridDrop.target(CGPoint(x: x, y: 50), geometry: grid, hole: hole, others: others) { _ in combines }
        }
        precondition(target(150, hole: 0) == (0, 0), "the middle of a cell joins it; the first other cell is in the second place")
        precondition(target(110, hole: 0) == (nil, 0) && target(190, hole: 0) == (nil, 1), "its sides make room beside it")
        precondition(target(50, hole: 0) == (nil, 0), "back where it came from")
        precondition(target(150, hole: 0, combines: false) == (nil, 1), "without joining, a cell only makes way")
        precondition(target(900, hole: nil) == (nil, 4), "past the last one")

        var drop = GridDrop()
        let cells = ["a", "b", "c"].map { ItemCell(id: $0, name: $0, picture: .finder) }
        drop.begin("a", hole: 2)
        precondition((0..<4).map { drop.cell(at: $0, in: cells)?.id } == ["b", "c", "a", nil], "the others close up around the empty place")
    }

    // MARK: Fan and panel

    static func fan() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 949), area = screen.insetBy(dx: 8, dy: 8)
        for x in stride(from: CGFloat(20), through: 1490, by: 70) {
            for count in [1, 4, 9, 12] {
                let labels = (0..<count).map { CGFloat(60 + ($0 * 53) % 200) }
                guard let fan = FanGeometry(labels: labels, tile: CGRect(x: x - 28, y: 5, width: 57, height: 73), area: area) else {
                    preconditionFailure("\(count) items fit on this screen")
                }
                precondition(area.insetBy(dx: -1, dy: -1).contains(fan.bounds), "on screen for a tile at \(x) with \(count) items: \(fan.bounds)")
                precondition(fan.slots.count == count && fan.slots[0].center.y > 78 + fan.icon / 2, "above the bar")
                precondition(zip(fan.slots, fan.slots.dropFirst()).allSatisfy { $1.center.y - $0.center.y > fan.icon * 0.95 && abs($1.angle) > abs($0.angle) })
            }
        }
        let tile = CGRect(x: 700, y: 5, width: 57, height: 73)
        precondition(FanGeometry(labels: Array(repeating: 100, count: 40), tile: tile, area: area) == nil, "too many")
        let room = FanGeometry.capacity(tile: tile, area: area), low = CGRect(x: 8, y: 8, width: 1000, height: 500)
        precondition(room == FanGeometry.most && FanGeometry(labels: Array(repeating: 100, count: room), tile: tile, area: area) != nil)
        precondition(FanGeometry.capacity(tile: tile, area: low) < room, "fewer on a low screen")
        precondition(FanGeometry(labels: Array(repeating: 100, count: FanGeometry.capacity(tile: tile, area: low)), tile: tile, area: low) != nil)
        precondition(ItemCell.moreInFinder(49).name.contains("49") && ItemCell.moreInFinder(1).id == ItemCell.finderID)
        precondition(FanGeometry(labels: [], tile: tile, area: area) == nil)
        let middle = FanGeometry(labels: [100, 100], tile: tile, area: area)!, left = FanGeometry(labels: [100, 100], tile: tile.offsetBy(dx: -690, dy: 0), area: area)!
        precondition(middle.bendsRight && abs(middle.slots[0].center.x - tile.midX) < 3 && !left.bendsRight, "labels go where there is room")
    }

    static func panelFrame() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        for edge in DockEdge.allCases {
            for position in stride(from: CGFloat(40), through: 940, by: 60) {
                let tile = switch edge {
                case .bottom: CGRect(x: position, y: 5, width: 57, height: 73)
                case .left: CGRect(x: 5, y: position, width: 73, height: 57)
                case .right: CGRect(x: 1434, y: position, width: 73, height: 57)
                }
                let frame = FolderPanelFrame(tile: tile, edge: edge, on: screen, below: 949, largest: CGSize(width: 1058, height: 1000))
                precondition(CGRect(x: 7, y: 7, width: 1498, height: 935).contains(frame.area), "on screen: \(frame.area)")
                precondition(!frame.area.intersects(tile))
                for length in [220, 500, edge.isHorizontal ? frame.largest.width : frame.largest.height] {
                    let lead = frame.lead(length), tail = frame.tailPosition(length)
                    precondition(lead >= 0 && lead + length <= (edge.isHorizontal ? frame.area.width : frame.area.height) + 0.5)
                    precondition(tail > FolderPanelFrame.radius && tail < length - FolderPanelFrame.radius, "the tail leaves the corners alone")
                }
            }
        }
        let frame = FolderPanelFrame(tile: CGRect(x: 700, y: 5, width: 56, height: 73), edge: .bottom, on: screen, below: 949, largest: CGSize(width: 1058, height: 600))
        precondition(abs(frame.area.minX + frame.lead(500) + frame.tailPosition(500) - 728) < 1, "the tail points at the tile")
    }

    // MARK: Closed tiles

    static func closedTiles() {
        func picture(_ size: NSSize) -> NSImage {
            NSImage(cgImage: NSImage(size: size, flipped: false) { NSColor.red.setFill(); $0.insetBy(dx: 9, dy: 9).fill(); return true }
                .cgImage(forProposedRect: nil, context: nil, hints: nil)!, size: size)
        }
        let icons = [NSSize(width: 90, height: 40), NSSize(width: 40, height: 90), NSSize(width: 60, height: 60)].map(picture)
        precondition(FolderIcons.image(.folder, of: icons) == nil && FolderIcons.stack([]) == nil && FolderIcons.miniGrid([]) == nil)
        for look in [FolderLook.Tile.stack, .miniGrid] {
            for count in 1...3 {
                let image = TileIcons.render(FolderIcons.image(look, of: Array(icons.prefix(count)))!, side: 53, scale: 2, appearance: NSAppearance(named: .aqua)!)!
                let bitmap = NSBitmapImageRep(cgImage: image)
                func isClear(_ x: Int, _ y: Int) -> Bool { (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) < 0.15 }
                precondition(!isClear(53, 53), "something in the middle")
                precondition((0..<106).allSatisfy { isClear($0, 1) && isClear($0, 104) && isClear(1, $0) && isClear(104, $0) }, "nothing is cut off")
            }
        }
    }
}
