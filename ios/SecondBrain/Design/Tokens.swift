import SwiftUI
import UIKit

// The numbers and colours Today, People and Lists are built from.

/// One spacing scale, on an 8 pt grid with a 4 pt half-step. Nothing in the app uses a number that is
/// not here.
enum Space {
    /// Title to meta: it makes the 22 pt line of a body title the grid's 24.
    static let hair: CGFloat = 2
    /// Sparkle after a title, photo to name, dot to chip text, glyph to label.
    static let xs: CGFloat = 4
    /// Between buttons, between chips, header to its card, text to trailing.
    static let s: CGFloat = 8
    /// Lead to text, between sibling cards and tiles, title band to first content.
    static let m: CGFloat = 16
    /// Page margin, card padding left and right.
    static let l: CGFloat = 16
    /// iPad margins and gutters; under a hero.
    static let xl: CGFloat = 24
    /// Above a section header.
    static let xxl: CGFloat = 32
}

/// One set of corner sizes, so every card, block and chip matches — and sits well beside the system's own
/// rounded sections and Liquid Glass bars. Anything else is a capsule or a circle.
enum Radius {
    /// Cards, tiles, deck cards.
    static let card: CGFloat = 24
    /// Blocks inside a card or row: timeline events, text boxes, selection on the bare page.
    static let inner: CGFloat = 16
    /// Icon tiles, small pictures, a chip that has had to wrap.
    static let chip: CGFloat = 8
    /// Sheets.
    static let sheet: CGFloat = 32
}

enum Size {
    /// The smallest hit area of any control.
    static let hit: CGFloat = 44
    /// The slot every row's lead sits in, whatever the lead is.
    static let lead: CGFloat = 40
    static let check: CGFloat = 24
    static let tile: CGFloat = 32
    /// A round glass button of our own (the system's bar buttons keep Apple's size).
    static let control: CGFloat = 48
    /// A photo beside a name in a meta line.
    static let avatarS: CGFloat = 20
    /// A photo leading a row.
    static let avatarM: CGFloat = 40
    /// Faces; a person's header on iPhone.
    static let avatarL: CGFloat = 64
    /// A person's header on iPad.
    static let avatarXL: CGFloat = 80
    /// The round photo in a person's hero.
    static let avatarHero: CGFloat = 96
    /// A one-line row with a ring or no lead.
    static let row: CGFloat = 48
    /// A one-line row with a photo or a tile.
    static let rowTall: CGFloat = 56
    /// A row with a second line.
    static let rowDouble: CGFloat = 64
    static let labelRow: CGFloat = 40
    /// A capsule button in a row or card.
    static let button: CGFloat = 32
    static let buttonMinWidth: CGFloat = 64
    /// The pair at the foot of a sheet or a deck.
    static let buttonLarge: CGFloat = 48
    static let field: CGFloat = 48
    static let badge: CGFloat = 24
    static let chipDot: CGFloat = 8
    static let stateGlyph: CGFloat = 32
    /// The ✕ on a card.
    static let close: CGFloat = 32
    /// A focus panel: what is next, who needs you.
    static let focus: CGFloat = 96
    /// The widest reading column on iPad.
    static let column: CGFloat = 640
    /// Rings, tiles, photos and the lead slot grow with text, but only this far.
    static let scaleCap: CGFloat = 1.5

    /// `base` grown with the text size (pass a `@ScaledMetric` whose value is 1), capped at `scaleCap`.
    static func scaled(_ base: CGFloat, by scale: CGFloat) -> CGFloat {
        base * min(max(scale, 1), scaleCap)
    }
}

/// What a colour means, and the only three ways a colour that is not ours (a list's, a calendar's) may be
/// drawn. The widgets have the same values in `WidgetTone`, for their plain white or black ground.
enum Tone {
    // MARK: Grounds

