import SwiftUI
import UniformTypeIdentifiers

/// Another picture for Finder, a folder or the Trash. The bar shows it at once, nothing else changes.
struct IconsPage: View {
    @ObservedObject private var preferences: DockPreferences
    @ObservedObject private var icons: CustomIcons
    @State private var selected: String?
    @State private var problem: String?
    /// Rises when a picture that is drawn in the background is ready.
    @State private var drawn = 0

    init(controller: DockController, icons: CustomIcons, selected: String? = nil) {
        preferences = controller.preferences
        self.icons = icons
        _selected = State(initialValue: selected)
    }

    private struct Choice: Identifiable {
        var tile: DockTile
        var isFull = false
        var id: String { TileIcons.key(for: tile, trashIsFull: isFull) }
        var name: String { tile.kind == .trash ? (isFull ? "Full Trash" : "Trash") : tile.name }
        /// The ones people come here for.
        var isMain: Bool { tile.kind == .app || tile.isApplications }
    }

    /// Finder and Applications, then the others as they are in the bar.
    private var choices: [Choice] {
        let all = DockTiles.build(pins: [AppleLayout.finder] + preferences.pins, widgets: [], running: []).filter(\.takesOwnIcon)
            .flatMap { $0.kind == .trash ? [Choice(tile: $0), Choice(tile: $0, isFull: true)] : [Choice(tile: $0)] }
        return all.filter(\.isMain) + all.filter { !$0.isMain }
    }

    var body: some View {
        let choices = choices, current = choices.first { $0.id == selected } ?? choices.first, _ = drawn
        SettingsGroup {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 4)], spacing: 4) {
                ForEach(choices) { choice in
                    IconButton(image: icons.image(for: choice.id) ?? original(choice), title: choice.name,
                               isSelected: choice.id == current?.id, isNamed: true) { selected = choice.id; problem = nil }
                        .onDrop(of: [.fileURL, .image], isTargeted: nil) { providers in
                            selected = choice.id
                            return drop(providers, on: choice.id)
                        }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
        }
        .onReceive(TileIcons.shared.changed) { drawn += 1 }
        if let current { editor(current) }
        if choices.contains(where: { icons.entries[$0.id] != nil }) {
            SettingsGroup { ActionRow("Everything back to its own icon", button: "Reset all icons") { icons.removeAll() } }
        }
    }

    private func original(_ choice: Choice) -> NSImage? { TileIcons.shared.original(of: choice.tile, trashIsFull: choice.isFull) }

    private func editor(_ choice: Choice) -> some View {
        SettingsGroup(choice.name) {
            HStack(spacing: 10) {
                Button("Choose picture…") { choosePicture(choice.id) }
                Button("Use an app’s icon…") { chooseApp(choice.id) }
                Button("Paste") { paste(choice.id) }
                Spacer(minLength: 0)
                if icons.entries[choice.id] != nil { Button("Use original") { icons.remove(choice.id) } }
            }
            .systemGlassButton()
            .padding(.horizontal, 14).padding(.vertical, 8)
            if let problem {
                Text(problem).font(.system(size: 11)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 8)
            }
            if let entry = icons.entries[choice.id], entry.preset == nil {
                SettingsDivider()
                ToggleRow("Give it the shape of an app icon", Binding(get: { entry.isShaped }, set: { icons.setShaped($0, for: choice.id) }))
            }
            if let set = choice.tile.iconSet {
                SettingsDivider()
                PresetPicker(set: set, original: original(choice), isOpen: choice.isMain,
                             chosen: icons.entries[choice.id].map { $0.preset ?? "" }) { preset in
                    if let preset { icons.set(preset, for: choice.id) } else { icons.remove(choice.id) }
                }
                .id(choice.id)
            }
        }
    }

    // MARK: Choosing

    private func use(_ image: NSImage?, for key: String, isShaped: Bool? = nil) {
        guard let image, icons.set(image, for: key, isShaped: isShaped ?? CustomIcons.isPlain(image)) else {
            problem = "That isn’t a picture BetterDock can read."
            return
        }
        problem = nil
    }

    private func choosePicture(_ key: String) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .icns, .svg]
        panel.prompt = "Use picture"
        if panel.runModal() == .OK, let url = panel.url { use(CustomIcons.load(url), for: key) }
    }

    private func chooseApp(_ key: String) {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = "Use icon"
        if panel.runModal() == .OK, let url = panel.url { use(NSWorkspace.shared.icon(forFile: url.path), for: key, isShaped: false) }
    }

    private func paste(_ key: String) {
        let board = NSPasteboard.general
        if let url = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first {
            use(CustomIcons.load(url), for: key)
        } else if let image = NSImage(pasteboard: board) { use(image, for: key) } else { problem = "There is no picture on the clipboard." }
    }

    private func drop(_ providers: [NSItemProvider], on key: String) -> Bool {
        guard let provider = providers.first else { return false }
        if provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                let image = url.flatMap(CustomIcons.load)
                DispatchQueue.main.async { use(image, for: key) }
            }
        } else {
            _ = provider.loadDataRepresentation(for: .image) { data, _ in
                let image = data.flatMap(NSImage.init(data:))
                DispatchQueue.main.async { use(image, for: key) }
            }
        }
        return true
    }
}

