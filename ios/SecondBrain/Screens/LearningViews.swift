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

// MARK: - "Learned last night" on Today

struct LearnedCard: View {
    @Environment(AppModel.self) private var app
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "brain.head.profile").font(.title3).foregroundStyle(.tint).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Learned \(count) thing\(count == 1 ? "" : "s") last night").font(.subheadline.weight(.semibold))
                Text("From your edits and messages · tap to see or undo").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button { withAnimation { app.dismissLearned() } } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    .frame(width: 28, height: 28).background(Color(.tertiarySystemFill), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
        .contentShape(.rect)
        .onTapGesture { app.showLearned = true }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("learned-card")
    }
}

/// What last night's run learned — each lesson can be undone; people link to their page.
struct LearnedSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var learning: Learning?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let l = learning {
                    if let n = l.learnedLast, !(n.lessonsAdded.isEmpty && n.profiles.isEmpty && n.lessonsRemoved.isEmpty) {
                        if !n.lessonsAdded.isEmpty {
                            Section {
                                ForEach(n.lessonsAdded) { lesson in LessonRow(lesson: lesson) { await remove(lesson) } }
                            } header: { Text("New lessons") } footer: { Text("Swipe to undo one.") }
                        }
                        if !n.profiles.isEmpty {
                            Section("People") {
                                ForEach(n.profiles) { p in
                                    Button {
                                        dismiss()
                                        app.open(link: "/people/\(p.key)")
                                    } label: {
                                        HStack(spacing: 12) {
                                            AvatarView(name: p.label, size: 30)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(p.label).foregroundStyle(.primary)
                                                ForEach(p.changes, id: \.self) { c in
                                                    Text(c).font(.footnote).foregroundStyle(.secondary)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        if !n.lessonsRemoved.isEmpty {
                            Section("Let go of") {
                                ForEach(n.lessonsRemoved, id: \.self) { Text($0).foregroundStyle(.secondary) }
                            }
                        }
                    } else {
                        ContentUnavailableView("Nothing new last night", systemImage: "moon.zzz",
                                               description: Text("Second Brain learns from what you edit, move and delete."))
                    }
                    if !l.lessons.isEmpty {
                        Section {
                            ForEach(l.lessons) { lesson in LessonRow(lesson: lesson) { await remove(lesson) } }
                        } header: { Text("Everything it's learned") }
                    }
                } else if let error {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Learned Last Night")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { app.dismissLearned(); dismiss() }.bold()
                }
            }
        }
        .task {
            guard let api = app.api else { return }
            do { learning = try await api.learning() } catch { self.error = error.localizedDescription }
        }
    }

    private func remove(_ lesson: Lesson) async {
        guard let api = app.api else { return }
        do {
            learning = try await api.deleteLesson(lesson.id)
            app.show("Forgot it")
        } catch { app.show(error.localizedDescription, error: true) }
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
                Text("Each night your model looks at what you edited, moved or deleted, and what people texted about, then updates its lessons and each person's About. Nothing leaves your network.")
            }
            Section {
                Button {
                    Task {
                        running = true
                        if let api = app.api {
                            do {
                                learning = try await api.runLearning()
                                if let e = learning?.error { app.show(e, error: true) }
                                else { app.show("Done — \(learning?.learnedLast?.count ?? 0) new"); app.changed() }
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
