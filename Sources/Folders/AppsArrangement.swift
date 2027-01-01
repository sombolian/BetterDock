import Foundation

/// The order of the Apps view and the groups the user made in it. Holds only
/// paths, so an app that is being updated finds its place again, and what kind
/// of app each one is, so one that comes back under another name does, too.
struct AppsArrangement: Codable, Equatable {
    struct Group: Codable, Equatable, Identifiable {
        var id = UUID().uuidString
        var name: String
        var apps: [String]
    }

    enum Entry: Codable, Equatable, Identifiable {
        case app(String), group(Group)
        var id: String {
            switch self {
            case .app(let id): id
            case .group(let group): group.id
            }
        }
    }

    /// Empty until the user moves something. Then every known app is in it.
    private(set) var entries: [Entry] = []
    /// Bundle identifiers of the apps above, by path.
    private(set) var bundleIDs: [String: String] = [:]

    func group(_ id: String?) -> Group? {
        entries.lazy.compactMap { if case .group(let group) = $0, group.id == id { group } else { nil } }.first
    }

    /// What there is to show. Apps that are gone leave no trace, but keep their place.
    /// - installed: identifiers and names, sorted by name.
    func visible(_ installed: [(id: String, name: String)]) -> [Entry] {
        let known = Set(installed.map(\.id))
        return complete(installed).entries.compactMap { entry in
            switch entry {
            case .app(let id): return known.contains(id) ? entry : nil
            case .group(var group):
                group.apps.removeAll { !known.contains($0) }
                return group.apps.isEmpty ? nil : .group(group)
            }
        }
    }

