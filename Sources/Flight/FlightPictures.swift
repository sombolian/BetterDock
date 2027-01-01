import CoreGraphics
import Foundation

/// Full-size pictures for flights. Each takes 15 to 30 ms, so they are asked for
/// when the mouse button goes down. Most clicks take longer than that.
final class FlightPictures {
    private var ready: [CGWindowID: (image: CGImage, at: TimeInterval)] = [:]
    private var waiting: [CGWindowID: [(CGImage) -> Void]] = [:]
    /// Older ones could show something else than the window does.
    private static let freshFor: TimeInterval = 0.6
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Calls back once, at once if it can. Not at all when there is no picture.
    func get(_ window: WindowInfo, _ done: @escaping (CGImage) -> Void = { _ in }) {
        let id = window.windowID
        if let known = ready[id], Self.now - known.at < Self.freshFor { return done(known.image) }
        guard waiting[id] == nil else { waiting[id]?.append(done); return }
        waiting[id] = [done]
        let asked = Self.now
        WindowThumbnails.shared.full(window) { [weak self] image in
            guard let self else { return }
            self.ready[id] = (image, asked)
            self.waiting.removeValue(forKey: id)?.forEach { $0(image) }
        }
        // Full-size pictures are large, and one that never comes must not block the next try.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.freshFor + 0.1) { [weak self] in
            guard let self else { return }
            self.ready = self.ready.filter { Self.now - $0.value.at < Self.freshFor }
            if self.ready[id] == nil { self.waiting[id] = nil }
        }
    }
}
