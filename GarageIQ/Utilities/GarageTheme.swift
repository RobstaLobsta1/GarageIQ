import SwiftUI
import UIKit

// Shared adaptive surfaces keep the interface consistent in both appearances.
enum GarageTheme {
    static let background = adaptive(0x111216, light: .systemGroupedBackground)
    static let surface = adaptive(0x1D1E25, light: .secondarySystemGroupedBackground)
    static let chrome = adaptive(0x15161B, light: .systemBackground)
    static let border = adaptive(0x444652, light: .separator)
    static let userBubble = adaptive(0x35304B, light: .secondarySystemGroupedBackground)
    static let accent = adaptive(0xC1B8FF, light: .systemPurple)

    private static func adaptive(_ hex: Int, light: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            guard traits.userInterfaceStyle == .dark else { return light }
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

/// High-contrast primary action, shared by forms, cards and empty states.
struct GaragePrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(GarageTheme.accent.opacity(configuration.isPressed ? 0.75 : 1), in: Capsule())
            .opacity(isEnabled ? 1 : 0.45)
    }
}
