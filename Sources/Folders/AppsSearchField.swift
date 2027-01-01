import SwiftUI

/// Large plain text, as at the top of Apple's Apps window. Has the keyboard from
/// the start and passes on what is meant for the grid.
///
/// No placeholder: AppKit draws its text again at every step of the panel's grow
/// animation, and each size stays in a system cache. `AppsPanel` shows one instead.
struct AppsSearchField: NSViewRepresentable {
    @ObservedObject var model: AppsModel
    var fontSize: CGFloat

    func makeNSView(context: Context) -> NSTextField {
        let field = Field()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: fontSize)
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Search")
        model.searchField = field
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) { if field.stringValue != model.query { field.stringValue = model.query } }
    func makeCoordinator() -> Coordinator { Coordinator(model) }

    private final class Field: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        private let model: AppsModel
        init(_ model: AppsModel) { self.model = model }

        func controlTextDidChange(_ note: Notification) {
            if let field = note.object as? NSTextField { model.query = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            let grid = model.remote.grid
            switch command {
            case #selector(NSResponder.moveUp): grid?.moveUp(nil)
            case #selector(NSResponder.moveDown): grid?.moveDown(nil)
            case #selector(NSResponder.moveLeft): grid?.moveLeft(nil)
            case #selector(NSResponder.moveRight): grid?.moveRight(nil)
            case #selector(NSResponder.insertTab): grid?.moveRight(nil)
            case #selector(NSResponder.insertBacktab): grid?.moveLeft(nil)
            case #selector(NSResponder.moveToBeginningOfDocument), #selector(NSResponder.scrollToBeginningOfDocument): grid?.move(.first)
            case #selector(NSResponder.moveToEndOfDocument), #selector(NSResponder.scrollToEndOfDocument): grid?.move(.last)
            case #selector(NSResponder.pageUp), #selector(NSResponder.scrollPageUp): grid?.pageUp(nil)
            case #selector(NSResponder.pageDown), #selector(NSResponder.scrollPageDown): grid?.pageDown(nil)
            case #selector(NSResponder.insertNewline): grid?.openFocused(NSApp.currentEvent?.modifierFlags ?? [])
            case #selector(NSResponder.cancelOperation): model.cancel()
            default: return false
            }
            return true
        }
    }
}
