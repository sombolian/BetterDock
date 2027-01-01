import AppKit

enum DockEdge: String, Codable, CaseIterable {
    case bottom, left, right
    var isHorizontal: Bool { self == .bottom }
}

/// One slot in the bar.
struct DockTile: Identifiable, Equatable {
    enum Kind: Equatable {
        case app, spacer, separator, widget(DockWidget), folder, file, website, stack, trash
        /// A separator the user added. `separator` is the bar's own.
        case line
        /// Some styles have a button that opens all apps.
        case launcher
    }

    var id: String
    var kind: Kind
    var name: String
    var pin: DockPin?
    var bundleID = ""
    var url: URL?
    /// Every running instance, most recently used first.
    var pids: [pid_t] = []
    var isActive = false
    var badge: String?
    /// The one window this tile stands for, in styles with a button for each.
    var window: WindowInfo.ID?
    /// Kept, but the app or file no longer exists.
    var isMissing = false

    var isRunning: Bool { !pids.isEmpty }
    /// Reacts to the pointer.
    var isInteractive: Bool { kind != .spacer && kind != .separator && kind != .line }
    /// Belongs to the group before the separator.
    var isAppSide: Bool { kind == .app || isDivider && pin?.isBehind != true }
    var isWidget: Bool { if case .widget = kind { true } else { false } }
    /// A space or line the user can move and remove.
    var isDivider: Bool { kind == .spacer || kind == .line }
    /// Names the app or item for custom icons. Survives restarts and updates.
    var iconKey: String { kind == .app ? String(id.dropLast(window.map { $0.count + 1 } ?? 0).dropFirst(4)) : id }
}

struct RunningApp: Equatable {
    var pid: pid_t
    var bundleID: String
    var url: URL?
    var name: String
    var key: String { AppIdentity.key(bundleID: bundleID, url: url, fallback: "pid:\(pid)") }
}

enum DockTiles {
    static let trashID = "trash"
    /// The line behind the widgets. They are neither apps nor folders.
    static let widgetsEnd = "separator:widgets"

    /// Pinned apps, then running ones, a separator, then widgets, another separator, folders and Trash.
    /// `running` is in launch order, `recent` holds pids most recently used first.
    static func build(pins: [DockPin], widgets: [DockWidget], running: [RunningApp], recent: [pid_t] = [],
                      front: pid_t? = nil, badges: [String: String] = [:], recentApps: [DockPin] = []) -> [DockTile] {
        var instances = Dictionary(grouping: running, by: \.key)
        var tiles: [DockTile] = []

        func app(_ key: String, pin: DockPin?) -> DockTile {
            let apps = instances.removeValue(forKey: key) ?? []
            let pids = apps.enumerated().sorted { a, b in
                (recent.firstIndex(of: a.element.pid) ?? .max, a.offset) < (recent.firstIndex(of: b.element.pid) ?? .max, b.offset)
            }.map(\.element.pid)
            return DockTile(id: "app:" + key, kind: .app, name: apps.first?.name ?? pin?.name ?? "", pin: pin,
                            bundleID: apps.first?.bundleID ?? pin?.bundleID ?? "", url: pin?.url ?? apps.first?.url,
                            pids: pids, isActive: front.map(pids.contains) ?? false, badge: badges[key])
        }

        var seen = Set<String>()
        for pin in pins where pin.isApp {
            if pin.isDivider {
                tiles.append(DockTile(id: pin.id, kind: pin.kind == .line ? .line : .spacer, name: pin.name, pin: pin))
            } else if seen.insert(pin.appKey).inserted {
                tiles.append(app(pin.appKey, pin: pin))
            }
        }
        for running in running where instances[running.key] != nil { tiles.append(app(running.key, pin: nil)) }
        for quit in recentApps where !tiles.contains(where: { $0.id == "app:" + quit.appKey }) {
            tiles.append(DockTile(id: "app:" + quit.appKey, kind: .app, name: quit.name, bundleID: quit.bundleID, url: quit.url))
        }

        tiles.append(DockTile(id: "separator", kind: .separator, name: ""))
        for widget in widgets {
            tiles.append(DockTile(id: "widget:" + widget.rawValue, kind: .widget(widget), name: widget.title))
        }
        if !widgets.isEmpty { tiles.append(DockTile(id: widgetsEnd, kind: .separator, name: "")) }
        for pin in pins where !pin.isApp {
            let kind: DockTile.Kind = switch pin.kind {
            case .file: .file
            case .website: .website
            case .stack: .stack
            case .spacer: .spacer
            case .line: .line
            default: .folder
            }
            tiles.append(DockTile(id: pin.id, kind: kind, name: pin.name, pin: pin, url: pin.url))
        }
        tiles.append(DockTile(id: trashID, kind: .trash, name: "Trash"))
        return tiles
    }

