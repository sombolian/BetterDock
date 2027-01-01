import Foundation

/// Apple's own words for its Dock menus, in the user's language, read from the
/// Dock's resources. The English text is the fallback.
enum AppleMenuText: String, CaseIterable {
    case options = "OPTIONS", keep = "KEEP_IN_DOCK", remove = "REMOVE_FROM_DOCK", openAtLogin = "OPEN_AT_LOGIN"
    case showInFinder = "SHOW_IN_FINDER", showAllWindows = "SHOW_ALL_WINDOWS", hide = "HIDE", hideOthers = "HIDE_OTHERS"
    case show = "SHOW", open = "OPEN", openNamed = "OPEN_FILENAME", quit = "QUIT", forceQuit = "FORCE_QUIT", relaunch = "RELAUNCH"
    case emptyTrash = "EMPTY_TRASH", sortBy = "SORT_BY", displayAs = "DISPLAY_AS", showAs = "SHOW_AS"
    case name = "NAME", dateAdded = "DATE_ADDED", dateModified = "DATE_MODIFIED", dateCreated = "DATE_CREATED", kind = "KIND"
    case folder = "DISPLAY_AS_FOLDER", stack = "DISPLAY_AS_STACK", fan = "FAN", grid = "GRID", list = "LIST"
    case hidingOn = "TURN_HIDING_ON", hidingOff = "TURN_HIDING_OFF", magnifyOn = "TURN_MAG_ON", magnifyOff = "TURN_MAG_OFF"
    case position = "POSITION_ON_SCREEN", left = "LEFT", bottom = "BOTTOM", right = "RIGHT", settings = "DOCK_SETTINGS"

    var text: String { Self.table[rawValue] ?? english }
    func text(_ name: String) -> String { text.replacingOccurrences(of: "%@", with: name) }

    private static let table: [String: String] = {
        guard let dock = Bundle(path: "/System/Library/CoreServices/Dock.app") else { return [:] }
        var table: [String: String] = [:]
        for item in allCases {
            let text = dock.localizedString(forKey: item.rawValue, value: "", table: "DockMenus")
            if !text.isEmpty { table[item.rawValue] = text }
        }
        return table
    }()

    private var english: String {
        switch self {
        case .options: "Options"
        case .keep: "Keep in Dock"
        case .remove: "Remove from Dock"
        case .openAtLogin: "Open at Login"
        case .showInFinder: "Show in Finder"
        case .showAllWindows: "Show All Windows"
        case .hide: "Hide"
        case .hideOthers: "Hide Others"
        case .show: "Show"
        case .open: "Open"
        case .openNamed: "Open “%@”"
        case .quit: "Quit"
        case .forceQuit: "Force Quit"
        case .relaunch: "Relaunch"
        case .emptyTrash: "Empty Trash"
        case .sortBy: "Sort by"
        case .displayAs: "Display as"
        case .showAs: "View content as"
        case .name: "Name"
        case .dateAdded: "Date Added"
        case .dateModified: "Date Modified"
        case .dateCreated: "Date Created"
        case .kind: "Kind"
        case .folder: "Folder"
        case .stack: "Stack"
        case .fan: "Fan"
        case .grid: "Grid"
        case .list: "List"
        case .hidingOn: "Turn Hiding On"
        case .hidingOff: "Turn Hiding Off"
        case .magnifyOn: "Turn Magnification On"
        case .magnifyOff: "Turn Magnification Off"
        case .position: "Position on Screen"
        case .left: "Left"
        case .bottom: "Bottom"
        case .right: "Right"
        case .settings: "Dock Settings…"
        }
    }
}
