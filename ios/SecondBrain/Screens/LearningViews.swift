import SecondBrainKit
import SwiftUI

// What Second Brain learns at night: lessons from your corrections, and a profile per person.

// MARK: - "About" on a person's page

/// Relationship, other names, gift taste and facts — written at night from your messages and edits.
/// Anything you change here is kept as you wrote it.
struct AboutSection: View {
    let key: String
    let label: String
    let profile: PersonProfile?
    @State private var editing = false

    var body: some View {
        Section {
            if let p = profile, !p.isEmpty {
                if let r = p.relationship?.nonEmpty { LabeledContent("Relationship", value: r) }
                if !p.alsoCalled.isEmpty { LabeledContent("Also called", value: p.alsoCalled.joined(separator: ", ")) }
                if !p.giftLikes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Gift ideas they'd like").font(.subheadline).foregroundStyle(.secondary)
                        Text(p.giftLikes.joined(separator: " · "))
                    }
                }
                ForEach(p.facts, id: \.self) { f in Label(f, systemImage: "info.circle").labelStyle(.titleAndIcon) }
                if let s = p.summary?.nonEmpty { Text(s).font(.subheadline).foregroundStyle(.secondary) }
            } else {
                Text("Nothing learned yet. Each night Second Brain adds what it picks up from your messages — who \(label) is, other names they go by, what they like.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Button(profile?.isEmpty == false ? "Edit" : "Add Details") { editing = true }
                .accessibilityIdentifier("about-edit")
        } header: {
            HeaderRow("About")
        } footer: {
            if let at = profile?.updatedAt { Text("Learned from your messages and edits · updated \(BrainDate.ago(at))") }
        }
        .headerProminence(.increased)
        .sheet(isPresented: $editing) { AboutEditSheet(key: key, label: label, profile: profile) }
    }
}

private struct AboutEditSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let key: String
    let label: String
    let profile: PersonProfile?

    @State private var relationship = ""
    @State private var alsoCalled = ""
    @State private var giftLikes = ""
    @State private var facts = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. Brother-in-law", text: $relationship)
                } header: { Text("Relationship") }
                Section {
                    TextField("e.g. Alex's brother, my brother", text: $alsoCalled, axis: .vertical)
                } header: { Text("Also called") } footer: {
                    Text("Separate with commas. Messages that say these are tied to \(label).")
                }
                Section {
                    TextField("e.g. Water bottles, pottery", text: $giftLikes, axis: .vertical)
                } header: { Text("Gift ideas they'd like") } footer: { Text("Separate with commas.") }
                Section {
                    TextField("One per line: ring size 6, allergic to cashews", text: $facts, axis: .vertical)
                        .lineLimit(3...8)
                } header: { Text("Things to remember") }
            }
            .navigationTitle("About \(label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.bold().disabled(busy)
                }
            }
        }
        .onAppear {
            relationship = profile?.relationship ?? ""
            alsoCalled = (profile?.alsoCalled ?? []).joined(separator: ", ")
            giftLikes = (profile?.giftLikes ?? []).joined(separator: ", ")
            facts = (profile?.facts ?? []).joined(separator: "\n")
        }
    }

    private func save() async {
        func list(_ s: String, _ sep: Character) -> JSONValue {
            .array(s.split(separator: sep).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map(JSONValue.string))
        }
        var fields: [String: JSONValue] = [:]
        let rel = relationship.trimmingCharacters(in: .whitespaces)
        if rel != (profile?.relationship ?? "") { fields["relationship"] = rel.isEmpty ? .null : .string(rel) }
        if alsoCalled != (profile?.alsoCalled ?? []).joined(separator: ", ") { fields["also_called"] = list(alsoCalled, ",") }
        if giftLikes != (profile?.giftLikes ?? []).joined(separator: ", ") { fields["gift_likes"] = list(giftLikes, ",") }
        if facts != (profile?.facts ?? []).joined(separator: "\n") { fields["facts"] = list(facts, "\n") }
        guard !fields.isEmpty else { dismiss(); return }
        busy = true
        let ok = await app.run("Saved") { _ = try await $0.setProfile(key, fields) }
        busy = false
        if ok { dismiss() }
    }
}

