import Foundation

/// The forms a title can take on a tight surface, longest first: the full title, then the brain's short
/// (≤ 21) and tiny (≤ 12) forms. Widgets show the first one that fits (SwiftUI `ViewThatFits`), so a title
/// is only shortened when it would otherwise be cut off.
public enum TitleForms {
    public static func of(_ title: String, _ short: String?, _ tiny: String?) -> [String] {
        var out = [title]
        for f in [short, tiny].compactMap({ $0?.trimmingCharacters(in: .whitespaces) }) where !f.isEmpty {
            if !out.contains(f) { out.append(f) }
        }
        return out
    }
}
