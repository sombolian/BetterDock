import SwiftUI

struct ShortcutsPanel: View {
    @ObservedObject private var library = ShortcutsLibrary.shared
    @ObservedObject private var options = WidgetOptions.shared

    /// The chosen ones that still exist, or all.
    private var shown: [String]? {
        library.names.map { names in
            let chosen = options.shortcuts.filter(names.contains)
            return chosen.isEmpty ? names : chosen
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let shown, !shown.isEmpty {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                            ForEach(shown, id: \.self) { ShortcutButton(name: $0, library: library) }
                        }
                        .padding(16)
                    }
                    .scrollIndicators(.automatic)
                    .frame(height: min(290, CGFloat((shown.count + 1) / 2) * 58 + 24))
                } else if library.isUnreadable {
                    PanelNotice("macOS didn’t hand out your shortcuts.", button: "Try Again") { library.load() }
                } else if shown != nil {
                    PanelNotice("No shortcuts yet. Make one in the Shortcuts app.")
                } else {
                    ProgressView().controlSize(.small).frame(height: 90)
                }
            }
            PanelLink("Open Shortcuts", app: "com.apple.shortcuts")
        }
        .frame(width: 300)
        .onAppear { library.load() }
    }
}

private struct ShortcutButton: View {
    var name: String
    @ObservedObject var library: ShortcutsLibrary

    var body: some View {
        Button { library.run(name) } label: {
            HStack(spacing: 6) {
                Text(name).font(.system(size: 12, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if library.running.contains(name) { ProgressView().controlSize(.mini) }
                else if library.failed.contains(name) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.system(size: 11))
                        .help("This shortcut didn’t finish").accessibilityLabel("Didn’t finish")
                }
            }
            .padding(.horizontal, 12).frame(height: 50)
        }
        .buttonStyle(GlassButtonStyle(shape: RoundedRectangle(cornerRadius: 14, style: .continuous), tint: nil))
    }
}
