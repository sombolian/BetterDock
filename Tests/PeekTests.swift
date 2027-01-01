import AppKit

/// Previews while the pointer moves along the bar. Everything happens on an
/// invented screen far away from the real ones, with an invented pointer.
@main enum PeekTests {
    final class FarScreen: NSScreen {
        override var frame: NSRect { NSRect(x: 40_000, y: 40_000, width: 1500, height: 900) }
        override var visibleFrame: NSRect { frame }
        override func isEqual(_ object: Any?) -> Bool { self === object as? FarScreen }
    }

    static let screen = FarScreen()
    static var point = CGPoint.zero
    static let peek = PeekController()
    static var owners: [String?] = []

    static func icon(_ index: Int) -> PeekTarget {
        PeekTarget(key: "app\(index)", title: "App \(index)", icon: nil, pids: [pid_t(900_000 + index)],
                   anchor: CGRect(x: 40_500 + CGFloat(index) * 60, y: 40_010, width: 56, height: 56), edge: .bottom, screen: screen)
    }
    static func middle(_ index: Int) -> CGPoint { CGPoint(x: icon(index).anchor.midX, y: icon(index).anchor.midY) }

    static func move(to index: Int) { point = middle(index); peek.pointerEntered(icon(index)) }
    static func leave() { point = CGPoint(x: 40_100, y: 40_700); peek.pointerLeft() }
    static func wait(_ time: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(time)) }
    static var shown: String? { peek.target?.key }

    /// A player's buttons lie under the cards, and a click on one leaves the preview open.
    static func transport() {
        let anchor = icon(3).anchor
        for (edge, windows) in [(PeekEdge.bottom, 1), (.bottom, 3), (.left, 2), (.right, 1)] {
            func layout(_ has: Bool) -> PeekLayout {
                PeekLayout(windows: Array(repeating: CGSize(width: 1200, height: 800), count: windows), titleWidths: Array(repeating: 90, count: windows), anchor: anchor, edge: edge,
                           area: screen.frame, previewHeight: 132, showsPictures: true, hasTransport: has)
            }
            let plain = layout(false), player = layout(true), size = CGRect(origin: .zero, size: player.slab.size)
            precondition(plain.keys.isEmpty && player.keys.count == 3 && player.cells == plain.cells, "everything else stays as it is")
            precondition(player.slab.width == plain.slab.width && player.slab.height > plain.slab.height + 20 && player.slab.height < plain.slab.height + 40)
            if edge == .bottom { precondition(player.slab.minY == plain.slab.minY, "it grows away from the bar") }
            for (index, key) in player.keys.enumerated() {
                precondition(size.contains(key) && !player.cells.contains { $0.frame.intersects(key) }, "\(edge): under the cards")
                let middle = CGPoint(x: player.slab.minX + key.midX, y: player.slab.maxY - key.midY)
                precondition(player.key(at: middle) == index && player.cell(at: middle, scroll: 0) == nil)
            }
        }
        let list = PeekLayout(windows: [CGSize(width: 9, height: 9)], titleWidths: [90], anchor: anchor, edge: .bottom, area: screen.frame, previewHeight: 132, showsPictures: false, hasTransport: true)
        precondition(list.keys.isEmpty, "a list of names has no place for them")

        let player = PreviewPlayer()
        precondition(player.transport(for: "com.apple.finder") == nil && player.transport(for: "com.google.Chrome") == nil, "only the two that can be controlled")
        precondition(player.transport(for: "com.spotify.client") != nil && player.transport(for: "com.apple.Music") != nil)

        var pressed: [PeekTransport.Key] = [], isPlaying = false
        peek.transportOf = { $0.key == "app3" ? PeekTransport(isPlaying: isPlaying) { pressed.append($0) } : nil }
        move(to: 3); wait(peek.settings.delay + 0.2)
        guard let layout = peek.state.layout else { preconditionFailure("no preview") }
        if !layout.keys.isEmpty {
            for key in layout.keys {
                point = CGPoint(x: layout.slab.minX + key.midX, y: layout.slab.maxY - key.midY)
                peek.clicked(at: point); peek.clicked(at: point)
            }
            precondition(pressed == [.previous, .previous, .toggle, .toggle, .next, .next] && shown == "app3", "every click counts and the preview stays: \(pressed)")
            isPlaying = true
            peek.transportChanged(); wait(0.05)
            precondition(peek.state.layout?.keys == layout.keys && shown == "app3")
        }
        leave(); wait(1.2)
        move(to: 2); wait(peek.settings.delay + 0.2)
        precondition(shown == "app2" && peek.state.layout?.keys.isEmpty == true, "other apps have none")
        leave(); wait(1.2)
        peek.transportOf = { _ in nil }
    }

    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        peek.pointer = { point }
        peek.windowsOf = { pids in pids.map { window($0) } }
        peek.onTargetChange = { owners.append(shown) }
        let rest = peek.settings.delay
        precondition(rest > 0.3, "longer than the time after which a preview the pointer has left closes")

        move(to: 0); wait(rest + 0.1)
        precondition(shown == "app0")

        move(to: 1)
        precondition(shown == "app0", "it stays on the first icon")
        wait(rest - 0.1)
        precondition(shown == "app0", "until the pointer has rested on the next one, and it doesn't close meanwhile")
        wait(0.25)
        precondition(shown == "app1", "then it follows")
        precondition(owners == ["app0", "app1"], "the bar hears about it")

        for index in 2...5 { move(to: index); wait(0.09) }
        precondition(shown == "app1", "crossing icons changes nothing, however long the way is")
        wait(rest + 0.05)
        precondition(shown == "app5" && owners == ["app0", "app1", "app5"], "only the one the pointer rests on")

        move(to: 4); wait(0.15); move(to: 5); wait(rest + 0.1)
        precondition(shown == "app5" && owners.count == 3, "there and back")

        move(to: 4); wait(0.1)
        var moved = icon(5); moved.anchor.origin.x += 3
        peek.refresh(moved)
        precondition(peek.target?.anchor == moved.anchor)
        wait(rest + 0.05)
        precondition(shown == "app4", "a bar that changes size doesn't forget where the pointer is")

        move(to: 3); wait(0.1); peek.dismiss()
        precondition(shown == nil, "a click ends it")
        wait(rest + 0.15)
        precondition(shown == nil, "for good")

        leave(); wait(0.45)
        move(to: 0); wait(rest + 0.1); move(to: 1); wait(0.1); leave(); wait(rest + 0.3)
        precondition(shown == nil, "leaving the bar closes it, and nothing opens afterwards")

        highlight()
        transport()
        print("PeekTests: pass")
    }

    /// One tile is highlighted: the one the pointer is on.
    static func window(_ pid: pid_t) -> WindowInfo {
        WindowInfo(id: "w\(pid)", pid: pid, windowID: CGWindowID(pid), bundleID: "test.\(pid)", appName: "App", title: "Window",
                   frame: CGRect(x: 40_100, y: 40_100, width: 800, height: 500))
    }

    static func highlight() {
        func lit(drop: String? = nil, pressed: String? = nil, menu: String? = nil, hovered: String? = nil, owner: String? = nil) -> String? {
            BarView.highlighted(drop: drop, pressed: pressed, menu: menu, hovered: hovered, owner: owner)
        }
        precondition(lit(hovered: "b", owner: "a") == "b", "the pointer wins over the app whose preview is open")
        precondition(lit(owner: "a") == "a", "the pointer is in the preview")
        precondition(lit(menu: "a", hovered: "b") == "a", "a menu keeps its tile")
        precondition(lit(drop: "c", pressed: "b", hovered: "b", owner: "a") == "c" && lit() == nil)
    }
}
