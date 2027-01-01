import SwiftUI

/// Every folder and group in the bar: how it opens, how it looks closed, and what is in it.
struct FoldersPage: View {
    @ObservedObject var preferences: DockPreferences
    @ObservedObject private var icons = TileIcons.shared.custom
    @StateObject private var previews = FolderPreviews()
    @State private var selection: DockPin.ID?
    @State private var asksToRemove = false

    private var folders: [DockPin] { preferences.pins.filter { $0.kind == .folder || $0.kind == .stack } }
    private var selected: DockPin? { folders.first { $0.id == selection } ?? folders.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsGroup {
                if folders.isEmpty {
                    Text("No folders in the Dock").font(.system(size: 13)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 22)
                } else { strip }
            }
            HStack(spacing: 10) {
                Button("Add folder…", action: addFolder).systemGlassButton()
                Button("New group", action: addGroup).systemGlassButton()
            }
            .padding(.top, -8)
            if let pin = selected { options(pin) }
        }
        .onAppear { previews.show(selected, all: folders) }
        .onChange(of: selected) { _, pin in previews.show(pin, all: folders) }
        .onChange(of: folders) { _, folders in previews.show(selected, all: folders) }
    }

    private var strip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(folders) { pin in
                    Button { selection = pin.id } label: {
                        VStack(spacing: 5) {
                            FolderPicture(image: icons.image(for: pin.id) ?? previews.tiles[pin.id]).frame(width: 48, height: 48)
                            Text(pin.name).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
                        }
                        .padding(.horizontal, 6).padding(.vertical, 8)
                        .frame(width: 84)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(pin.id == selected?.id ? 0.1 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(pin.id == selected?.id ? .isSelected : [])
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 4)
        }
    }

    // MARK: One folder

    @ViewBuilder
    private func options(_ pin: DockPin) -> some View {
        SettingsGroup("Opens as", footer: pin.look.view == .fan ? "With the Dock at the side, the grid opens instead." : nil) {
            HStack(spacing: 6) {
                ForEach(FolderLook.View.allCases, id: \.self) { view in
                    ChoiceCard(title: view.title, isOn: pin.look.view == view) { change(pin) { $0.look.view = view } } preview: {
                        OpenPreview(view: view, icons: previews.icons)
                    }
                }
            }
            .padding(10)
        }
        SettingsGroup("In the Dock") {
            HStack(spacing: 6) {
                ForEach(FolderLook.Tile.allCases, id: \.self) { tile in
                    ChoiceCard(title: tile.title, isOn: pin.look.tile == tile && icons.entries[pin.id] == nil) {
                        icons.remove(pin.id) // it would hide the choice
                        change(pin) { $0.look.tile = tile }
                    } preview: {
                        FolderPicture(image: previews.looks[tile]).frame(width: 53, height: 53)
                    }
                }
            }
            .padding(10)
        }
        if pin.kind == .stack { GroupItems(pin: pin, icons: previews.items, change: { change(pin, $0) }) }
        SettingsGroup {
            if pin.kind == .stack {
                SettingsRow("Name") {
                    TextField("Name", text: Binding(get: { pin.name }, set: { name in change(pin) { $0.name = name } }))
                        .textFieldStyle(.roundedBorder).frame(width: 200)
                }
            } else {
                ChoiceRow("Sort by", Binding(get: { pin.look.sort }, set: { sort in change(pin) { $0.look.sort = sort } }),
                          FolderLook.Sort.allCases.map { ($0, $0.title) })
            }
            SettingsDivider()
            ActionRow("Remove from Dock", detail: pin.kind == .stack ? "Deletes the group. The items themselves stay where they are."
                      : "The folder itself stays where it is.", button: "Remove") {
                if pin.children.isEmpty { remove(pin) } else { asksToRemove = true }
            }
        }
        .confirmationDialog("Remove the group “\(pin.name)”?", isPresented: $asksToRemove) {
            Button("Remove", role: .destructive) { remove(pin) }
        }
    }

    private func change(_ pin: DockPin, _ change: (inout DockPin) -> Void) {
        if let index = preferences.pins.firstIndex(where: { $0.id == pin.id }) { change(&preferences.pins[index]) }
    }

    private func remove(_ pin: DockPin) {
        selection = nil
        preferences.pins.removeAll { $0.id == pin.id }
    }

    private func addFolder() {
        for url in FilePicker.pick(folders: true) {
            guard let new = DockPin.make(from: url), new.kind == .folder else { continue }
            let known = preferences.pins.first { $0.kind == .folder && $0.isSame(as: new) }
            if known == nil { preferences.pins = DockTiles.place(new, before: nil, in: preferences.pins) }
            selection = (known ?? new).id
        }
    }

    private func addGroup() {
        let new = DockPin(kind: .stack, name: "New group", look: FolderLook(view: .grid, tile: .miniGrid))
        preferences.pins = DockTiles.place(new, before: nil, in: preferences.pins)
        selection = new.id
    }
}

