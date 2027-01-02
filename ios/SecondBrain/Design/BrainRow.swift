import SwiftUI

/// The one row of Today, People and Lists: a lead in a 36 pt slot, a title that is never cut, a meta line
/// that breaks only at a " · ", and at most one thing at the trailing edge.
///
/// It draws from its container's edge (16 pt in, text on the 80 pt guide of a card). In a `ListCard` the
/// hairline above it starts at its text edge; in a system `List` add `.brainListRow()`.
/// The ring ticks; a tap anywhere else in the row runs `action`.
struct BrainRow: View {
    enum Lead {
        case none
        /// A to-do. `color` from `CheckRing.color(late:promise:waiting:saved:list:)`; `id` is the ring's
        /// accessibility identifier (`tick-<title>`).
        case ring(done: Bool, color: Color, id: String? = nil, toggle: () -> Void)
        case tile(symbol: String, fill: IconTile.Fill)
        /// A person; `symbol` replaces the initials (a group chat's `person.3.fill`).
        case photo(name: String?, photo: String?, symbol: String? = nil)
        /// A bare glyph: a row of choices in a sheet.
        case glyph(symbol: String, color: Color = .accentColor)
    }

    enum Trailing {
        case none
        /// The row opens a page.
        case chevron
        /// A count phrase ("1 open", "12"), with the chevron unless the row opens no page.
        case count(String, chevron: Bool = true)
        /// One capsule button, one word. Under the text at the largest text sizes. `id` is the button's
        /// accessibility identifier; `label` is what VoiceOver says in place of the word ("Call Sarah").
        case button(String, prominent: Bool = false, busy: Bool = false, id: String? = nil, label: String? = nil,
                    action: () -> Void)
        /// The Loved heart of a saved thing.
        case heart(on: Bool, toggle: () -> Void)
        /// Round buttons with a symbol and no word: Message and Call on a row about reaching someone.
        case icons([Icon])
    }

    /// One round button of a row.
    struct Icon: Identifiable {
        let symbol: String
        /// The row's one accent-filled control (only on a focus panel).
        let prominent: Bool
        /// The button's accessibility identifier.
        let id: String
        /// What VoiceOver says: "Call Andy".
        let label: String
        let action: () -> Void

        init(_ symbol: String, prominent: Bool = false, id: String, label: String, action: @escaping () -> Void) {
            self.symbol = symbol
            self.prominent = prominent
            self.id = id
            self.label = label
            self.action = action
        }
    }

