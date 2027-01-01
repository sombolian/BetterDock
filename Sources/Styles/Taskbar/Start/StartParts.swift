import SwiftUI

// The pieces every Start menu is made of. How they look is up to each style.

/// An app's or a document's icon, there as soon as it is drawn.
struct StartIcon: View {
    var item: StartItem
    var size: CGFloat
    var model: StartModel
    @State private var picture: CGImage?

    init(item: StartItem, size: CGFloat, model: StartModel) {
        self.item = item
        self.size = size
        self.model = model
        // There in the first frame if it was ever drawn before.
        if case .app(let cell, _) = item { _picture = State(initialValue: StartCache.picture(cell.picture, like: model.pictures)) }
    }

    private var source: ItemCell.Picture? {
        if case .app(let cell, _) = item { cell.picture } else { nil }
    }

    /// The user's own icon for Finder. Other apps keep theirs.
    private var custom: NSImage? {
        if case .app(_, let key?) = item, key == AppIdentity.finder { TileIcons.shared.custom.image(for: key) } else { nil }
    }

    var body: some View {
        Group {
            if case .file(let file) = item { Image(nsImage: NSWorkspace.shared.icon(for: file.type)).resizable() }
            else if let custom { Image(nsImage: custom).resizable() }
            else if let picture { Image(decorative: picture, scale: model.pictures.scale).resizable() }
            else { Color.clear }
        }
        .aspectRatio(contentMode: .fit).frame(width: size, height: size)
        .onAppear { if picture == nil { picture = source.flatMap(model.pictures.picture) } }
        .onReceive(model.arrived) { if $0 == source { picture = source.flatMap(model.pictures.picture) } }
        .onChange(of: item.id) { picture = source.flatMap { StartCache.picture($0, like: model.pictures) ?? model.pictures.picture($0) } }
    }
}

/// Opens an item on a click, shows its menu on a right-click, and can be dragged into the bar to keep it there.
struct StartEntry<Label: View>: View {
    var item: StartItem
    var isSelected: Bool
    var model: StartModel
    /// Whether the pointer or the arrow keys are on it.
    @ViewBuilder var label: (_ isHovered: Bool, _ isSelected: Bool) -> Label
    @State private var isHovered = false

    var body: some View {
        label(isHovered, isSelected)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .onTapGesture { model.open(item, NSApp.currentEvent?.modifierFlags ?? []) }
            .onDrag { item.url.map { NSItemProvider(object: $0 as NSURL) } ?? NSItemProvider() }
            .contextMenu {
                Button(AppleMenuText.open.text) { model.open(item) }
                Button(AppleMenuText.showInFinder.text) { model.open(item, .command) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(item.name)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.open(item) }
    }
}

/// Anything else in Start that can be clicked: lights up under the pointer.
struct StartButton<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: (_ isHovered: Bool, _ isPressed: Bool) -> Label
    @State private var isHovered = false

    init(action: @escaping () -> Void, @ViewBuilder label: @escaping (_ isHovered: Bool, _ isPressed: Bool) -> Label) {
        self.action = action
        self.label = label
    }

    var body: some View {
        Button(action: action) { EmptyView() }
            .buttonStyle(Style(isHovered: isHovered, label: label))
            .onHover { isHovered = $0 }
    }

    private struct Style: ButtonStyle {
        var isHovered: Bool
        var label: (Bool, Bool) -> Label
        func makeBody(configuration: Configuration) -> some View {
            label(isHovered, configuration.isPressed).contentShape(Rectangle())
        }
    }
}

/// Opens a system menu above itself.
struct StartMenuButton<Label: View>: View {
    var name: String
    var menu: () -> NSMenu
    @ViewBuilder var label: (_ isHovered: Bool, _ isPressed: Bool) -> Label
    @State private var place = Place()

    private final class Place { weak var view: NSView? }

    var body: some View {
        StartButton(action: open, label: label)
            .background(Marker(place: place))
            .accessibilityLabel(name).help(name)
    }

    private func open() {
        guard let view = place.view else { return }
        let menu = menu()
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.isFlipped ? -menu.size.height - 4 : view.bounds.height + menu.size.height + 4), in: view)
    }

    private struct Marker: NSViewRepresentable {
        var place: Place
        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            place.view = view
            return view
        }
        func updateNSView(_ view: NSView, context: Context) { place.view = view }
    }
}

