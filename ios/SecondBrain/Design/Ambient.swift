import SwiftUI
import UIKit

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
                AmbientGlow(kind: kind, dark: scheme == .dark)
                    .frame(height: Self.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .animation(.easeInOut(duration: 1.2), value: kind)
        .ignoresSafeArea()
        .accessibilityHidden(true)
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
