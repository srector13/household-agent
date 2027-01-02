import SwiftUI

// MARK: - Section header (on the page)

/// The name of a section, above its card. A count only where the rows are things to do; at most one
/// text button. If title, count and button do not fit one line, the count goes under the title.
struct SectionHeader: View {
    private let title: String
    private let count: Int?
    private let titleColor: Color
    private let actionTitle: String?
    private let spaced: Bool
    private let actionID: String?
    private let action: (() -> Void)?

    /// - Parameters:
    ///   - titleColor: `Tone.red` for "Overdue", the only coloured header; the count stays grey.
    ///   - spaced: 32 pt above and 8 pt below. Pass false in a system `List`, which spaces its own headers.
    ///   - actionID: the accessibility identifier of the text button.
    init(_ title: String, count: Int? = nil, titleColor: Color = .primary, actionTitle: String? = nil,
         spaced: Bool = true, actionID: String? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.count = count
        self.titleColor = titleColor
        self.actionTitle = actionTitle
        self.spaced = spaced
        self.actionID = actionID
        self.action = action
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(stacked: false)
            line(stacked: true)
        }
        .textCase(nil)
        .padding(.horizontal, Space.l)
        .padding(.top, spaced ? Space.xxl : 0)
        .padding(.bottom, spaced ? Space.s : 0)
    }

    private func line(stacked: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Group {
                if stacked {
                    VStack(alignment: .leading, spacing: Space.hair) {
                        name.fixedSize(horizontal: false, vertical: true)
                        number
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        name
                        number
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.textLink).identifier(actionID)
            }
        }
    }

    private var name: some View {
        Text(verbatim: title)
            .font(.title2.weight(.semibold))
            .foregroundStyle(titleColor)
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder private var number: some View {
        if let count {
            Text(verbatim: "\(count)")
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Label row (inside a card)

/// A group's name inside a card: a day, an aisle, "Likes". 36 pt; 44 pt when it carries a button.
struct LabelRow: View {
    private let title: String
    private let detail: String?
    private let titleColor: Color
    private let actionTitle: String?
    private let action: (() -> Void)?

    /// - Parameters:
    ///   - detail: a quieter second part, 8 pt after the first ("Monday" + "Dec 28").
    ///   - titleColor: `Tone.red` for "Overdue", the only coloured label.
    ///   - actionTitle: a capsule button at the trailing edge ("Move All"); only "Overdue" has one.
    init(_ title: String, detail: String? = nil, titleColor: Color = .primary, actionTitle: String? = nil,
         action: (() -> Void)? = nil) {
        self.title = title
        self.detail = detail
        self.titleColor = titleColor
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.s) {
            FlowLayout(spacing: Space.s, lineSpacing: 0) {
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(titleColor)
                if let detail, !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.capsule)
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity, minHeight: action == nil ? Size.labelRow : Size.row, alignment: .leading)
        .cardRule(inset: Space.l, isLabel: true)
    }
}

// MARK: - Fold row

/// "Show All 22", "Show Earlier", "Show Less": opens more rows in place. The chevron sits in the lead
/// slot, the words on the text edge.
struct FoldRow: View {
    private let title: String
    private let isOpen: Bool
    private let inset: CGFloat
    private let id: String?
    private let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// - Parameter inset: from the container's edge to the lead slot: 16 in a card, as `BrainRow`.
    init(_ title: String, isOpen: Bool = false, inset: CGFloat = Space.l, id: String? = nil,
         action: @escaping () -> Void) {
        self.title = title
        self.isOpen = isOpen
        self.inset = inset
        self.id = id
        self.action = action
    }

    var body: some View {
        let slot = Size.scaled(Size.lead, by: scale)
        Button(action: action) {
            HStack(alignment: .center, spacing: Space.m) {
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .frame(width: slot)
                    .accessibilityHidden(true)
                Text(verbatim: title)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Tone.link)
            .padding(.leading, inset)
            .padding(.trailing, Space.l)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .identifier(id)
        .cardRule(inset: inset + slot + Space.m)
    }
}

// MARK: - Finished group

/// The last label row of a card: "Completed 2", "In Cart 3". The whole row opens and closes the group.
/// Rows inside it lead with a filled ring and keep a primary, unstruck title.
struct FinishedGroupRow: View {
    private let title: String
    private let count: Int
    private let isOpen: Bool
    private let id: String?
    private let action: () -> Void

    init(_ title: String, count: Int, isOpen: Bool, id: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.count = count
        self.isOpen = isOpen
        self.id = id
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Text(verbatim: "\(count)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Spacer(minLength: Space.s)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(title), \(count)"))
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
        .accessibilityAddTraits(.isHeader)
        .identifier(id)
        .cardRule(inset: Space.l, isLabel: true)
    }
}
