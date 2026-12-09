import CoreText
import SwiftUI

extension Color {
    private init(light: UInt32, dark: UInt32) {
        func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
                    blue: Double(hex & 0xff) / 255, alpha: 1)
        }
        self.init(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? color(dark) : color(light)
        })
    }

    static let teal_ = Color(light: 0x0b6e69, dark: 0x5fd4c8)
    /// Text on the accent-colored buttons.
    static let onTeal = Color.white
    static let amber = Color(light: 0x8a5200, dark: 0xf0b35a)
}

extension Font {
    static func broid(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Instrument Sans", fixedSize: size).weight(weight)
    }

    static func registerBroid() {
        guard let url = Bundle.main.url(forResource: "InstrumentSans", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}
