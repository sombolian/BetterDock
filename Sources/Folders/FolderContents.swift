import AppKit

struct FolderItem: Identifiable, Equatable {
    var url: URL
    var name: String
    var isFolder = false
    var added: Date?
    var modified: Date?
    var created: Date?
    var type = ""
    var id: URL { url }
}

/// Reads folders. Blocks on the disk: use `load` or a background queue.
enum FolderContents {
    private static let queue = DispatchQueue(label: "folder-contents", qos: .userInitiated, attributes: .concurrent, autoreleaseFrequency: .workItem)

    static func load(_ pin: DockPin, then done: @escaping ([FolderItem]) -> Void) {
        queue.async {
            let items = items(of: pin)
            onMain { done(items) }
        }
    }

    static func load(_ folder: URL, sort: FolderLook.Sort, then done: @escaping ([FolderItem]) -> Void) {
        queue.async {
            let items = items(in: folder, sort: sort)
            onMain { done(items) }
        }
    }

    /// Also while a menu is open: the main dispatch queue stands still then.
    static func onMain(_ work: @escaping () -> Void) {
        RunLoop.main.perform(inModes: [.common], block: work)
        CFRunLoopWakeUp(CFRunLoopGetMain())
    }

    static func items(of pin: DockPin) -> [FolderItem] {
        guard pin.kind == .stack else { return pin.url.map { items(in: $0, sort: pin.look.sort) } ?? [] }
        return pin.children.compactMap { child in
            child.url.map { FolderItem(url: $0, name: child.name, isFolder: child.kind == .folder) }
        }
    }

    static func items(in folder: URL, sort: FolderLook.Sort) -> [FolderItem] {
        // Dates cost time per file. Only what the order needs is asked for.
        var keys: Set<URLResourceKey> = [.isDirectoryKey, .hasHiddenExtensionKey]
        switch sort {
        case .name, .kind: break
        case .dateAdded: keys.insert(.addedToDirectoryDateKey)
        case .dateModified: keys.insert(.contentModificationDateKey)
        case .dateCreated: keys.insert(.creationDateKey)
        }
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys),
                                                                 options: .skipsHiddenFiles)) ?? []
        var kinds: [String: String] = [:]
        return sorted(urls.map { url in
            let values = try? url.resourceValues(forKeys: keys)
            var item = FolderItem(url: url, name: url.lastPathComponent.replacingOccurrences(of: ":", with: "/"),
                                  added: values?.addedToDirectoryDate, modified: values?.contentModificationDate, created: values?.creationDate)
            // The system takes 25 times as long to answer these. A plain file shows its own name.
            if values?.isDirectory != false || values?.hasHiddenExtension == true {
                let shown = try? url.resourceValues(forKeys: [.localizedNameKey, .isPackageKey])
                item.name = plain(shown?.localizedName ?? item.name)
                item.isFolder = values?.isDirectory == true && shown?.isPackage != true
            }
            if sort == .kind { item.type = kind(of: url, isPlain: values?.isDirectory == false, &kinds) }
            return item
        }, by: sort)
    }

    /// Files with the same ending are of the same kind.
    private static func kind(of url: URL, isPlain: Bool, _ known: inout [String: String]) -> String {
        let ending = url.pathExtension.lowercased()
        if isPlain, !ending.isEmpty, let hit = known[ending] { return hit }
        let kind = (try? url.resourceValues(forKeys: [.localizedTypeDescriptionKey]))?.localizedTypeDescription ?? ""
        if isPlain { known[ending] = kind }
        return kind
    }

    /// Apps go by their name alone, whatever Finder is set to show.
    static func plain(_ name: String) -> String { name.hasSuffix(".app") ? String(name.dropLast(4)) : name }

    /// Dates newest first, everything else by name.
    static func sorted(_ items: [FolderItem], by sort: FolderLook.Sort) -> [FolderItem] {
        func name(_ a: FolderItem, _ b: FolderItem) -> Bool { a.name.localizedStandardCompare(b.name) == .orderedAscending }
        func newest(_ date: KeyPath<FolderItem, Date?>) -> [FolderItem] {
            items.sorted { a, b in
                let x = a[keyPath: date] ?? .distantPast, y = b[keyPath: date] ?? .distantPast
                return x == y ? name(a, b) : x > y
            }
        }
        switch sort {
        case .name: return items.sorted(by: name)
        case .dateAdded: return newest(\.added)
        case .dateModified: return newest(\.modified)
        case .dateCreated: return newest(\.created)
        case .kind: return items.sorted { $0.type == $1.type ? name($0, $1) : $0.type.localizedStandardCompare($1.type) == .orderedAscending }
        }
    }
}
