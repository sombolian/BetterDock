import AppKit

/// Follows what the user keeps in the bar. A folder that was renamed or moved is
/// still the same folder, and one that is gone is known to be gone.
/// Asks the disk, and a server that has gone away can take its time: use it off the main thread.
enum KeptItems {
    struct Finding: Equatable {
        var pins: [DockPin]
        /// Neither where they were nor anywhere else, or in the Trash.
        var gone: Set<DockPin.ID> = []
    }

    /// - app: where macOS knows an app to be.
    static func look(for pins: [DockPin], app: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }) -> Finding {
        var finding = Finding(pins: pins)
        for index in pins.indices {
            if finding.pins[index].kind == .stack {
                finding.pins[index].children = look(for: pins[index].children, app: app).pins
            } else if !find(&finding.pins[index], app: app) { finding.gone.insert(pins[index].id) }
        }
        return finding
    }

    private static func find(_ pin: inout DockPin, app: (String) -> URL?) -> Bool {
        guard [.app, .folder, .file].contains(pin.kind), let old = pin.url, old.isFileURL else { return true }
        if FileManager.default.fileExists(atPath: old.path) {
            if pin.bookmark == nil { pin.bookmark = try? old.bookmarkData() }
            return true
        }
        // An update puts the old copy aside for a moment. macOS knows the app itself.
        if pin.kind == .app, !pin.bundleID.isEmpty, let url = app(pin.bundleID), !isInTrash(url) { return true }
        var isStale = false
        if let data = pin.bookmark, let new = try? URL(resolvingBookmarkData: data, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &isStale),
           !isInTrash(new), FileManager.default.fileExists(atPath: new.path) {
            if pin.name == old.lastPathComponent { pin.name = new.lastPathComponent }
            else if pin.name == old.deletingPathExtension().lastPathComponent { pin.name = new.deletingPathExtension().lastPathComponent }
            pin.url = new
            pin.bookmark = try? new.bookmarkData()
            return true
        }
        return false
    }

    /// Whether anything is somewhere else than it was, or gone.
    static func isNews(_ finding: Finding, asked: [DockPin], gone: Set<DockPin.ID>) -> Bool {
        func places(_ pins: [DockPin]) -> [URL?] { pins.flatMap { [$0.url] + $0.children.map(\.url) } }
        return finding.gone != gone || places(finding.pins) != places(asked)
    }

    static func isInTrash(_ url: URL) -> Bool { !Set(url.pathComponents).isDisjoint(with: [".Trash", ".Trashes"]) }

    /// What was found, for every item the user hasn't changed in the meantime.
    static func merge(_ found: [DockPin], asked: [DockPin], into current: [DockPin]) -> [DockPin] {
        let answers = Dictionary(zip(asked, found).map { ($0.id, (asked: $0, found: $1)) }, uniquingKeysWith: { first, _ in first })
        return current.map { pin in answers[pin.id].flatMap { $0.asked == pin ? $0.found : nil } ?? pin }
    }
}
