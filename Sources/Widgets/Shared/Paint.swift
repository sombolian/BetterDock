import SwiftUI

/// Apple's colours with their true values. The named ones turn pale on glass.
enum Paint {
    static let red = Color(rgb: 0xFF3B30), orange = Color(rgb: 0xFF9500), yellow = Color(rgb: 0xFFCC00)
    static let green = Color(rgb: 0x34C759), blue = Color(rgb: 0x0A84FF)
}

extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
