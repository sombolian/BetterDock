import CoreGraphics

// The two effects that bend the picture. Both work on lines across the way to
// the Dock: how far each has come, and how wide the funnel is there.
extension FlightShape {
    /// The side next to the Dock leaves first and arrives first. The far side
    /// waits, so the picture stretches into the funnel and slips through it.
    func genie(_ part: CGFloat, _ p: CGFloat) -> Row {
        let from = Track(window, edge), to = Track(tile, edge)
        let start = 0.4 * (1 - part), end = 1 - 0.36 * part
        let along = mix(from.at(part), to.at(part), Self.ease((p - start) / (end - start)))
        // The funnel itself closes during the first third.
        let bend = Self.ease(p / 0.34) * Self.ease((along - from.near) / (to.near - from.near))
        return place(along: along, center: mix(from.center, to.center, bend), half: mix(from.half, to.half, bend))
    }

    /// One short pull: all of the window comes along at once, and its sides
    /// close in right behind the edge that leads.
    func suck(_ part: CGFloat, _ p: CGFloat) -> Row {
        let from = Track(window, edge), to = Track(tile, edge)
        let start = 0.1 * (1 - part), end = 1 - 0.3 * part
        let along = mix(from.at(part), to.at(part), Self.ease((p - start) / (end - start)))
        let way = min(1, max(0, (along - from.near) / (to.near - from.near)))
        let bend = 1 - pow(1 - Self.ease(p / 0.8) * way, 2.4)
        return place(along: along, center: mix(from.center, to.center, bend), half: mix(from.half, to.half, bend))
    }
}
