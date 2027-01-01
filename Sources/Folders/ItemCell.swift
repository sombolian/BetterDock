import AppKit

/// One thing in an open folder: a file, an app, a group of apps, or the way to Finder.
struct ItemCell: Identifiable, Equatable {
    enum Picture: Hashable {
        case item(URL)
        /// A plate with the first few of these on it.
        case group([URL])
        case finder
    }

    var id: String
    var name: String
    var picture: Picture
    var isFolder = false

    /// nil for a group and for "Open in Finder".
    var url: URL? { if case .item(let url) = picture { url } else { nil } }

    init(_ item: FolderItem) {
        id = Self.id(item.url)
        name = item.name
        picture = .item(item.url)
        isFolder = item.isFolder
    }

    init(id: String, name: String, picture: Picture) {
        self.id = id
        self.name = name
        self.picture = picture
    }

    static func id(_ url: URL) -> String {
        guard url.isFileURL else { return url.absoluteString }
        // Tidying a path costs more than everything else about a cell, and nearly all are tidy.
        let path = url.path, slash = UInt8(ascii: "/"), dot = UInt8(ascii: ".")
        let isTidy = !path.hasPrefix("/private") && zip(path.utf8, path.utf8.dropFirst()).allSatisfy { $0 != slash || $1 != slash && $1 != dot }
        return isTidy ? path : url.standardizedFileURL.path
    }

    static let finderID = "open-in-finder"
    static var openInFinder: ItemCell { ItemCell(id: finderID, name: FolderText.openInFinder, picture: .finder) }
    /// The way to Finder at the end of a fan that has no room for everything.
    static func moreInFinder(_ count: Int) -> ItemCell { ItemCell(id: finderID, name: FolderText.moreInFinder(count), picture: .finder) }
}

/// Apple's own words, in the user's language.
enum FolderText {
    private static let dock = Bundle(path: "/System/Library/CoreServices/Dock.app")
    static let openInFinder = dock?.localizedString(forKey: "OPEN_IN_FINDER", value: "Open in Finder", table: "DockMenus") ?? "Open in Finder"

    static func moreInFinder(_ count: Int) -> String {
        let key = count == 1 ? "%@ ONE_MORE_IN_FINDER" : "%@ MORE_IN_FINDER", english = "%@ More in Finder"
        return (dock?.localizedString(forKey: key, value: english, table: "Localizable") ?? english).replacingOccurrences(of: "%@", with: count.formatted())
    }
}
