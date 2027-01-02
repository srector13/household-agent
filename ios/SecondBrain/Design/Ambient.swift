import SecondBrainKit
import SwiftUI
import UIKit

/// The light behind a screen: two soft glows and one bright spot at the top, falling off into the page
/// colour. It never carries text and never moves with the content. Today's follows the time of day and
/// the weather; a list or a person brings their own colour. No purple anywhere: night is navy.
enum AmbientKind: Equatable {
    case morning
    case day
    case golden
    case night
    case rain
    /// People.
    case warm
    /// Settings, and anything with no colour of its own.
    case neutral
    /// A list's colour, or the colour of a person's photo.
    case tint(Color)

    /// Today's light: morning from 5, day from 8, golden hour from 4 PM, night from 7 PM; rain while the
    /// sun is up on a wet day.
    static func time(_ now: Date = Date(), wet: Bool = false) -> AmbientKind {
        let hour = Calendar.current.component(.hour, from: now)
        switch hour {
        case 5..<8: return wet ? .rain : .morning
        case 8..<16: return wet ? .rain : .day
        case 16..<19: return wet ? .rain : .golden
        default: return .night
        }
    }

    /// Wet enough to change the light: rain likely, or rain, snow or a storm right now.
    static func isWet(_ weather: WidgetWeather?) -> Bool {
        guard let weather else { return false }
        if let code = weather.code, code >= 51 { return true }
        return weather.rainPct >= 60
    }

    fileprivate struct Palette {
        var a: Color
        var b: Color
        var spot: Color?
        var base: Color
        var aAlpha: Double = 0.95
        var bAlpha: Double = 0.90
        var baseAlpha: Double = 1
    }

    fileprivate func palette(dark: Bool) -> Palette {
        func c(_ hex: UInt32) -> Color {
            Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
        switch (self, dark) {
        case (.day, false): return Palette(a: c(0x86C5FF), b: c(0xC4E4FF), spot: c(0xFFE9B0), base: c(0xDDEEFF))
        case (.morning, false): return Palette(a: c(0xFFC39B), b: c(0xFFE0B0), spot: c(0xFFF2D2), base: c(0xFFEBDC))
        case (.golden, false): return Palette(a: c(0xFFB36B), b: c(0xFF9C86), spot: c(0xFFE08A), base: c(0xFFE3C6))
        case (.rain, false): return Palette(a: c(0xA6B7C9), b: c(0xC6D2DE), spot: nil, base: c(0xDAE2EA))
        case (.night, false): return Palette(a: c(0x8EA9DA), b: c(0xB6C6E6), spot: nil, base: c(0xD5DDEE))
        case (.warm, false): return Palette(a: c(0xFFC7A6), b: c(0xFFE2C2), spot: nil, base: c(0xFBECE2))
        case (.neutral, false): return Palette(a: c(0xC9D3E2), b: c(0xE2E8F0), spot: nil, base: c(0xE9EDF3))
        case (.day, true): return Palette(a: c(0x0C5A9E), b: c(0x0A3A66), spot: c(0x2A86C8), base: c(0x061A2E))
        case (.morning, true): return Palette(a: c(0x8A4A22), b: c(0x5A3420), spot: c(0xB06A30), base: c(0x1C100A))
        case (.golden, true): return Palette(a: c(0x9A5214), b: c(0x7A2E22), spot: c(0xC47A1E), base: c(0x1E1008))
        case (.rain, true): return Palette(a: c(0x2E4054), b: c(0x1F2C3A), spot: nil, base: c(0x0B1118))
        case (.night, true): return Palette(a: c(0x0D3566), b: c(0x08404C), spot: nil, base: c(0x040A14))
        case (.warm, true): return Palette(a: c(0x7A4428), b: c(0x4A2C1E), spot: nil, base: c(0x160D09))
        case (.neutral, true): return Palette(a: c(0x2A3444), b: c(0x1A212C), spot: nil, base: c(0x0A0D12))
        case (.tint(let color), false):
            return Palette(a: color, b: color, spot: nil, base: color, aAlpha: 0.52, bAlpha: 0.28, baseAlpha: 0.16)
        case (.tint(let color), true):
            return Palette(a: color, b: color, spot: nil, base: color, aAlpha: 0.40, bAlpha: 0.22, baseAlpha: 0.14)
        }
    }
}

/// The page colour with the light over its top 560 pt. With Reduce Transparency or Increase Contrast
/// the light is off and the page is plain.
struct AmbientLight: View {
    let kind: AmbientKind

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    static let height: CGFloat = 560

    var body: some View {
        ZStack(alignment: .top) {
            Tone.page
            if !reduceTransparency && contrast != .increased {
                glow
                    .frame(height: Self.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .animation(.easeInOut(duration: 1.2), value: kind)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var glow: some View {
        let p = kind.palette(dark: scheme == .dark)
        return ZStack {
            LinearGradient(stops: [Gradient.Stop(color: p.base.opacity(p.baseAlpha), location: 0),
                                   Gradient.Stop(color: p.base.opacity(p.baseAlpha * 0.55), location: 0.55),
                                   Gradient.Stop(color: p.base.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            EllipticalGradient(colors: [p.b.opacity(p.bAlpha), p.b.opacity(0)],
                               center: UnitPoint(x: 1, y: 0.18), startRadiusFraction: 0, endRadiusFraction: 0.85)
            EllipticalGradient(colors: [p.a.opacity(p.aAlpha), p.a.opacity(0)],
                               center: UnitPoint(x: 0.12, y: 0), startRadiusFraction: 0, endRadiusFraction: 0.8)
            if let spot = p.spot {
                EllipticalGradient(colors: [spot.opacity(0.95), spot.opacity(0)],
                                   center: UnitPoint(x: 0.86, y: 0.08), startRadiusFraction: 0, endRadiusFraction: 0.3)
            }
        }
    }
}

extension View {
    /// The ground of a screen that scrolls its own content: the page colour with the light over it,
    /// edge to edge and up behind the status bar.
    func ambientGround(_ kind: AmbientKind) -> some View {
        background { AmbientLight(kind: kind) }
    }

    /// The same for a system `List`, whose own grey ground is taken away first.
    func ambientList(_ kind: AmbientKind) -> some View {
        scrollContentBackground(.hidden).ambientGround(kind)
    }
}

extension UIImage {
    /// The one colour a photo comes to, for the light on a person's page. Lifted a little so a dark
    /// photo still gives light.
    var ambientColor: Color? {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let cg = cgImage,
              let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard pixel[3] > 0 else { return nil }
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        let flat = UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
        guard flat.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else { return Color(uiColor: flat) }
        return Color(uiColor: UIColor(hue: hue, saturation: min(saturation * 1.15, 0.8), brightness: max(brightness, 0.72), alpha: 1))
    }
}
