import SwiftUI

/// Empty, nothing found, cannot load: a glyph, one short title, and a button only when there is
/// something to do. Never a second sentence, never a raw system error. Centred in the space it is given.
struct StateBlock: View {
    private let symbol: String?
    private let title: String
    private let actions: [CapsuleAction]

    @ScaledMetric(relativeTo: .title3) private var glyph: CGFloat = Size.stateGlyph

    /// - Parameter actions: usually none or one; search's "nothing found" lists one per shopping list.
    init(symbol: String?, title: String, actions: [CapsuleAction] = []) {
        self.symbol = symbol
        self.title = title
        self.actions = actions
    }

    /// The brain cannot be reached and nothing is saved on the phone. The same words on every tab.
    static func unreachable(retry: @escaping () -> Void) -> StateBlock {
        StateBlock(symbol: "wifi.exclamationmark", title: "Can’t Reach Your Brain",
                   actions: [CapsuleAction("Try Again", prominent: true, id: "state-retry", run: retry)])
    }

    var body: some View {
        VStack(spacing: Space.m) {
            VStack(spacing: Space.s) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: glyph))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                Text(verbatim: title)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(actions) { item in
                Button(item.title, action: item.run)
                    .buttonStyle(CapsuleButtonStyle(prominent: item.prominent, height: .tall, busy: item.busy))
                    .disabled(item.busy)
                    .identifier(item.id)
            }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The quiet variant of a state, for inside a running layout: "The rest of today is yours".
/// Set it on the text edge of the rows around it.
struct QuietLine: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(verbatim: text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The first row of the scroll content while the phone shows its saved copy: `Offline · 2:41 PM`, or
/// `Offline · 2 changes waiting` when something is queued. It scrolls away with the page.
struct OfflineRow: View {
    private let since: Date?
    private let waiting: Int
    private let retry: () -> Void

    /// - Parameters:
    ///   - since: when the copy on screen was saved.
    ///   - waiting: changes made offline and not yet sent.
    init(since: Date?, waiting: Int = 0, retry: @escaping () -> Void) {
        self.since = since
        self.waiting = waiting
        self.retry = retry
    }

    /// The words of the row, for whoever else needs them (the sidebar, a widget).
    static func text(since: Date?, waiting: Int = 0) -> String {
        if waiting > 0 { return "Offline · \(waiting) \(waiting == 1 ? "change" : "changes") waiting" }
        guard let since else { return "Offline" }
        return "Offline · \(since.formatted(date: .omitted, time: .shortened))"
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                Image(systemName: "wifi.slash").accessibilityHidden(true)
                Text(verbatim: Self.text(since: since, waiting: waiting))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            Spacer(minLength: Space.s)
            Button("Retry", action: retry)
                .buttonStyle(TextLinkButtonStyle(font: .footnote.weight(.medium)))
                .accessibilityIdentifier("offline-retry")
        }
        .frame(maxWidth: .infinity, minHeight: Size.row, alignment: .leading)
    }
}