    static let page = Color(uiColor: .systemGroupedBackground)
    /// Content glass: every card, list and row. Frosted white over the light, so text stays black on
    /// near-white; solid with Reduce Transparency or Increase Contrast.
    static let surface = glass(light: 0.62, dark: 0.09, solid: .secondarySystemGroupedBackground)
    /// Focus glass: the one bright panel of a screen.
    static let focus = glass(light: 0.90, dark: 0.16, solid: .secondarySystemGroupedBackground)
    /// The lit edge of a glass surface.
    static let edge = glass(light: 0.70, dark: 0.10, solid: .clear)
    /// Behind something that sits straight on the light: the inside of a ring on Today's rail, the ring
    /// round a badge.
    static let ground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 0, alpha: 0.55) : UIColor(white: 1, alpha: 0.72)
    })
    /// Neutral buttons, neutral tiles, fields, quote boxes.
    static let fill = Color(uiColor: .tertiarySystemFill)
    static let hairline = Color(uiColor: .separator)

    // MARK: Roles

    /// Now and late, nothing else.
    static let red = pair(light: 0xD70015, dark: 0xFF6961)
    /// "You promised" and a promise's ring.
    static let teal = pair(light: 0x006F80, dark: 0x40C8E0)
    /// Needs you, as a fill. Never text; a waiting ring uses `orangeRing`.
    static let orange = pair(light: 0xFF9500, dark: 0xFF9F0A)
    /// Orange dark enough to read as a 2 pt ring on the page.
    static let orangeRing = pair(light: 0xC96D00, dark: 0xFF9F0A)
    /// Dates, gifts, the Loved heart.
    static let pink = pair(light: 0xFF2D55, dark: 0xFF375F)
    /// The Done swipe, nothing else.
    static let green = pair(light: 0x1E7B34, dark: 0x1E7B34)
    /// Blue words under 18 pt: the accent itself is 3.2 : 1 on the page.
    static let link = pair(light: 0x0066CC, dark: 0x4DA3FF)
    /// The one disc behind everybody's initials.
    static let monogram = pair(light: 0x6C6C70, dark: 0x636366)
    static let slate = pair(light: 0x333D52, dark: 0x6B7690)
    /// Swipe fills that are neither Done nor Delete; white stays above 5 : 1 on it in both modes.
    static let swipeNeutral = pair(light: 0x6C6C70, dark: 0x6C6C70)
    static let swipeDelete = pair(light: 0xD70015, dark: 0xD70015)

    /// Text and glyphs on `red`.
    static let onRed = pair(light: 0xFFFFFF, dark: 0x000000)
    /// Text and glyphs on `orange`.
    static let onOrange = Color.black

    /// The open row on iPad.
    static let selection = wash(.accentColor)

    // MARK: A colour as a background, a ring, a word

    /// `color` as a background: 15 % in Light, 26 % in Dark, so a block stays visible on black.
    static func wash(_ color: Color) -> Color {
        let base = UIColor(color)
        return Color(uiColor: UIColor { traits in
            base.resolvedColor(with: traits).withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.26 : 0.15)
        })
    }

    /// `color` as a 2 pt ring or a bare glyph: at least 3 : 1, on a card and on the bare page alike.
    static func stroke(_ color: Color) -> Color { clamped(color, to: 3) }

    /// `color` as a word: at least 4.5 : 1.
    static func ink(_ color: Color) -> Color { clamped(color, to: 4.5) }

    // MARK: Internals

    private static func clamped(_ color: Color, to ratio: CGFloat) -> Color {
        let base = UIColor(color)
        return Color(uiColor: UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            let resolved = base.resolvedColor(with: traits)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard resolved.getRed(&r, green: &g, blue: &b, alpha: &a) else { return resolved }
            let start = RGB(min(max(r, 0), 1), min(max(g, 0), 1), min(max(b, 0), 1))
            // Measured against the harder of the two grounds: the grey page in Light, the card in Dark.
            let ground = dark ? RGB(hex: 0x1C1C1E) : RGB(hex: 0xF2F2F7)
            var out = start
            var step: CGFloat = 0
            while out.contrast(with: ground) < ratio, step < 1 {
                step += 0.025
                out = start.mixed(toward: dark ? 1 : 0, by: min(step, 1))
            }
            return UIColor(red: out.r, green: out.g, blue: out.b, alpha: a)
        })
    }

    private static func glass(light: CGFloat, dark: CGFloat, solid: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            if UIAccessibility.isReduceTransparencyEnabled || traits.accessibilityContrast == .high {
                return solid.resolvedColor(with: traits)
            }
            return UIColor(white: 1, alpha: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    private static func pair(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = RGB(hex: traits.userInterfaceStyle == .dark ? dark : light)
            return UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
        })
    }

    private struct RGB {
        var r: CGFloat
        var g: CGFloat
        var b: CGFloat

        init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) {
            self.r = r
            self.g = g
            self.b = b
        }

        init(hex: UInt32) {
            self.init(CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255)
        }

        /// WCAG relative luminance.
        var luminance: CGFloat {
            func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }

        func contrast(with other: RGB) -> CGFloat {
            let mine = luminance
            let theirs = other.luminance
            return (max(mine, theirs) + 0.05) / (min(mine, theirs) + 0.05)
        }

        func mixed(toward value: CGFloat, by amount: CGFloat) -> RGB {
            RGB(r + (value - r) * amount, g + (value - g) * amount, b + (value - b) * amount)
        }
    }
}
