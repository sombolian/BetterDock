import SwiftUI

/// The first words of the note.
struct NotesTile: View {
    @ObservedObject private var pad = NotePad.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        let words = pad.beginning
        CardPlate { _, side in
            Group {
                if words.isEmpty {
                    HStack(spacing: side * 0.1) {
                        Image(systemName: "square.and.pencil").font(.system(size: side * (look.form == .tall ? 0.38 : 0.27), weight: .medium))
                        if look.form != .tall { Text("Write a note").font(.system(size: side * 0.19, weight: .medium)).lineLimit(2) }
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text(words).font(.system(size: side * (look.form == .tall ? 0.155 : 0.175), weight: .medium)).lineSpacing(side * 0.01)
                        .lineLimit(look.form == .tall ? 4 : 3).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, side * (look.form == .tall ? 0.12 : 0.18)).padding(.vertical, side * 0.1)
        }
    }
}
