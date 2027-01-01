import SwiftUI

/// A yellow slip of paper with the first words of the note. Not Apple's notepad:
/// that icon opens another app.
struct NotesTile: View {
    @ObservedObject private var pad = NotePad.shared
    private static let ink = Color(rgb: 0x4A3A08)

    var body: some View {
        let words = pad.beginning
        IconPlate(LinearGradient(colors: [Color(rgb: 0xFFE27A), Color(rgb: 0xFBCB3C)], startPoint: .top, endPoint: .bottom)) { side in
            if words.isEmpty {
                Image(systemName: "pencil.line").font(.system(size: side * 0.44, weight: .semibold)).foregroundStyle(Self.ink.opacity(0.8))
            } else {
                Text(words).font(.system(size: side * 0.18, weight: .semibold)).foregroundStyle(Self.ink).lineLimit(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, side * 0.12).padding(.top, side * 0.1).padding(.bottom, side * 0.06)
            }
        }
    }
}
