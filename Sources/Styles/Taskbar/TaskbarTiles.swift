import Foundation

/// A button for every window, with its title, instead of one for each app.
enum TaskbarTiles {
    /// An app's windows stand where the app stands.
    /// - windows: of all apps, most recently used first.
    static func perWindow(_ tiles: [DockTile], windows: [WindowInfo]) -> [DockTile] {
        let byProcess = Dictionary(grouping: windows, by: \.pid)
        return tiles.flatMap { tile -> [DockTile] in
            guard tile.kind == .app else { return [tile] }
            let own = tile.pids.flatMap { byProcess[$0] ?? [] }
            guard !own.isEmpty else { return [tile] }
            // The window used last is the active one. The order never follows it.
            let front = tile.isActive ? own.first { !$0.isMinimized && !$0.isHidden }?.id : nil
            return own.sorted { ($0.pid, $0.windowID) < ($1.pid, $1.windowID) }.enumerated().map { index, window in
                var button = tile
                button.id = tile.id + "#" + window.id
                button.window = window.id
                button.name = window.displayTitle
                button.isActive = window.id == front
                // An unread count belongs to the app, not to each window.
                if index > 0 { button.badge = nil }
                return button
            }
        }
    }

    /// The tiles with a title: windows, and open apps that have none and are not kept.
    static func titled(_ tiles: [DockTile]) -> Set<DockTile.ID> {
        Set(tiles.filter { $0.kind == .app && ($0.window != nil || ($0.pin == nil && $0.isRunning)) }.map(\.id))
    }
}
