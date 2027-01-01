import AppKit
import SwiftUI

/// The Mac's hidden icons: apps that are open but only live in the menu bar.
struct TrayApp: Identifiable, Equatable {
    var name: String
    var url: URL
    var id: String { url.path }

    static var running: [TrayApp] {
        #if DEBUG
        if let sample = TaskbarSamples.trayApps { return sample }
        #endif
        let found = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .accessory && !$0.isTerminated }
            .compactMap { app in app.bundleURL.map { TrayApp(name: app.localizedName ?? $0.deletingPathExtension().lastPathComponent, url: $0) } }
        var seen = Set<String>()
        return found.filter { isShown($0.url.path) && seen.insert($0.id).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Something the user installed, not a helper inside another app or a part of macOS.
    static func isShown(_ path: String) -> Bool {
        path.hasSuffix(".app") && !path.dropLast(4).contains(".app/") && !path.contains("/Library/") && !path.hasPrefix("/System/") && !path.hasPrefix("/usr/")
    }
}

struct TrayAppsPanel: View {
    var apps = TrayApp.running
    var isSquare = false
    @Environment(\.closePanel) private var close
    @Environment(\.colorScheme) private var scheme
    @State private var hovered: String?

    var body: some View {
        let columns = min(max(apps.count, 1), 5)
        Group {
            if apps.isEmpty { Text("No hidden icons").font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 12).frame(height: 40) } else {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 0), count: columns), spacing: 0) {
                    ForEach(apps) { app in
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 20, height: 20)
                            .frame(width: 40, height: 40)
                            .background { RoundedRectangle(cornerRadius: isSquare ? 0 : 4).fill(Fluent(isDark: scheme == .dark).subtleHover.opacity(hovered == app.id ? 1 : 0)) }
                            .contentShape(Rectangle())
                            .onHover { hovered = $0 ? app.id : hovered == app.id ? nil : hovered }
                            .onTapGesture { open(app) }
                            .help(app.name)
                            .accessibilityElement(children: .ignore).accessibilityLabel(app.name).accessibilityAddTraits(.isButton)
                            .accessibilityAction { open(app) }
                    }
                }
                .frame(width: CGFloat(columns) * 40)
            }
        }
        .padding(isSquare ? 4 : 8)
    }

    /// Opening an app that is open already shows its window or menu.
    private func open(_ app: TrayApp) {
        close()
        guard TestPlacement.mayTouch(app.url) else { return }
        NSWorkspace.shared.openApplication(at: app.url, configuration: .init())
    }
}

/// macOS's own Notification Center, opened the only way there is: through the clock in the menu bar.
enum NotificationCenterPanel {
    /// Who has the clock: macOS 27, and the versions before it.
    private static let agent = "com.apple.MenuBarAgent", owners = [agent, "com.apple.controlcenter"]

    /// Blocks for a moment. False when the clock can't be found.
    static func open() -> Bool {
        guard !TestPlacement.isTest else { return false }
        // A click beside it closes it, and the click on our button was one.
        guard !isOpen else { return true }
        for owner in owners.lazy.compactMap({ NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }) {
            let app = AXUIElementCreateApplication(owner.processIdentifier)
            AXUIElementSetMessagingTimeout(app, 1)
            guard let bar: AXUIElement = value(app, "AXExtrasMenuBar"),
                  let clock = find(from: bar, levels: 3, children: { value($0, kAXChildrenAttribute) ?? [] },
                                   where: { (value($0, kAXIdentifierAttribute) as String?) == "com.apple.menuextra.clock" }) else { continue }
            return owner.bundleIdentifier == agent ? click(clock) : AXUIElementPerformAction(clock, kAXPressAction as CFString) == .success
        }
        return false
    }

    /// Also while it is still sliding out.
    private static var isOpen: Bool {
        guard let center = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else { return false }
        // Widgets on the desktop are its windows too, far below.
        return WindowServer.onScreen().contains { $0.pid == center.processIdentifier && $0.layer > 0 && $0.frame.width > 200 }
    }

    /// On macOS 27 a press through Accessibility opens it and closes it again at
    /// once. Only a click stays, so the pointer goes there and back.
    private static func click(_ clock: AXUIElement) -> Bool {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let position: AXValue = value(clock, kAXPositionAttribute), let extent: AXValue = value(clock, kAXSizeAttribute),
              AXValueGetValue(position, .cgPoint, &origin), AXValueGetValue(extent, .cgSize, &size), size.width > 4,
              let pointer = CGEvent(source: nil)?.location else { return false }
        let middle = CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: middle, mouseButton: .left) else { return false }
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.post(tap: .cghidEventTap)
            usleep(15_000)
        }
        CGWarpMouseCursorPosition(pointer)
        return true
    }

    /// Since macOS 27 the items sit in groups.
    static func find<Node>(from node: Node, levels: Int, children: (Node) -> [Node], where matches: (Node) -> Bool) -> Node? {
        if matches(node) { return node }
        guard levels > 0 else { return nil }
        for child in children(node) { if let found = find(from: child, levels: levels - 1, children: children, where: matches) { return found } }
        return nil
    }

    private static func value<Value>(_ element: AXUIElement, _ name: String) -> Value? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value as? Value : nil
    }
}
