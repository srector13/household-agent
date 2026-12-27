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

    /// "wife" → "Wife" for a relationship the brain learned in lower case. A first word with a capital
    /// anywhere ("iPad repair guy") stays as typed.
    public static func capitalFirst(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard let first = t.split(separator: " ").first, String(first) == first.lowercased() else { return t }
        return t.prefix(1).uppercased() + String(t.dropFirst())
    }
}

public extension PeopleAttention {
    /// A to-do row's title, longest first: the whole title, then the brain's short form (≤ 21).
    var itemTitleForms: [String] { TitleForms.of(itemTitle ?? title, itemShortTitle, nil) }
}

public extension ListLine {
    /// A list row's title, longest first: the whole title, then the brain's short form (≤ 21). A row wraps,
    /// so it stops there; only a widget line goes on to the tiny form.
    var rowTitleForms: [String] { TitleForms.of(entry.title, entry.shortTitle, nil) }
    /// A widget line's title: whole, then short (≤ 21), then tiny (≤ 12).
    var titleForms: [String] { entry.titleForms }
}

public extension Item {
    /// A Completed or search row's title: the whole title, then the short form (≤ 21).
    var rowTitleForms: [String] { TitleForms.of(title, shortTitle, nil) }
}
