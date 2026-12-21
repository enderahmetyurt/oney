import SwiftUI
import UIKit

/// Oney's palette, taken from Ünye itself:
/// the Black Sea off the coast, hazelnut orchards, the pines of Çamlık,
/// the grey magnetic sand of its beaches and the stone of Ünye Castle.
enum Theme {
    /// Karadeniz — deep sea teal. Primary / tint.
    static let sea = Color(light: 0x0B4F5E, dark: 0x4FB3BF)
    /// Shallow water near the shore.
    static let shallow = Color(light: 0x2E8C99, dark: 0x6CC6CF)
    /// Fındık — hazelnut brown. Secondary accent, headings.
    static let hazel = Color(light: 0x8A5A2B, dark: 0xD9A066)
    /// Çamlık — pine green.
    static let pine = Color(light: 0x3E7D4F, dark: 0x7CC08C)
    /// Manyetik kum — Ünye's beaches are dark grey magnetite sand.
    static let sand = Color(light: 0x4B4A47, dark: 0x8E8B85)
    /// Gün batımı — sunset over the harbour, for warm highlights.
    static let sunset = Color(light: 0xD9683A, dark: 0xF08A5D)

    /// Kale taşı — castle-stone page background.
    static let background = Color(light: 0xF4EFE6, dark: 0x081A20)
    /// Cards sit on the stone like paper.
    static let card = Color(light: 0xFFFDF8, dark: 0x10303A)
    static let hairline = Color(light: 0xE2D8C6, dark: 0x1D4450)

/// Sky gradient for the weather card.
    static func sky(isDay: Bool) -> LinearGradient {
        isDay
            ? LinearGradient(colors: [Color(hex: 0x0B4F5E), Color(hex: 0x2E8C99), Color(hex: 0x7FC4C4)],
                             startPoint: .topLeading, endPoint: .bottomTrailing)
            : LinearGradient(colors: [Color(hex: 0x05161C), Color(hex: 0x0B3440), Color(hex: 0x0B4F5E)],
                             startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Duty-pharmacy red for text and outlines: lighter in dark mode so it stays readable.
let pharmacyRed = Color(light: 0xB23A48, dark: 0xF07A88)
/// Duty-pharmacy red for filled shapes with white content (buttons, pins).
let pharmacyFill = Color(hex: 0xB23A48)

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

/// Wavy line used as a section divider — a nod to the sea.
struct WaveDivider: View {
    var color: Color = Theme.shallow.opacity(0.5)

    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            let mid = size.height / 2
            let wave: CGFloat = 14
            path.move(to: CGPoint(x: 0, y: mid))
            var x: CGFloat = 0
            while x < size.width {
                path.addQuadCurve(to: CGPoint(x: x + wave, y: mid),
                                  control: CGPoint(x: x + wave / 2, y: mid - 3))
                path.addQuadCurve(to: CGPoint(x: x + wave * 2, y: mid),
                                  control: CGPoint(x: x + wave * 1.5, y: mid + 3))
                x += wave * 2
            }
            ctx.stroke(path, with: .color(color), lineWidth: 1.5)
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
