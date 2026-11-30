import SwiftUI
import UIKit

/// The Second Brain mark (no tile), matching the app icon you picked in More → App Icon.
/// Blue-to-teal in Light Mode, a little brighter in Dark Mode.
struct LogoMark: View {
    var size: CGFloat = 28
    /// The icon you picked ("" = the default), kept so every logo redraws the moment it changes.
    @AppStorage(LogoMark.key) private var picked: String = LogoMark.unset

    init(size: CGFloat = 28) { self.size = size }

    static let key = "appIcon.alternate"
    static let unset = "\u{1}"

    static func remember(_ alternateName: String?) {
        UserDefaults.standard.set(alternateName ?? "", forKey: key)
    }

    private var alternate: String? {
        if picked == Self.unset { return UIApplication.shared.alternateIconName }
        return picked.isEmpty ? nil : picked
    }

    var body: some View {
        Image(Self.assetName(for: alternate))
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
