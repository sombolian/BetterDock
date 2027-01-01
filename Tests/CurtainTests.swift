import AppKit

/// Whether a window can leave unseen, and how.
@main struct CurtainTests {
    static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982), below = CGRect(x: 108, y: 982, width: 1296, height: 73)
    static let full = CGRect(x: 0, y: 33, width: 1512, height: 870), small = CGRect(x: 200, y: 200, width: 500, height: 400)

    static func surface(_ id: CGWindowID, _ pid: pid_t, _ frame: CGRect, layer: Int = 0, alpha: Double = 1) -> WindowServer.Surface {
        WindowServer.Surface([kCGWindowNumber as String: id, kCGWindowOwnerPID as String: pid, kCGWindowBounds as String: frame.dictionaryRepresentation,
                              kCGWindowLayer as String: layer, kCGWindowAlpha as String: alpha, kCGWindowIsOnscreen as String: true])!
    }

    /// App 7 minimizes window 1. Its other windows were used in the order of their numbers.
    static func way(_ surfaces: [WindowServer.Surface], active: pid_t = 7, recent: [CGWindowID] = [1, 2, 3, 4], flying: Set<CGWindowID> = [],
                    elsewhere: Bool = false) -> Curtain.Way? {
        let window = surfaces.first { $0.id == 1 }!.frame
        return Curtain.way(for: 1, of: 7, recent: recent, flying: flying, active: active, hasElsewhere: elsewhere,
                           path: Curtain.path(from: window, dock: below, displays: [screen], strip: 82), surfaces)
    }

    static func main() {
        // Alone, whatever else is on the screen.
        precondition(way([surface(1, 7, small), surface(5, 8, full)]) == .hideApp)
        precondition(way([surface(1, 7, small), surface(2, 7, CGRect(x: 205, y: 205, width: 66, height: 20)), surface(3, 7, small, alpha: 0),
                          surface(4, 7, small, layer: 101)]) == .hideApp, "the small window of the title bar buttons, invisible ones, menus")
        precondition(way([surface(1, 7, small), surface(2, 7, full)], flying: [2]) == .hideApp)

        precondition(way([surface(1, 7, small)], elsewhere: true) == nil && way([surface(1, 7, full), surface(2, 7, full)], elsewhere: true) == .behind(2))

        // Two of the same size, or the next one larger. Also when that one lies under somebody else's.
        precondition(way([surface(1, 7, full), surface(2, 7, full)]) == .behind(2))
        precondition(way([surface(1, 7, small), surface(5, 8, full), surface(2, 7, full)]) == .behind(2))
        precondition(way([surface(1, 7, full), surface(2, 7, full.offsetBy(dx: 0.5, dy: 0))]) == .behind(2))

        // The animation would stick out.
        precondition(way([surface(1, 7, full), surface(2, 7, small)]) == nil)
        precondition(way([surface(1, 7, small), surface(2, 7, small.offsetBy(dx: 20, dy: 20))]) == nil)
        // Or shine through.
        precondition(way([surface(1, 7, small), surface(2, 7, full, alpha: 0.9)]) == nil)

        // Two of the same size in the middle of the screen: it would be seen on its way down.
        precondition(way([surface(1, 7, small), surface(2, 7, small)]) == nil)
        // On one half, with the Dock reaching into the other.
        let half = CGRect(x: 0, y: 33, width: 756, height: 870)
        precondition(way([surface(1, 7, half), surface(2, 7, half)]) == nil && way([surface(1, 7, half), surface(2, 7, full)]) == .behind(2))

        // Only the one that gets the focus afterwards. Another would change the order.
        precondition(way([surface(1, 7, small), surface(2, 7, small.offsetBy(dx: 90, dy: 0)), surface(3, 7, full)]) == nil)
        precondition(way([surface(1, 7, small), surface(3, 7, full), surface(2, 7, small)], recent: [1, 3, 2]) == .behind(3))
        paths()
        strips()
        precondition(way([surface(1, 7, small), surface(9, 7, full)]) == nil, "a window nobody knows")

        // In the background nothing may rise above anybody else's window.
        precondition(way([surface(5, 8, full), surface(1, 7, full), surface(2, 7, full)], active: 8) == .behind(2))
        precondition(way([surface(5, 8, small), surface(1, 7, full), surface(6, 9, small), surface(2, 7, full)], active: 8) == nil)
        precondition(way([surface(1, 7, full), surface(2, 7, full), surface(5, 8, full)], active: 8) == nil, "nor sink")
        precondition(way([surface(5, 8, full), surface(1, 7, full), surface(2, 7, full), surface(6, 9, full)], active: 8) == .behind(2))

        precondition(Curtain.isBehind(1, 2, [surface(2, 7, full), surface(1, 7, full)]) && !Curtain.isBehind(1, 2, [surface(1, 7, full), surface(2, 7, full)]))
        precondition(!Curtain.isBehind(1, 2, [surface(1, 7, full)]))
        print("Curtain tests passed")
    }

    /// What the next window leaves open, and what has to be in its picture.
    static func strips() {
        func strip(_ next: CGRect, _ dock: CGRect = below, _ displays: [CGRect] = [screen]) -> CGRect? { Curtain.strip(beyond: next, dock: dock, displays: displays) }
        precondition(strip(full) == CGRect(x: 0, y: 903, width: 1512, height: 79))
        precondition(strip(CGRect(x: 90, y: 33, width: 1422, height: 949), CGRect(x: -73, y: 100, width: 73, height: 700)) == CGRect(x: 0, y: 0, width: 90, height: 982))
        precondition(strip(CGRect(x: 0, y: 33, width: 1422, height: 949), CGRect(x: 1512, y: 100, width: 73, height: 700)) == CGRect(x: 1422, y: 0, width: 90, height: 982))
        // Down to the edge, there is nothing to hide. Beyond half a point, whole ones.
        precondition(strip(CGRect(x: 0, y: 33, width: 1512, height: 949)) == nil && strip(CGRect(x: 0, y: 33, width: 1512, height: 960)) == nil)
        precondition(strip(CGRect(x: 0, y: 33, width: 1512, height: 869.5)) == CGRect(x: 0, y: 902, width: 1512, height: 80))
        precondition(strip(full, CGRect(x: 108, y: 900, width: 1296, height: 73)) == nil, "Apple's Dock in plain sight")
        // Only on the Dock's own display.
        let side = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        precondition(strip(full, below, [screen, side]) == CGRect(x: 0, y: 903, width: 1512, height: 79))

        // The leaving window isn't in it, nor anything from the cover upwards. Shadows reach in from above.
        let place = strip(full)!, desktop = Int(CGWindowLevelForKey(.desktopWindow))
        let pile = [surface(20, 1, screen, layer: 25), surface(21, 1, CGRect(x: 90, y: 904, width: 1300, height: 73), layer: 20), surface(22, 1, screen, layer: StripPanel.level),
                    surface(2, 7, full), surface(1, 7, full), surface(5, 8, full, alpha: 0), surface(6, 8, small), surface(7, 8, CGRect(x: 300, y: 500, width: 400, height: 460)),
                    surface(8, 9, screen, layer: desktop)]
        precondition(StripPicture.windows(pile, in: place, without: [1]) == [2, 7, 8])
        precondition(StripPicture.windows(pile, in: place, without: [1, 7]) == [2, 8], "two on their way at once")
        precondition(StripPanel.level < Int(CGWindowLevelForKey(.dockWindow)) - 1, "under the bar and under what flies")
    }

    static func paths() {
        func path(_ window: CGRect, _ dock: CGRect, strip: CGFloat = 80, _ displays: [CGRect] = [screen]) -> CGRect? {
            Curtain.path(from: window, dock: dock, displays: displays, strip: strip)
        }
        precondition(path(small, below) == CGRect(x: 108, y: 200, width: 1296, height: 702), "\(path(small, below)!)")
        precondition(path(small, CGRect(x: -73, y: 100, width: 73, height: 700)) == CGRect(x: 80, y: 100, width: 620, height: 700))
        precondition(path(small, CGRect(x: 1512, y: 100, width: 73, height: 700)) == CGRect(x: 200, y: 100, width: 1232, height: 700))
        precondition(path(small, CGRect(x: 108, y: 900, width: 1296, height: 73)) == nil, "Apple's Dock can be seen")
        // On another display than the Dock.
        let side = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        precondition(path(CGRect(x: 1700, y: 200, width: 500, height: 400), below, [screen, side]) == nil)
    }
}
