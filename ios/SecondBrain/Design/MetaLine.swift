import SwiftUI

/// One part of the line under a row's title: a few words, with an optional small glyph in front and an
/// optional person (photo, then name) behind.
struct MetaPart: Hashable {
    enum Ink: Hashable {
        case plain
        /// "Overdue".
        case red
        /// "You promised".
        case teal
    }

    /// What a to-do is besides late.
    enum Standing: Hashable {
        case none
        case promise
        case waiting
    }

    var words: String
    var ink: Ink
    var symbol: String?
    var person: String?
    var photo: String?
    /// The accent sparkle in front of the words: "✦ Added Do our taxes" in a person's History.
    var sparkle: Bool

    init(_ words: String, ink: Ink = .plain, symbol: String? = nil, person: String? = nil, photo: String? = nil,
         sparkle: Bool = false) {
        self.words = words
        self.ink = ink
        self.symbol = symbol
        self.person = person
        self.photo = photo
        self.sparkle = sparkle
    }

    static let overdue = MetaPart("Overdue", ink: .red)
    static let promised = MetaPart("You promised", ink: .teal)

    /// "Waiting on (S) Sarah", or "Waiting" where the person is already known (their own page).
    static func waiting(on name: String? = nil, photo: String? = nil) -> MetaPart {
        guard let name, !name.isEmpty else { return MetaPart("Waiting") }
        return MetaPart("Waiting on", person: name, photo: photo)
    }

    /// The person, always the last part: a 20 pt photo, then the name.
    static func who(_ name: String, photo: String? = nil) -> MetaPart {
        MetaPart("", person: name, photo: photo)
    }

    /// A sender who is not one of your people: `envelope` or `message`, then "Mail".
    static func sender(_ label: String, symbol: String) -> MetaPart {
        MetaPart(label, symbol: symbol)
    }

    /// The parts of a to-do's line in the one order: status · when · list · who.
    /// Late: `Overdue · Thursday · You promised · Household · (S) Sarah`. Otherwise the standing leads:
    /// `You promised · Today · Household · (S) Sarah`, `Waiting on (S) Sarah · Monday`.
    /// Leave out what the page already says (pass nil): the date under a day label, the list on its own
    /// page, "Overdue" under an Overdue label, and the person on their own page (`showWho: false`).
    static func parts(overdue: Bool = false, standing: Standing = .none, when: String? = nil, list: String? = nil,
                      who: String? = nil, photo: String? = nil, showWho: Bool = true) -> [MetaPart] {
        let name = showWho ? who.flatMap { $0.isEmpty ? nil : $0 } : nil
        var status: [MetaPart] = []
        switch standing {
        case .none: break
        case .promise: status = [.promised]
        case .waiting: status = [.waiting(on: name, photo: photo)]
        }
        var out: [MetaPart] = []
        if overdue { out.append(.overdue) } else { out += status }
        if let when, !when.isEmpty { out.append(MetaPart(when)) }
        if overdue { out += status }
        if let list, !list.isEmpty { out.append(MetaPart(list)) }
        if let name, standing != .waiting { out.append(.who(name, photo: photo)) }
        return out
    }

    /// For words the brain learned in lower case ("wife"): every part starts with a capital. Only an
    /// all-lower-case first word is changed, so "iPad case" stays as typed. Names of lists stay as typed.
    static func capitalised(_ words: String) -> String {
        guard let first = words.split(separator: " ").first, String(first) == first.lowercased(),
              let letter = words.first, letter.isLetter else { return words }
        return letter.uppercased() + String(words.dropFirst())
    }

    /// How VoiceOver reads the part.
    var spoken: String {
        [words, person ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// The line under a title: parts joined by " · ". It breaks only at a " · ", never drops a part and
/// never cuts a word; at most one part is coloured.
struct MetaLine: View {
    private let parts: [MetaPart]

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .subheadline) private var gap: CGFloat = 4

    init(_ parts: [MetaPart]) {
        var seenInk = false
        self.parts = parts.filter { !$0.spoken.isEmpty }.map { part in
            guard part.ink != .plain else { return part }
            var copy = part
            if seenInk { copy.ink = .plain }
            seenInk = true
            return copy
        }
    }

    /// How VoiceOver reads the whole line.
    static func spoken(_ parts: [MetaPart]) -> String {
        parts.map(\.spoken).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        if !parts.isEmpty {
            let ladder = Self.breakings(parts.count)
            Group {
                if ladder.count == 1 {
                    stack(ladder[0], wraps: true)
                } else {
                    ViewThatFits(in: .horizontal) {
                        ForEach(Array(ladder.dropLast().enumerated()), id: \.offset) { _, lines in
                            stack(lines, wraps: false)
                        }
                        stack(ladder[ladder.count - 1], wraps: true)
                    }
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.spoken(parts))
        }
    }

    /// Every way to break `count` parts into lines, fewest lines first, fuller upper lines first.
    /// Each entry lists how many parts sit on each line.
    static func breakings(_ count: Int) -> [[Int]] {
        guard count > 1 else { return [[max(count, 0)]] }
        guard count <= 5 else { return [[count], Array(repeating: 1, count: count)] }
        var out: [[Int]] = []
        for mask in 0..<(1 << (count - 1)) {
            var lines: [Int] = []
            var run = 1
            for gapIndex in 0..<(count - 1) {
                if mask & (1 << gapIndex) != 0 {
                    lines.append(run)
                    run = 1
                } else {
                    run += 1
                }
            }
            lines.append(run)
            out.append(lines)
        }
        return out.sorted { a, b in
            if a.count != b.count { return a.count < b.count }
            return a.lexicographicallyPrecedes(b, by: >)
        }
    }

    private func rows(_ lines: [Int]) -> [[MetaPart]] {
        var out: [[MetaPart]] = []
        var start = 0
        for length in lines {
            let end = min(start + length, parts.count)
            if start < end { out.append(Array(parts[start..<end])) }
            start = end
        }
        return out
    }

    private func stack(_ lines: [Int], wraps: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows(lines).enumerated()), id: \.offset) { _, row in
                HStack(alignment: .center, spacing: gap) {
                    ForEach(Array(row.enumerated()), id: \.offset) { index, part in
                        if index > 0 { Text(verbatim: "·").fixedSize() }
                        piece(part, wraps: wraps)
                    }
                }
            }
        }
        .fixedSize(horizontal: !wraps, vertical: true)
    }

    /// On a line chosen because it fits, every word keeps its full width: a rounding of half a point must
    /// not break a name in two.
    private func piece(_ part: MetaPart, wraps: Bool) -> some View {
        HStack(alignment: .center, spacing: Space.xs) {
            if let symbol = part.symbol {
                Image(systemName: symbol).font(.footnote)
            }
            if part.sparkle {
                Image(systemName: "sparkle")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.accentColor)
            }
            if !part.words.isEmpty {
                Text(verbatim: part.words)
                    .foregroundStyle(color(part.ink))
                    .fixedSize(horizontal: !wraps, vertical: true)
            }
            if let name = part.person, !name.isEmpty {
                AvatarView(name: name, photo: part.photo, size: Size.scaled(Size.avatarS, by: scale))
                Text(verbatim: name).fixedSize(horizontal: !wraps, vertical: true)
            }
        }
    }

    private func color(_ ink: MetaPart.Ink) -> Color {
        switch ink {
        case .plain: return .secondary
        case .red: return Tone.red
        case .teal: return Tone.teal
        }
    }
}
