import SecondBrainKit
import SwiftUI

// The cards above Today's rail: review, weather, plan or wrap up, learned. One per kind, three at most.

// MARK: - The queue

/// One card above the rail.
enum TodayCard: Identifiable, Hashable {
    case review(ReviewBanner)
    /// The first weather suggestion; the others wait behind it (`index` of `total`).
    case weather(WeatherSuggestion, index: Int, total: Int)
    /// Plan Today in the morning, Wrap Up Today in the evening (with how many things are left).
    case plan(PlanKind, left: Int)
    case learned(Int)

    var id: String {
        switch self {
        case .review: return "review"
        case .weather: return "weather"
        case .plan: return "plan"
        case .learned: return "learned"
        }
    }
}

/// The cards for the day shown, in their one order. A second weather suggestion waits behind the
/// first; a fourth kind waits until one above it is answered.
struct TodayCardStack: View {
    @Environment(AppModel.self) private var app
    let t: Timeline
    let now: Date
    /// Room above the first card and at the sides, only taken when there is a card.
    var top: CGFloat = 0
    var side: CGFloat = 0
    /// iPhone: the first card whole, the others waiting behind it until a tap fans them out.
    var stacks = false
    @State private var fanned = false

    private var isToday: Bool { t.date == t.today }

    private var cards: [TodayCard] {
        var out: [TodayCard] = []
        if isToday, let banner = t.banner { out.append(.review(banner)) }
        // A weather card also shows on another day, for a to-do on that day.
        if let first = t.weatherSuggestions.first {
            out.append(.weather(first, index: 1, total: t.weatherSuggestions.count))
        }
        if isToday, let plan = planCard { out.append(.plan(plan.0, left: plan.1)) }
        if isToday, let learned = app.learnedToShow { out.append(.learned(learned)) }
        return Array(out.prefix(3))
    }

    /// Morning (5 AM to 2 PM): Plan Today. Evening (from 5 PM) when something is left: Wrap Up Today.
    private var planCard: (PlanKind, Int)? {
        let hour = Calendar.current.component(.hour, from: now)
        if (5..<14).contains(hour), !app.planned(.plan) { return (.plan, 0) }
        if hour >= 17, !app.planned(.wrapup) {
            let left = t.entries.filter { entry in
                !entry.isEvent && !entry.done && (entry.carried || entry.late || entry.due == t.today)
            }.count
            if left > 0 { return (.wrapup, left) }
        }
        return nil
    }