// MARK: - Learned things on Today: a card, then a deck you keep or ignore one at a time

struct LearnedCard: View {
    @Environment(AppModel.self) private var app
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "brain.head.profile").font(.title3).foregroundStyle(.tint).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(count) learned thing\(count == 1 ? "" : "s") to look at").font(.subheadline.weight(.semibold))
                Text("Keep or ignore each one · nothing is used until you keep it").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button { withAnimation { app.dismissLearned() } } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    .frame(width: 28, height: 28).background(Color(.tertiarySystemFill), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide for now")
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
        .contentShape(.rect)
        .onTapGesture { app.openLearned() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("learned-card")
    }
}

/// iPhone: the deck as a sheet.
struct LearnedSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LearnedDeck()
                .navigationTitle("What I Learned")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { app.changed(); dismiss() }.bold()
                    }
                }
        }
    }
}

/// iPad: the deck in the panel beside Today.
struct LearnedInspector: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("What I Learned").font(.headline)
                Spacer()
                Button { withAnimation(.snappy) { app.learnedInline = false; app.changed() } } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 18).padding(.top, 16)
            LearnedDeck()
        }
        .background(Color(.systemGroupedBackground))
    }
}

/// One learned thing at a time. Swipe right (or → / Keep) to keep it, left (← / Ignore) to ignore it.
/// Everything stays here until you decide — nights pile up rather than expire.
struct LearnedDeck: View {
    @Environment(AppModel.self) private var app
    @State private var pending: [LearnedProposal]?
    @State private var error: String?
    @State private var offset: CGSize = .zero
    @State private var busy = false
    @State private var handled = 0
    @FocusState private var focused: Bool

    private static let threshold: CGFloat = 110