/// The ready-made icons, open for Finder and Applications and one click away for other folders.
private struct PresetPicker: View {
    var set: IconSet
    var original: NSImage?
    @State var isOpen: Bool
    /// nil: the original. Empty: the user's own picture.
    var chosen: String?
    var choose: (IconPreset?) -> Void
    @StateObject private var thumbnails = Thumbnails()

    var body: some View {
        if isOpen {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 4)], alignment: .leading, spacing: 4) {
                IconButton(image: original, title: "Original", isSelected: chosen == nil) { choose(nil) }
                ForEach(set.sections, id: \.title) { section in
                    Section {
                        ForEach(section.icons) { icon in
                            IconButton(image: thumbnails.images[icon.id], title: icon.title, isSelected: chosen == icon.id) { choose(icon) }
                        }
                    } header: {
                        Text(section.title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                            .padding(.leading, 6).padding(.top, 8).accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .padding(12)
            .task { await thumbnails.load(set) }
        } else {
            ActionRow("Ready-made icons", button: "Show") { isOpen = true }
        }
    }
}

/// Small pictures of a whole set, read in the background, so that nothing is
/// decoded while scrolling. They go when the picker does.
@MainActor private final class Thumbnails: ObservableObject {
    @Published private(set) var images: [IconPreset.ID: NSImage] = [:]

    func load(_ set: IconSet) async {
        for section in set.sections where images[section.icons[0].id] == nil {
            let new = await withTaskGroup(of: (IconPreset.ID, NSImage?).self) { group in
                for icon in section.icons { group.addTask { (icon.id, icon.thumbnail) } }
                return await group.reduce(into: images) { $0[$1.0] = $1.1 }
            }
            guard !Task.isCancelled else { return }
            images = new
        }
    }
}

private struct IconButton: View {
    var image: NSImage?
    var title: String
    var isSelected: Bool
    var isNamed = false
    var action: () -> Void
    @State private var isHovering = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 13, style: .continuous) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(nsImage: image ?? NSImage()).resizable().interpolation(.high).scaledToFit().frame(width: 52, height: 52)
                if isNamed { Text(title).font(.system(size: 11)).lineLimit(1).truncationMode(.middle) }
            }
            .padding(6)
            .frame(maxWidth: isNamed ? .infinity : nil)
            .background(Color.primary.opacity(isSelected ? 0.14 : isHovering ? 0.07 : 0), in: shape)
            .overlay { if isSelected { shape.strokeBorder(Color.accentColor, lineWidth: 2) } }
            .contentShape(shape).contentShape(.focusEffect, shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
