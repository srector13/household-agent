import SwiftUI
import UIKit

/// The Second Brain mark (no tile), matching the app icon you picked in More → App Icon.
/// Blue-to-teal in Light Mode, a little brighter in Dark Mode.
struct LogoMark: View {
    var size: CGFloat = 28

    var body: some View {
        Image(Self.assetName(for: UIApplication.shared.alternateIconName))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityLabel("Second Brain")
    }

    /// "AppIcon-MindsLight" → "LogoMark-Minds"; the primary icon (nil) is Caught thought.
    static func assetName(for alternateIconName: String?) -> String {
        let mark = AppIconChoice.all.first { $0.alternateName == alternateIconName }?.mark ?? "Caught thought"
        switch mark {
        case "Two minds": return "LogoMark-Minds"
        case "Loop": return "LogoMark-Loop"
        case "Orbit": return "LogoMark-Orbit"
        default: return "LogoMark-Caught"
        }
    }
}
