import SwiftUI

// The top of a screen: one thing first. A small label in capitals, the one 48 pt title, one line under
// it, and at most one bright panel. The light behind it is `AmbientLight`.

/// The hero's words. The title wraps; nothing is ever cut.
struct HeroHeader<Sub: View>: View {
    private let label: String?
    private let title: String
    private let tint: Color?
    private let sub: Sub

    /// - Parameters:
    ///   - label: the line in small capitals above the title ("Sunday, December 27", "2 need you").
    ///   - tint: for words on a photo (white); nil for the usual label colours.
    init(label: String? = nil, title: String, tint: Color? = nil, @ViewBuilder sub: () -> Sub) {
        self.label = label
        self.title = title
        self.tint = tint
        self.sub = sub()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label, !label.isEmpty {
                Text(verbatim: label)
                    .microType()
                    .foregroundStyle(tint?.opacity(0.92) ?? Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, Space.xs)
            }
            Text(verbatim: title)
                .displayType()
                .foregroundStyle(tint ?? Color.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("hero-title")
            sub
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension HeroHeader where Sub == EmptyView {
    init(label: String? = nil, title: String, tint: Color? = nil) {
        self.init(label: label, title: title, tint: tint) { EmptyView() }
    }
}

/// A screen's one bright panel: a small label, a 22 pt title, one line under it; a colour bar or a
/// picture in front, and whatever belongs at the end (a chevron, the one filled button).
///
/// ```
/// ╭──────────────────────────────────────────────────╮
/// │ ▌ NEXT · IN 1 H 14 MIN                           │
/// │ ▌ Piano lesson                                 › │
/// │ ▌ 4:00 – 5:00 PM · Ms. Lee’s                     │
/// ╰──────────────────────────────────────────────────╯
/// ```
struct FocusPanel<Lead: View, Trailing: View>: View {
    private let label: String?
    private let labelColor: Color
    private let title: String
    private let detail: String?
    private let bar: Color?
    private let sparkle: Bool
    private let id: String?
    private let action: (() -> Void)?
    private let lead: Lead
    private let trailing: Trailing

    /// - Parameters:
    ///   - bar: a calendar's or a list's colour as an 8 pt bar down the leading edge of the words.
    ///   - action: what a tap on the panel (outside its own buttons) does.
    init(label: String? = nil, labelColor: Color = .secondary, title: String, detail: String? = nil, bar: Color? = nil,
         sparkle: Bool = false, id: String? = nil, action: (() -> Void)? = nil,
         @ViewBuilder lead: () -> Lead, @ViewBuilder trailing: () -> Trailing) {
        self.label = label
        self.labelColor = labelColor
        self.title = title
        self.detail = detail
        self.bar = bar
        self.sparkle = sparkle
        self.id = id
        self.action = action
        self.lead = lead()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.s) {
            face
            trailing
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, minHeight: Size.focus, alignment: .leading)
        .focusSurface()
    }

    @ViewBuilder private var face: some View {
        if let action {
            Button(action: action) { words.contentShape(.rect) }
                .buttonStyle(.plain)
                .identifier(id)
        } else {
            words
                .accessibilityElement(children: .combine)
                .identifier(id)
        }
    }

    private var words: some View {
        HStack(alignment: .center, spacing: Space.m) {
            lead
            VStack(alignment: .leading, spacing: 0) {
                if let label, !label.isEmpty {
                    Text(verbatim: label)
                        .microType()
                        .foregroundStyle(labelColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
                FitTitle(title, lines: 3, sparkle: sparkle)
                    .font(Typo.headline)
                    .foregroundStyle(.primary)
                if let detail, !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(Typo.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.leading, bar == nil ? 0 : Space.m + Space.s)
            .overlay(alignment: .leading) {
                if let bar {
                    Capsule().fill(bar).frame(width: Space.s).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension FocusPanel where Lead == EmptyView {
    init(label: String? = nil, labelColor: Color = .secondary, title: String, detail: String? = nil, bar: Color? = nil,
         sparkle: Bool = false, id: String? = nil, action: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.init(label: label, labelColor: labelColor, title: title, detail: detail, bar: bar, sparkle: sparkle, id: id,
                  action: action, lead: { EmptyView() }, trailing: trailing)
    }
}

/// What the navigation bar carries once a hero has scrolled away: the screen's name, and one grey line.
struct HeroBarTitle: View {
    let title: String
    var caption: String? = nil
    let shown: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: title).font(.headline).foregroundStyle(.primary)
            if let caption, !caption.isEmpty {
                Text(verbatim: caption).font(Typo.caption).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .opacity(shown ? 1 : 0)
        .animation(.easeInOut(duration: 0.18), value: shown)
        .accessibilityHidden(!shown)
    }
}

extension View {
    /// Tells `gone` when a hero of about `height` points has scrolled under the bar.
    func heroGone(_ gone: Binding<Bool>, after height: CGFloat = 72) -> some View {
        onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > height
        } action: { _, now in
            gone.wrappedValue = now
        }
    }
}

/// How far a page has scrolled, for the one view that moves with it (a hero's backdrop). Only that view
/// reads it, so only that view is drawn again while a finger moves.
@Observable final class ScrollTrack {
    var y: CGFloat = 0
}

/// A picture behind a hero, edge to edge and up behind the status bar: blurred, because contact photos
/// are small, and shaded at the top (for the bar's buttons) and the bottom (for the name). It scrolls
/// away with the page and stretches when the page is pulled down.
struct HeroBackdrop: View {
    let image: UIImage
    /// From the top of the screen to where the hero ends.
    let height: CGFloat
    let scroll: ScrollTrack

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let y = scroll.y
        VStack(spacing: 0) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: max(height - min(y, 0), 0))
                .background {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: reduceTransparency ? 60 : 28, opaque: true)
                        .saturation(1.15)
                }
                .overlay {
                    LinearGradient(stops: [Gradient.Stop(color: Color.black.opacity(0.24), location: 0),
                                           Gradient.Stop(color: Color.black.opacity(0.10), location: 0.35),
                                           Gradient.Stop(color: Color.black.opacity(0.52), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .clipped()
                .offset(y: -max(y, 0))
            Spacer(minLength: 0)
        }
        .ignoresSafeArea(edges: .top)
        .accessibilityHidden(true)
    }
}
