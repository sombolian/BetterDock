import SwiftUI

/// Whether Apple draws app icons light or dark. That is a setting of its own:
/// by default icons stay light in dark mode too, and widgets stand among them.
final class IconStyle: NSObject, ObservableObject {
    static let shared = IconStyle()
    private static let key = "AppleIconAppearanceTheme"
    @Published private(set) var theme: String?

    private override init() {
        theme = UserDefaults.standard.string(forKey: Self.key)
        super.init()
        UserDefaults.standard.addObserver(self, forKeyPath: Self.key, context: nil)
    }

    override func observeValue(forKeyPath path: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        DispatchQueue.main.async { [self] in
            let new = UserDefaults.standard.string(forKey: Self.key)
            if new != theme { theme = new }
        }
    }

    /// Themes are called "RegularDark", "ClearAutomatic" and so on. None is the default.
    static func isDark(_ theme: String?, inDarkMode: Bool) -> Bool {
        guard let theme else { return false }
        return theme.hasSuffix("Dark") || theme.hasSuffix("Automatic") && inDarkMode
    }
}
