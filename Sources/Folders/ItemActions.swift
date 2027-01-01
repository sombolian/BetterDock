import AppKit

/// What can be done with an item in an open folder, whichever view shows it.
struct ItemActions {
    var close: () -> Void
    /// Set for the items of a group, which live only in BetterDock.
    var remove: ((URL) -> Void)?
    /// Set for a group: remembers more things.
    var add: (([URL]) -> Void)?

    /// Like Apple's: Command shows the item in Finder instead.
    func open(_ url: URL, _ flags: NSEvent.ModifierFlags = []) {
        close()
        guard TestPlacement.mayTouch(url) else { return }
        if flags.contains(.command), url.isFileURL { return NSWorkspace.shared.activateFileViewerSelecting([url]) }
        let options = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open(url, configuration: options) { _, error in if error != nil { DispatchQueue.main.async { NSSound.beep() } } }
    }

    func menu(for url: URL, extra: [NSMenuItem] = []) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionItem(AppleMenuText.open.text) { open(url) })
        if url.isFileURL { menu.addItem(ActionItem(AppleMenuText.showInFinder.text) { open(url, .command) }) }
        let more = extra + (remove.map { remove in [ActionItem("Remove") { remove(url) }] } ?? [])
        if !more.isEmpty { menu.addItem(.separator()) }
        more.forEach(menu.addItem)
        return menu
    }
}
