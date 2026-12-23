import SwiftUI

// Warm sunset palette matching the app icon: stone neutrals with orange
// accents (bright orange highlights, dark orange for prominent actions).
enum Theme {
    static let page = Color(hex: 0xFCF9F7)   // warm blush white
    static let surface = Color.white
    static let textPrimary = Color(hex: 0x1C1917)   // stone-900
    static let textSecondary = Color(hex: 0x44403C) // stone-700
    static let textTertiary = Color(hex: 0x57534E)    // stone-600
    static let accent = Color(hex: 0xEA580C)       // orange-600
    static let accentStrong = Color(hex: 0xC2410C)  // orange-700
    static let accentGradient = LinearGradient(
        colors: [
            Color(hex: 0xF97316), // orange-500
            Color(hex: 0xDC2626)   // red-600
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let danger = Color(hex: 0x991B1B)
    static let borderSubtle = Color(hex: 0x1C1917).opacity(0.15)
    static let borderSoft = Color(hex: 0x1C1917).opacity(0.08)
    static let stateHover = textTertiary.opacity(0.08)
    static let statePill = textTertiary.opacity(0.10)

    // Quiz reveal tones.
    static let correctBorder = Color(hex: 0x059669)  // emerald-600
    static let correctFill = Color(hex: 0xECFDF5)    // emerald-50
    static let correctText = Color(hex: 0x065F46)    // emerald-800
    static let wrongBorder = Color(hex: 0xE11D48)    // rose-600
    static let wrongFill = Color(hex: 0xFFF1F2)        // rose-50
    static let wrongText = Color(hex: 0x9F0B2D)      // rose-800
    static let amberFill = Color(hex: 0xFEF3C7)      // amber-100
    static let amberText = Color(hex: 0x92400E)      // amber-800
    static let amberBar = Color(hex: 0xF59E0B)       // amber-500
    static let emeraldFill = Color(hex: 0xD1FAE5)    // emerald-100
    static let emeraldBar = Color(hex: 0x10B981)     // emerald-500
    static let roseFill = Color(hex: 0xFFE4E6)         // rose-100
}

extension Color {
    /// Such as `0xFCF9F7`.
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension Font {
    /// Titles: Libre Baskerville (bundled, registered at launch). The
    /// variable font spans wght 400–700, so heavier requests map to Bold.
    static func serifDisplay(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch weight {
        case .semibold, .bold, .heavy, .black:
            .custom("LibreBaskerville-Bold", size: size)
        default:
            .custom("LibreBaskerville-Regular", size: size)
        }
    }

    /// Everything else: Baskervville (variable wght 400–700), with the
    /// requested weight applied on top of the variable axis.
    static func appBody(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Baskervville-Regular", size: size).weight(weight)
    }
}
