import AppKit

/// Decides what is in an app's right-click menu. Pure: the same input gives the
/// same menu, and the tests compare it with Apple's.
enum AppMenu {
    enum Action: Equatable {
        case focus(WindowInfo.ID)
        /// An item only Apple's Dock can carry out.
        case apple(AppleDockReader.MenuItem)
        case keep, remove, showInFinder, showAllWindows, hide, hideOthers, show, open, quit, forceQuit
        case none
    }

    struct Entry: Equatable {
        var title = ""
        var action = Action.none
        var mark = AppleDockReader.MenuItem.Mark.none
        var isEnabled = true
        var isSeparator = false
        /// Shown instead of the one before while Option is held.
        var isAlternate = false
        var children: [Entry] = []
        static let separator = Entry(isSeparator: true)
    }

    struct App {
        var isPinned: Bool
        var isRunning: Bool
        var isHidden = false
        var isFinder = false
        /// More than one instance shares the tile.
        var isShared = false
        /// Can be shown in Finder.
        var hasFile = true
        /// Most recently used first.
        var windows: [WindowInfo] = []
    }

    /// Apple's menu item for item. What concerns the bar, "Keep in Dock" and
    /// "Remove from Dock", acts on our bar. The rest does what Apple's does.
    static func build(for app: App, from apple: [AppleDockReader.MenuItem]) -> [Entry] {
        let end = apple.firstIndex(where: \.isSeparator) ?? 0
        // Apple lists the windows first and marks at least one of them.
        let listed = Array(apple[..<end])
        let hasWindows = !app.windows.isEmpty && listed.contains { item in
            item.mark == .diamond || app.windows.contains { matches($0, item.title) }
        }
        var entries: [Entry] = []
        if app.isShared, !app.windows.isEmpty {
            // Apple has an icon for each instance and knows only its windows.
            entries = windowEntries(app) + (hasWindows ? [] : [.separator])
        } else if hasWindows {
            var left = app.windows
            entries = listed.map { item in
                let index = left.firstIndex { $0.displayTitle == item.title } ?? left.firstIndex { matches($0, item.title) }
                let window = index.map { left.remove(at: $0) }
                return Entry(title: item.title, action: window.map { .focus($0.id) } ?? .apple(item), mark: item.mark)
            }
        }
        return tidy(entries + apple[(hasWindows ? end : 0)...].map { entry($0, app) })
    }

    /// Apple shortens some titles: "Inbox" for "Inbox - Mail".
    private static func matches(_ window: WindowInfo, _ title: String) -> Bool {
        !title.isEmpty && (window.displayTitle == title || window.displayTitle.hasPrefix(title))
    }

    /// For an app Apple's Dock has no icon for: the same menu from Apple's template.
    static func build(for app: App) -> [Entry] {
        var entries = windowEntries(app)
        if !entries.isEmpty { entries.append(.separator) }
        if !app.isFinder {
            var options = [keep(app)]
            if app.hasFile { options.append(Entry(title: AppleMenuText.showInFinder.text, action: .showInFinder)) }
            entries += [Entry(title: AppleMenuText.options.text, children: options), .separator]
        }
        guard app.isRunning else { return entries + [Entry(title: AppleMenuText.open.text, action: .open)] }
        entries.append(Entry(title: AppleMenuText.showAllWindows.text, action: .showAllWindows))
        entries.append(app.isHidden ? Entry(title: AppleMenuText.show.text, action: .show)
                       : Entry(title: AppleMenuText.hide.text, action: .hide))
        entries.append(Entry(title: AppleMenuText.hideOthers.text, action: .hideOthers, isAlternate: true))
        if !app.isFinder {
            entries.append(Entry(title: AppleMenuText.quit.text, action: .quit))
            entries.append(Entry(title: AppleMenuText.forceQuit.text, action: .forceQuit, isAlternate: true))
        }
        return entries
    }

    /// Apple's wording: a running app is kept or not, one that isn't can only leave.
    private static func keep(_ app: App) -> Entry {
        if app.isPinned && !app.isRunning { return Entry(title: AppleMenuText.remove.text, action: .remove) }
        return Entry(title: AppleMenuText.keep.text, action: app.isPinned ? .remove : .keep, mark: app.isPinned ? .check : .none)
    }

    /// By name, the app's current window ticked, minimized ones with a diamond.
    private static func windowEntries(_ app: App) -> [Entry] {
        let current = app.windows.first { !$0.isMinimized }
        return app.windows.enumerated().sorted { a, b in
            let names = a.element.displayTitle.localizedStandardCompare(b.element.displayTitle)
            return names == .orderedSame ? a.offset < b.offset : names == .orderedAscending
        }.map { _, window in
            Entry(title: window.displayTitle, action: .focus(window.id),
                  mark: window.isMinimized ? .diamond : window.id == current?.id ? .check : .none)
        }
    }

    private static func entry(_ item: AppleDockReader.MenuItem, _ app: App) -> Entry {
        if item.isSeparator { return .separator }
        var entry = Entry(title: item.title, action: .apple(item), mark: item.mark, isEnabled: item.isEnabled)
        entry.children = item.children.map { child($0, app) }
        if !entry.children.isEmpty { entry.action = .none }
        switch item.title {
        case AppleMenuText.showAllWindows.text: entry.action = .showAllWindows
        case AppleMenuText.hide.text: entry.action = .hide
        case AppleMenuText.show.text: entry.action = .show
        case AppleMenuText.open.text: entry.action = .open
        case AppleMenuText.quit.text: entry.action = .quit
        case AppleMenuText.hideOthers.text: entry.action = .hideOthers; entry.isAlternate = true
        case AppleMenuText.forceQuit.text: entry.action = .forceQuit; entry.isAlternate = true
        case AppleMenuText.relaunch.text: entry.isAlternate = true
        default: break
        }
        return entry
    }

    private static func child(_ item: AppleDockReader.MenuItem, _ app: App) -> Entry {
        switch item.title {
        case AppleMenuText.keep.text, AppleMenuText.remove.text:
            // Apple's hidden Dock and our bar may disagree on what is kept.
            return keep(app)
        case AppleMenuText.showInFinder.text: return Entry(title: item.title, action: .showInFinder)
        default: return item.isSeparator ? .separator : Entry(title: item.title, action: .apple(item), mark: item.mark, isEnabled: item.isEnabled)
        }
    }

    /// No separator first, last or twice in a row.
    static func tidy(_ entries: [Entry]) -> [Entry] {
        var result: [Entry] = []
        for entry in entries where !entry.isSeparator || !(result.last?.isSeparator ?? true) { result.append(entry) }
        while result.last?.isSeparator == true { result.removeLast() }
        return result
    }
}
