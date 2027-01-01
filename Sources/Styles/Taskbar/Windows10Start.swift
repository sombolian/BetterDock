import SwiftUI

/// What is being typed shows in the bar's search box, as in Windows 10. Without
/// a box, the menu has a field of its own.
final class StartTyping: ObservableObject {
    static let shared = StartTyping()
    @Published var text = ""
    /// How many bars show their box.
    var boxes = 0
}

/// The user's places down the left side, all apps in a list, and the kept ones as square
/// tiles. Measured from Windows 10 at 100 %, point for pixel.
struct Windows10Start: View {
    @ObservedObject var model: StartModel
    @Environment(\.startRoom) private var room
    @Environment(\.colorScheme) private var scheme
    @State private var isWide = false
    static let shape = StartShape(home: [.init(group: .recent, limit: 3), .init(group: .apps), .init(group: .pinned, columns: 3, isBeside: true)], recentCount: 3)

    private let rail: CGFloat = 48, list: CGFloat = 264, tile: CGFloat = 100, gap: CGFloat = 4
    private var tiles: CGFloat { tile * 3 + gap * 2 + 28 }
    private var ink: Color { scheme == .dark ? .white : .black }

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: rail)
            if model.isSearching { results.frame(width: list + tiles) } else {
                apps.frame(width: list)
                pinned.frame(width: tiles)
            }
        }
        .frame(height: min(room, 641))
        .overlay(alignment: .leading) { places }
        // Has the keyboard from the start, and is seen only when the bar has no box.
        .background(alignment: .topLeading) { if !showsField { StartSearchField(model: model).frame(width: 1, height: 1).opacity(0) } }
        .foregroundStyle(ink)
        .modifier(AcrylicPanel(tint: AcrylicTint.tenMenu, radius: 0))
        .onChange(of: model.query) { _, now in StartTyping.shared.text = now }
        .onDisappear { StartTyping.shared.text = "" }
    }

    private var showsField: Bool { StartTyping.shared.boxes == 0 }

    // MARK: The left side

    private var places: some View {
        VStack(alignment: .leading, spacing: 0) {
            StartButton(action: { isWide.toggle() }) { isHovered, isPressed in
                place(WinGlyph(kind: .menu, isSquare: true), "Start", isHovered, isPressed, isBold: true)
            }
            .accessibilityLabel(isWide ? "Hide names" : "Show names")
            Spacer()
            StartButton(action: { model.openSettings("com.apple.Users-Groups-Settings.extension") }) { isHovered, isPressed in
                place(StartPicture(person: model.person).frame(width: 24, height: 24).clipShape(Circle()), model.person.name, isHovered, isPressed)
            }
            .help(model.person.name).accessibilityLabel(model.person.name)
            shortcut("Documents", .document) { model.open(.documentsDirectory) }
            shortcut("Pictures", .picture) { model.open(.picturesDirectory) }
            shortcut("Downloads", .download) { model.open(.downloadsDirectory) }
            shortcut("Settings", .gear) { model.open(URL(fileURLWithPath: "/System/Applications/System Settings.app")) }
            StartMenuButton(name: "Power", menu: { model.powerMenu }) { isHovered, isPressed in
                place(WinGlyph(kind: .power, isSquare: true), "Power", isHovered, isPressed)
            }
        }
        .frame(width: isWide ? 256 : rail, alignment: .leading)
        .background { if isWide { (scheme == .dark ? Color(rgb: 0x2B2B2B) : Color(rgb: 0xEDEDED)).shadow(color: .black.opacity(0.3), radius: 8, x: 2) } }
    }

    private func place(_ picture: some View, _ name: String, _ isHovered: Bool, _ isPressed: Bool, isBold: Bool = false) -> some View {
        HStack(spacing: 0) {
            picture.frame(width: rail, height: rail)
            if isWide {
                Text(name).font(.system(size: 14, weight: isBold ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 8)
            }
        }
        .frame(width: isWide ? 256 : rail, height: rail)
        .background(ink.opacity(isPressed ? 0.06 : isHovered ? 0.11 : 0))
    }

    private func shortcut(_ name: String, _ glyph: WinGlyph.Kind, _ open: @escaping () -> Void) -> some View {
        StartButton(action: open) { isHovered, isPressed in place(WinGlyph(kind: glyph, isSquare: true), name, isHovered, isPressed) }
            .help(name).accessibilityLabel(name)
    }

    // MARK: Searching

    private var results: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsField {
                HStack(spacing: 12) {
                    WinGlyph(kind: .search, isSquare: true)
                    StartSearchField(model: model, placeholder: "Type here to search", font: .systemFont(ofSize: 15), placeholderColor: ink.opacity(0.6))
                }
                .padding(.horizontal, 12).frame(height: 40).overlay { Rectangle().strokeBorder(Color(nsColor: Windows10.accent(isDark: scheme == .dark)), lineWidth: 2) }
                .padding(12)
            }
            header("Best match").padding(.top, showsField ? 0 : 8)
            if model.results.isEmpty { Text("No results").font(.system(size: 14)).foregroundStyle(ink.opacity(0.6)).padding(.leading, 23).padding(.top, 8) } else {
                StartList(model: model, group: 0) {
                    VStack(spacing: 0) { ForEach(Array(model.results.enumerated()), id: \.element.id) { index, item in row(item, group: 0, index: index) } }
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: The list

    private var apps: some View {
        StartList(model: model, group: 1) {
            LazyVStack(alignment: .leading, spacing: 0) {
                let files = model.blocks.first?.items ?? []
                if !files.isEmpty {
                    header("Recent files")
                    ForEach(Array(files.enumerated()), id: \.element.id) { index, item in row(item, group: 0, index: index) }
                }
                ForEach(StartLetters.sections(model.apps)) { section in
                    header(section.letter)
                    ForEach(section.entries, id: \.item.id) { index, item in row(item, group: 1, index: index) }
                }
            }
            .padding(.vertical, 8)
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(.system(size: 13)).padding(.leading, 23).frame(height: 36)
    }

    private func row(_ item: StartItem, group: Int, index: Int) -> some View {
        StartEntry(item: item, isSelected: model.isSelected(group, index), model: model) { isHovered, isSelected in
            HStack(spacing: 6) {
                StartIcon(item: item, size: 29, model: model)
                Text(item.name).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.leading, 13).padding(.trailing, 12).frame(height: 36)
            .background(ink.opacity(isSelected ? 0.18 : isHovered ? 0.1 : 0))
        }
        .id(item.id)
    }

    // MARK: Tiles

    private var pinned: some View {
        let items = model.blocks.last?.items ?? []
        return StartList(model: model, group: 2) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Pinned").font(.system(size: 13)).frame(height: 40).padding(.top, 8)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(tile), spacing: gap), count: 3), alignment: .leading, spacing: gap) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        StartEntry(item: item, isSelected: model.isSelected(2, index), model: model) { isHovered, isSelected in
                            StartIcon(item: item, size: 42, model: model)
                                .frame(width: tile, height: tile)
                                .overlay(alignment: .bottomLeading) {
                                    Text(item.name).font(.system(size: 12)).lineLimit(1).padding(.horizontal, 8).padding(.bottom, 6)
                                }
                                .background(Color.white.opacity(scheme == .dark ? 0.1 : 0.45))
                                .overlay { Rectangle().strokeBorder(ink.opacity(isSelected ? 0.9 : isHovered ? 0.4 : 0), lineWidth: 2) }
                        }
                        .id(item.id)
                    }
                }
            }
            .padding(.leading, 12).padding(.trailing, 16).padding(.bottom, 14)
        }
    }
}