    var body: some View {
        Group {
            if let pending {
                if pending.isEmpty {
                    ContentUnavailableView {
                        Label("All caught up", systemImage: "checkmark.circle")
                    } description: {
                        Text("New things from tonight will wait here for you.")
                    }
                } else {
                    deck(pending)
                }
            } else if let error {
                ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await load() }
    }

    private func deck(_ ps: [LearnedProposal]) -> some View {
        VStack(spacing: 14) {
            HStack {
                Text("Swipe right to keep, left to ignore.")
                Spacer()
                Text("\(handled + 1) of \(handled + ps.count)").monospacedDigit()
            }
            .font(.footnote).foregroundStyle(.secondary)
            .padding(.horizontal, 20).padding(.top, 10)

            ZStack {
                ForEach(Array(ps.prefix(3).enumerated()).reversed(), id: \.element.id) { i, p in
                    ProposalCard(p: p, lean: i == 0 ? offset.width : 0)
                        .scaleEffect(1 - CGFloat(i) * 0.04)
                        .offset(y: CGFloat(i) * 10)
                        .opacity(i == 0 ? 1 : 0.85 - Double(i) * 0.25)
                        .offset(i == 0 ? offset : .zero)
                        .rotationEffect(.degrees(i == 0 ? Double(offset.width / 22) : 0))
                        .gesture(swipe, isEnabled: i == 0 && !busy)
                        .accessibilityAction(named: "Keep") { decide(ps[0], keep: true) }
                        .accessibilityAction(named: "Ignore") { decide(ps[0], keep: false) }
                }
            }
            .frame(height: 290)
            .padding(.horizontal, 16)

            HStack(spacing: 12) {
                Button { decide(ps[0], keep: false) } label: {
                    Label("Ignore", systemImage: "xmark").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).tint(.red)
                .accessibilityIdentifier("learned-ignore")
                Button { decide(ps[0], keep: true) } label: {
                    Label("Keep", systemImage: "checkmark").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(.green)
                .accessibilityIdentifier("learned-keep")
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .disabled(busy)
            .padding(.horizontal, 20)

            if ps.count > 1 {
                List {
                    Section {
                        ForEach(ps.dropFirst().prefix(20)) { p in
                            HStack(spacing: 10) {
                                ProposalIcon(p: p, size: 26)
                                Text(p.text).font(.subheadline).lineLimit(2)
                                Spacer(minLength: 4)
                                Text(ProposalCard.night(p.at)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if ps.count > 21 {
                            Text("+ \(ps.count - 21) more — they wait here until you decide")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("Coming up")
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
        .onKeyPress(.rightArrow) { decide(ps[0], keep: true); return .handled }
        .onKeyPress(.leftArrow) { decide(ps[0], keep: false); return .handled }
        .onAppear { focused = true }
        .sensoryFeedback(.success, trigger: handled)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in offset = CGSize(width: v.translation.width, height: v.translation.height * 0.25) }
            .onEnded { v in
                guard let top = pending?.first else { return }
                if v.translation.width > Self.threshold || v.predictedEndTranslation.width > Self.threshold * 2 {
                    decide(top, keep: true)
                } else if v.translation.width < -Self.threshold || v.predictedEndTranslation.width < -Self.threshold * 2 {
                    decide(top, keep: false)
                } else {
                    withAnimation(.spring(duration: 0.3)) { offset = .zero }
                }
            }
    }

    private func decide(_ p: LearnedProposal, keep: Bool) {
        guard !busy, let api = app.api else { return }
        busy = true
        withAnimation(.easeIn(duration: 0.22)) { offset = CGSize(width: keep ? 700 : -700, height: 40) }
        Task {
            do {
                let l = try await api.learned(p.id, keep: keep)
                try? await Task.sleep(for: .milliseconds(180))
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) {
                    pending = l.pending
                    offset = .zero
                }
                handled += 1
                await app.refreshInfo()
            } catch {
                withAnimation(.spring(duration: 0.3)) { offset = .zero }
                app.show(error.localizedDescription, error: true)
                await load()   // someone else may have handled it
            }
            busy = false
        }
    }

    private func load() async {
        guard let api = app.api else { return }
        do { pending = try await api.learning().pending; error = nil } catch { self.error = error.localizedDescription }
    }
}

/// The card: what kind of thing, who it's about, the night it came from, the headline and why.
private struct ProposalCard: View {
    let p: LearnedProposal
    var lean: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ProposalIcon(p: p, size: 32)
                Text(ProposalCard.kindLabel(p)).font(.subheadline.weight(.semibold)).foregroundStyle(ProposalCard.color(p))
                Spacer()
                Text(ProposalCard.night(p.at)).font(.footnote).foregroundStyle(.secondary)
            }
            Text(p.text).font(.title2.bold()).fixedSize(horizontal: false, vertical: true).lineLimit(5)
            if let d = p.detail, !d.isEmpty {
                Text(d).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
            }
            Spacer(minLength: 0)
            Label("Learned overnight by your own model", systemImage: "brain.head.profile")
                .font(.caption.weight(.semibold)).foregroundStyle(.teal)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
        .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
        .overlay(alignment: .topTrailing) { stamp("KEEP", .green, show: lean > 30, opacity: (lean - 30) / 80) }
        .overlay(alignment: .topLeading) { stamp("IGNORE", .red, show: lean < -30, opacity: (-lean - 30) / 80) }
    }

    @ViewBuilder
    private func stamp(_ text: String, _ color: Color, show: Bool, opacity: CGFloat) -> some View {
        if show {
            Text(text).font(.title3.weight(.heavy)).foregroundStyle(color)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(color, lineWidth: 3))
                .rotationEffect(.degrees(text == "KEEP" ? 12 : -12))
                .padding(22)
                .opacity(min(1, max(0, Double(opacity))))
        }
    }

    static func kindLabel(_ p: LearnedProposal) -> String {
        switch p.kind {
        case "lesson": return "New house rule"
        case "lesson_change": return "Change a rule"
        case "lesson_drop": return "Stop using a rule"
        default:
            let who = p.person?.label ?? "Someone"
            switch p.field {
            case "gift_likes": return "Gift idea · \(who)"
            case "also_called": return "Also called · \(who)"
            case "relationship": return "Who \(who) is"
            default: return "About \(who)"
            }
        }
    }

    static func color(_ p: LearnedProposal) -> Color {
        switch (p.kind, p.field) {
        case ("person", "gift_likes"): return .orange
        case ("person", _): return .teal
        case ("lesson_drop", _): return .secondary
        default: return .blue
        }
    }

    /// "Tue night" / "Last night".
    static func night(_ at: String?) -> String {
        guard let d = BrainDate.parse(at) else { return "" }
        let cal = Calendar.current
        let ran = cal.date(byAdding: .hour, value: -6, to: d) ?? d   // a 3 AM run belongs to the evening before
        if cal.isDateInYesterday(ran) || cal.isDateInToday(ran) { return "Last night" }
        return ran.formatted(.dateTime.weekday(.abbreviated)) + " night"
    }
}

private struct ProposalIcon: View {
    let p: LearnedProposal
    var size: CGFloat = 30

    var body: some View {
        if let who = p.person {
            AvatarView(name: who.label, photo: who.photo, size: size)
        } else {
            Image(systemName: p.kind == "lesson_drop" ? "xmark.circle" : p.kind == "lesson_change" ? "pencil" : "sparkles")
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(ProposalCard.color(p))
                .frame(width: size, height: size)
                .background(ProposalCard.color(p).opacity(0.14), in: .rect(cornerRadius: size * 0.3))
        }
    }
}

private struct LessonRow: View {
    let lesson: Lesson
    var remove: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(lesson.text)
            Text(lesson.source == "you" ? "Added by you" : "Seen \(lesson.seen) time\(lesson.seen == 1 ? "" : "s")")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .swipeActions {
            Button("Forget", role: .destructive) { Task { await remove() } }
        }
    }
}

// MARK: - Settings → Routines → Nightly Learning

struct NightlyLearningPage: View {
    @Environment(AppModel.self) private var app
    let store: SettingsStore
    @State private var learning: Learning?
    @State private var newLesson = ""
    @State private var running = false

    var body: some View {
        Form {
            Section {
                ToggleField(store: store, path: "learning.enabled", label: "Learn at night")
                TimeField(store: store, path: "learning.time", label: "At")
            } footer: {
                Text("Each night your model looks at what you edited, moved or deleted, and what people texted about, then suggests new lessons and facts about people for you to keep or ignore. Nothing leaves your network.")
            }
            if let n = learning?.pending.count, n > 0 {
                Section {
                    Button { app.openLearned() } label: {
                        Label("Review \(n) learned thing\(n == 1 ? "" : "s")", systemImage: "rectangle.stack")
                    }
                    .accessibilityIdentifier("review-learned")
                } footer: {
                    Text("Nothing it learns is used until you keep it. They wait here until you decide.")
                }
            }
            Section {
                Button {
                    Task {
                        running = true
                        if let api = app.api {
                            do {
                                learning = try await api.runLearning()
                                if let e = learning?.error { app.show(e, error: true) }
                                else { app.show("Done — \(learning?.pending.count ?? 0) waiting for you"); app.changed() }
                            }
                            catch { app.show(error.localizedDescription, error: true) }
                        }
                        running = false
                    }
                } label: { Label(running ? "Learning…" : "Learn Now", systemImage: "brain.head.profile") }
                .disabled(running)
            }
            Section {
                ForEach(learning?.lessons ?? []) { lesson in
                    LessonRow(lesson: lesson) {
                        guard let api = app.api else { return }
                        learning = try? await api.deleteLesson(lesson.id)
                    }
                }
                HStack {
                    TextField("Teach it something", text: $newLesson, axis: .vertical)
                    Button("Add") {
                        let t = newLesson.trimmingCharacters(in: .whitespacesAndNewlines)
                        newLesson = ""
                        Task { if let api = app.api { learning = try? await api.addLesson(t) } }
                    }
                    .disabled(newLesson.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Lessons")
            } footer: {
                Text("Plain rules it follows when reading your messages, like “Untimed chores from Sarah are for the evening.” Swipe to forget one.")
            }
        }
        .task { learning = try? await app.api?.learning() }
    }
}
