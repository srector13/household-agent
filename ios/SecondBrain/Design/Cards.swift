import SwiftUI

// MARK: - Rules between rows

/// What a row tells the card it sits in about the hairline above it.
struct CardRule: Equatable {
    /// Where the hairline starts, from the card's leading edge; nil for no hairline above this row.
    var inset: CGFloat?
    /// A label row: nothing is ruled off from the label above it.
    var isLabel: Bool

    init(inset: CGFloat? = Space.l, isLabel: Bool = false) {
        self.inset = inset
        self.isLabel = isLabel
    }
}

extension ContainerValues {
    @Entry var cardRule: CardRule = CardRule()
}

extension View {
    /// For a row of your own inside a `ListCard`. `BrainRow`, `LabelRow`, `FoldRow` and
    /// `FinishedGroupRow` already say theirs.
    func cardRule(inset: CGFloat?, isLabel: Bool = false) -> some View {
        containerValue(\.cardRule, CardRule(inset: inset, isLabel: isLabel))
    }

    /// The surface of every card: content glass, radius 24, a lit edge. `outline` is for the one card
    /// that asks for a decision (review, orange). `focus` is the one bright, lifted panel of a screen.
    func cardSurface(outline: Color? = nil, focus: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        return background(focus ? Tone.focus : Tone.surface, in: shape)
            .overlay {
                if let outline {
                    shape.strokeBorder(outline.opacity(0.8), lineWidth: 1.5)
                } else {
                    shape.strokeBorder(Tone.edge, lineWidth: 1)
                }
            }
            .shadow(color: Color.black.opacity(focus ? 0.10 : 0), radius: focus ? 20 : 0, y: focus ? 8 : 0)
    }

    /// The one bright panel of a screen: what is next, who needs you, what is due.
    func focusSurface(outline: Color? = nil) -> some View { cardSurface(outline: outline, focus: true) }

    /// A shared row as a row of a system `List` (which the swipe actions need): the row keeps its own
    /// insets, and the list's separator follows the row's text edge.
    func brainListRow(focus: Bool = false) -> some View {
        listRowInsets(EdgeInsets()).listRowBackground(focus ? Tone.focus : Tone.surface)
    }
}

extension View {
    /// iPad: a list's cards stay at most 640 pt wide and centred, however wide the pane is.
    func readableRows() -> some View { modifier(ReadableRows()) }
}

private struct ReadableRows: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        let spare = (width - Size.column) / 2
        content
            .contentMargins(.horizontal, spare > Space.xl ? spare : nil, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

// MARK: - List card

/// Rows edge to edge on one surface, with a hairline between them where the rows ask for one. Each
/// direct child is a row; a `ForEach` of rows counts as its rows.
struct ListCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group(subviews: content) { subviews in
                let rows = Array(subviews)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0, let inset = row.containerValues.cardRule.inset,
                       !rows[index - 1].containerValues.cardRule.isLabel {
                        Hairline().padding(.leading, inset).padding(.trailing, Space.l)
                    }
                    row
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tone.surface)
        .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Tone.edge, lineWidth: 1)
        }
    }
}

// MARK: - Banner card

/// One of Today's four cards (review, weather, plan, learned): a lead, a title, one second line, and at
/// most a pair of buttons under them.
struct BannerCard: View {
    enum Lead {
        case none
        /// A bare `.title3` glyph. Weather passes its two palette colours; the others are accent.
        case glyph(String, primary: Color = .accentColor, secondary: Color? = nil)
        case photo(name: String?, photo: String?)
    }

    enum Trailing {
        case none
        case chevron
        /// How many are waiting, on the orange badge, then a chevron.
        case count(Int)
        /// The ✕, with what it does for VoiceOver ("Hide for Now").
        case close(label: String, action: () -> Void)
    }

    private let lead: Lead
    private let title: Text
    private let detail: String?
    private let trailing: Trailing
    private let outline: Color?
    private let actions: [CapsuleAction]
    private let id: String?
    private let action: (() -> Void)?
    /// The top card of Today's stack is the screen's bright panel.
    var focus = false

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// - Parameters:
    ///   - title: a `Text`, for the one title with a bold run in it (the weather card's).
    ///   - action: what a tap on the card (outside its buttons) does.
    init(lead: Lead = .none, title: Text, detail: String? = nil, trailing: Trailing = .none, outline: Color? = nil,
         actions: [CapsuleAction] = [], id: String? = nil, action: (() -> Void)? = nil) {
        self.lead = lead
        self.title = title
        self.detail = detail
        self.trailing = trailing
        self.outline = outline
        self.actions = actions
        self.id = id
        self.action = action
    }

    init(lead: Lead = .none, title: String, detail: String? = nil, trailing: Trailing = .none, outline: Color? = nil,
         actions: [CapsuleAction] = [], id: String? = nil, action: (() -> Void)? = nil) {
        self.init(lead: lead, title: Text(verbatim: title), detail: detail, trailing: trailing, outline: outline,
                  actions: actions, id: id, action: action)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .center, spacing: Space.s) {
                head
                if case .close(let label, let close) = trailing {
                    CloseCircle(label: label, action: close)
                }
            }
            if !actions.isEmpty { buttons }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(outline: outline, focus: focus)
    }

    @ViewBuilder private var head: some View {
        if let action {
            Button(action: action) { face }
                .buttonStyle(.plain)
                .identifier(id)
        } else {
            face
                .accessibilityElement(children: .combine)
                .identifier(id)
        }
    }

    private var face: some View {
        HStack(alignment: .center, spacing: Space.s) {
            HStack(alignment: .center, spacing: Space.m) {
                leadView
                VStack(alignment: .leading, spacing: Space.hair) {
                    title
                        .font(Typo.bodyStrong)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail, !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(Typo.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            switch trailing {
            case .chevron:
                Chevron()
            case .count(let count):
                HStack(spacing: Space.s) {
                    if count > 0 { CountBadge(count, kind: .orange) }
                    Chevron()
                }
            case .none, .close:
                EmptyView()
            }
        }
        .frame(minHeight: Size.scaled(Size.lead, by: scale))
        .contentShape(.rect)
    }

    @ViewBuilder private var leadView: some View {
        let slot = Size.scaled(Size.lead, by: scale)
        switch lead {
        case .none:
            EmptyView()
        case .glyph(let symbol, let primary, let secondary):
            Image(systemName: symbol)
                .symbolRenderingMode(.palette)
                .foregroundStyle(primary, secondary ?? primary)
                .font(.title2)
                .frame(width: slot)
                .accessibilityHidden(true)
        case .photo(let name, let photo):
            AvatarView(name: name, photo: photo, size: slot)
        }
    }

    /// Side by side and equal while both words fit; one above the other when they do not.
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s) { buttonList }
            VStack(spacing: Space.s) { buttonList }
        }
        .frame(minHeight: Size.hit)
    }

    private var buttonList: some View {
        ForEach(actions) { item in
            Button(item.title, action: item.run)
                .buttonStyle(CapsuleButtonStyle(prominent: item.prominent, wide: true, busy: item.busy))
                .disabled(item.busy)
                .identifier(item.id)
        }
    }
}
