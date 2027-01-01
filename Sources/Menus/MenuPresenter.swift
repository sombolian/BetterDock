import AppKit

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, isOn: Bool = false, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(choose), keyEquivalent: "")
        target = self
        state = isOn ? .on : .off
    }

    required init(coder: NSCoder) { fatalError() }
    @objc private func choose() { run() }
}

extension NSMenu {
    static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu()
        items.forEach(menu.addItem)
        item.submenu = menu
        return item
    }

    /// Opens next to a tile with the small tail that points at it, the way
    /// Apple's Dock opens its own. Returns when the menu has closed.
    func open(from frame: CGRect, in view: NSView, edge: DockEdge) {
        guard let window = view.window else { return }
        let rect = view.convert(window.convertFromScreen(frame), from: nil)
        let selector = NSSelectorFromString("_popUpMenuRelativeToRect:inView:preferredEdge:flags:options:")
        if let method = class_getInstanceMethod(NSMenu.self, selector),
           let types = method_getTypeEncoding(method).map({ String(cString: $0) }),
           types.hasSuffix("@0:8{CGRect={CGPoint=dd}{CGSize=dd}}16@48Q56Q64@72") {
            typealias Open = @convention(c) (NSMenu, Selector, CGRect, NSView, UInt, UInt, NSDictionary?) -> Bool
            let side: NSRectEdge = switch edge {
            case .bottom: .minY
            case .left: .maxX
            case .right: .minX
            }
            _ = unsafeBitCast(method_getImplementation(method), to: Open.self)(self, selector, rect, view, UInt(side.rawValue), 0, nil)
            return
        }
        let point = switch edge {
        case .bottom: NSPoint(x: rect.minX, y: rect.maxY + size.height + 6)
        case .left: NSPoint(x: rect.maxX + 6, y: rect.maxY)
        case .right: NSPoint(x: rect.minX - size.width - 6, y: rect.maxY)
        }
        popUp(positioning: nil, at: point, in: view)
    }

    func fill(_ entries: [AppMenu.Entry], perform: @escaping (AppMenu.Action) -> Void) {
        removeAllItems()
        autoenablesItems = false
        for entry in entries {
            if entry.isSeparator { addItem(.separator()); continue }
            let item = ActionItem(entry.title) { perform(entry.action) }
            item.isEnabled = entry.isEnabled && (entry.action != .none || !entry.children.isEmpty)
            switch entry.mark {
            case .none: break
            case .check: item.state = .on
            case .diamond: item.state = .on; item.onStateImage = NSImage(named: "NSMenuItemDiamond") ?? item.onStateImage
            case .bullet: item.state = .on; item.onStateImage = NSImage(named: "NSMenuItemBullet") ?? item.onStateImage
            }
            if entry.isAlternate {
                item.isAlternate = true
                item.keyEquivalentModifierMask = .option
            }
            if !entry.children.isEmpty {
                let menu = NSMenu()
                menu.fill(entry.children, perform: perform)
                item.submenu = menu
            }
            addItem(item)
        }
    }
}
