import SwiftUI

/// What the fan shows, and which of its items the pointer or the keyboard is on.
final class FanModel: ObservableObject {
    let cells: [ItemCell]
    let geometry: FanGeometry
    let labels: [CGFloat]
    let pictures: ItemPictures
    let actions: ItemSurface.Actions
    /// The tile the items come out of.
    let origin: CGPoint
    @Published fileprivate(set) var images: [ItemCell.Picture: CGImage] = [:]
    @Published fileprivate(set) var focus: ItemCell.ID?
    @Published fileprivate(set) var pressed: ItemCell.ID?

    /// nil when the items don't fit in a fan.
    init?(cells: [ItemCell], tile: CGRect, area: CGRect, scale: CGFloat, appearance: NSAppearance, actions: ItemSurface.Actions) {
        labels = cells.map { FanLabel.width($0.name) }
        guard let geometry = FanGeometry(labels: labels, tile: tile, area: area) else { return nil }
        self.cells = cells
        self.geometry = geometry
        self.actions = actions
        origin = CGPoint(x: tile.midX, y: tile.midY)
        pictures = ItemPictures(side: geometry.icon, scale: scale, appearance: appearance)
        pictures.listen(self) { [weak self] picture in self?.images[picture] = self?.pictures.picture(picture) }
        for cell in cells { images[cell.picture] = pictures.picture(cell.picture) }
    }
}

/// Apple's fan. Stands above the tile on glass labels, without a panel.
struct FanPanel: View {
    @ObservedObject var model: FanModel
    @Environment(\.isPopoverOpen) private var isOut
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let bounds = model.geometry.bounds
        ZStack(alignment: .topLeading) {
            ForEach(Array(model.cells.enumerated()), id: \.element.id) { index, cell in
                let slot = model.geometry.slots[index]
                let place = isOut || reduceMotion ? slot.center : start(slot)
                row(cell, label: model.labels[index], angle: slot.angle)
                    .scaleEffect(isOut || reduceMotion ? 1 : 0.6)
                    .position(x: place.x - bounds.minX, y: bounds.maxY - place.y)
            }
        }
        .frame(width: bounds.width, height: bounds.height)
        .animation(.easeOut(duration: GlassPopover.duration), value: isOut)
        .overlay { FanInput(model: model) }
    }

    /// Most of the way back to the tile. All of it would be a blur in so little time.
    private func start(_ slot: FanGeometry.Slot) -> CGPoint {
        CGPoint(x: slot.center.x + (model.origin.x - slot.center.x) * 0.8, y: slot.center.y + (model.origin.y - slot.center.y) * 0.8)
    }

    /// Centred on the icon. The label hangs off its side, along the same tilted line.
    private func row(_ cell: ItemCell, label: CGFloat, angle: CGFloat) -> some View {
        let icon = model.geometry.icon
        let distance = (icon / 2 + FanGeometry.labelGap + label / 2) * (model.geometry.bendsRight ? -1 : 1)
        return ZStack {
            if cell.picture == .finder { FanFinderButton(isPressed: model.pressed == cell.id, side: icon, angle: angle) } else {
                FanIcon(image: model.images[cell.picture], isPressed: model.pressed == cell.id, side: icon)
                    .rotationEffect(.radians(angle))
            }
            FanLabel(name: cell.name, isOn: model.focus == cell.id, width: label, angle: angle)
                .offset(x: distance * cos(angle), y: distance * sin(angle))
        }
        .frame(width: icon, height: icon)
    }
}

private struct FanIcon: View {
    var image: CGImage?
    var isPressed: Bool
    var side: CGFloat

    var body: some View {
        Group {
            if let image { Image(decorative: image, scale: CGFloat(image.width) / side).resizable().interpolation(.high) } else { Color.clear }
        }
        .frame(width: side, height: side)
        .brightness(isPressed ? -0.28 : 0)
        .shadow(color: .black.opacity(0.28), radius: 5, y: 2.5)
    }
}

/// Glass like the labels, as wide as an app icon's body.
private struct FanFinderButton: View {
    var isPressed: Bool
    var side: CGFloat
    var angle: CGFloat

