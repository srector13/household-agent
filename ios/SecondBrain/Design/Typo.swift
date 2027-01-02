import SwiftUI

/// The seven text sizes. Nothing in the app is set in any other.
///
/// | Step | Size | Where |
/// |---|---|---|
/// | Display | 48 bold | the hero title, one per screen (`displayType()`) |
/// | Title | 32 bold | big numbers on tiles; a hero title that has to shrink (`titleType()`) |
/// | Headline | 22 semibold | section headers, the title on a focus panel and a sheet |
/// | Body | 17 | row titles; semibold for events and buttons |
/// | Callout | 15 | the second line of a row, small buttons |
/// | Caption | 13 | times, counts, names under faces |
/// | Micro | 11 semibold capitals | labels above a title, weekdays, badges (`microType()`) |
///
/// Five of them are the system's own text styles, so they follow Dynamic Type by themselves; Display and
/// Title scale with Large Title.
enum Typo {
    static let headline = Font.title2.weight(.semibold)
    static let body = Font.body
    static let bodyStrong = Font.body.weight(.semibold)
    static let callout = Font.subheadline
    static let calloutStrong = Font.subheadline.weight(.semibold)
    static let caption = Font.footnote
    static let captionStrong = Font.footnote.weight(.semibold)
    static let micro = Font.caption2.weight(.semibold)
}

extension View {
    /// 48 pt bold: the hero title.
    func displayType() -> some View { modifier(BigType(size: 48, limit: 64)) }

    /// 32 pt bold: a number on a tile, a hero title with little room.
    func titleType() -> some View { modifier(BigType(size: 32, limit: 44)) }

    /// 11 pt semibold capitals, the only all-capitals style.
    func microType() -> some View {
        font(Typo.micro).textCase(.uppercase).tracking(0.6)
    }
}

/// A size outside the system's styles, grown with the text size setting up to `limit`.
private struct BigType: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1
    let size: CGFloat
    let limit: CGFloat

    func body(content: Content) -> some View {
        content
            .font(.system(size: min(size * scale, limit), weight: .bold))
            .tracking(-size * 0.02)
    }
}
