import SwiftUI

/// Apple's grid: the folder's name, its items, and "Open in Finder" as the last of them.
struct FolderGridPanel: View {
    @ObservedObject var browser: FolderBrowser
    var style: GridStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FolderPanel(frame: browser.frame, size: browser.size) {
            VStack(spacing: 0) {
                header.frame(height: FolderBrowser.header - 0.5)
                line
                if browser.place.cells.isEmpty {
                    Text("Drop apps, files and links on its tile").font(.system(size: 13)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                ItemGrid(cells: browser.place.cells, style: style, columns: browser.columns, inset: CGSize(width: browser.inset, height: 0),
                         bottom: FolderBrowser.footer, pictures: browser.pictures,
                         actions: .init(open: browser.open, menu: browser.menu, back: browser.back, droppedOutside: browser.droppedOutside,
                                        allows: browser.allows),
                         receiving: browser.receiving, start: browser.place.entered)
                    .frame(height: browser.place.cells.isEmpty ? 0 : nil)
            }
            .overlay {
                RoundedRectangle(cornerRadius: FolderPanelFrame.radius, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2.5).opacity(browser.isTarget ? 1 : 0).allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: browser.size)
    }

    private var header: some View {
        Text(browser.place.name)
            .font(.system(size: 14)).lineLimit(1).truncationMode(.middle)
            .foregroundStyle(.primary.opacity(0.85))
            .padding(.horizontal, 40)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) {
                if browser.places.count > 1 {
                    Button(action: browser.back) {
                        Image(systemName: "chevron.backward").font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.75))
                            .frame(width: 34, height: 26).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).focusable(false)
                    .help("Back").accessibilityLabel("Back")
                    .padding(.leading, 8)
                }
            }
    }

    /// Only where something scrolls under it.
    private var line: some View {
        Rectangle().fill(Color.primary.opacity(browser.scrolls ? 0.14 : 0)).frame(height: 0.5)
    }
}
