import AppKit
import SwiftUI

struct NotesPanel: View {
    @ObservedObject private var pad = NotePad.shared

    var body: some View {
        VStack(spacing: 0) {
            PlainEditor(text: $pad.text)
                .overlay(alignment: .topLeading) {
                    if pad.text.isEmpty {
                        Text("Write something down").font(.system(size: 14)).foregroundStyle(.tertiary)
                            .padding(PlainEditor.inset).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            if pad.isUnsaved {
                Text("This note can’t be saved. Is the disk full?").font(.system(size: 11)).foregroundStyle(.secondary).padding(.bottom, 10)
            }
        }
        .frame(width: 300, height: 260)
        .onDisappear { pad.saveNow() }
    }
}

/// Plain text exactly as it was typed or pasted: no curly quotes in a command,
/// no fonts from a web page.
private struct PlainEditor: NSViewRepresentable {
    static let inset: CGFloat = 18
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        guard let editor = scroll.documentView as? NSTextView else { return scroll }
        editor.delegate = context.coordinator
        editor.drawsBackground = false
        editor.isRichText = false
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.font = .systemFont(ofSize: 14)
        editor.textColor = .labelColor
        editor.textContainerInset = NSSize(width: Self.inset - 5, height: Self.inset)
        editor.string = text
        editor.setAccessibilityLabel("Note")
        // Where one would go on writing.
        editor.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        DispatchQueue.main.async {
            editor.window?.makeFirstResponder(editor)
            editor.scrollRangeToVisible(editor.selectedRange())
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? NSTextView, editor.string != text else { return }
        editor.string = text
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainEditor
        init(_ parent: PlainEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) { (notification.object as? NSTextView).map { parent.text = $0.string } }
    }
}
