import SwiftUI

/// Complete looks to pick from: ready-made ones, then the user's own.
struct LookGallery: View {
    @ObservedObject var preferences: DockPreferences
    var tiles: [DockTile]
    @State private var renaming: String?

    /// The bar as it is, if that is no known look, or as it was before one replaced it.
    private var unsaved: DockLook? { preferences.isUnsaved ? preferences.look : preferences.looks.unsaved }

    var body: some View {
        let now = preferences.look, sample = LookPicture.sample(tiles)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
            ForEach(DockLook.macPresets + DockLook.otherDocks) { preset in
                LookCard(name: preset.name, look: preset.look, tiles: sample, isSelected: preset.look.matches(now)) { preferences.apply(preset.look) } label: {
                    Text(preset.name)
                }
            }
            ForEach(preferences.looks.saved) { saved in
                LookCard(name: saved.name, look: saved.look, tiles: sample, isSelected: saved.look.matches(now)) { preferences.apply(saved.look) } label: {
                    if renaming == saved.id { NameField(name: saved.name) { rename(saved.id, $0) } } else { Text(saved.name) }
                }
                .contextMenu {
                    Button("Rename") { renaming = saved.id }
                    Button("Delete", role: .destructive) { preferences.looks.saved.removeAll { $0.id == saved.id } }
                }
            }
            if let unsaved {
                LookCard(name: "Unsaved look", look: unsaved, tiles: sample, isSelected: preferences.isUnsaved) {
                    if !preferences.isUnsaved { preferences.apply(unsaved) }
                } label: {
                    Button("Save look") { renaming = preferences.save(unsaved) }.controlSize(.small).systemGlassButton()
                }
            }
        }
    }

    private func rename(_ id: String, _ name: String) {
        renaming = nil
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let index = preferences.looks.saved.firstIndex(where: { $0.id == id }) else { return }
        preferences.looks.saved[index].name = name
    }
}

private struct LookCard<Label: View>: View {
    var name: String
    var look: DockLook
    var tiles: [DockTile]
    var isSelected: Bool
    var choose: () -> Void
    @ViewBuilder var label: Label

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    var body: some View {
        VStack(spacing: 6) {
            Button(action: choose) {
                LookPicture(look: look, tiles: tiles).frame(height: 70).clipShape(shape)
                    .overlay { shape.strokeBorder(Color.primary.opacity(0.12)) }
                    .padding(3)
                    .overlay {
                        if isSelected { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2) }
                    }
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(name).accessibilityAddTraits(isSelected ? .isSelected : [])
            label.font(.system(size: 11, weight: isSelected ? .semibold : .medium)).lineLimit(1)
                .foregroundStyle(isSelected ? .primary : .secondary).frame(height: 20)
        }
    }
}

/// Return or a click elsewhere keeps the name, Esc keeps the old one.
private struct NameField: View {
    @State var name: String
    var done: (String) -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Name", text: $name).textFieldStyle(.roundedBorder).controlSize(.small).multilineTextAlignment(.center)
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onSubmit { done(name) }
            .onExitCommand { done("") }
            .onChange(of: isFocused) { _, focused in if !focused { done(name) } }
    }
}
