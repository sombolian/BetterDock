import AppKit

/// Something the user keeps in the bar.
struct DockPin: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case app, spacer
        /// A separator of the user's own.
        case line
        // Everything from here on lives after the separator.
        case folder, file, website
        /// A group of apps, files or links that exists only in BetterDock.
        case stack
    }

    var id = UUID().uuidString
    var kind: Kind
    var name: String
    var url: URL?
    var bundleID = ""
    var children: [DockPin] = []
    var look = FolderLook()
    /// A space or line among the folders instead of the apps.
    var isBehind = false
    /// How macOS finds the file again after it was renamed or moved. `KeptItems` fills it in.
    var bookmark: Data?

    var isDivider: Bool { kind == .spacer || kind == .line }
    var isApp: Bool { kind == .app || isDivider && !isBehind }

    /// A space or line on either side of the bar.
    static func divider(_ kind: Kind, behind: Bool = false) -> DockPin {
        var pin = DockPin(kind: kind, name: kind == .line ? "Line" : "Space")
        pin.isBehind = behind
        return pin
    }

    init(id: String = UUID().uuidString, kind: Kind, name: String, url: URL? = nil, bundleID: String = "",
         children: [DockPin] = [], look: FolderLook = .init()) {
        self.id = id
        self.kind = kind
        self.name = name
        self.url = url
        self.bundleID = bundleID
        self.children = children
        self.look = look
    }

    private enum Keys: String, CodingKey { case id, kind, name, url, bundleID, children, look, isBehind, bookmark }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        kind = try box.decode(Kind.self, forKey: .kind)
        id = try box.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try box.decodeIfPresent(String.self, forKey: .name) ?? ""
        url = try box.decodeIfPresent(URL.self, forKey: .url)
        bundleID = try box.decodeIfPresent(String.self, forKey: .bundleID) ?? ""
        children = try box.decodeIfPresent([Lossy<DockPin>].self, forKey: .children)?.compactMap(\.value) ?? []
        look = (try? box.decodeIfPresent(FolderLook.self, forKey: .look)) ?? .init()
        isBehind = (try? box.decodeIfPresent(Bool.self, forKey: .isBehind)) ?? false
        bookmark = try? box.decodeIfPresent(Data.self, forKey: .bookmark)
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: Keys.self)
        try box.encode(id, forKey: .id)
        try box.encode(kind, forKey: .kind)
        try box.encode(name, forKey: .name)
        try box.encodeIfPresent(url, forKey: .url)
        try box.encode(bundleID, forKey: .bundleID)
        if !children.isEmpty { try box.encode(children, forKey: .children) }
        if !isApp, !isDivider { try box.encode(look, forKey: .look) }
        if isBehind { try box.encode(isBehind, forKey: .isBehind) }
        try box.encodeIfPresent(bookmark, forKey: .bookmark)
    }

    /// The same app, folder or link, wherever it was added from.
    func isSame(as other: DockPin) -> Bool {
        if isDivider || other.isDivider { return id == other.id }
        if kind == .app && other.kind == .app { return appKey == other.appKey }
        guard let a = url, let b = other.url else { return id == other.id }
        return a.isFileURL && b.isFileURL ? a.standardizedFileURL.path == b.standardizedFileURL.path : a == b
    }

    var appKey: String { AppIdentity.key(bundleID: bundleID, url: url, fallback: "pin:" + id) }

    static func make(from url: URL) -> DockPin? {
        guard url.isFileURL else {
            guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""), let host = url.host else { return nil }
            return DockPin(kind: .website, name: host.hasPrefix("www.") ? String(host.dropFirst(4)) : host, url: url)
        }
        let url = url.standardizedFileURL
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .localizedNameKey]) else { return nil }
        if url.pathExtension.lowercased() == "app" {
            return DockPin(kind: .app, name: url.deletingPathExtension().lastPathComponent, url: url,
                           bundleID: Bundle(url: url)?.bundleIdentifier ?? "")
        }
        let folder = values.isDirectory == true && values.isPackage != true
        return DockPin(kind: folder ? .folder : .file, name: values.localizedName ?? url.lastPathComponent, url: url)
    }
}

/// How a folder tile looks closed, and how it opens.
struct FolderLook: Codable, Equatable {
    enum View: String, Codable, CaseIterable { case fan, grid, list, apps }
    enum Tile: String, Codable, CaseIterable { case folder, stack, miniGrid }
    enum Sort: String, Codable, CaseIterable { case name, dateAdded, dateModified, dateCreated, kind }
    var view = View.grid
    var tile = Tile.folder
    var sort = Sort.name
}

/// Skips an array element this version can't read instead of losing the array.
struct Lossy<Value: Decodable>: Decodable {
    var value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

enum AppIdentity {
    static let finder = "com.apple.finder"

    /// All copies and instances of an app share one key, and so one tile.
    static func key(bundleID: String, url: URL?, fallback: String) -> String {
        if !bundleID.isEmpty { return bundleID.lowercased() }
        if let url, url.isFileURL { return url.standardizedFileURL.path }
        return fallback
    }
}
