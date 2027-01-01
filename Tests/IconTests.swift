import AppKit

@main struct IconTests {
    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("BetterDockIconTests-\(getpid())")

    static func picture(_ width: Int, _ height: Int, _ color: NSColor, corners: Bool = true) -> NSImage {
        NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            color.setFill()
            if corners { rect.fill() } else { NSBezierPath(ovalIn: rect).fill() }
            return true
        }
    }

    static func main() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("source.png")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let red = NSBitmapImageRep(cgImage: TileIcons.render(picture(300, 200, .red), side: 300, scale: 1, appearance: .currentDrawing())!)
        try red.representation(using: .png, properties: [:])!.write(to: source)

        let icons = CustomIcons(folder: folder.appendingPathComponent("Icons"))
        precondition(icons.image(for: "com.example.atlas") == nil, "nothing chosen shows the app's own icon")
        precondition(icons.set(CustomIcons.load(source)!, for: "com.example.atlas", isShaped: true))

        // Our copy outlives the original, and a restart.
        try FileManager.default.removeItem(at: source)
        let again = CustomIcons(folder: folder.appendingPathComponent("Icons"))
        precondition(again.image(for: "com.example.atlas") != nil && again.entries["com.example.atlas"]?.isShaped == true)

        // A missing or broken copy falls back to the original icon.
        let file = folder.appendingPathComponent("Icons/" + again.entries["com.example.atlas"]!.file)
        try Data("not a picture".utf8).write(to: file)
        precondition(CustomIcons(folder: folder.appendingPathComponent("Icons")).image(for: "com.example.atlas") == nil)
        try FileManager.default.removeItem(at: file)
        precondition(CustomIcons(folder: folder.appendingPathComponent("Icons")).image(for: "com.example.atlas") == nil)
        precondition(CustomIcons.load(folder.appendingPathComponent("nowhere.png")) == nil)

        // Replacing and removing leave no files behind.
        icons.set(picture(64, 64, .blue), for: "trash", isShaped: false)
        icons.set(picture(64, 64, .green), for: "trash", isShaped: false)
        icons.removeAll()
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("Icons").path)
        precondition(left == ["icons.json"] && icons.entries.isEmpty, "\(left)")

        // Photos get the icon shape by default, cut-out pictures don't.
        precondition(CustomIcons.isPlain(picture(400, 400, .red)) && CustomIcons.isPlain(picture(600, 300, .red)))
        precondition(!CustomIcons.isPlain(picture(400, 400, .red, corners: false)))
        let shaped = TileIcons.render(CustomIcons.shaped(picture(600, 300, .red)), side: 128, scale: 1, appearance: .currentDrawing())!
        let bitmap = NSBitmapImageRep(cgImage: shaped)
        precondition(bitmap.colorAt(x: 2, y: 64)!.alphaComponent < 0.05, "margins as on Apple's icons")
        precondition(bitmap.colorAt(x: 64, y: 16)!.redComponent > 0.8, "a wide picture fills the shape")

        // Version 1's links: Finder's is copied. Other apps have their own icons.
        let linked = folder.appendingPathComponent("linked.png")
        try red.representation(using: .png, properties: [:])!.write(to: linked)
        icons.adopt(oldPins: Data("""
        [{"id":"1","kind":"app","name":"Finder","bundleID":"com.apple.finder","children":[],"iconURL":"\(linked.absoluteString)"},
         {"id":"2","kind":"app","name":"B","bundleID":"com.example.b","children":[],"iconURL":"\(linked.absoluteString)"}]
        """.utf8))
        precondition(icons.image(for: AppIdentity.finder) != nil && icons.entries["com.example.b"] == nil)
        icons.adopt(oldPins: Data("""
        [{"id":"1","kind":"app","name":"Finder","bundleID":"com.apple.finder","children":[],"iconURL":"file:///nowhere/b.png"}]
        """.utf8))
        precondition(icons.image(for: AppIdentity.finder) != nil)
        // An update brings a new icon under the same name.
        let app = folder.appendingPathComponent("Atlas.app"), plist = app.appendingPathComponent("Contents/Info.plist")
        try FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("1".utf8).write(to: plist)
        let tile = DockTile(id: "app:atlas", kind: .app, name: "Atlas", url: app)
        func shown() -> CGImage? { TileIcons.shared.picture(for: tile, side: 32, scale: 1, trashIsFull: false, appearance: .currentDrawing()) }
        let first = shown()
        precondition(first != nil && shown() === first, "decoded once")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-500)], ofItemAtPath: plist.path)
        precondition(shown() !== first, "and again after an update")
        whichTiles()
        try sets()
        try shippedSets()
        try oldChoices()
        print("Icon tests passed")
    }

    // MARK: Ready-made icons

    static func whichTiles() {
        let apps = DockPin(id: "a", kind: .folder, name: "Applications", url: URL(fileURLWithPath: "/Applications/", isDirectory: true))
        let papers = DockPin(id: "p", kind: .folder, name: "Papers", url: URL(fileURLWithPath: "/tmp/Papers"))
        let pins = [AppleLayout.finder, DockPin(kind: .app, name: "Atlas", bundleID: "com.example.atlas"), apps, papers,
                    DockPin(id: "g", kind: .stack, name: "Group"), DockPin(kind: .file, name: "File"), DockPin(kind: .website, name: "Site"), .divider(.line)]
        let tiles = DockTiles.build(pins: pins, widgets: [.clock], running: [])
        precondition(tiles.filter(\.takesOwnIcon).map(\.id) == ["app:com.apple.finder", "a", "p", "g", "trash"])
        precondition(tiles.filter(\.isApplications).map(\.id) == ["a"])

        // An app that got another icon in version 2.0 shows its own again. A folder shows the chosen one.
        let icons = CustomIcons(folder: folder.appendingPathComponent("Tiles")), shown = TileIcons(custom: icons)
        for key in ["com.example.atlas", "a"] { icons.set(picture(64, 64, .red), for: key, isShaped: false) }
        func isRed(_ id: String) -> Bool {
            let picture = shown.image(for: tiles.first { $0.id == id }!).flatMap { TileIcons.render($0, side: 32, scale: 1, appearance: .currentDrawing()) }
            let color = NSBitmapImageRep(cgImage: picture!).colorAt(x: 2, y: 2)!
            return color.alphaComponent > 0.9 && color.redComponent > 0.8 && color.greenComponent < 0.4
        }
        precondition(isRed("a") && !isRed("app:com.example.atlas"))
    }

    /// Writes a set with pictures of one color.
    static func make(_ name: String, in place: URL, _ entries: [(file: String, title: String, category: String)]) throws {
        let folder = place.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let png = NSBitmapImageRep(cgImage: TileIcons.render(picture(256, 256, .orange), side: 256, scale: 1, appearance: .currentDrawing())!)
            .representation(using: .png, properties: [:])!
        for entry in entries { try png.write(to: folder.appendingPathComponent(entry.file)) }
        let index = entries.map { ["file": $0.file, "title": $0.title, "category": $0.category] }
        try JSONEncoder().encode(index).write(to: folder.appendingPathComponent("index.json"))
    }

    /// Ready-made icons are read in the background.
    static func wait(_ done: () -> Bool) {
        let end = Date().addingTimeInterval(5)
        while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }

    static func sets() throws {
        let place = folder.appendingPathComponent("Set"), more = place.appendingPathComponent("Personal")
        precondition(IconSet("AppsIcons", in: [place, more]).icons.isEmpty, "a missing set")
        try make("AppsIcons", in: place, [])
        precondition(IconSet("AppsIcons", in: [place, more]).icons.isEmpty, "an empty set")
        try make("AppsIcons", in: place, [("01-rocket.png", "Rocket", "Space"), ("03-crate.png", "Crate", "Boxes")])
        let two = IconSet("AppsIcons", in: [place, more])
        precondition(two.icons.map(\.id) == ["AppsIcons/rocket", "AppsIcons/crate"] && two.icons.allSatisfy { $0.thumbnail != nil })

        // The second folder's icons go where their numbers say.
        try make("AppsIcons", in: more, [("02-moon.png", "Moon", "Space")])
        let all = IconSet("AppsIcons", in: [place, more])
        precondition(all.sections.map(\.title) == ["Space", "Boxes"] && all.sections[0].icons.map(\.title) == ["Rocket", "Moon"])

        // Chosen for a folder, it is shown instead of the folder's contents, and after a restart.
        let stored = folder.appendingPathComponent("Chosen"), icons = CustomIcons(folder: stored)
        icons.set(all.icons[0], for: "a")
        icons.set(all.icons[1], for: "b")
        icons.remove("b")
        icons.set(all.icons[1], for: "c")
        icons.set(all.icons[2], for: "c")
        wait { icons.entries.count == 2 }
        precondition(icons.entries["b"] == nil && icons.entries["c"]?.preset == all.icons[2].id, "the last choice counts")
        precondition(icons.entries["a"]?.preset == "AppsIcons/rocket" && CustomIcons(folder: stored).image(for: "a") != nil)
    }

    /// What is in the repository, with and without pictures of one's own.
    static func shippedSets() throws {
        let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Assets")
        let places = [assets.appendingPathComponent("Resources"), assets.appendingPathComponent("Personal")]
        precondition(!IconSet("FinderIcons", in: [places[0]]).icons.isEmpty, "works without the personal set")
        for name in ["FinderIcons", "AppsIcons"] { for places in [[places[0]], places] {
            let icons = IconSet(name, in: places).icons
            precondition(Set(icons.map(\.id)).count == icons.count && Set(icons.map(\.title)).count == icons.count, "\(name): no duplicates")
            for icon in icons {
                precondition(!icon.title.isEmpty && !icon.category.isEmpty, icon.id)
                guard let image = icon.thumbnail?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { fatalError("\(icon.id) can't be read") }
                precondition(image.width == 104 && NSBitmapImageRep(cgImage: image).colorAt(x: 0, y: 0)!.alphaComponent < 0.05, "\(icon.id) is cut out")
            }
            let listed = Set(icons.map(\.url.path)), files = places.flatMap { place in
                ((try? FileManager.default.contentsOfDirectory(atPath: place.appendingPathComponent(name).path)) ?? [])
                    .filter { $0 != "index.json" && !$0.hasPrefix(".") }.map { place.appendingPathComponent(name).appendingPathComponent($0).path }
            }
            precondition(listed == Set(files), "\(name): the index and the files are the same")
        } }
    }

    static func oldChoices() throws {
        let place = folder.appendingPathComponent("New"), stored = folder.appendingPathComponent("Old")
        try make("FinderIcons", in: place, [("27-cat.png", "Cat", "Animals")])
        try FileManager.default.createDirectory(at: stored, withIntermediateDirectories: true)
        for name in ["1", "2", "3"] { try Data("old".utf8).write(to: stored.appendingPathComponent(name + ".png")) }
        try Data("""
        {"com.apple.finder":{"file":"1.png","isShaped":false,"preset":"09-cat.png"},"trash":{"file":"2.png","isShaped":false,"preset":"02-sunset.png"},
         "f":{"file":"3.png","isShaped":true}}
        """.utf8).write(to: stored.appendingPathComponent("icons.json"))
        let icons = CustomIcons(folder: stored)
        icons.renew(from: IconSet("Nothing", in: [place]))
        precondition(icons.entries.count == 3, "a set that can't be read changes nothing")
        let set = IconSet("FinderIcons", in: [place])
        icons.renew(from: set)
        wait { icons.entries[AppIdentity.finder]?.preset != "09-cat.png" }
        precondition(icons.entries[AppIdentity.finder]?.preset == "FinderIcons/cat" && icons.image(for: AppIdentity.finder) != nil, "the new cat")
        precondition(icons.entries["trash"] == nil, "no successor: the original")
        precondition(icons.entries["f"]?.file == "3.png", "own pictures stay")
        let entry = icons.entries[AppIdentity.finder]
        icons.renew(from: set)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        precondition(icons.entries[AppIdentity.finder] == entry, "only once")
        let left = try FileManager.default.contentsOfDirectory(atPath: stored.path)
        precondition(left.count == 3, "no files left behind: \(left)")

        // Every icon of version 2.0 that is in this copy has exactly one successor.
        let old = ["midnight", "sunset", "gold", "inverted", "retro", "blueprint", "pixel", "bubblegum", "cat", "shades", "side-eye", "derp", "monday", "sleepy",
                   "this-is-fine", "melting", "upside-down", "pirate", "detective", "evil-twin", "ghost", "old-computer"]
        let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Assets")
        let personal = assets.appendingPathComponent("Personal")
        guard FileManager.default.fileExists(atPath: personal.path) else { return }
        let ids = IconSet("FinderIcons", in: [assets.appendingPathComponent("Resources"), personal]).icons.map(\.id)
        for motif in old { precondition(ids.filter { $0 == "FinderIcons/" + motif }.count == 1, motif) }
    }
}
