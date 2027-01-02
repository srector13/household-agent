import SecondBrainKit
import SwiftUI

// What Second Brain learns at night: lessons from your corrections, and a profile per person.

// MARK: - Learned things: a deck you keep or ignore one at a time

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
    @State private var handled = 0
    /// The card being reworded, and the words so far.
    @State private var editing: String?
    @State private var draft = ""
    @State private var saving = false

    var body: some View {
        Group {
            if let pending {
                if pending.isEmpty {
                    ContentUnavailableView("All Caught Up", systemImage: "checkmark.circle")
                } else {
                    SwipeDeck(items: pending, handled: handled, locked: editing != nil && editing == pending.first?.id) { p in
                        ProposalCard(p: p, editing: editing == p.id, draft: $draft, saving: saving,
                                     edit: { draft = p.editable ?? ""; editing = p.id },
                                     cancel: { editing = nil },
                                     save: { Task { await save(p) } })
                    } row: { p in
                        HStack(spacing: 10) {
                            ProposalIcon(p: p, size: 26)
                            Text(p.text).font(.subheadline).lineLimit(2)
                            Spacer(minLength: 4)
                            Text(ProposalCard.night(p.at)).font(.footnote).foregroundStyle(.secondary)
                        }
                    } decide: { p, keep in
                        await decide(p, keep: keep)
                    }
                }
            } else if let error {
                ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await load() }
    }

    /// Save on a card being reworded: it is kept in your words.
    private func save(_ p: LearnedProposal) async {
        saving = true
        defer { saving = false }
        if await decide(p, keep: true, text: draft) {
            editing = nil
            app.show("Kept in your words")
        }
    }

    private func decide(_ p: LearnedProposal, keep: Bool, text: String? = nil) async -> Bool {
        guard let api = app.api else { return false }
        do {
            let l = try await api.learned(p.id, keep: keep, text: text)
            pending = l.pending
            handled += 1
            await app.refreshInfo()
            return true
        } catch {
            app.show(error.localizedDescription, error: true)
            await load()   // someone else may have handled it
            return false
        }
    }

    private func load() async {
        guard let api = app.api else { return }
        do { pending = try await api.learning().pending; error = nil } catch { self.error = error.localizedDescription }
    }
}

/// The card: what kind of thing, who it's about, the night it came from, the headline and why.
///
/// Edit puts the words themselves in a field (the fact, like or rule, without "About Sara:" around it);
/// Save keeps it as you wrote it.
private struct ProposalCard: View {
    let p: LearnedProposal
    var editing = false
    @Binding var draft: String
    var saving = false
    var edit: () -> Void = {}
    var cancel: () -> Void = {}
    var save: () -> Void = {}

    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .center, spacing: Space.s) {
                ProposalIcon(p: p, size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(ProposalCard.kindLabel(p)).font(.subheadline.weight(.semibold)).foregroundStyle(ProposalCard.color(p))
                    Text(ProposalCard.night(p.at)).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: Space.s)
                if p.editable != nil, !editing {
                    Button("Edit", systemImage: "pencil", action: edit)
                        .labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold))
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                        .accessibilityIdentifier("learned-edit")
                }
            }
            if editing {
                field
            } else {
                Text(p.text).font(.title2.bold()).fixedSize(horizontal: false, vertical: true).lineLimit(5)
                if let d = p.detail, !d.isEmpty {
                    Text(d).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
                }
            }
            Spacer(minLength: 0)
            if editing {
                HStack(spacing: Space.s) {
                    Button("Cancel", action: cancel)
                        .buttonStyle(CapsuleButtonStyle(height: .tall, wide: true))
                        .accessibilityIdentifier("learned-cancel")
                    Button("Save", action: save)
                        .buttonStyle(CapsuleButtonStyle(prominent: true, height: .tall, wide: true, busy: saving))
                        .disabled(saving || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("learned-save")
                }
            } else {
                Label("Learned overnight by your own model", systemImage: "brain.head.profile")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.teal)
            }
        }
        .padding(20)
        .onChange(of: editing, initial: true) { _, now in typing = now }
    }

    private var field: some View {
        TextField(ProposalCard.prompt(p), text: $draft, axis: .vertical)
            .font(.title3.weight(.semibold))
            .lineLimit(1...6)
            .focused($typing)
            .submitLabel(.done)
            .padding(Space.m)
            .background(Tone.fill, in: .rect(cornerRadius: Radius.inner, style: .continuous))
            .accessibilityIdentifier("learned-field")
    }

    /// What the field is for, when it is empty.
    static func prompt(_ p: LearnedProposal) -> String {
        switch (p.kind, p.field) {
        case ("person", "relationship"): return "Who they are to you"
        case ("person", "gift_likes"): return "What they like"
        case ("person", "also_called"): return "Another name for them"
        case ("person", _): return "What to remember"
        default: return "The rule, in your words"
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
                ToggleField(store: store, path: "learning.enabled", label: "Learn at Night")
                TimeField(store: store, path: "learning.time", label: "Time")
            } footer: {
                Text("Suggests rules and facts from your edits and messages. Nothing is used until you keep it.")
            }
            if let n = learning?.pending.count, n > 0 {
                Section {
                    Button { app.openLearned() } label: {
                        Label("Review \(n) learned thing\(n == 1 ? "" : "s")", systemImage: "rectangle.stack")
                    }
                    .accessibilityIdentifier("review-learned")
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
                    TextField("Add a Rule", text: $newLesson, axis: .vertical)
                    Button("Add") {
                        let t = newLesson.trimmingCharacters(in: .whitespacesAndNewlines)
                        newLesson = ""
                        Task { if let api = app.api { learning = try? await api.addLesson(t) } }
                    }
                    .disabled(newLesson.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Rules It Follows")
            }
        }
        .task { learning = try? await app.api?.learning() }
    }
}
