import SwiftUI

enum ClubTheme {
    static let bgDark = Color(hex: 0x0A0514)
    static let bgDeep = Color(hex: 0x060310)
    static let barBg = Color(hex: 0x0B051B)
    static let dmBg = Color(hex: 0x090418)
    static let surfaceCard = Color(hex: 0x160D2E)
    static let surfaceElevated = Color(hex: 0x1E1138)
    static let accentViolet = Color(hex: 0x7C4DFF)
    static let accentNeon = Color(hex: 0x00E5FF)
    static let accentPink = Color(hex: 0xFF2E93)
    static let accentGold = Color(hex: 0xFFD54F)
    static let accentGreen = Color(hex: 0x00E676)
    static let accentRed = Color(hex: 0xFF1744)
    static let textMain = Color(hex: 0xE8E2F8)
    static let textMuted = Color(hex: 0x9E94B8)
    static let textSoft = Color(hex: 0xC4BAE0)

    static let ctaGradient = LinearGradient(
        colors: [Color(hex: 0x7C4DFF), Color(hex: 0x00B0FF)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let cyanPillGradient = LinearGradient(
        colors: [Color(hex: 0x1A1038), Color(hex: 0x10223A)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let fabGradient = LinearGradient(
        colors: [Color(hex: 0xFF2E93), Color(hex: 0x7C4DFF)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let goldGradient = LinearGradient(
        colors: [Color(hex: 0xFFB300), Color(hex: 0xAA00FF)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func accentPair(for name: String, isMod: Bool) -> (Color, Color) {
        if isMod || name.localizedCaseInsensitiveContains("modbot") {
            return (Color(hex: 0xFFB300), Color(hex: 0xAA00FF))
        }
        let lower = name.lowercased()
        var hash: Int32 = 0
        for scalar in lower.unicodeScalars {
            hash = hash &* 31 &+ Int32(scalar.value)
        }
        let idx = Int(abs(Int64(hash)) % 6)
        switch idx {
        case 0: return (Color(hex: 0x7C4DFF), Color(hex: 0x00E5FF))
        case 1: return (Color(hex: 0xFF2E93), Color(hex: 0x7C4DFF))
        case 2: return (Color(hex: 0x00B0FF), Color(hex: 0x00E676))
        case 3: return (Color(hex: 0xFF6D00), Color(hex: 0xFF2E93))
        case 4: return (Color(hex: 0xD500F9), Color(hex: 0x00E5FF))
        default: return (Color(hex: 0x00BFA5), Color(hex: 0x536DFE))
        }
    }

    static func rarityColor(_ rarity: String) -> Color {
        switch rarity.lowercased() {
        case "rare": return Color(hex: 0x40C4FF)
        case "epic": return Color(hex: 0xB388FF)
        case "legendary": return Color(hex: 0xFFD54F)
        case "mythic": return Color(hex: 0xFF2E93)
        case "exclusive": return Color(hex: 0x00E676)
        default: return Color(hex: 0xC4BAE0)
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    init(cssHex: String, fallback: Color = ClubTheme.accentViolet) {
        let cleaned = cssHex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard let value = UInt32(cleaned, radix: 16), cleaned.count == 6 else {
            self = fallback
            return
        }
        self.init(hex: value)
    }
}
