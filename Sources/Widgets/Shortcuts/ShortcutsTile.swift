import AppKit
import SwiftUI

/// The Shortcuts app's own icon. There is nothing to report, so nothing is invented.
struct ShortcutsTile: View {
    private static let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts")
        .map { NSWorkspace.shared.icon(forFile: $0.path) }

    var body: some View {
        Image(nsImage: Self.icon ?? NSImage()).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
    }
}