/// What is in a group. Files, apps and links can also be dropped here.
private struct GroupItems: View {
    var pin: DockPin
    var icons: [URL: NSImage]
    var change: ((inout DockPin) -> Void) -> Void
    @State private var isTarget = false

    var body: some View {
        SettingsGroup("Items", footer: "Or drop them here, or on the group in the Dock.") {
            ForEach(pin.children) { child in
                HStack(spacing: 10) {
                    FolderPicture(image: child.url.flatMap { icons[$0] }).frame(width: 24, height: 24)
                    Text(child.name).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Button { change { $0.children.removeAll { $0.id == child.id } } } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: 14)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain).help("Remove").accessibilityLabel("Remove \(child.name)")
                }
                .padding(.horizontal, 16).frame(height: 34)
                .contentShape(Rectangle())
                .draggable(child.id)
                .dropDestination(for: String.self) { ids, _ in move(ids.first, before: child.id) }
                SettingsDivider()
            }
            ActionRow("Add apps, files or links", button: "Choose…") { add(FilePicker.pick(folders: false)) }
        }
        .overlay {
            RoundedRectangle(cornerRadius: Glass.blockRadius, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: 2).opacity(isTarget ? 1 : 0).allowsHitTesting(false)
        }
        .dropDestination(for: URL.self) { urls, _ in add(urls); return true } isTargeted: { isTarget = $0 }
    }

    private func add(_ urls: [URL]) {
        let new = urls.compactMap(DockPin.make)
        change { pin in for item in new where !pin.children.contains(where: { $0.isSame(as: item) }) { pin.children.append(item) } }
    }

    private func move(_ id: String?, before target: String) -> Bool {
        guard let id, id != target, pin.children.contains(where: { $0.id == id }) else { return false }
        change { pin in
            guard let from = pin.children.firstIndex(where: { $0.id == id }) else { return }
            let child = pin.children.remove(at: from)
            pin.children.insert(child, at: pin.children.firstIndex { $0.id == target } ?? pin.children.count)
        }
        return true
    }
}

private enum FilePicker {
    static func pick(folders: Bool) -> [URL] {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = !folders
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        return panel.runModal() == .OK ? panel.urls : []
    }
}

/// A choice shown as a picture, like the appearance settings of macOS.
private struct ChoiceCard<Preview: View>: View {
    var title: String
    var isOn: Bool
    var choose: () -> Void
    @ViewBuilder var preview: Preview

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 7) {
                preview
                    .frame(maxWidth: .infinity).frame(height: 84)
                    .background { shape.fill(Color.primary.opacity(0.06)) }
                    .overlay { shape.strokeBorder(Color.accentColor, lineWidth: 2.5).opacity(isOn ? 1 : 0) }
                Text(title).font(.system(size: 12, weight: isOn ? .semibold : .regular))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 13, style: .continuous) }
}
