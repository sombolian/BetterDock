import AppKit
import CoreServices
import UniformTypeIdentifiers

struct RecentFile: Identifiable, Equatable {
    var url: URL
    var name: String
    var used: Date
    var type: UTType
    var id: String { url.path }

    /// "12 min. ago", "Yesterday": as short as the language allows.
    func age(at now: Date = Date(), locale: Locale = .autoupdatingCurrent) -> String {
        if now.timeIntervalSince(used) < 60 { return "Just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .short
        let text = formatter.localizedString(for: used, relativeTo: now)
        return text.prefix(1).uppercased(with: locale) + text.dropFirst()
    }
}

/// The documents opened last, as Spotlight knows them. Asked once each time Start
/// opens. The files themselves are not touched, so macOS has nothing to ask about.
enum RecentFiles {
    private static let queue = DispatchQueue(label: "recent-files", qos: .userInitiated)
    private static let days = 30

    static func load(_ count: Int, then done: @escaping ([RecentFile]) -> Void) {
        #if DEBUG
        if let sample = TaskbarSamples.recentFiles { return done(sample) }
        if TestPlacement.isTest { return done([]) }
        #endif
        queue.async {
            let files = find(count)
            FolderContents.onMain { done(files) }
        }
    }

    private static func find(_ count: Int) -> [RecentFile] {
        let text = "kMDItemLastUsedDate >= $time.now(-\(days * 86_400)) && kMDItemContentTypeTree == 'public.content'"
        guard let query = MDQueryCreate(nil, text as CFString, nil, [kMDItemLastUsedDate] as CFArray) else { return [] }
        MDQuerySetSearchScope(query, [kMDQueryScopeHome] as CFArray, 0)
        MDQuerySetSortOptionFlagsForAttribute(query, kMDItemLastUsedDate, kMDQueryReverseSortOrderFlag.rawValue)
        guard MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        var files: [RecentFile] = []
        for index in 0..<MDQueryGetResultCount(query) where files.count < count {
            let item = unsafeBitCast(MDQueryGetResultAtIndex(query, index), to: MDItem.self)
            func value<Value>(_ name: CFString) -> Value? { MDItemCopyAttribute(item, name) as? Value }
            guard let path: String = value(kMDItemPath), isShown(path), let used: Date = value(kMDItemLastUsedDate) else { continue }
            let type = (value(kMDItemContentType) as String?).flatMap(UTType.init) ?? .data
            files.append(RecentFile(url: URL(fileURLWithPath: path), name: value(kMDItemDisplayName) ?? (path as NSString).lastPathComponent, used: used, type: type))
        }
        return files
    }

    /// Not what apps keep for themselves.
    static func isShown(_ path: String) -> Bool {
        !path.contains("/Library/") && !path.contains("/.") && !path.contains(".app/")
    }
}