/// The user's picture from their account, or a plain figure.
struct StartPicture: View {
    var person: StartPerson
    var body: some View {
        if let picture = person.picture { Image(nsImage: picture).resizable().aspectRatio(contentMode: .fill) } else {
            ZStack {
                Color.primary.opacity(0.12)
                GeometryReader { space in
                    Image(systemName: "person.fill").font(.system(size: space.size.height * 0.52)).foregroundStyle(.secondary)
                        .frame(width: space.size.width, height: space.size.height)
                }
            }
        }
    }
}

/// Has the keyboard from the moment Start opens, and passes arrows, Return and Esc on.
struct StartSearchField: View {
    @ObservedObject var model: StartModel
    var placeholder = "Search for apps and files"
    var font = NSFont.systemFont(ofSize: 13)
    var color = NSColor.labelColor
    var placeholderColor = Color.secondary

    var body: some View {
        Field(model: model, font: font, color: color)
            .frame(height: ceil(font.ascender - font.descender) + 4)
            .overlay(alignment: .leading) {
                // Not the field's own, for the reason given in `AppsSearchField`.
                if model.query.isEmpty {
                    Text(placeholder).font(Font(font as CTFont)).foregroundStyle(placeholderColor).lineLimit(1)
                        .padding(.leading, 2).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }

    private struct Field: NSViewRepresentable {
        @ObservedObject var model: StartModel
        var font: NSFont
        var color: NSColor

        func makeNSView(context: Context) -> NSTextField {
            let field = FirstField()
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.font = font
            field.textColor = color
            field.cell?.usesSingleLineMode = true
            field.cell?.isScrollable = true
            field.delegate = context.coordinator
            field.setAccessibilityLabel("Search")
            model.field = field
            return field
        }

        func updateNSView(_ field: NSTextField, context: Context) { if field.stringValue != model.query { field.stringValue = model.query } }
        func makeCoordinator() -> Coordinator { Coordinator(model) }
    }

    private final class FirstField: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        private let model: StartModel
        init(_ model: StartModel) { self.model = model }

        func controlTextDidChange(_ note: Notification) { if let field = note.object as? NSTextField { model.query = field.stringValue } }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.moveUp): model.move(.up)
            case #selector(NSResponder.moveDown), #selector(NSResponder.insertTab): model.move(.down)
            // Within typed text the arrows move the caret.
            case #selector(NSResponder.moveLeft) where !model.isSearching: model.move(.left)
            case #selector(NSResponder.moveRight) where !model.isSearching: model.move(.right)
            case #selector(NSResponder.insertBacktab): model.move(.up)
            case #selector(NSResponder.insertNewline): model.openSelected(NSApp.currentEvent?.modifierFlags ?? [])
            case #selector(NSResponder.cancelOperation): model.cancel()
            default: return false
            }
            return true
        }
    }
}

/// A list that keeps the item the arrow keys are on in view.
struct StartList<Content: View>: View {
    @ObservedObject var model: StartModel
    /// Which of the model's blocks this list shows.
    var group: Int
    @ViewBuilder var content: Content

    var body: some View {
        ScrollViewReader { reader in
            ScrollView { content }
                .onChange(of: model.selected) { _, now in
                    guard let now, now.group == group, model.blocks.indices.contains(group), model.blocks[group].items.indices.contains(now.index) else { return }
                    reader.scrollTo(model.blocks[group].items[now.index].id)
                }
        }
    }
}

/// The apps under their first letters, as Windows lists them.
enum StartLetters {
    struct Section: Identifiable { var letter: String; var entries: [(index: Int, item: StartItem)]; var id: String { letter } }

    static func sections(_ apps: [StartItem]) -> [Section] {
        var sections: [Section] = []
        for (index, app) in apps.enumerated() {
            let first = app.name.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: .current).first
            let letter = first.map { $0.isLetter ? String($0).uppercased() : $0.isNumber ? "0–9" : "#" } ?? "#"
            if sections.last?.letter == letter { sections[sections.count - 1].entries.append((index, app)) } else {
                // An app sorted elsewhere by its accent must not make a second "A".
                if let known = sections.firstIndex(where: { $0.letter == letter }) { sections[known].entries.append((index, app)) } else {
                    sections.append(Section(letter: letter, entries: [(index, app)]))
                }
            }
        }
        return sections
    }
}
