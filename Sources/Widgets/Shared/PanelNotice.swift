import SwiftUI

/// What a panel says when it has nothing to show, and the one thing to do about it.
struct PanelNotice: View {
    var text: String
    var button: String?
    var action: () -> Void

    init(_ text: String, button: String? = nil, action: @escaping () -> Void = {}) {
        self.text = text
        self.button = button
        self.action = action
    }

    var body: some View {
        VStack(spacing: 10) {
            Text(text).font(.system(size: 13)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if let button { Button(button, action: action).systemGlassButton() }
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 16)
    }
}

extension URL {
    /// A page of System Settings' Privacy & Security.
    static func privacy(_ page: String) -> URL { URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + page)! }
}