    var body: some View {
        Image(systemName: "arrowshape.turn.up.right.fill").font(.system(size: side * 0.34, weight: .semibold))
            .foregroundStyle(.primary.opacity(isPressed ? 0.5 : 0.8))
            .rotationEffect(.radians(angle))
            .frame(width: side * 0.82, height: side * 0.82)
            .background { Circle().fill(Color.primary.opacity(FolderPanel<EmptyView>.solid)) }
            .glassBar(in: Circle())
    }
}

struct FanLabel: View {
    static let padding: CGFloat = 12
    static let longest: CGFloat = 240
    var name: String
    var isOn: Bool
    var width: CGFloat
    var angle: CGFloat

    static func width(_ name: String) -> CGFloat {
        min(longest, ceil((name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width) + 1) + padding * 2
    }

    var body: some View {
        let height = FanGeometry.labelHeight, shape = TiltedCapsule(size: CGSize(width: width, height: height), angle: angle)
        Text(name).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
            .frame(width: width - Self.padding * 2)
            .rotationEffect(.radians(angle))
            .frame(width: width * cos(angle) + height * abs(sin(angle)), height: height * cos(angle) + width * abs(sin(angle)))
            .background { shape.fill(Color.primary.opacity(isOn ? 0.16 : FolderPanel<EmptyView>.solid)) }
            .glassBar(in: shape)
    }
}

/// Glass can't be turned after it is drawn: it fills the upright box around it.
/// It can be cut to a shape that is already tilted.
private struct TiltedCapsule: Shape {
    var size: CGSize
    var angle: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(roundedRect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height), cornerRadius: size.height / 2,
             style: .continuous)
            .applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: angle))
    }
}

/// Mouse and keyboard for the whole fan.
private struct FanInput: NSViewRepresentable {
    var model: FanModel
    func makeNSView(context: Context) -> FanSurface { FanSurface(model) }
    func updateNSView(_ view: FanSurface, context: Context) {}
}

private final class FanSurface: ItemSurface {
    private let model: FanModel
    /// In place of one large tracking area: the empty space beside the fan belongs to what is behind it.
    init(_ model: FanModel) {
        self.model = model
        super.init(frame: .zero)
        cells = model.cells
        actions = model.actions
    }

    required init?(coder: NSCoder) { fatalError() }

    override func index(at point: CGPoint) -> Int? {
        let geometry = model.geometry, half = geometry.icon / 2
        return geometry.slots.indices.first { index in
            // Turn the point back instead of the item forth.
            let slot = geometry.slots[index]
            let x = point.x + geometry.bounds.minX - slot.center.x, y = point.y + geometry.bounds.minY - slot.center.y
            let across = (x * cos(slot.angle) - y * sin(slot.angle)) * (geometry.bendsRight ? -1 : 1)
            let up = x * sin(slot.angle) + y * cos(slot.angle)
            return abs(up) <= half && across >= -half && across <= half + FanGeometry.labelGap + model.labels[index]
        }
    }

    override func frame(of index: Int) -> CGRect {
        let geometry = model.geometry, slot = geometry.slots[index], side = geometry.icon
        return CGRect(x: slot.center.x - geometry.bounds.minX - side / 2, y: slot.center.y - geometry.bounds.minY - side / 2, width: side, height: side)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { index(at: convert(point, from: superview)) == nil ? nil : self }

    /// The first item is the lowest.
    override func next(from index: Int?, _ move: GridGeometry.Move) -> Int? {
        guard let index else { return move == .down || move == .last ? cells.count - 1 : 0 }
        switch move {
        case .up, .right: return min(cells.count - 1, index + 1)
        case .down, .left: return max(0, index - 1)
        case .first: return 0
        case .last: return cells.count - 1
        }
    }

    override func focusChanged() { model.focus = focus }
    override func pressChanged() { model.pressed = pressed }

    override func dragImage(_ index: Int) -> (image: NSImage, frame: CGRect)? {
        model.images[cells[index].picture].map { (NSImage(cgImage: $0, size: frame(of: index).size), frame(of: index)) }
    }
}
