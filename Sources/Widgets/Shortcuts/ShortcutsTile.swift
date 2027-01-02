import SwiftUI

/// Four shortcuts that run with one click.
struct ShortcutsTile: View {
    @ObservedObject private var library = ShortcutsLibrary.shared
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        let names = library.onCard
        CardPlate(isBare: !names.isEmpty) { size, side in
            if names.isEmpty {
                Text(library.names == nil ? "Shortcuts" : "No shortcuts yet").font(.system(size: side * 0.18, weight: .medium)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).minimumScaleFactor(0.7).padding(side * 0.1)
            } else {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(zip(CardButton.all(.shortcuts, look.form, look.style, in: size), names)), id: \.1) { button, name in
                        CardKey(button: button, plate: .capsule, tint: library.running.contains(name) ? .accentColor : nil) {
                            HStack(spacing: side * 0.04) {
                                if library.failed.contains(name) { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Paint.orange) }
                                Text(name).lineLimit(1)
                            }
                            .font(.system(size: side * (look.form == .tall ? 0.14 : look.hasTiles ? 0.2 : 0.18), weight: .medium)).padding(.horizontal, side * 0.07)
                        }
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
        }
        .onAppear { if library.names == nil { library.load() } }
    }
}

extension ShortcutsLibrary {
    /// The chosen ones that still exist, or simply the first.
    var onCard: [String] {
        let names = names ?? [], chosen = WidgetOptions.shared.shortcuts.filter(names.contains)
        return Array((chosen.isEmpty ? names : chosen).prefix(4))
    }
}
