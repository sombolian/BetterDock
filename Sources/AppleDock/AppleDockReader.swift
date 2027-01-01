import AppKit
import ApplicationServices

/// Reads Apple's Dock through Accessibility. It keeps running while hidden and
/// is the only place that knows every app's badge and Dock menu.
/// All calls block for a few milliseconds: use them off the main thread.
final class AppleDockReader {
    struct Icon {
        fileprivate var element: AXUIElement
        var title: String
        var url: URL?
        var isRunning: Bool
        var badge: String?
    }

    static let shared = AppleDockReader()
    let queue = DispatchQueue(label: "betterdock.apple-dock", qos: .userInitiated)
    private var bundleIDs: [URL: String] = [:]
    private var lateMenus = 0

    /// The key our own tiles use for the same app.
    func key(of icon: Icon) -> String {
        guard let url = icon.url else { return "" }
        let id = bundleIDs[url] ?? Bundle(url: url)?.bundleIdentifier ?? ""
        bundleIDs[url] = id
        return AppIdentity.key(bundleID: id, url: url, fallback: "")
    }

    /// One icon per app instance, in Apple's order.
    func icons() -> [Icon] {
        guard let dock = AppleDockProcess.current else { return [] }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.5)
        return app.children.flatMap(\.children).compactMap { element in
            let names = ["AXSubrole", "AXTitle", "AXURL", "AXIsApplicationRunning", "AXStatusLabel"]
            var raw: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &raw) == .success,
                  let values = raw as? [Any], values.count == names.count,
                  values[0] as? String == "AXApplicationDockItem" else { return nil }
            let badge = (values[4] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return Icon(element: element, title: values[1] as? String ?? "", url: (values[2] as? NSURL) as URL?,
                        isRunning: (values[3] as? NSNumber)?.boolValue ?? false, badge: badge?.isEmpty == false ? badge : nil)
        }
    }

    /// Where Apple's Dock is, in Quartz coordinates. Hidden, it waits just behind its edge.
    func frame() -> CGRect? {
        guard let dock = AppleDockProcess.current else { return nil }
        return AXUIElementCreateApplication(dock.processIdentifier).limited(0.3).children.first { $0.text(kAXRoleAttribute) == kAXListRole }?.frame
    }

    /// Unread counts by app key. Several instances add up when they are numbers.
    func badges() -> [String: String] {
        Self.combine(icons().compactMap { icon in icon.badge.map { (key(of: icon), $0) } })
    }

    static func combine(_ badges: [(key: String, text: String)]) -> [String: String] {
        Dictionary(badges.map { ($0.key, $0.text) }) { a, b in
            if let x = Int(a), let y = Int(b) { return String(x + y) }
            return Int(a) == nil ? a : b
        }
    }

    /// Exposé for one app, the way Apple's Dock starts it.
    func showAllWindows(_ key: String) {
        guard let icon = icon(for: key) else { return }
        AXUIElementPerformAction(icon.element, "AXShowExpose" as CFString)
    }

    private func icon(for key: String) -> Icon? {
        let matches = icons().filter { self.key(of: $0) == key }
        return matches.first(where: \.isRunning) ?? matches.first
    }

    // MARK: Menus

    struct MenuItem: Equatable {
        enum Mark { case none, check, diamond, bullet }
        var title = ""
        var isEnabled = true
        var mark = Mark.none
        var isSeparator = false
        var children: [MenuItem] = []
        /// Titles alone can repeat, so an item is found again by its position.
        var path: [Int] = []
    }

    /// Apple's own menu for an app: opened, read and closed again before it can
    /// be noticed. nil when Apple's Dock has no icon for it or takes too long.
    func menu(for key: String) -> [MenuItem]? {
        guard let icon = icon(for: key) else { return nil }
        return withMenu(of: icon) { menu in
            let items = Self.read(menu, path: [])
            return items.isEmpty ? nil : items
        } ?? nil
    }

    /// Chooses an item in Apple's menu. The title guards against a menu that
    /// changed since it was read.
    @discardableResult
    func choose(_ item: MenuItem, for key: String) -> Bool {
        guard let icon = icon(for: key) else { return false }
        return withMenu(of: icon, closes: false) { menu in
            var level = menu
            for (depth, index) in item.path.enumerated() {
                let items = level.children
                if depth < item.path.count - 1 {
                    guard items.indices.contains(index), let next = items[index].children.first else { return false }
                    level = next
                    continue
                }
                let exact = items.indices.contains(index) && items[index].text("AXTitle") == item.title ? items[index] : nil
                guard let target = exact ?? items.first(where: { $0.text("AXTitle") == item.title }) else { return false }
                return AXUIElementPerformAction(target, kAXPressAction as CFString) == .success
            }
            return false
        } ?? false
    }

    private func withMenu<Result>(of icon: Icon, closes: Bool = true, _ body: (AXUIElement) -> Result?) -> Result? {
        lateMenus += 1 // whoever waits for an earlier menu must not close this one
        AXUIElementSetMessagingTimeout(icon.element, 1)
        guard AXUIElementPerformAction(icon.element, "AXShowMenu" as CFString) == .success else { return nil }
        guard let menu = Self.openMenu(of: icon.element, within: 1.2) else {
            closeLateMenu(of: icon.element, turn: lateMenus)
            return nil
        }
        let result = body(menu)
        if closes || (result as? Bool) == false { AXUIElementPerformAction(menu, kAXCancelAction as CFString) }
        return result
    }

    private static func openMenu(of element: AXUIElement, within limit: TimeInterval, every pause: UInt32 = 2000,
                                 while isWanted: () -> Bool = { true }) -> AXUIElement? {
        let deadline = ProcessInfo.processInfo.systemUptime + limit
        while ProcessInfo.processInfo.systemUptime < deadline, isWanted() {
            if let menu = element.children.first(where: { $0.text("AXRole") == "AXMenu" }) { return menu }
            usleep(pause)
        }
        return nil
    }

    /// A slow app's menu can still open after we have given up on it. Nobody asked
    /// for it any more, and it would sit on the screen until the next click.
    private func closeLateMenu(of element: AXUIElement, turn: Int) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let isWanted = { self?.queue.sync { self?.lateMenus == turn } ?? false }
            guard let menu = Self.openMenu(of: element, within: 20, every: 50_000, while: isWanted), isWanted() else { return }
            AXUIElementPerformAction(menu, kAXCancelAction as CFString)
        }
    }

    private static func read(_ menu: AXUIElement, path: [Int]) -> [MenuItem] {
        menu.children.enumerated().map { index, element in
            var item = MenuItem()
            item.path = path + [index]
            item.title = element.text("AXTitle") ?? ""
            item.isEnabled = (element.attribute("AXEnabled") as? NSNumber)?.boolValue ?? true
            item.isSeparator = item.title.isEmpty
            item.mark = switch element.text("AXMenuItemMarkChar") {
            case nil, "": .none
            case "✓": .check
            case "•", "●": .bullet
            default: .diamond
            }
            if let submenu = element.children.first { item.children = read(submenu, path: item.path) }
            return item
        }
    }
}

private extension AXUIElement {
    func attribute(_ name: String) -> Any? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success ? value : nil
    }
    func text(_ name: String) -> String? { attribute(name) as? String }
    var children: [AXUIElement] { attribute("AXChildren") as? [AXUIElement] ?? [] }
}
