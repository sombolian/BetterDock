import AppKit

/// What happens to files dropped on a tile. Pure, so every case can be tested.
enum DropRule {
    /// - allowed: what the app they come from permits. A browser or a chat only
    ///   hands out copies, and Option in Finder asks for one. A drop answered
    ///   with anything else is refused, or takes a file away that isn't ours to move.
    static func operation(on kind: DockTile.Kind, allowed: NSDragOperation, isSameDisk: Bool) -> NSDragOperation {
        let wishes: [NSDragOperation] = switch kind {
        case .app: [.generic, .copy, .link] // opening a file leaves it where it is
        case .stack: [.copy, .link, .generic] // a group only remembers where things are
        case .trash: [.delete, .move, .generic]
        case .folder: isSameDisk ? [.move, .generic, .copy] : [.copy, .generic] // like Finder
        default: []
        }
        return wishes.first(where: allowed.contains) ?? []
    }
}

/// Holding something dragged over an app brings it forward. The user's own
/// setting for Finder and Apple's Dock counts here too.
enum SpringLoading {
    static var isOn: Bool { UserDefaults.standard.object(forKey: "com.apple.springing.enabled") as? Bool ?? true }
    static var delay: TimeInterval { min(2, max(0.3, UserDefaults.standard.object(forKey: "com.apple.springing.delay") as? Double ?? 0.5)) }
}
