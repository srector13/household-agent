import Foundation
import SwiftUI

/// The app's colour roles, on the widgets' pure white or black background: one red for late, teal for
/// a promise, orange for waiting, and a calendar's or list's own colour made dark (or light) enough to
/// be seen as a ring or read as a word.
enum WidgetTone {
    static func red(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? RGB(0xFF6961).color : RGB(0xD70015).color
    }

    static func teal(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? RGB(0x40C8E0).color : RGB(0x006F80).color
    }

    /// Orange as a ring (never as words).
    static func orange(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? RGB(0xFF9F0A).color : RGB(0xC96D00).color
    }

    /// A colour from the brain as a ring or a glyph: at least 3 : 1 against the background.
    static func stroke(_ hex: String?, _ scheme: ColorScheme) -> Color? {
        RGB(hex: hex)?.clamped(to: 3, dark: scheme == .dark).color
    }

    /// A colour from the brain as it is, for the light behind a list's widget.
    static func plain(_ hex: String?) -> Color? {
        RGB(hex: hex)?.color
    }

    /// The same for words: at least 4.5 : 1.
    static func ink(_ hex: String?, _ scheme: ColorScheme) -> Color? {
        RGB(hex: hex)?.clamped(to: 4.5, dark: scheme == .dark).color
    }
}

private struct RGB {
    var r: Double
    var g: Double
    var b: Double

    init(_ v: UInt32) {
        r = Double((v >> 16) & 0xFF) / 255
        g = Double((v >> 8) & 0xFF) / 255
        b = Double(v & 0xFF) / 255
    }

    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(v)
    }

    var color: Color { Color(red: r, green: g, blue: b) }

    /// WCAG relative luminance.
    private var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// Stepped toward black (on white) or white (on black) until it has this much contrast.
    func clamped(to ratio: Double, dark: Bool) -> RGB {
        var c = self
        let end: Double = dark ? 1 : 0
        for _ in 0..<24 {
            let contrast = dark ? (c.luminance + 0.05) / 0.05 : 1.05 / (c.luminance + 0.05)
            if contrast >= ratio { break }
            c.r += (end - c.r) * 0.08
            c.g += (end - c.g) * 0.08
            c.b += (end - c.b) * 0.08
        }
        return c
    }
}