    var body: some View {
        let cards = self.cards
        if !cards.isEmpty {
            let stacked = stacks && cards.count > 1 && !fanned
            VStack(alignment: .leading, spacing: Space.s) {
                if stacked, let first = cards.first {
                    view(first, focus: true)
                        .padding(.bottom, CGFloat(cards.count - 1) * Space.s)
                        .background(alignment: .bottom) { edges(cards.count - 1) }
                } else {
                    VStack(alignment: .leading, spacing: Space.m) {
                        ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                            view(card, focus: stacks && index == 0)
                        }
                    }
                }
                if stacks && cards.count > 1 {
                    Button(stacked ? Self.more(Array(cards.dropFirst())) : "Show Less") {
                        withAnimation(.snappy) { fanned.toggle() }
                    }
                    .buttonStyle(.plain)
                    .font(Typo.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: Size.button)
                    .contentShape(.rect)
                    .accessibilityIdentifier("cards-more")
                }
            }
            .padding(.horizontal, side)
            .padding(.top, top)
        }
    }

    /// The cards behind the first, as edges: each a little narrower and 8 pt lower than the one in front.
    private func edges(_ count: Int) -> some View {
        ZStack(alignment: .bottom) {
            ForEach((1...max(count, 1)).reversed(), id: \.self) { depth in
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(Tone.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Tone.edge, lineWidth: 1)
                    }
                    .frame(height: 40)
                    .padding(.horizontal, CGFloat(depth) * Space.m)
                    .padding(.bottom, CGFloat(count - depth) * Space.s)
                    .opacity(1 - 0.25 * Double(depth))
            }
        }
        // Only what sticks out under the first card: the card is glass, and an edge behind it would show
        // through.
        .mask(alignment: .bottom) { Rectangle().frame(height: CGFloat(count) * Space.s) }
        .accessibilityHidden(true)
    }

    /// "2 more for you: the weather, Wrap Up Today".
    static func more(_ cards: [TodayCard]) -> String {
        let names: [String] = cards.map { card in
            switch card {
            case .review: return "to review"
            case .weather: return "the weather"
            case .plan(let kind, _): return kind == .plan ? "Plan Today" : "Wrap Up Today"
            case .learned: return "what it learned"
            }
        }
        return "\(cards.count) more for you: " + names.joined(separator: ", ")
    }

    @ViewBuilder
    private func view(_ card: TodayCard, focus: Bool) -> some View {
        switch card {
        case .review(let banner):
            ReviewBannerCard(banner: banner, focus: focus) { app.openReview() }
        case .weather(let suggestion, let index, let total):
            WeatherSuggestionCard(s: suggestion, index: index, total: total, focus: focus)
        case .plan(let kind, let left):
            PlanCard(kind: kind, count: left, focus: focus)
                .transition(.opacity.combined(with: .move(edge: .top)))
        case .learned(let count):
            TodayLearnedCard(count: count, focus: focus)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

// MARK: - Review

/// The message waiting for a yes or no: who sent it, what it would add, and their own words. The one
/// card with an outline. Nothing on it is ever cut: the title takes two lines before its short form,
/// and the quote gives way to "From Sarah" when it would need a third line.
///
/// ```
/// ╭──────────────────────────────────────────────────╮
/// │ (S)  Call the plumber about the sink     (2)  ›  │
/// │      Sarah: “maybe get the plumber to look       │
/// │      at the sink”                                │
/// ╰──────────────────────────────────────────────────╯
/// ```
struct ReviewBannerCard: View {
    let banner: ReviewBanner
    var focus = false
    var open: () -> Void

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let slot = Size.scaled(Size.lead, by: scale)
        Button(action: open) {
            HStack(alignment: .top, spacing: Space.m) {
                AvatarView(name: banner.entry.event.sender, photo: banner.entry.event.photo, size: slot)
                words
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, minHeight: slot + 2 * Space.l, alignment: .leading)
            .cardSurface(outline: Tone.orange, focus: focus)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier("review-banner")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            HStack(alignment: .center, spacing: Space.s) {
                Text(verbatim: "To review")
                    .microType()
                    .foregroundStyle(Tone.ink(Tone.orange))
                Spacer(minLength: Space.s)
                if banner.count > 1 { CountBadge(banner.count, kind: .orange) }
            }
            FitTitle(titleForms, lines: 2)
                .font(Typo.bodyStrong)
                .foregroundStyle(.primary)
            if !secondForms.isEmpty {
                FitTitle(secondForms, lines: 2)
                    .font(Typo.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sender: String? {
        guard let name = banner.entry.event.sender?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
        return name
    }

    private var quote: String? {
        let text = banner.entry.event.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// The proposal's title with nothing around it, then its short form.
    private var titleForms: [String] {
        guard let proposal = banner.entry.proposals.first else { return ["Check a message"] }
        if proposal.isGiftIdea {
            if let person = proposal.person, !person.isEmpty { return ["Gift idea for " + person] }
            return ["Gift idea"]
        }
        return proposal.titleForms
    }

    /// Their words, whole; behind them "From Sarah", for when the words would need a third line.
    private var secondForms: [String] {
        var forms: [String] = []
        if let quote {
            if let sender {
                forms.append(sender + ": “" + quote + "”")
            } else {
                forms.append("“" + quote + "”")
            }
        }
        if let sender { forms.append("From " + sender) }
        return forms
    }

    private var spoken: String {
        var parts: [String] = [banner.count > 1 ? "To review, \(banner.count)" : "To review"]
        parts.append(titleForms[0])
        if let quote {
            if let sender {
                parts.append(sender + ": " + quote)
            } else {
                parts.append(quote)
            }
        } else if let sender {
            parts.append("From " + sender)
        }
        return parts.joined(separator: ". ") + "."
    }
}

// MARK: - Learned

/// "3 learned things to review": opens the cards; the ✕ hides it until the next night's run.
struct TodayLearnedCard: View {
    @Environment(AppModel.self) private var app
    let count: Int
    var focus = false

    var body: some View {
        let title: String = "\(count) learned \(count == 1 ? "thing" : "things") to review"
        var card = BannerCard(lead: .glyph("brain.head.profile"),
                              title: title,
                              trailing: .close(label: "Hide for Now", action: { withAnimation { app.dismissLearned() } }),
                              id: "learned-card",
                              action: { app.openLearned() })
        card.focus = focus
        return card
    }
}

// MARK: - Pick a Date

/// The calendar button's "Pick a Date": a month to tap a day in. Tapping a day closes the sheet and
/// shows that day.
struct TodayDatePickSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let pick: (Date) -> Void
    @State private var date: Date

    /// - Parameter shown: the day Today is showing now.
    init(shown: Date, pick: @escaping (Date) -> Void) {
        self.pick = pick
        _date = State(initialValue: shown)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .center, spacing: Space.s) {
                Spacer(minLength: Space.s)
                GlassClose { dismiss() }
            }
            DatePicker("Pick a Date", selection: $date, displayedComponents: [.date])
                .datePickerStyle(.graphical)
                .labelsHidden()
                .accessibilityIdentifier("date-picker")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.l)
        .onChange(of: date) { _, picked in
            pick(picked)
            dismiss()
        }
        .presentationDetents([.medium, .large])
        .sheetGround()
    }
}
