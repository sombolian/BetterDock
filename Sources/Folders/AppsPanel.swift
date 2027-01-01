import SwiftUI

/// The two sizes of the Apps view.
struct AppsLayout: Equatable {
    var style: GridStyle
    var columns: Int
    var header: CGFloat
    var searchFont: CGFloat
    var side: CGFloat
    static let top: CGFloat = 10

    /// The panel over a tile.
    static let panel = AppsLayout(style: .apps, columns: 7, header: 56, searchFont: 22, side: 17)
    /// For a Start menu: as wide as six apps.
    static let compact = AppsLayout(style: .compact, columns: 6, header: 48, searchFont: 17, side: 14)

    /// As high as the apps need. More than five rows scroll, and half a row shows that they do.
    func size(for count: Int, on screen: CGRect) -> CGSize {
        let columns = max(3, min(CGFloat(columns), ((screen.width * 0.9 - side * 2) / style.cell.width).rounded(.down)))
        let rows = max(3, (CGFloat(count) / columns).rounded(.up))
        return CGSize(width: columns * style.cell.width + side * 2, height: header + Self.top * 2 + style.cell.height * (rows > 5 ? 5.5 : rows))
    }
}

/// All apps on a glass panel over a tile.
struct AppsPanel: View {
    @ObservedObject var model: AppsModel
    var frame: FolderPanelFrame

    var body: some View {
        FolderPanel(frame: frame, size: frame.largest) { AppsView(model: model, layout: .panel, size: frame.largest) }
    }
}

/// Search on top, then the grid, with groups opening over it. Has no surface of
/// its own, so it can stand on any panel.
struct AppsView: View {
    @ObservedObject var model: AppsModel
    var layout: AppsLayout
    var size: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var columns: Int { max(1, Int((size.width - layout.side * 2) / layout.style.cell.width)) }
    private var isGroupOpen: Bool { model.group != nil && !model.isGroupAside }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: layout.searchFont / 2) {
                Image(systemName: "magnifyingglass").font(.system(size: layout.searchFont - 2, weight: .medium))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
                AppsSearchField(model: model, fontSize: layout.searchFont).frame(height: layout.searchFont + 6)
                    .overlay(alignment: .leading) {
                        if model.query.isEmpty {
                            Text(model.name).font(.system(size: layout.searchFont)).foregroundStyle(.secondary).lineLimit(1)
                                .padding(.leading, 2).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
            }
            .padding(.horizontal, layout.side + 5).frame(height: layout.header - 0.5)
            Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 0.5).padding(.horizontal, layout.side + 3)
            ZStack {
                grid.opacity(isGroupOpen ? 0.12 : 1).allowsHitTesting(!isGroupOpen)
                if model.isSearching, model.cells.isEmpty {
                    Text("No results").font(.system(size: 15)).foregroundStyle(.secondary)
                }
                if isGroupOpen { Color.clear.contentShape(Rectangle()).onTapGesture { model.openGroup(nil) } }
                if let group = model.group {
                    AppsGroupCard(model: model, group: group, style: layout.style, widest: size.width - 80, tallest: size.height - layout.header - 48)
                        // Out of the way, but there: the drag that began in it still needs it.
                        .opacity(model.isGroupAside ? 0 : 1).allowsHitTesting(!model.isGroupAside)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.14), value: model.group?.id)
        .animation(.easeOut(duration: 0.18), value: model.isGroupAside)
    }

    private var grid: some View {
        ItemGrid(cells: model.cells, style: layout.style, columns: columns, inset: CGSize(width: layout.side, height: AppsLayout.top),
                 pictures: model.pictures, actions: .init(open: model.open, menu: model.menu, droppedOutside: model.close),
                 arranging: model.arranging, remote: model.mainGrid, isCovered: isGroupOpen, focusesFirst: model.isSearching)
    }
}

/// An open group: its name, which can be edited, and its apps.
private struct AppsGroupCard: View {
    @ObservedObject var model: AppsModel
    var group: AppsArrangement.Group
    var style: GridStyle
    var widest: CGFloat
    var tallest: CGFloat
    @State private var name = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        let cells = model.groupCells, cell = style.cell
        let columns = min(Int((widest - 32) / cell.width), GridGeometry.columns(for: cells.count, cell: cell, within: min(widest, cell.width * 5 + 32) - 32))
        let rows = CGFloat((cells.count + columns - 1) / columns)
        VStack(spacing: 4) {
            Group {
                if model.isRenaming {
                    TextField("Name", text: $name)
                        .textFieldStyle(.plain).multilineTextAlignment(.center)
                        .focused($isEditing)
                        .onSubmit { model.rename(name) }
                        .onExitCommand { model.rename(group.name) }
                        .onAppear {
                            name = group.name
                            DispatchQueue.main.async { isEditing = true }
                        }
                        .onChange(of: isEditing) { _, now in if !now { model.rename(name) } }
                } else {
                    Text(group.name).lineLimit(1).contentShape(Rectangle()).onTapGesture { model.isRenaming = true }
                        .help("Rename").accessibilityAddTraits(.isButton)
                }
            }
            .font(.system(size: 17, weight: .semibold)).frame(height: 22)
            .padding(.horizontal, 20)
            ItemGrid(cells: cells, style: style, columns: columns, pictures: model.pictures,
                     actions: .init(open: model.open, menu: model.menu, droppedOutside: model.close),
                     arranging: model.arrangingGroup, remote: model.groupGrid)
                .frame(width: CGFloat(columns) * cell.width, height: min(rows * cell.height, tallest - 56))
        }
        .padding(.horizontal, 16).padding(.top, 15).padding(.bottom, 10)
        .fixedSize()
        .glassBlock()
    }
}
