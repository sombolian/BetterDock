import Foundation

/// The apps on this Mac, or the items of any other folder shown in the Apps view.
enum AppsCatalog {
    private static let queue = DispatchQueue(label: "apps-catalog", qos: .userInitiated, autoreleaseFrequency: .workItem)
    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    static var folders: [URL] {
        [URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/System/Applications"), home.appendingPathComponent("Applications")]
    }

    /// Stands for all apps, for a view that has no folder in the bar.
    static let applications = DockPin(id: "applications", kind: .folder, name: "Apps", url: URL(fileURLWithPath: "/Applications", isDirectory: true),
                                      look: FolderLook(view: .apps))

    /// One Applications folder stands for all of them, like in Launchpad.
    static func isApplications(_ pin: DockPin) -> Bool {
        pin.kind == .folder && pin.url.map { url in folders.contains { $0.path == url.standardizedFileURL.path } } == true
    }

    static func load(_ pin: DockPin, then done: @escaping ([FolderItem]) -> Void) {
        guard isApplications(pin) else { return FolderContents.load(pin, then: done) }
        queue.async {
            let found = current(folders)
            FolderContents.onMain {
                nested = found.nested
                done(found.apps)
            }
        }
    }

    /// Folders in the ones above, such as Utilities, as the last `load` found them.
    private static var nested: [URL] = []

    /// Every folder whose changes matter. Never looks at the disk.
    static func watched(_ pin: DockPin) -> [URL] {
        if isApplications(pin) { return folders + nested }
        return pin.kind == .stack ? [] : [pin.url].compactMap { $0 }
    }

    /// Apps lie in the folder itself or one level down, as with Utilities and larger suites.
    static func apps(in folders: [URL]) -> [FolderItem] { scan(folders).apps }

    /// The last list, for as long as nothing was added to or removed from its folders.
    /// Listing a folder costs time and a little memory that macOS never gives back. On `queue` only.
    private static var last: (folders: [URL], changes: [timespec?], apps: [FolderItem], nested: [URL])?

    static func current(_ folders: [URL]) -> (apps: [FolderItem], nested: [URL]) {
        if let last, last.folders == folders, zip(last.changes, changes(folders + last.nested)).allSatisfy({ $0?.tv_sec == $1?.tv_sec && $0?.tv_nsec == $1?.tv_nsec }) {
            return (last.apps, last.nested)
        }
        // Looked at before reading: a change in between is seen the next time.
        let before = changes(folders), found = scan(folders)
        last = (folders, before + changes(found.nested), found.apps, found.nested)
        return found
    }

    private static func changes(_ folders: [URL]) -> [timespec?] {
        folders.map { folder in
            var info = stat()
            return stat(folder.path, &info) == 0 ? info.st_mtimespec : nil
        }
    }

    private static func scan(_ folders: [URL]) -> (apps: [FolderItem], nested: [URL]) {
        var apps: [URL] = [], nested: [URL] = []
        func read(_ folder: URL, isTop: Bool) {
            let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                                     options: .skipsHiddenFiles)) ?? []
            for url in urls {
                if url.pathExtension.lowercased() == "app" { apps.append(url); continue }
                guard isTop, let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]),
                      values.isDirectory == true, values.isSymbolicLink != true, values.isPackage != true else { continue }
                nested.append(url)
                read(url, isTop: false)
            }
        }
        folders.forEach { read($0, isTop: true) }
        var seen = Set<String>()
        let items = apps.filter { seen.insert(ItemCell.id($0)).inserted }.map { url in
            let name = (try? url.resourceValues(forKeys: [.localizedNameKey]))?.localizedName ?? url.lastPathComponent
            return FolderItem(url: url, name: FolderContents.plain(name))
        }
        return (FolderContents.sorted(items, by: .name), nested)
    }

    // MARK: About the apps, for whoever needs more than their names

    /// Paths and bundle identifiers, empty for an app without one. Reads a file per app: not for the main thread.
    static func bundleIDs(of apps: [URL]) -> [String: String] {
        var found: [String: String] = [:]
        for url in apps where url.pathExtension.lowercased() == "app" {
            let info = CFBundleCopyInfoDictionaryForURL(url as CFURL) as? [String: Any]
            found[ItemCell.id(url)] = info?["CFBundleIdentifier"] as? String ?? ""
        }
        return found
    }

    /// Paths and when each app was last opened, from Spotlight. Not for the main thread either.
    static func lastUsed(_ apps: [URL]) -> [String: Date] {
        var found: [String: Date] = [:]
        for url in apps where url.pathExtension.lowercased() == "app" {
            guard let item = MDItemCreateWithURL(nil, url.resolvingSymlinksInPath() as CFURL) else { continue }
            found[ItemCell.id(url)] = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
        }
        return found
    }
}
