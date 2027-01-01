import Foundation

/// What the user already arranged in Apple's Dock. Read once, on first run.
enum AppleLayout {
    static func read() -> [DockPin] {
        func tiles(_ key: String) -> [[String: Any]] { preference(key) as? [[String: Any]] ?? [] }
        return pins(apps: tiles("persistent-apps"), others: tiles("persistent-others"))
    }

    static var iconSize: Double? { (preference("tilesize") as? NSNumber)?.doubleValue }
    static var edge: DockEdge? { (preference("orientation") as? String).flatMap(DockEdge.init) }

    private static func preference(_ key: String) -> Any? {
        CFPreferencesCopyAppValue(key as CFString, "com.apple.dock" as CFString)
    }

    static let finder = DockPin(kind: .app, name: "Finder",
                                url: URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"),
                                bundleID: AppIdentity.finder)

    static func pins(apps: [[String: Any]], others: [[String: Any]],
                     exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> [DockPin] {
        var result = [finder]
        for tile in apps {
            if (tile["tile-type"] as? String ?? "").hasSuffix("spacer-tile") {
                result.append(DockPin(kind: .spacer, name: "Space"))
                continue
            }
            guard let data = tile["tile-data"] as? [String: Any], let url = fileURL(data), exists(url) else { continue }
            let pin = DockPin(kind: .app, name: data["file-label"] as? String ?? url.deletingPathExtension().lastPathComponent,
                              url: url, bundleID: data["bundle-identifier"] as? String ?? "")
            if !result.contains(where: { $0.isSame(as: pin) }) { result.append(pin) }
        }
        for tile in others {
            guard let data = tile["tile-data"] as? [String: Any] else { continue }
            let type = tile["tile-type"] as? String
            if type == "url-tile" {
                if let text = (data["url"] as? [String: Any])?["_CFURLString"] as? String, let url = URL(string: text),
                   var pin = DockPin.make(from: url) {
                    pin.name = data["label"] as? String ?? pin.name
                    result.append(pin)
                }
                continue
            }
            guard var url = fileURL(data) else { continue }
            let name = data["file-label"] as? String ?? url.lastPathComponent
            // An Applications folder on a disk that is gone still means "my apps".
            if !exists(url), name == "Applications" { url = URL(fileURLWithPath: "/Applications", isDirectory: true) }
            let isFolder = type == "directory-tile" || url.hasDirectoryPath || url.pathExtension.isEmpty
            result.append(DockPin(kind: isFolder ? .folder : .file, name: name, url: url, look: look(data, url)))
        }
        return result
    }

    private static func look(_ data: [String: Any], _ url: URL) -> FolderLook {
        var look = FolderLook()
        switch data["showas"] as? Int {
        case 1: look.view = .fan
        case 3: look.view = .list
        default: look.view = .grid
        }
        switch data["arrangement"] as? Int {
        case 2: look.sort = .dateAdded
        case 3: look.sort = .dateModified
        case 4: look.sort = .dateCreated
        case 5: look.sort = .kind
        default: look.sort = .name
        }
        if data["displayas"] as? Int == 0 { look.tile = .stack }
        if url.standardizedFileURL.path == "/Applications" { look.view = .apps }
        return look
    }

    private static func fileURL(_ data: [String: Any]) -> URL? {
        guard let text = (data["file-data"] as? [String: Any])?["_CFURLString"] as? String else { return nil }
        let url = text.hasPrefix("/") ? URL(fileURLWithPath: text) : URL(string: text)
        return url?.isFileURL == true ? url : nil
    }
}
