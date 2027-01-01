import Foundation

/// Finds items by name, best match first: the start of the name, the start of a
/// word, initials ("vsc"), anywhere, and last the letters in order.
enum AppsSearch {
    /// - used: when things were last opened, by `ItemCell.id`. Among equally good matches the latest comes first.
    static func find(_ query: String, in items: [FolderItem], used: [String: Date] = [:]) -> [FolderItem] {
        let query = plain(query.trimmingCharacters(in: .whitespaces))
        guard !query.isEmpty else { return items }
        let hits = items.enumerated().compactMap { index, item -> (rank: Int, age: Double, length: Int, index: Int, item: FolderItem)? in
            // An app can also be found by the name of its file, whatever language its name is shown in.
            let file = FolderContents.plain(item.url.lastPathComponent)
            guard let rank = [rank(query, item.name), file == item.name ? nil : rank(query, file)].compactMap({ $0 }).min() else { return nil }
            return (rank, used.isEmpty ? 0 : -(used[ItemCell.id(item.url)] ?? .distantPast).timeIntervalSinceReferenceDate, item.name.count, index, item)
        }
        // Letters scattered over a name only count when nothing fits better.
        let isScattered = hits.allSatisfy { $0.rank == 5 }
        return hits.filter { isScattered || $0.rank < 5 }
        .sorted { ($0.rank, $0.age, $0.length, $0.index) < ($1.rank, $1.age, $1.length, $1.index) }
        .map(\.item)
    }

    /// Lower is better, nil is no match. `query` is already plain.
    static func rank(_ query: String, _ name: String) -> Int? {
        let whole = plain(name)
        if whole == query { return 0 }
        if whole.hasPrefix(query) { return 1 }
        let words = words(name).map(plain)
        let parts = query.split(separator: " ")
        if parts.allSatisfy({ part in words.contains { $0.hasPrefix(part) } }) { return 2 }
        let letters = query.filter { $0 != " " }
        if letters.count > 1, words.compactMap(\.first).map(String.init).joined().contains(letters) { return 3 }
        if whole.contains(query) { return 4 }
        guard letters.count > 2, words.contains(where: { $0.first == letters.first }) else { return nil }
        return isSubsequence(letters, of: whole) ? 5 : nil
    }

    private static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }

    /// "QuickTime Player" has the words Quick, Time and Player.
    static func words(_ name: String) -> [String] {
        var words: [String] = [], last: Character?
        for character in name {
            guard character.isLetter || character.isNumber else { last = nil; continue }
            if let previous = last, !(character.isUppercase && previous.isLowercase) { words[words.count - 1].append(character) } else {
                words.append(String(character))
            }
            last = character
        }
        return words
    }

    private static func isSubsequence(_ letters: String, of text: String) -> Bool {
        var rest = letters[...]
        for character in text where character == rest.first { rest.removeFirst() }
        return rest.isEmpty
    }
}
