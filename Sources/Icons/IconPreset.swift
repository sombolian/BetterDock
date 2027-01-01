import SwiftUI

enum RoundedRectanglePath {
    static func make(_ rect: CGRect, radius: CGFloat) -> CGPath {
        RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
    }
}

/// One ready-made icon.
struct IconPreset: Identifiable, Equatable {
    /// The set and the motif without its number, so that a set can be sorted anew: "FinderIcons/cat".
    var id: String
    var title: String
    var category: String
    var url: URL

    static func motif(of file: String) -> Substring {
        (file as NSString).deletingPathExtension.drop { $0.isNumber }.drop { $0 == "-" }
    }

    /// Decoded here, at the size of the picker, and not when it is first drawn.
    var thumbnail: NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 104,
                kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: 52, height: 52))
    }
}

/// A folder of ready-made icons with an index. One that is missing or empty isn't offered.
struct IconSet {
    static let finder = IconSet("FinderIcons")
    static let apps = IconSet("AppsIcons")

    let icons: [IconPreset]

    /// The second place is for pictures of your own: `Assets/Personal`, which git ignores.
    static var places: [URL] {
        guard let resources = Bundle.main.resourceURL else { return [] }
        return [resources, resources.appendingPathComponent("Personal")]
    }

    init(_ name: String, in places: [URL] = IconSet.places) {
        struct Entry: Decodable { var file: String; var title: String; var category: String? }
        let found = places.flatMap { place -> [(file: String, icon: IconPreset)] in
            let folder = place.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("index.json")),
                  let entries = try? JSONDecoder().decode([Lossy<Entry>].self, from: data) else { return [] }
            return entries.compactMap(\.value).map {
                ($0.file, IconPreset(id: "\(name)/\(IconPreset.motif(of: $0.file))", title: $0.title, category: $0.category ?? "",
                                     url: folder.appendingPathComponent($0.file)))
            }
        }
        // The files are numbered across both places.
        icons = found.sorted { $0.file < $1.file }.map(\.icon)
    }

    var sections: [(title: String, icons: [IconPreset])] {
        var titles: [String] = []
        for icon in icons where !titles.contains(icon.category) { titles.append(icon.category) }
        return titles.map { title in (title, icons.filter { $0.category == title }) }
    }
}

extension DockTile {
    /// Apps keep their own icons. Finder, folders, groups and the Trash can have another.
    var takesOwnIcon: Bool {
        switch kind {
        case .app: iconKey == AppIdentity.finder
        case .folder, .stack, .trash: true
        default: false
        }
    }

    var isApplications: Bool { pin.map(AppsCatalog.isApplications) ?? false }

    /// The ready-made icons for this tile.
    var iconSet: IconSet? {
        let set: IconSet? = switch kind {
        case .app where iconKey == AppIdentity.finder: .finder
        case .folder, .stack: .apps
        default: nil
        }
        return set?.icons.isEmpty == false ? set : nil
    }
}