    private let leadSlot: CGFloat
    private let leadGap: CGFloat
    private let lead: Lead
    private let title: String
    private let short: String?
    private let meta: [MetaPart]
    private let trailing: Trailing
    private let sparkle: Bool
    private let strong: Bool
    private let struck: Bool
    private let selected: Bool
    private let titleLines: Int?
    private let surface: Color
    private let inset: CGFloat
    private let id: String?
    private let action: (() -> Void)?

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var titleLine: CGFloat = 22
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - short: the brain's short title, shown only when the whole one needs more than `titleLines`.
    ///   - meta: in the order status · when · list · who; see `MetaPart.parts`.
    ///   - sparkle: Second Brain made this from a message.
    ///   - strong: an event's title (semibold).
    ///   - struck: ticked, and still sitting among open rows.
    ///   - selected: the row open in a pane on iPad.
    ///   - titleLines: 3, or 2 beside a button, when nil.
    ///   - surface: what the row sits on, for the inside of the ring: `Tone.page` on Today's rail.
    ///   - inset: from the container's edge to the lead slot.
    ///   - leadSlot: the slot's width, 40 pt everywhere but on Today's rail (32).
    ///   - leadGap: from the slot to the words, 16 pt everywhere but on Today's rail (8).
    ///   - id: the accessibility identifier of the row (its text; the ring has its own).
    init(lead: Lead = .none, title: String, short: String? = nil, meta: [MetaPart] = [], trailing: Trailing = .none,
         sparkle: Bool = false, strong: Bool = false, struck: Bool = false, selected: Bool = false,
         titleLines: Int? = nil, surface: Color = Tone.surface, inset: CGFloat = Space.l, leadSlot: CGFloat = Size.lead,
         leadGap: CGFloat = Space.m, id: String? = nil, action: (() -> Void)? = nil) {
        self.leadSlot = leadSlot
        self.leadGap = leadGap
        self.lead = lead
        self.title = title
        self.short = short
        self.meta = meta
        self.trailing = trailing
        self.sparkle = sparkle
        self.strong = strong
        self.struck = struck
        self.selected = selected
        self.titleLines = titleLines
        self.surface = surface
        self.inset = inset
        self.id = id
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Space.s) {
                HStack(alignment: leadCentred ? .center : .top, spacing: leadGap) {
                    if hasLead {
                        leadView
                            .frame(width: slot)
                            .alignmentGuide(.top) { d in leadTop(d.height) }
                    }
                    text
                }
                if !restacks { control }
            }
            if restacks, hasControl {
                control
                    .padding(.leading, textEdge - inset)
                    .padding(.bottom, Space.s)
            }
        }
        .padding(.leading, inset)
        .padding(.trailing, Space.l)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
        .background(selected ? Tone.selection : Color.clear)
        .contentShape(.rect)
        .onTap(action)
        .alignmentGuide(.listRowSeparatorLeading) { _ in textEdge }
        .alignmentGuide(.listRowSeparatorTrailing) { d in d.width - Space.l }
        .cardRule(inset: textEdge)
    }

    // MARK: Geometry

    private var slot: CGFloat { Size.scaled(leadSlot, by: scale) }

    private var hasLead: Bool {
        if case .none = lead { return false }
        return true
    }

    /// Where titles and meta lines start, from the container's edge.
    private var textEdge: CGFloat { hasLead ? inset + slot + leadGap : inset }

    private var leadHeight: CGFloat {
        switch lead {
        case .none, .glyph: return 0
        case .ring: return Size.scaled(Size.check, by: scale)
        case .tile: return Size.scaled(Size.tile, by: scale)
        case .photo: return Size.scaled(Size.avatarM, by: scale)
        }
    }

    private var minHeight: CGFloat {
        switch lead {
        case .tile, .photo: return Size.scaled(Size.rowTall, by: scale)
        case .none, .ring, .glyph: return Size.row
        }
    }

    /// A photo or a tile is centred on the whole row: beside a first line it would touch the card's edge.
    private var leadCentred: Bool {
        switch lead {
        case .photo, .tile: return true
        case .none, .ring, .glyph: return false
        }
    }

    /// A ring or a glyph is centred on the title's first line, but never rises above the text.
    private func leadTop(_ height: CGFloat) -> CGFloat {
        min(height / 2 - (rowPadding + titleLine / 2), 0)
    }

    /// With a 22 pt title and a 20 pt meta line this makes the two-line row 64 pt.
    private var rowPadding: CGFloat { 10 }

    private var restacks: Bool { typeSize.isAccessibilitySize }

    private var hasControl: Bool {
        switch trailing {
        case .button, .heart, .icons: return true
        case .none, .chevron, .count: return false
        }
    }

    private var lines: Int {
        if let titleLines { return titleLines }
        switch trailing {
        case .button, .icons: return 2
        case .none, .chevron, .count, .heart: return 3
        }
    }

    // MARK: Parts

    @ViewBuilder private var leadView: some View {
        switch lead {
        case .none:
            EmptyView()
        case .ring(let done, let color, let ringID, let toggle):
            CheckRing(done: done, color: color, surface: surface, id: ringID, action: toggle)
        case .tile(let symbol, let fill):
            IconTile(symbol, fill: fill)
        case .photo(let name, let photo, let symbol):
            AvatarView(name: name, photo: photo, size: Size.scaled(Size.avatarM, by: scale), symbol: symbol)
        case .glyph(let symbol, let color):
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(color)
                .accessibilityHidden(true)
        }
    }

    /// Title, meta and the count: one element for VoiceOver, and the row's button for the UI tests.
    @ViewBuilder private var text: some View {
        let block = HStack(alignment: .center, spacing: Space.s) {
            words
            passiveTrailing
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityActions { ringAction }
        if let action {
            block
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, action)
                .identifier(id)
        } else {
            block.identifier(id)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            FitTitle(title, short: short, lines: lines, sparkle: sparkle, struck: struck)
                .font(strong ? Font.body.weight(.semibold) : Font.body)
                .foregroundStyle(.primary)
            if !meta.isEmpty { MetaLine(meta) }
        }
        .padding(.vertical, rowPadding)
        .frame(minHeight: leadHeight, alignment: .center)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var passiveTrailing: some View {
        switch trailing {
        case .chevron:
            Chevron()
        case .count(let phrase, let chevron):
            HStack(spacing: Space.s) {
                Text(verbatim: phrase)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
                if chevron { Chevron() }
            }
            .layoutPriority(1)
        case .none, .button, .heart, .icons:
            EmptyView()
        }
    }

    /// The trailing things that are buttons themselves.
    @ViewBuilder private var control: some View {
        switch trailing {
        case .button(let word, let prominent, let busy, let buttonID, let spokenLabel, let run):
            Button(word, action: run)
                .buttonStyle(CapsuleButtonStyle(prominent: prominent, busy: busy))
                .disabled(busy)
                .accessibilityLabel(Text(verbatim: spokenLabel ?? word))
                .identifier(buttonID)
        case .heart(let on, let toggle):
            Button(action: toggle) {
                Image(systemName: on ? "heart.fill" : "heart")
                    .font(.body)
                    .foregroundStyle(on ? Tone.pink : Color.secondary)
                    .hitArea(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Loved")
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("saved-status-loved")
        case .icons(let icons):
            let side = Size.scaled(Size.lead, by: scale)
            HStack(spacing: Space.s) {
                ForEach(icons) { icon in
                    Button(action: icon.action) {
                        Image(systemName: icon.symbol)
                            .font(.system(size: side * 0.42, weight: .semibold))
                            .foregroundStyle(icon.prominent ? Color.white : Color.primary)
                            .frame(width: side, height: side)
                            .background(icon.prominent ? Color.accentColor : Tone.fill, in: .circle)
                            .hitArea(width: side, height: side)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: icon.label))
                    .accessibilityIdentifier(icon.id)
                }
            }
        case .none, .chevron, .count:
            EmptyView()
        }
    }

    // MARK: VoiceOver

    /// "Call the plumber, from a message, Overdue, Thursday, Household, Sarah".
    private var spoken: String {
        var out = [sparkle ? title + ", from a message" : title]
        let detail = MetaLine.spoken(meta)
        if !detail.isEmpty { out.append(detail) }
        if case .count(let phrase, _) = trailing { out.append(phrase) }
        return out.joined(separator: ", ")
    }

    @ViewBuilder private var ringAction: some View {
        if case .ring(let done, _, _, let toggle) = lead {
            Button(done ? "Mark Not Done" : "Mark Done", action: toggle)
        }
    }
}
