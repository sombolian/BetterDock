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
