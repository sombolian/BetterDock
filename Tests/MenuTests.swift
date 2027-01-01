import AppKit

@main struct MenuTests {
    typealias Item = AppleDockReader.MenuItem
    static let separator = Item(title: "", isSeparator: true)
    static func item(_ title: String, _ mark: Item.Mark = .none, _ children: [Item] = []) -> Item { Item(title: title, mark: mark, children: children) }

    static let tail: [Item] = [
        separator,
        item(AppleMenuText.options.text, .none, [item(AppleMenuText.keep.text, .check), item(AppleMenuText.openAtLogin.text),
                                                 item(AppleMenuText.showInFinder.text)]),
        separator, item(AppleMenuText.showAllWindows.text), item(AppleMenuText.hide.text), item(AppleMenuText.hideOthers.text),
        item(AppleMenuText.quit.text), item(AppleMenuText.forceQuit.text)
    ]

    static func window(_ pid: pid_t, _ number: Int, _ title: String, minimized: Bool = false) -> WindowInfo {
        WindowInfo(id: "\(pid):\(number)", pid: pid, windowID: 1, bundleID: "", appName: "Atlas", title: title, frame: .zero, isMinimized: minimized)
    }
    static func titles(_ entries: [AppMenu.Entry]) -> [String] { entries.map { $0.isSeparator ? "-" : $0.title } }

    static func main() {
        // One instance: exactly Apple's items, in Apple's order.
        let apple = [item("Inbox", .check), item("Draft", .diamond), separator, item("New Window"), item("New Private Window")] + tail
        let windows = [window(1, 1, "Inbox"), window(1, 2, "Draft", minimized: true)]
        let menu = AppMenu.build(for: .init(isPinned: true, isRunning: true, windows: windows), from: apple)
        precondition(titles(menu) == apple.map { $0.isSeparator ? "-" : $0.title })
        precondition(menu[0].action == .focus("1:1") && menu[0].mark == .check)
        precondition(menu[1].action == .focus("1:2") && menu[1].mark == .diamond)
        precondition(menu[3].action == .apple(apple[3]), "the app's own command goes through Apple's Dock")
        precondition(menu.last?.action == .forceQuit && menu.last?.isAlternate == true)

        // Apple shortens titles and may list a window we don't know. Its words stay.
        let short = AppMenu.build(for: .init(isPinned: true, isRunning: true, windows: [window(1, 1, "Inbox - Atlas")]),
                                  from: [item("Inbox", .check), item("Ghost")] + tail)
        precondition(short[0] == .init(title: "Inbox", action: .focus("1:1"), mark: .check))
        precondition(short[1].action == .apple(item("Ghost")))
        // An app without windows can start with a ticked command of its own.
        let ticked = AppMenu.build(for: .init(isPinned: true, isRunning: true), from: [item("Shuffle", .check)] + tail)
        precondition(ticked[0].action == .apple(item("Shuffle", .check)))

        // "Keep in Dock" speaks about our bar, whatever Apple's hidden Dock thinks.
        func keep(pinned: Bool) -> AppMenu.Entry {
            AppMenu.build(for: .init(isPinned: pinned, isRunning: true), from: apple).first { $0.title == AppleMenuText.options.text }!.children[0]
        }
        precondition(keep(pinned: true).action == .remove && keep(pinned: true).mark == .check)
        precondition(keep(pinned: false).action == .keep && keep(pinned: false).mark == .none)

        // Two instances: every window, though Apple's icon only knows its own.
        let both = [window(2, 1, "Archive")] + windows
        let shared = AppMenu.build(for: .init(isPinned: true, isRunning: true, isShared: true, windows: both), from: apple)
        precondition(titles(shared).prefix(5) == ["Archive", "Draft", "Inbox", "-", "New Window"])
        precondition(shared[0].mark == .check && shared[1].mark == .diamond && shared[2].mark == .none)

        // An app without windows starts with its own commands.
        let bare = AppMenu.build(for: .init(isPinned: true, isRunning: true), from: [item("New Window")] + tail)
        precondition(titles(bare).prefix(3) == ["New Window", "-", AppleMenuText.options.text])

        // No icon in Apple's Dock: the template says the same things.
        let own = AppMenu.build(for: .init(isPinned: false, isRunning: true, windows: [windows[0]]))
        precondition(titles(own) == ["Inbox", "-", AppleMenuText.options.text, "-", AppleMenuText.showAllWindows.text, AppleMenuText.hide.text,
                                     AppleMenuText.hideOthers.text, AppleMenuText.quit.text, AppleMenuText.forceQuit.text])
        let closed = AppMenu.build(for: .init(isPinned: true, isRunning: false))
        precondition(titles(closed) == [AppleMenuText.options.text, "-", AppleMenuText.open.text])
        precondition(closed[0].children[0].title == AppleMenuText.remove.text && closed[0].children[0].action == .remove)

        precondition(titles(AppMenu.tidy([.separator, .separator, .init(title: "A"), .separator, .separator])) == ["A"])
        precondition(AppleDockReader.combine([("a", "2"), ("a", "3"), ("b", "•"), ("b", "4")]) == ["a": "5", "b": "•"])
        print("Menu tests passed")
    }
}
