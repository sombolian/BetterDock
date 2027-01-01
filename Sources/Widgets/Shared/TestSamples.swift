#if DEBUG
import AppKit

/// `BETTERDOCK_SAMPLE=playing`, `paused` or `none`: an invented song, invented shortcuts and
/// only Apple's own apps, because a test must not touch or picture
/// what is the user's.
enum TestSamples {
    private static let environment = ProcessInfo.processInfo.environment
    static let isActive = environment["BETTERDOCK_SAMPLE"] != nil
    /// Lets widgets work in a window that is on no screen, to picture and measure them.
    static let countsAsVisible = environment["BETTERDOCK_VISIBLE"] != nil

    static var playback: Playback? {
        guard let state = environment["BETTERDOCK_SAMPLE"], state != "none" else { return nil }
        let track = Track(title: "Paper Lanterns", artist: "The Night Ferries", album: "Harbour Lights", length: 214)
        return Playback(player: .music, track: track, isPlaying: state == "playing", position: 83, asOf: Date())
    }

    static var shortcuts: [String]? {
        isActive ? ["Morning Light", "Start Focus", "Resize Images", "Log Water", "Text I’m on My Way", "Make a PDF"] : nil
    }

    static let cover: CGImage? = NSImage(size: NSSize(width: 300, height: 300), flipped: false) { rect in
        NSGradient(colors: [.systemIndigo, .systemPink, .systemOrange])?.draw(in: rect, angle: 60)
        NSColor.white.withAlphaComponent(0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: 165, y: 160, width: 70, height: 70)).fill()
        return true
    }.cgImage(forProposedRect: nil, context: nil, hints: nil)
}
#endif
