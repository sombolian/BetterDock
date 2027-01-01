import Foundation

/// How a running app is marked. What it looks like is up to the style.
enum RunningMark: String, Codable, CaseIterable { case dot, line, none }

/// What the tile under the pointer does.
enum HoverStyle: String, Codable, CaseIterable { case plate, glow, lift, none }

/// Everything about the bar's appearance, as one thing to keep and to go back to.
struct DockLook: Codable, Equatable {
    var style = BarStyle.ID.mac
    var material = BarMaterial.glass
    var tint = "#B4694A"
    var spacing = 0.0
    var padding = 0.0
    var edgeGap = 5.0
    var roundness = BarStyle.appleRoundness
    var mark = RunningMark.dot
    var hover = HoverStyle.plate
    /// Size and place are the user's own. A look only has them when they are part of it.
    var iconSize: Double?
    var edge: DockEdge?

    init(style: BarStyle.ID = .mac, material: BarMaterial = .glass, tint: String = "#B4694A", spacing: Double = 0, padding: Double = 0,
         edgeGap: Double = 5, roundness: Double = BarStyle.appleRoundness, mark: RunningMark = .dot, hover: HoverStyle = .plate,
         iconSize: Double? = nil, edge: DockEdge? = nil) {
        self.style = style
        self.material = material
        self.tint = tint
        self.spacing = spacing
        self.padding = padding
        self.edgeGap = edgeGap
        self.roundness = roundness
        self.mark = mark
        self.hover = hover
        self.iconSize = iconSize
        self.edge = edge
    }

    private enum Keys: String, CodingKey {
        case style, material, tint, spacing, padding, edgeGap, roundness, mark, hover, iconSize, edge
    }

    /// A look from another version keeps everything this one understands. Only
    /// a style that doesn't exist here makes it worthless.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self), usual = DockLook()
        func read<Value: Decodable>(_ key: Keys, _ other: Value) -> Value { (try? box.decodeIfPresent(Value.self, forKey: key)) ?? other }
        style = try box.decodeIfPresent(BarStyle.ID.self, forKey: .style) ?? .mac
        material = read(.material, usual.material)
        tint = read(.tint, usual.tint)
        spacing = read(.spacing, usual.spacing)
        padding = read(.padding, usual.padding)
        edgeGap = read(.edgeGap, usual.edgeGap)
        roundness = read(.roundness, usual.roundness)
        mark = read(.mark, usual.mark)
        hover = read(.hover, usual.hover)
        iconSize = try? box.decodeIfPresent(Double.self, forKey: .iconSize)
        edge = try? box.decodeIfPresent(DockEdge.self, forKey: .edge)
    }

    /// Whether a bar that looks like `other` is showing this look.
    func matches(_ other: DockLook) -> Bool {
        var mine = self, theirs = other
        // A colour nobody sees makes no difference.
        if material != .tinted, theirs.material != .tinted { mine.tint = ""; theirs.tint = "" }
        if iconSize == nil { theirs.iconSize = nil }
        if edge == nil { theirs.edge = nil }
        return mine == theirs
    }

    // MARK: Ready-made

    struct Preset: Identifiable {
        var name: String
        var look: DockLook
        var id: String { name }
    }

    /// The Mac's own Dock first, then the same Dock dressed differently.
    static let macPresets = [
        Preset(name: "Mac", look: DockLook()),
        Preset(name: "Clear", look: DockLook(material: .clear, padding: 2, edgeGap: 10, roundness: 1, hover: .lift)),
        Preset(name: "Midnight", look: DockLook(material: .dark, spacing: 4, mark: .line, hover: .glow)),
        Preset(name: "Clay", look: DockLook(material: .tinted, padding: 1, edgeGap: 8, roundness: 0.76, hover: .glow))
    ]
    /// One for each style that isn't the Mac's.
    static let otherDocks = [
        Preset(name: "Mac 2007", look: ShelfStyle.look), Preset(name: "iPad", look: PadStyle.look),
        Preset(name: "Windows 11", look: Taskbar.look(.windows11)), Preset(name: "Windows 10", look: Taskbar.look(.windows10))
    ]

    /// What "back to the default" means while this style is on.
    static func original(of style: BarStyle.ID) -> DockLook { (macPresets + otherDocks).first { $0.look.style == style }?.look ?? DockLook() }
}

/// The user's own looks, and what has to be remembered between two of them.
struct LookBook: Codable, Equatable {
    struct Saved: Codable, Equatable, Identifiable {
        var id = UUID().uuidString
        var name: String
        var look: DockLook
    }

    var saved: [Saved] = []
    /// The bar as it was before a preset replaced it, if it was not saved.
    var unsaved: DockLook?
    /// The user's own size and place while a look has its own.
    var ownSize: Double?
    var ownEdge: DockEdge?

    init() {}

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        // One look this version can't show must not cost the others.
        saved = (try? box.decodeIfPresent([Lossy<Saved>].self, forKey: .saved))?.compactMap(\.value) ?? []
        unsaved = try? box.decodeIfPresent(DockLook.self, forKey: .unsaved)
        ownSize = try? box.decodeIfPresent(Double.self, forKey: .ownSize)
        ownEdge = try? box.decodeIfPresent(DockEdge.self, forKey: .ownEdge)
    }

    /// "My look", "My look 2" and so on.
    func freeName(_ base: String = "My look") -> String {
        let names = Set(saved.map(\.name))
        return names.contains(base) ? (2...).lazy.map { "\(base) \($0)" }.first { !names.contains($0) }! : base
    }
}

extension DockPreferences {
    /// The bar as it is now.
    var look: DockLook {
        DockLook(style: style, material: material, tint: tint, spacing: spacing, padding: padding, edgeGap: edgeGap,
                 roundness: roundness, mark: mark, hover: hover, iconSize: iconSize, edge: edge)
    }

    /// What the running mark is, with version 2.0's switch for it.
    var runningMark: RunningMark { showsMarks ? mark : .none }

    /// Neither a preset nor saved.
    var isUnsaved: Bool {
        let now = look
        return !(DockLook.macPresets + DockLook.otherDocks).contains { $0.look.matches(now) } && !looks.saved.contains { $0.look.matches(now) }
    }

    /// Changes the whole appearance. A look that was not saved can be had back with one click.
    func apply(_ new: DockLook) {
        var book = looks
        if isUnsaved {
            // Size and place stay what they are when it comes back.
            book.unsaved = look
            book.unsaved?.iconSize = nil
            book.unsaved?.edge = nil
        }
        if book.unsaved?.matches(new) == true { book.unsaved = nil }

        // What the user chose for themselves comes back when a look has no say in it.
        if let size = new.iconSize { book.ownSize = book.ownSize ?? iconSize; iconSize = size }
        else if let own = book.ownSize { iconSize = own; book.ownSize = nil }
        if let place = new.edge { book.ownEdge = book.ownEdge ?? edge; edge = place }
        else if let own = book.ownEdge { edge = own; book.ownEdge = nil }

        style = new.style
        material = new.material
        tint = new.tint
        spacing = new.spacing
        padding = new.padding
        edgeGap = new.edgeGap
        roundness = new.roundness
        mark = new.mark
        hover = new.hover
        looks = book
    }

    /// - Returns: the new look's ID.
    @discardableResult func save(_ look: DockLook) -> String {
        let new = LookBook.Saved(name: looks.freeName(), look: look)
        looks.saved.append(new)
        looks.unsaved = nil
        return new.id
    }

    /// Version 2.0 had a switch where there is a choice now.
    func moveOldMarkSetting() {
        guard !showsMarks else { return }
        mark = .none
        showsMarks = true
    }
}
