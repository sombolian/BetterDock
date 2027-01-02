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
                        if look.form != .tall { Text("Write a note").font(.system(size: side * CardText.detail, weight: .medium)).lineLimit(2) }
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text(words).font(.system(size: side * (look.form == .tall ? 0.165 : 0.205), weight: .medium)).lineSpacing(side * 0.005)
                        .lineLimit(look.form == .tall ? 4 : 3).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            }
            .padding(.leading, side * (look.form == .tall ? 0.1 : look.hasTiles ? 0.3 : 0.17)).padding(.trailing, side * (look.hasTiles ? 0.1 : 0.05)).padding(.vertical, side * 0.06)
            // A strip at the edge, as on a page one has marked.
            .overlay(alignment: .leading) {
                if look.form != .tall { Capsule().fill(Paint.yellow).frame(width: side * 0.06, height: side * 0.72).padding(.leading, side * (look.hasTiles ? 0.14 : 0.02)) }
            }
        }
    }
}