    /// The places a tile of one group can have in `tiles`, which doesn't contain
    /// it. Finder stays first and the Trash behind everything the user added.
    static func room(forApps: Bool, in tiles: [DockTile]) -> ClosedRange<Int> {
        if forApps {
            var start = tiles.firstIndex(where: \.isAppSide) ?? tiles.firstIndex { $0.kind != .launcher } ?? tiles.count
            var end = start
            while end < tiles.count, tiles[end].isAppSide { end += 1 }
            if start < tiles.count, tiles[start].bundleID == AppIdentity.finder { start += 1 }
            return start...max(start, end)
        }
        let end = tiles.firstIndex { $0.kind == .trash } ?? tiles.count
        var start = end
        while start > 0, !tiles[start - 1].isAppSide, tiles[start - 1].kind != .separator, tiles[start - 1].kind != .launcher { start -= 1 }
        return start...end
    }

    /// Whether something put at `index` belongs to the folders rather than the apps.
    static func isBehind(_ index: Int, in tiles: [DockTile]) -> Bool { !room(forApps: true, in: tiles).contains(index) }

    /// The index a dragged tile gets when the pointer is at `index`.
    /// - before: the order when the drag began.
    static func landing(_ tile: DockTile, at index: Int, in tiles: [DockTile], from before: [DockTile]) -> Int {
        func nearest(_ range: ClosedRange<Int>) -> Int { min(range.upperBound, max(range.lowerBound, index)) }
        if tile.isWidget, let end = tiles.firstIndex(where: { $0.id == widgetsEnd }) {
            var start = end
            while start > 0, tiles[start - 1].isWidget { start -= 1 }
            return nearest(start...end)
        }
        let apps = room(forApps: true, in: tiles), others = room(forApps: false, in: tiles)
        // Spaces and lines go anywhere.
        if tile.isDivider { return abs(nearest(apps) - index) <= abs(nearest(others) - index) ? nearest(apps) : nearest(others) }
        // An app that isn't kept and has its own group behind the others stays there unless it is pulled out.
        if tile.kind == .app, tile.pin == nil, index > apps.upperBound, let old = before.firstIndex(where: { $0.id == tile.id }),
           old > apps.upperBound { return old }
        return nearest(tile.isAppSide ? apps : others)
    }

    /// Apps that were open a moment ago, newest first. Kept ones have their own place already.
    static func recentApps(_ known: [DockPin], quit: [RunningApp], pins: [DockPin], limit: Int = 3) -> [DockPin] {
        let kept = Set(pins.filter { $0.kind == .app }.map(\.appKey))
        let new = quit.filter { !$0.name.isEmpty && !kept.contains($0.key) && $0.url != nil }.map {
            DockPin(id: "recent:" + $0.key, kind: .app, name: $0.name, url: $0.url, bundleID: $0.bundleID)
        }
        var seen = Set<String>()
        return Array((new + known).filter { !kept.contains($0.appKey) && seen.insert($0.appKey).inserted }.prefix(limit))
    }

    /// The tile of the folder a file is in.
    static func folder(of file: String, in tiles: [DockTile]) -> DockTile? {
        let folder = URL(fileURLWithPath: file).deletingLastPathComponent().resolvingSymlinksInPath().path
        return tiles.first { $0.kind == .folder && $0.url?.resolvingSymlinksInPath().path == folder }
    }

    /// What a tile dropped at this place comes before: the next one of its own
    /// group. A folder dropped in front of the widgets is the first folder, not the last.
    static func next(of tile: DockTile, at index: Int, in order: [DockTile]) -> DockTile? {
        order[min(index, order.count)...].first {
            tile.isWidget ? $0.isWidget : $0.pin?.isApp == tile.isAppSide
        }
    }

    /// Puts a pin before another one, or at the end of its own group.
    static func place(_ pin: DockPin, before target: String?, in pins: [DockPin]) -> [DockPin] {
        guard target != pin.id else { return pins }
        var result = pins.filter { $0.id != pin.id }
        let index = result.firstIndex { $0.id == target && $0.isApp == pin.isApp }
            ?? (pin.isApp ? (result.lastIndex(where: \.isApp) ?? -1) + 1 : result.count)
        result.insert(pin, at: index)
        // Finder stays first, as in Apple's Dock.
        if let finder = result.firstIndex(where: { $0.bundleID == AppIdentity.finder && $0.kind == .app }), finder > 0 {
            result.insert(result.remove(at: finder), at: 0)
        }
        return result
    }
}
