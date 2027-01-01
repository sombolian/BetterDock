import SwiftUI

/// Windows 11's colours by the names its own resources give them: alpha on black or white.
/// Taken from WinUI's published theme resources and measured against screenshots.
struct Fluent: Equatable {
    var isDark: Bool

    private func pick(_ light: Double, _ dark: Double) -> Color { isDark ? .white.opacity(dark) : .black.opacity(light) }

    var text: Color { pick(0.894, 1) }
    var textSecondary: Color { pick(0.62, 0.773) }
    var textTertiary: Color { pick(0.447, 0.53) }
    /// Rows and tiles under the pointer.
    var subtleHover: Color { pick(0.035, 0.059) }
    var subtlePressed: Color { pick(0.024, 0.039) }
    /// Buttons and boxes.
    var control: Color { .white.opacity(isDark ? 0.059 : 0.7) }
    var controlHover: Color { isDark ? .white.opacity(0.082) : Color(rgb: 0xF9F9F9).opacity(0.5) }
    var controlPressed: Color { isDark ? .white.opacity(0.031) : Color(rgb: 0xF9F9F9).opacity(0.3) }
    var divider: Color { pick(0.059, 0.082) }
    /// Around flyouts.
    var outline: Color { isDark ? Color(rgb: 0x757575).opacity(0.4) : Color.black.opacity(0.14) }

    /// What a taskbar button lies on. The same for apps, Start and the clock's side.
    static func plate(isDark: Bool, isActive: Bool, isHovered: Bool, isPressed: Bool) -> CGFloat {
        guard isActive || isHovered || isPressed else { return 0 }
        if isPressed { return isDark ? 0.039 : 0.3 }
        return isActive && isHovered ? (isDark ? 0.082 : 0.7) : (isDark ? 0.059 : 0.5)
    }

    /// A plate's or a button's rim: lighter at the top in the dark, darker at the bottom in the light.
    static func rim(isDark: Bool, strong: Bool = false) -> [Gradient.Stop] {
        isDark ? [.init(color: .white.opacity(0.102), location: 0), .init(color: .white.opacity(0.059), location: 0.08)]
            : [.init(color: .black.opacity(0.03), location: 0.92), .init(color: .black.opacity(strong ? 0.16 : 0.085), location: 1)]
    }

    static func rimStyle(isDark: Bool, strong: Bool = false) -> LinearGradient {
        LinearGradient(stops: rim(isDark: isDark, strong: strong), startPoint: .top, endPoint: .bottom)
    }
}

/// Windows' accent: its own blue as long as the Mac's is blue, too. It comes in a light
/// tone for dark surfaces and a dark one for light surfaces.
enum WinAccent {
    static func fill(isDark: Bool) -> NSColor {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        let isBlue = accent.hueComponent > 0.54 && accent.hueComponent < 0.63 && accent.saturationComponent > 0.5
        if isBlue { return NSColor(rgb: isDark ? 0x4CC2FF : 0x0067C0) }
        return accent.blended(withFraction: isDark ? 0.4 : 0.15, of: isDark ? .white : .black) ?? accent
    }
}
