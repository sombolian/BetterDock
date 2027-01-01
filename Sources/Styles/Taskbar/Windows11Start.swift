import SwiftUI

/// Search on top, kept apps in a grid, recent files under them, the user and the power
/// button at the bottom. Measured from Windows 11 at 100 %, point for pixel.
struct Windows11Start: View {
    @ObservedObject var model: StartModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.startRoom) private var room
    static let shape = StartShape(home: [.init(group: .pinned, columns: 6, limit: 18), .init(group: .recent, columns: 2)], recentCount: 6)
    static let size = CGSize(width: 642, height: 726)
    private let side: CGFloat = 32

    private var isDark: Bool { scheme == .dark }
    private var fluent: Fluent { Fluent(isDark: isDark) }

    var body: some View {
        VStack(spacing: 0) {
            search.padding(.horizontal, side).padding(.top, 34)
            Group {
                if model.isSearching { results.padding(.top, 16) } else if model.page == .allApps { allApps } else { home }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
            footer
        }
        .foregroundStyle(fluent.text)
        // Its size never depends on what has been loaded.
        .frame(width: Self.size.width, height: min(Self.size.height, max(room, 420)))
        .modifier(AcrylicPanel(tint: AcrylicTint.flyout, radius: 8))
    }

    private var search: some View {
        HStack(spacing: 10) {
            WinGlyph(kind: .search, size: 16, weight: 1.3).foregroundStyle(fluent.textSecondary)
            StartSearchField(model: model, placeholder: "Search for apps, settings, and documents", font: .systemFont(ofSize: 14), placeholderColor: fluent.textSecondary)
        }
        .padding(.leading, 16).padding(.trailing, 12).frame(height: 32)
        .background { Capsule().fill(isDark ? Color(rgb: 0x1E1E1E).opacity(0.7) : .white) }
        .overlay { Capsule().strokeBorder(Fluent.rimStyle(isDark: isDark, strong: true), lineWidth: 1) }
    }

    // MARK: Pages

    private var home: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Pinned") { chip("All apps", .chevronRight) { model.page = .allApps } }.padding(.top, 35)
            let apps = model.blocks[0].items
            ZStack(alignment: .topLeading) {
                // Three rows, whether they are full or not.
                Color.clear
                if apps.isEmpty { hint("Apps you keep in the bar show up here.") }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(96), spacing: 0), count: 6), alignment: .leading, spacing: 0) {
                    ForEach(Array(apps.enumerated()), id: \.element.id) { index, item in
                        StartEntry(item: item, isSelected: model.isSelected(0, index), model: model) { isHovered, isSelected in
                            ZStack(alignment: .top) {
                                // Apple's icons fill 32 of 39.
                                StartIcon(item: item, size: 39, model: model).padding(.top, 12.5)
                                Text(item.name).font(.system(size: 12)).lineLimit(1).truncationMode(.tail).padding(.horizontal, 6).padding(.top, 54)
                            }
                            .frame(width: 96, height: 84, alignment: .top)
                            .background { plate(isHovered, isSelected) }
                        }
                    }
                }
                .padding(.horizontal, side)
            }
            .frame(height: 252).padding(.top, 8)
            title("Recommended") { EmptyView() }.padding(.top, 35)
            let files = model.blocks[1].items
            ZStack(alignment: .topLeading) {
                Color.clear
                if files.isEmpty { hint("Files you open show up here.") }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(288), spacing: 0), count: 2), alignment: .leading, spacing: 0) {
                    ForEach(Array(files.enumerated()), id: \.element.id) { index, item in row(item, group: 1, index: index) }
                }
                .padding(.horizontal, side)
            }
            .padding(.top, 14)
        }
    }

    private var allApps: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("All apps") { chip("Back", .chevronLeft, isLeading: true) { model.page = .home } }.padding(.top, 35)
            StartList(model: model, group: 0) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(StartLetters.sections(model.apps)) { section in
                        Text(section.letter).font(.system(size: 14, weight: .semibold)).padding(.leading, 32).frame(height: 40)
                        ForEach(section.entries, id: \.item.id) { index, item in row(item, group: 0, index: index) }
                    }
                }
                .padding(.horizontal, side).padding(.bottom, 10)
            }
            .padding(.top, 8)
        }
    }

    private var results: some View {
        Group {
            if model.results.isEmpty { Text("No results").font(.system(size: 14)).foregroundStyle(fluent.textSecondary).padding(.top, 60) } else {
                StartList(model: model, group: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(model.results.enumerated()), id: \.element.id) { index, item in row(item, group: 0, index: index) }
                    }
                    .padding(.horizontal, side)
                }
            }
        }
    }

    // MARK: Pieces

    private func title(_ text: String, @ViewBuilder _ trailing: () -> some View) -> some View {
        HStack {
            Text(text).font(.system(size: 14, weight: .semibold))
            Spacer()
            trailing()
        }
        .padding(.leading, side * 2 - 1).padding(.trailing, side * 2).frame(height: 32)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(fluent.textSecondary).padding(.leading, side * 2).frame(height: 40)
    }

    private func chip(_ text: String, _ glyph: WinGlyph.Kind, isLeading: Bool = false, _ action: @escaping () -> Void) -> some View {
        StartButton(action: action) { isHovered, isPressed in
            HStack(spacing: 8) {
                if isLeading { WinGlyph(kind: glyph, size: 9, weight: 1.6) }
                Text(text).font(.system(size: 12))
                if !isLeading { WinGlyph(kind: glyph, size: 9, weight: 1.6) }
            }
            .padding(.horizontal, 10).frame(height: 24)
            .background { RoundedRectangle(cornerRadius: 4).fill(isPressed ? fluent.controlPressed : isHovered ? fluent.controlHover : fluent.control) }
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Fluent.rimStyle(isDark: isDark), lineWidth: 1) }
        }
    }

    private func row(_ item: StartItem, group: Int, index: Int) -> some View {
        StartEntry(item: item, isSelected: model.isSelected(group, index), model: model) { isHovered, isSelected in
            let isFile = if case .file = item { true } else { false }
            HStack(spacing: isFile ? 9 : 13) {
                StartIcon(item: item, size: isFile ? 38 : 29, model: model)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    if case .file(let file) = item { Text(file.age()).font(.system(size: 12)).foregroundStyle(fluent.textSecondary) }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, isFile ? 29 : 30).padding(.trailing, 12).frame(height: isFile ? 56 : 40)
            .background { plate(isHovered, isSelected) }
        }
        .id(item.id)
    }

    private func plate(_ isHovered: Bool, _ isSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4), isLit = isHovered || isSelected
        return shape.fill(isSelected ? fluent.control : isDark ? fluent.subtleHover : .white.opacity(0.7)).opacity(isLit ? 1 : 0)
            .overlay { shape.strokeBorder(Fluent.rimStyle(isDark: isDark), lineWidth: 1).opacity(isLit ? 1 : 0) }
            .overlay { if isSelected, !model.isSearching { shape.strokeBorder(fluent.textSecondary, lineWidth: 1) } }
            .padding(2)
    }

    private var footer: some View {
        HStack {
            StartButton(action: { model.openSettings("com.apple.Users-Groups-Settings.extension") }) { isHovered, isPressed in
                HStack(spacing: 12) {
                    StartPicture(person: model.person).frame(width: 32, height: 32).clipShape(Circle())
                    Text(model.person.name).font(.system(size: 12)).lineLimit(1)
                }
                .padding(.horizontal, 12).frame(height: 44).background { plate(isHovered, false) }
            }
            Spacer()
            StartMenuButton(name: "Power", menu: { model.powerMenu }) { isHovered, isPressed in
                WinGlyph(kind: .power, weight: 1.1).frame(width: 40, height: 40).background { plate(isHovered || isPressed, false) }
            }
        }
        .padding(.horizontal, 52).frame(height: 64)
        .background(Color.black.opacity(isDark ? 0.14 : 0.02))
        .overlay(alignment: .top) { fluent.divider.frame(height: 1) }
    }
}