    /// With every installed app in it. A new one is sorted in while the apps are
    /// still in order, and comes last once the user has rearranged them.
    private func complete(_ installed: [(id: String, name: String)]) -> AppsArrangement {
        guard !entries.isEmpty else { return AppsArrangement(entries: installed.map { .app($0.id) }) }
        let names = Dictionary(installed.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }), placed = placed
        var result = self
        let loose = entries.compactMap { if case .app(let id) = $0 { names[id] } else { nil } }
        let isSorted = zip(loose, loose.dropFirst()).allSatisfy { $0.localizedStandardCompare($1) != .orderedDescending }
        for app in installed where !placed.contains(app.id) {
            let index = !isSorted ? nil : result.entries.firstIndex { entry in
                guard case .app(let id) = entry, let name = names[id] else { return false }
                return name.localizedStandardCompare(app.name) == .orderedDescending
            }
            result.entries.insert(.app(app.id), at: index ?? result.entries.count)
        }
        return result
    }

    private init(entries: [Entry]) { self.entries = entries }
    init() {}

    // MARK: Apps that were renamed or moved

    /// Every app that has a place, in a group or on its own.
    var placed: Set<String> {
        entries.reduce(into: []) { found, entry in
            switch entry {
            case .app(let id): found.insert(id)
            case .group(let group): found.formUnion(group.apps)
            }
        }
    }

    /// Whether `follow` has anything to do. Cheap, unlike reading bundle identifiers.
    func wantsBundleIDs(_ installed: Set<String>) -> Bool {
        let placed = placed
        guard !placed.isEmpty else { return false }
        return placed.contains { installed.contains($0) && bundleIDs[$0] == nil } || !placed.isSubset(of: installed) && !installed.isSubset(of: placed)
    }

    /// "Studio 4" that is now "Studio 5" takes the place of its old file.
    /// - found: bundle identifiers of everything installed, by path.
    mutating func follow(_ found: [String: String]) {
        let placed = placed, gone = placed.filter { found[$0] == nil && bundleIDs[$0] != nil }
        var moved: [String: String] = [:]
        for (id, bundle) in found.sorted(by: { $0.key < $1.key }) where !placed.contains(id) && !bundle.isEmpty {
            if let old = gone.filter({ bundleIDs[$0] == bundle && moved[$0] == nil }).min() { moved[old] = id }
        }
        entries = entries.map { entry in
            switch entry {
            case .app(let id): return .app(moved[id] ?? id)
            case .group(var group):
                group.apps = group.apps.map { moved[$0] ?? $0 }
                return .group(group)
            }
        }
        moved.keys.forEach { bundleIDs[$0] = nil }
        for id in self.placed { bundleIDs[id] = found[id] ?? bundleIDs[id] }
    }

    // MARK: Saving

    private enum Keys: String, CodingKey { case entries, bundleIDs }

    /// An entry this version can't read must not cost the others.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        entries = try box.decode([Lossy<Entry>].self, forKey: .entries).compactMap(\.value)
        bundleIDs = (try? box.decodeIfPresent([String: String].self, forKey: .bundleIDs)) ?? [:]
    }

    // MARK: Changes. `installed` is what the user saw when making them.

    typealias Installed = [(id: String, name: String)]

    /// Puts an app or a group before another entry; nil: at the end. Takes an app out of its group.
    mutating func move(_ id: String, before next: String?, _ installed: Installed) {
        guard id != next else { return }
        self = complete(installed)
        let entry: Entry
        if let index = entries.firstIndex(where: { $0.id == id }) { entry = entries.remove(at: index) } else {
            guard takeOut(id) else { return }
            entry = .app(id)
        }
        entries.insert(entry, at: entries.firstIndex { $0.id == next } ?? entries.count)
        dissolve()
    }

    /// Two apps become a group, or an app joins one. Returns the group.
    @discardableResult
    mutating func combine(_ id: String, with target: String, named name: String, _ installed: Installed) -> String? {
        guard id != target, group(id) == nil else { return nil }
        self = complete(installed)
        guard entries.contains(where: { $0.id == target }) else { return nil }
        if let index = entries.firstIndex(where: { $0.id == id }) { entries.remove(at: index) } else if !takeOut(id) { return nil }
        guard let index = entries.firstIndex(where: { $0.id == target }) else { return nil }
        defer { dissolve() }
        switch entries[index] {
        case .group(var group):
            group.apps.append(id)
            entries[index] = .group(group)
            return group.id
        case .app(let other):
            let group = Group(name: name, apps: [other, id])
            entries[index] = .group(group)
            return group.id
        }
    }

    mutating func reorder(_ id: String, in group: String, before next: String?) {
        change(group) { group in
            guard id != next, let index = group.apps.firstIndex(of: id) else { return }
            group.apps.remove(at: index)
            group.apps.insert(id, at: next.flatMap(group.apps.firstIndex(of:)) ?? group.apps.count)
        }
    }

    mutating func rename(_ group: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { change(group) { $0.name = name } }
    }

    /// The apps take the group's place.
    mutating func ungroup(_ id: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }), case .group(let group) = entries[index] else { return }
        entries.replaceSubrange(index...index, with: group.apps.map(Entry.app))
    }

    private mutating func change(_ id: String, _ change: (inout Group) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }), case .group(var group) = entries[index] else { return }
        change(&group)
        entries[index] = .group(group)
    }

    private mutating func takeOut(_ app: String) -> Bool {
        for case .group(let group) in entries where group.apps.contains(app) {
            change(group.id) { $0.apps.removeAll { $0 == app } }
            return true
        }
        return false
    }

    /// One app alone is no group.
    private mutating func dissolve() {
        entries = entries.compactMap { entry in
            guard case .group(let group) = entry, group.apps.count < 2 else { return entry }
            return group.apps.first.map(Entry.app)
        }
    }
}

/// Saved next to the other settings, one arrangement per folder shown as Apps.
final class AppsArrangementStore {
    static let shared = AppsArrangementStore(.standard)
    private static let key = "dock.appsViews"
    private let defaults: UserDefaults?
    private var all: [String: AppsArrangement] = [:]
    /// What was saved, when some of it could not be read. Set aside before anything is written over it.
    private var unread: Data?

    /// nil keeps everything in memory, for tests.
    init(_ defaults: UserDefaults?) {
        self.defaults = defaults
        guard let data = defaults?.data(forKey: Self.key) else { return }
        all = ((try? JSONDecoder().decode([String: Lossy<AppsArrangement>].self, from: data)) ?? [:]).compactMapValues(\.value)
        if !isComplete(data) { unread = data }
    }

    /// Nothing got lost if saving it again gives the same number of entries.
    private func isComplete(_ data: Data) -> Bool {
        guard let saved = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else { return false }
        return saved.allSatisfy { key, value in (value["entries"] as? [Any])?.count == all[key]?.entries.count }
    }

    subscript(key: String) -> AppsArrangement {
        get { all[key] ?? AppsArrangement() }
        set {
            guard newValue != self[key], let defaults else { all[key] = newValue; return }
            all[key] = newValue
            guard let data = try? JSONEncoder().encode(all) else { return }
            if let unread { defaults.set(unread, forKey: Self.key + ".unread") }
            unread = nil
            defaults.set(data, forKey: Self.key)
        }
    }
}
