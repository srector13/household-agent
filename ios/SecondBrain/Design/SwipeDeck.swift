import SwiftUI

/// The one card system for anything you decide on: learned things, approvals, and (later) planning the day.
/// The top card follows your finger; past the threshold it flies off and `decide` runs (right = yes, left = no).
/// Buttons and ← / → keys do the same. The parent owns the list and removes an item when `decide` succeeds.
struct SwipeDeck<Item: Identifiable, Card: View, Row: View>: View {
    let items: [Item]
    /// How many were handled already this session (for "3 of 12").
    var handled: Int = 0
    var hint = "Swipe right to keep, left to ignore."
    var yesLabel = "Keep"
    var yesSymbol = "checkmark"
    var noLabel = "Ignore"
    var noSymbol = "xmark"
    var yesStamp = "KEEP"
    var noStamp = "IGNORE"
    var yesTint: Color = .green
    var noTint: Color = .red
    var cardHeight: CGFloat = 290
    var upNextTitle = "Coming up"
    /// The card in front is being edited: it stays put (no swipe, no arrow keys) and its own buttons take
    /// the place of the pair under it.
    var locked = false
    @ViewBuilder var card: (Item) -> Card
    @ViewBuilder var row: (Item) -> Row
    /// Returns true when it worked (the parent drops the item); false puts the card back.
    var decide: (Item, Bool) async -> Bool

    @State private var offset: CGSize = .zero
    @State private var busy = false
    @FocusState private var focused: Bool

    private static var threshold: CGFloat { 110 }

    var body: some View {
        VStack(spacing: Space.m) {
            HStack {
                Text(hint)
                Spacer()
                Text("\(handled + 1) of \(handled + items.count)").monospacedDigit()
            }
            .font(.footnote).foregroundStyle(.secondary)
            .padding(.horizontal, 20).padding(.top, 10)
            .fixedSize(horizontal: false, vertical: true)

            ZStack {
                ForEach(Array(items.prefix(3).enumerated()).reversed(), id: \.element.id) { i, item in
                    card(item)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        // Solid, not glass: the cards lie on top of each other, and the next one's words
                        // must not show through the one in front.
                        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Tone.edge, lineWidth: 1)
                        }
                        .shadow(color: .black.opacity(i == 0 ? 0.10 : 0.04), radius: 20, y: 8)
                        .overlay(alignment: .topTrailing) {
                            if i == 0 { DeckStamp(text: yesStamp, color: yesTint, amount: (offset.width - 30) / 80, tilt: 12) }
                        }
                        .overlay(alignment: .topLeading) {
                            if i == 0 { DeckStamp(text: noStamp, color: noTint, amount: (-offset.width - 30) / 80, tilt: -12) }
                        }
                        .scaleEffect(1 - CGFloat(i) * 0.04)
                        .offset(y: CGFloat(i) * 10)
                        .opacity(i == 0 ? 1 : 0.85 - Double(i) * 0.25)
                        .offset(i == 0 ? offset : .zero)
                        .rotationEffect(.degrees(i == 0 ? Double(offset.width / 22) : 0))
                        .allowsHitTesting(i == 0)
                        .gesture(swipe(item), isEnabled: i == 0 && !busy && !locked)
                        .accessibilityAction(named: yesLabel) { go(item, true) }
                        .accessibilityAction(named: noLabel) { go(item, false) }
                }
            }
            // Shrinks (down to 180) rather than overflowing when the space is short, so the hint
            // never slides under the title and the buttons never fall off the bottom.
            .frame(minHeight: 180, idealHeight: cardHeight, maxHeight: cardHeight)
            .padding(.horizontal, Space.l)
            .layoutPriority(1) // full height first; the "Coming up" list gets what's left

            if let top = items.first, !locked {
                // One filled button on the sheet, the accent; the other is neutral. The stamps on a
                // dragged card keep their green and red.
                HStack(spacing: Space.s) {
                    Button { go(top, false) } label: {
                        Label(noLabel, systemImage: noSymbol).font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered).tint(.primary)
                    .accessibilityIdentifier("deck-no")
                    Button { go(top, true) } label: {
                        Label(yesLabel, systemImage: yesSymbol).font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("deck-yes")
                }
                .controlSize(.large)
                .buttonBorderShape(.capsule)
                .disabled(busy)
                .padding(.horizontal, Space.l)
            }

            if items.count > 1 {
                List {
                    Section {
                        ForEach(items.dropFirst().prefix(20)) { item in row(item) }
                        if items.count > 21 {
                            Text("+ \(items.count - 21) more")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } header: {
                        Text(upNextTitle)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            } else {
                Spacer(minLength: 0)
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.rightArrow) {
            guard !locked else { return .ignored }   // the arrows move the cursor in the card's field
            if let t = items.first { go(t, true) }
            return .handled
        }
        .onKeyPress(.leftArrow) {
            guard !locked else { return .ignored }
            if let t = items.first { go(t, false) }
            return .handled
        }
        .onAppear { focused = true }
        .sensoryFeedback(.success, trigger: handled)
        .onChange(of: items.first?.id) { _, _ in offset = .zero }
    }

    private func swipe(_ item: Item) -> some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { v in
                // mostly sideways: vertical drags stay with the sheet / scroll view
                guard abs(v.translation.width) > abs(v.translation.height) * 0.6 || offset != .zero else { return }
                offset = CGSize(width: v.translation.width, height: v.translation.height * 0.2)
            }
            .onEnded { v in
                let w = v.translation.width, p = v.predictedEndTranslation.width
                if w > Self.threshold || (offset != .zero && p > Self.threshold * 2) {
                    go(item, true)
                } else if w < -Self.threshold || (offset != .zero && p < -Self.threshold * 2) {
                    go(item, false)
                } else {
                    withAnimation(.spring(duration: 0.3)) { offset = .zero }
                }
            }
    }

    private func go(_ item: Item, _ yes: Bool) {
        guard !busy else { return }
        busy = true
        withAnimation(.easeIn(duration: 0.22)) { offset = CGSize(width: yes ? 700 : -700, height: 40) }
        Task {
            let ok = await decide(item, yes)
            if ok {
                try? await Task.sleep(for: .milliseconds(120))
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { offset = .zero }
            } else {
                withAnimation(.spring(duration: 0.3)) { offset = .zero }
            }
            busy = false
        }
    }
}

/// "KEEP" / "IGNORE" stamped on the card as you drag it.
private struct DeckStamp: View {
    let text: String
    let color: Color
    let amount: CGFloat
    let tilt: Double

    var body: some View {
        if amount > 0 {
            Text(text).font(.title2.weight(.heavy)).foregroundStyle(color)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).stroke(color, lineWidth: 3))
                .rotationEffect(.degrees(tilt))
                .padding(22)
                .opacity(min(1, Double(amount)))
        }
    }
}
