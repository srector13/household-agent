import Foundation

// Shapes of the brain's /api/v1 responses (see brain/app/api_v1.py). Every struct maps its snake_case
// keys explicitly: a key strategy would also rewrite dictionary keys ("needs_review") on some platforms.
// Dates stay strings; use `BrainDate` to read them.

// MARK: - Shared

/// A reminder, event or saved note that Second Brain made.
public struct Item: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var kind: String              // reminder | event
    public var category: String?         // todo | event | collection | promise | waiting
    public var collection: String?
    public var collectionLabel: String?
    public var person: String?
    public var status: String            // proposed | planned | active | completed | cancelled | …
    public var due: String?
    public var dueTime: String?
    public var start: String?
    public var end: String?
    public var allDay: Bool
    public var location: String?
    public var list: String?
    public var section: String?
    public var tags: [String]
    public var url: String?
    public var firstStep: String?
    public var steps: [String]
    public var notes: String?
    /// Your own note on it (from Edit), separate from the notes Second Brain wrote.
    public var myNotes: String?
    /// The Lock Screen title: yours (from Edit) or the generated one; nil = the title fits.
    public var shortTitle: String?
    public var shortTitleMine: Bool?
    /// An even shorter form (≤ 12) for the tightest spots; nil = the title fits. Brain ≥ 0.25.
    public var tinyTitle: String?
    /// Done outdoors (weather-sensitive): yours from Edit, else the model's guess. Older brains don't send it.
    public var outdoor: Bool?
    /// How it repeats (reminders only); nil = doesn't repeat.
    public var repeatRule: RepeatRule?
    /// Which `steps` are ticked off (indices). Older brains don't send it.
    public var stepsDoneRaw: [Int]?
    public var stepsDone: [Int] { stepsDoneRaw ?? [] }
    public var originEventId: String?
    public var createdAt: String?
    public var updatedAt: String?
    public var completedAt: String?
    public var origin: Origin?
    public var log: [LogEntry]?
    public var why: String?              // candidates only
    /// Completed rows only (`items(tab: "history", apple: true)`): one of your own reminders, ticked in the
    /// app. It is not an item: put it back with `appleDone(_:done: false)`, never by its `id`. Brain ≥ 0.32.
    public var appleId: String?

    public struct Origin: Codable, Hashable, Sendable {
        public var text: String
        public var sender: String?
        public var fromMe: Bool
        public var at: String?

        enum CodingKeys: String, CodingKey {
            case text, sender, fromMe = "from_me", at
        }
    }

    public struct LogEntry: Codable, Hashable, Sendable {
        public var action: String
        public var at: String
        public var eventId: String?
        public var detail: String?

        enum CodingKeys: String, CodingKey {
            case action, at, eventId = "event_id", detail
        }
    }

    public var isOpen: Bool { status == "planned" || status == "active" || status == "proposed" }
    public var isReminder: Bool { kind != "event" }
    public var isDone: Bool { status == "completed" }
    public var isGone: Bool { ["cancelled", "undone", "rejected", "deleted", "failed"].contains(status) }

    public init(id: String, title: String, kind: String = "reminder", category: String? = "todo", collection: String? = nil,
                collectionLabel: String? = nil, person: String? = nil, status: String = "active", due: String? = nil,
                dueTime: String? = nil, start: String? = nil, end: String? = nil, allDay: Bool = false,
                location: String? = nil, list: String? = nil, section: String? = nil, tags: [String] = [],
                url: String? = nil, firstStep: String? = nil, steps: [String] = [], notes: String? = nil,
                originEventId: String? = nil, createdAt: String? = nil, updatedAt: String? = nil,
                completedAt: String? = nil, origin: Origin? = nil, log: [LogEntry]? = nil, why: String? = nil) {
        self.id = id; self.title = title; self.kind = kind; self.category = category; self.collection = collection
        self.collectionLabel = collectionLabel; self.person = person; self.status = status; self.due = due
        self.dueTime = dueTime; self.start = start; self.end = end; self.allDay = allDay; self.location = location
        self.list = list; self.section = section; self.tags = tags; self.url = url; self.firstStep = firstStep
        self.steps = steps; self.notes = notes; self.originEventId = originEventId; self.createdAt = createdAt
        self.updatedAt = updatedAt; self.completedAt = completedAt; self.origin = origin; self.log = log; self.why = why
    }

    enum CodingKeys: String, CodingKey {
        case id, title, kind, category, collection, collectionLabel = "collection_label", person
        case status, due, dueTime = "due_time", start, end, allDay = "all_day", location, list, section
        case tags, url, firstStep = "first_step", steps, notes, myNotes = "my_notes", shortTitle = "short_title", shortTitleMine = "short_title_mine", tinyTitle = "tiny_title", originEventId = "origin_event_id"
        case outdoor
        case repeatRule = "repeat", stepsDoneRaw = "steps_done"
        case createdAt = "created_at", updatedAt = "updated_at", completedAt = "completed_at", origin
        case log, why, appleId = "apple_id"
    }
}

/// One message (iMessage, mail, quick capture) and what happened to it.
public struct Message: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var source: String
    public var sender: String?
    public var senderHandle: String?
    public var fromMe: Bool
    public var text: String
    public var subject: String?
    public var receivedAt: String
    public var status: String
    public var statusLabel: String
    public var reason: String?
    public var confidence: Double?
    public var actions: [ActionSummary]
    public var photo: String?

    public struct ActionSummary: Codable, Hashable, Sendable {
        public var type: String?
        public var title: String
    }

    enum CodingKeys: String, CodingKey {
        case id, source, sender, senderHandle = "sender_handle", fromMe = "from_me", text, subject
        case receivedAt = "received_at", status, statusLabel = "status_label", reason, confidence
        case actions, photo
    }
}

/// Something dated: ours, or one of your own iCloud events / reminders (`external`).
public struct AgendaEntry: Codable, Hashable, Identifiable, Sendable {
    public var title: String
    public var when: String
    public var allDay: Bool
    public var kind: String
    public var `where`: String?
    public var who: String?
    public var location: String?
    public var itemId: String?
    public var eventId: String?
    public var external: Bool
    public var appleId: String?
    public var color: String?
    public var late: Bool

    public var id: String { [itemId, appleId, title, when].compactMap { $0 }.joined(separator: "|") }

    enum CodingKeys: String, CodingKey {
        case title, when, allDay = "all_day", kind, `where`, who, location, itemId = "item_id"
        case eventId = "event_id", external, appleId = "apple_id", color, late
    }
}

public struct Pick: Codable, Hashable, Identifiable, Sendable {
    public var itemId: String
    public var title: String
    public var why: String?
    public var firstStep: String?
    public var status: String
    public var kind: String
    public var category: String?
    public var snoozedTo: String?

    public var id: String { itemId }
    public var isDone: Bool { status == "completed" }
    public var isGone: Bool { !["planned", "active", "completed"].contains(status) || snoozedTo != nil }

    enum CodingKeys: String, CodingKey {
        case itemId = "item_id", title, why, firstStep = "first_step", status, kind, category
        case snoozedTo = "snoozed_to"
    }
}

// MARK: - Screens

public struct Info: Codable, Hashable, Sendable {
    public var appName: String
    public var version: String
    public var timezone: String
    public var now: String
    public var badge: Int
    public var reviewCount: Int
    public var agentOnline: Bool
    public var llmOk: Bool
    public var publicUrl: String?
    public var morningTime: String
    public var eveningTime: String
    /// The brain can send Apple push to the native app (it has an APNs key).
    public var apns: Bool?
    /// Your own name and photo (Settings → You).
    public var me: Profile?
    /// Last night's learning found something new (within ~36 h) — for the "Learned N things" card.
    public var learned: LearnedBadge?

    enum CodingKeys: String, CodingKey {
        case appName = "app_name", version, timezone, now, badge, reviewCount = "review_count"
        case agentOnline = "agent_online", llmOk = "llm_ok", publicUrl = "public_url"
        case morningTime = "morning_time", eveningTime = "evening_time", apns, me, learned
    }
}

public struct Home: Codable, Hashable, Sendable {
    public var greeting: String
    public var now: String
    public var doneToday: Int
    public var problems: [String]
    public var next: NextUp?
    public var picks: [Pick]
    public var picksLeft: Int
    public var beforeMorning: Bool
    public var evening: Bool
    public var morningTime: String
    public var attention: Attention
    public var agenda: [AgendaEntry]
    public var recent: [Recent]
    public var weeklyCount: Int

    public struct NextUp: Codable, Hashable, Sendable {
        public var kind: String
        public var title: String
        public var at: String
        public var end: String?
        public var ongoing: Bool
        public var inLabel: String
        public var `where`: String?
        public var eventId: String?
        public var itemId: String?
        public var color: String?

        enum CodingKeys: String, CodingKey {
            case kind, title, at, end, ongoing, `where`, color
            case eventId = "event_id", itemId = "item_id", inLabel = "in"
        }
    }

    public struct Attention: Codable, Hashable, Sendable {
        public var reviews: [ReviewSummary]
        public var followups: [Item]
        public var late: [Item]
        public var failed: Int
        public var count: Int
    }

    public struct ReviewSummary: Codable, Hashable, Identifiable, Sendable {
        public var event: Message
        public var titles: [String]
        public var id: String { event.id }
    }

    public struct Recent: Codable, Hashable, Identifiable, Sendable {
        public var verb: String
        public var title: String
        public var person: String?
        public var kind: String
        public var category: String?
        public var collection: String?
        public var at: String
        public var via: String?
        public var eventId: String?
        public var id: String { "\(verb)|\(title)|\(at)" }

        enum CodingKeys: String, CodingKey {
            case verb, title, person, kind, category, collection, at, via, eventId = "event_id"
        }
    }

    enum CodingKeys: String, CodingKey {
        case greeting, now, doneToday = "done_today", problems, next, picks, picksLeft = "picks_left"
        case beforeMorning = "before_morning", evening, morningTime = "morning_time", attention, agenda
        case recent, weeklyCount = "weekly_count"
    }
}

public struct Today: Codable, Hashable, Sendable {
    public var date: String
    public var summary: String?
    public var picks: [Pick]
    public var done: [Item]
    public var events: [DayEvent]
    public var candidates: [Item]
    public var tomorrowChosen: [String]
    public var tomorrowLocked: Bool
    public var morningTime: String
    public var eveningTime: String
    public var eveningDone: Bool

    public struct DayEvent: Codable, Hashable, Identifiable, Sendable {
        public var title: String?
        public var start: String?
        public var end: String?
        public var allDay: Bool
        public var `where`: String?
        public var external: Bool
        public var id: String { "\(title ?? "")|\(start ?? "")" }

        enum CodingKeys: String, CodingKey {
            case title, start, end, allDay = "all_day", `where`, external
        }
    }

    enum CodingKeys: String, CodingKey {
        case date, summary, picks, done, events, candidates, tomorrowChosen = "tomorrow_chosen"
        case tomorrowLocked = "tomorrow_locked", morningTime = "morning_time"
        case eveningTime = "evening_time", eveningDone = "evening_done"
    }
}

public struct WeeklyCard: Codable, Hashable, Identifiable, Sendable {
    public var itemId: String
    public var title: String
    public var kind: String
    public var category: String?
    public var person: String?
    public var why: String
    public var rank: Int
    public var due: String?
    public var age: Int
    public var quote: String?
    public var fromMe: Bool
    public var id: String { itemId }

    enum CodingKeys: String, CodingKey {
        case itemId = "item_id", title, kind, category, person, why, rank, due, age, quote
        case fromMe = "from_me"
    }
}

public struct Weekly: Codable, Hashable, Sendable {
    public var cards: [WeeklyCard]
    public var last: Last?
    public var due: Bool

    public struct Last: Codable, Hashable, Sendable {
        public var at: String
        public var counts: [String: Int]
    }
}

public struct Person: Codable, Hashable, Identifiable, Sendable {
    public var key: String
    public var label: String
    public var handle: String?
    public var group: Bool
    public var photo: String?
    public var contactName: String?
    public var mentioned: Bool
    public var last: String?
    public var promises: Int
    public var waiting: Int
    public var gifts: Int
    public var facts: Int
    public var todos: Int
    // People v2 (brain ≥ 0.24; nil on older brains)
    public var relationship: String?
    /// family / friends / school / providers / groups / other
    public var section: String?
    public var lastTalked: String?
    /// Keep in touch every N days (nil = off).
    public var cadenceDays: Int?
    public var nextDate: PersonDate?
    // People v3 (brain ≥ 0.32; nil on older brains)
    /// Pinned to the top of People, and the place there (0 first; the order you pinned them).
    public var pinned: Bool?
    public var pinOrder: Int?
    /// Open between the two of you: your promises, what you wait on from them, a call to return and a
    /// question you haven't answered. The number on a face.
    public var betweenYou: Int?
    /// "Brother-in-law": the relationship before any " (…)", with a capital, when it is short enough for a
    /// caption (16 characters); nil otherwise.
    public var relationshipShort: String?
    /// The brain's group as one word ("Family", "Friend", "School", "Provider", "Group chat"); nil for none.
    public var sectionLabel: String?
    /// Someone you text one to one (not a group chat, not someone only mentioned).
    public var canMessage: Bool?
    /// `canMessage`, and the handle is a phone number.
    public var canCall: Bool?
    public var id: String { key }

    enum CodingKeys: String, CodingKey {
        case key, label, handle, group, photo, contactName = "contact_name", mentioned, last, promises
        case waiting, gifts, facts, todos, relationship, section, lastTalked = "last_talked"
        case cadenceDays = "cadence_days", nextDate = "next_date"
        case pinned, pinOrder = "pin_order", betweenYou = "between_you", relationshipShort = "relationship_short"
        case sectionLabel = "section_label", canMessage = "can_message", canCall = "can_call"
    }

    public var isPinned: Bool { pinned ?? false }
    /// Who they are, for a row's caption: the short relationship, else the group word, else nothing.
    public var whoCaption: String? { relationshipShort ?? sectionLabel }
}

/// A birthday, anniversary or other date: `on`/`days` say when it next comes round (nil = a one-off that passed).
public struct PersonDate: Codable, Hashable, Identifiable, Sendable {
    public var label: String
    public var date: String
    /// "contacts" | "learned"
    public var source: String?
    public var on: String?
    public var days: Int?
    public var id: String { label + date }

    public init(label: String, date: String, source: String? = nil, on: String? = nil, days: Int? = nil) {
        self.label = label; self.date = date; self.source = source; self.on = on; self.days = days
    }

    /// "today", "tomorrow", "in 5 days", "Dec 10"
    public var whenText: String {
        guard let days else { return date }
        switch days {
        case 0: return "today"
        case 1: return "tomorrow"
        case 2...13: return "in \(days) days"
        case 14...20: return "in 2 weeks"
        default: return BrainDate.shortDay(on) ?? "in \(days) days"
        }
    }
}

public struct PeopleList: Codable, Hashable, Sendable {
    public var people: [Person]
    /// Needs attention, most urgent first (brain ≥ 0.24).
    public var attention: [PeopleAttention]?
    public var sections: [PeopleSection]?
}

public struct PeopleSection: Codable, Hashable, Identifiable, Sendable {
    public var key: String
    public var title: String
    public var id: String { key }

    public init(key: String, title: String) {
        self.key = key
        self.title = title
    }
}

/// "Sarah asked you something", "Nick's invoice is late", "Mom's birthday in 5 days", "Call Dad — it's been 3 weeks".
/// `title` / `subtitle` / `action` are whole sentences from the brain; from 0.32 the fields under them let
/// the app compose its own.
public struct PeopleAttention: Codable, Hashable, Identifiable, Sendable {
    /// reply | waiting | date | checkin, and from brain 0.32: callback | promise
    public var kind: String
    public var key: String
    public var label: String
    public var photo: String?
    public var title: String
    public var subtitle: String?
    /// The button: "Reply", "Nudge", "Gifts", "Call" …
    public var action: String?
    public var on: String?
    public var rank: Int?
    /// What snooze / dismiss refer to ("checkin:mom", "date:sarah:2026-12-22"). Brain ≥ 0.25.
    public var nudgeId: String?
    // Brain ≥ 0.32 (the first three were sent before, but not decoded)
    /// reply: the text that asked. callback: the missed call's event.
    public var eventId: String?
    /// callback, promise, waiting: the to-do to tick or open.
    public var itemId: String?
    /// reply: when they asked. callback: when the call was missed. checkin: when you last talked (nil = never).
    public var at: String?
    /// The number or address to call or text: the person's, or for a callback the one the call came from.
    public var handle: String?
    public var canCall: Bool?
    public var canMessage: Bool?
    /// date: days until it (0 = today).
    public var days: Int?
    /// promise, waiting: days past due (1 or more), and the day it was due (YYYY-MM-DD).
    public var lateDays: Int?
    public var due: String?
    /// checkin: days since you talked (nil = never), and the rhythm you set.
    public var gapDays: Int?
    public var cadenceDays: Int?
    /// date: "Birthday", "Anniversary" …, and how many gift ideas are saved for them.
    public var dateLabel: String?
    public var giftCount: Int?
    /// reply: the question itself, whole (80 characters at most); nil when it is longer or there is none.
    public var questionShort: String?
    /// callback, promise, waiting: the to-do's title, and its short form (≤ 21) when it has one.
    public var itemTitle: String?
    public var itemShortTitle: String?
    public var id: String { nudgeId ?? (kind + ":" + key + ":" + title) }

    enum CodingKeys: String, CodingKey {
        case kind, key, label, photo, title, subtitle, action, on, rank, nudgeId = "id"
        case eventId = "event_id", itemId = "item_id", at, handle, canCall = "can_call", canMessage = "can_message"
        case days, lateDays = "late_days", due, gapDays = "gap_days", cadenceDays = "cadence_days"
        case dateLabel = "date_label", giftCount = "gift_count", questionShort = "question_short"
        case itemTitle = "item_title", itemShortTitle = "item_short_title"
    }

    public var symbol: String {
        switch kind {
        case "reply": "bubble.left.and.text.bubble.right"
        case "waiting": "hourglass"
        case "date": "gift"
        case "promise": "checkmark.circle"
        default: "phone"
        }
    }
}

/// PUT /api/v1/people/{key}/pin (brain ≥ 0.32)
public struct PinReply: Codable, Hashable, Sendable {
    public var ok: Bool
    public var pinned: Bool
    /// Everyone pinned now, as keys, in the order pinned.
    public var pins: [String]?
}

/// GET /api/v1/people/{key}/timeline (brain ≥ 0.32): an older page of someone's history.
public struct PersonTimeline: Codable, Hashable, Sendable {
    public var timeline: [PersonDetail.Moment]
    /// There is still more before the last of these (ask again with its `at`).
    public var more: Bool
}

public enum NudgeAction: String, Sendable { case snooze, dismiss, clear }

/// POST /api/v1/people/attention
public struct NudgeReply: Codable, Hashable, Sendable {
    public var ok: Bool
    public var id: String
    /// YYYY-MM-DD it's hidden until ("9999-12-31" = for good); nil after clear.
    public var hiddenUntil: String?
    enum CodingKeys: String, CodingKey { case ok, id, hiddenUntil = "hidden_until" }
}

/// POST /api/v1/activity/retry-failed (brain ≥ 0.30)
public struct RetryFailedReply: Codable, Hashable, Sendable {
    public var ok: Bool
    public var retried: Int
}

/// GET /api/v1/connector (brain ≥ 0.30): Second Brain as an MCP connector for Muse, Claude and others.
public struct ConnectorStatus: Codable, Hashable, Sendable {
    public var enabled: Bool
    public var allowChanges: Bool
    public var allowAsk: Bool
    /// The private address to paste into Muse (nil until the brain has an https:// address).
    public var url: String?
    public var needsHttps: Bool
    public var funnelCommand: String
    /// What it can do now, by title ("What's on my day", "Tell Second Brain"…).
    public var tools: [String]
    public var lastUsedAt: String?
    public var lastTool: String?
    public var calls: Int
    enum CodingKeys: String, CodingKey {
        case enabled, url, tools, calls
        case allowChanges = "allow_changes", allowAsk = "allow_ask", needsHttps = "needs_https"
        case funnelCommand = "funnel_command", lastUsedAt = "last_used_at", lastTool = "last_tool"
    }
}

/// GET /api/v1/app/build (brain ≥ 0.28): the newest signed build the brain can install, or why it can't.
public struct AppBuild: Codable, Hashable, Sendable {
    public var available: Bool
    public var version: String?
    public var build: String?
    public var bundleId: String?
    public var tag: String?
    public var publishedAt: String?
    /// itms-services:// link: opening it installs the app (needs the brain's https:// address).
    public var installUrl: String?
    public var pageUrl: String?
    /// nil, "not_set_up", "not_https", "no_signed_build" or "error".
    public var problem: String?
    public var error: String?
    enum CodingKeys: String, CodingKey {
        case available, version, build, tag, problem, error
        case bundleId = "bundle_id", publishedAt = "published_at", installUrl = "install_url", pageUrl = "page_url"
    }

    /// Newer than the version that's running (1.0.9 < 1.0.10).
    public func isNewer(than running: String?) -> Bool {
        guard available, let version else { return false }
        guard let running, !running.isEmpty else { return true }
        return version.compare(running, options: .numeric) == .orderedDescending
    }
}

/// GET/PUT /api/v1/llm (brain ≥ 0.27): the model in use, how hard it thinks, and what the server offers.
public struct ModelSettings: Codable, Hashable, Sendable {
    public var model: String
    /// "off" | "default" | "low" | "medium" | "high"
    public var thinking: String
    public var levels: [String]
    public var models: [String]
    public var reachable: Bool
    /// false when the chosen name isn't one the server serves; nil when the server couldn't be asked.
    public var modelFound: Bool?
    public var latencyMs: Int?
    public var error: String?
    enum CodingKeys: String, CodingKey {
        case model, thinking, levels, models, reachable, error
        case modelFound = "model_found", latencyMs = "latency_ms"
    }

    /// What each level is called in the app.
    public static func label(_ level: String) -> String {
        switch level {
        case "off": return "Off"
        case "low": return "Low"
        case "medium": return "Medium"
        case "high": return "High"
        default: return "Model's Default"
        }
    }

    /// The server's models with the one in use first-class even when the server didn't list it.
    public var choices: [String] { models.contains(model) ? models : [model] + models }
}

public struct PersonDetail: Codable, Hashable, Sendable {
    public var person: Person
    public var promises: [Item]
    public var waiting: [Item]
    public var todos: [Item]
    public var gifts: [Item]
    public var facts: [Item]
    public var other: [Item]
    public var done: [Item]
    public var messages: [ChatMessage]
    /// What the nightly job knows about them (nil until there's something); fields you edited are pinned.
    public var profile: PersonProfile?
    // People v2 (brain ≥ 0.24; nil on older brains)
    /// Their last message asked you something and you haven't answered.
    public var owesReply: OwedReply?
    public var comingUp: [ComingUp]?
    public var dates: [PersonDate]?
    /// Messages, things added, events and done items mixed, newest first.
    public var timeline: [Moment]?
    public var giftsGiven: [GiftGiven]?
    // People v3 (brain ≥ 0.32; nil on older brains)
    /// History goes further back than `timeline` (BrainAPI.personTimeline has the rest).
    public var timelineMore: Bool?
    /// Open "Call back …" to-dos from missed calls, newest first. They are in `todos` as well.
    public var callbacks: [Callback]?
    /// `todos` without events and call-backs, in order: dated ones soonest first, then undated, newest first.
    public var openTodos: [Item]?

    enum CodingKeys: String, CodingKey {
        case person, promises, waiting, todos, gifts, facts, other, done, messages, profile
        case owesReply = "owes_reply", comingUp = "coming_up", dates, timeline, giftsGiven = "gifts_given"
        case timelineMore = "timeline_more", callbacks, openTodos = "open_todos"
    }

    public struct OwedReply: Codable, Hashable, Sendable {
        public var eventId: String?
        public var text: String
        public var at: String?
        /// The question itself, whole (80 characters at most); nil when it is longer. Brain ≥ 0.32.
        public var questionShort: String?
        enum CodingKeys: String, CodingKey { case eventId = "event_id", text, at, questionShort = "question_short" }
    }

    /// A missed call to return.
    public struct Callback: Codable, Hashable, Identifiable, Sendable {
        public var item: Item
        /// When the call was missed.
        public var at: String?
        /// The number it came from (the person may have none of their own).
        public var handle: String?
        public var canCall: Bool?
        public var id: String { item.id }
        enum CodingKeys: String, CodingKey { case item, at, handle, canCall = "can_call" }
    }

    public struct ComingUp: Codable, Hashable, Identifiable, Sendable {
        /// date | event
        public var kind: String
        public var title: String
        /// A date: YYYY-MM-DD. An event: when it starts.
        public var on: String?
        public var days: Int?
        public var detail: String?
        /// An event's item (it was sent before 0.32, but not decoded).
        public var itemId: String?
        // Brain ≥ 0.32
        public var allDay: Bool?
        /// The event's calendar colour ("#FF9500"), when the Mac has told the brain.
        public var color: String?
        /// A date's name alone ("Birthday"); `title` also carries the day.
        public var dateLabel: String?
        public var id: String { kind + title + (on ?? "") }
        enum CodingKeys: String, CodingKey {
            case kind, title, on, days, detail, itemId = "item_id", allDay = "all_day", color, dateLabel = "date_label"
        }
    }

    public struct Moment: Codable, Hashable, Identifiable, Sendable {
        /// message | sent | added | event | done
        public var kind: String
        public var title: String
        public var at: String?
        public var eventId: String?
        public var itemId: String?
        // Brain ≥ 0.32
        /// message, sent: the opening sentences, whole (about 120 characters; `title` is the first 240).
        public var preview: String?
        /// message, sent: how the text was handled ("done", "needs_review", "skipped" …).
        public var status: String?
        /// added, event: who sent the text it came from; nil for what you added or said yourself.
        public var sentBy: String?
        /// added, event: where it came from ("imessage", "call", "manual", "mail" …).
        public var source: String?
        /// event: its own start, and whether it is all day.
        public var start: String?
        public var allDay: Bool?
        public var id: String { kind + (at ?? "") + title }

        public init(kind: String, title: String, at: String? = nil, eventId: String? = nil, itemId: String? = nil,
                    status: String? = nil) {
            self.kind = kind; self.title = title; self.at = at; self.eventId = eventId; self.itemId = itemId
            self.status = status
        }

        enum CodingKeys: String, CodingKey {
            case kind, title, at, eventId = "event_id", itemId = "item_id"
            case preview, status, sentBy = "from", source, start, allDay = "all_day"
        }

        public var symbol: String {
            switch kind {
            case "message": "bubble.left"
            case "sent": "bubble.right"
            case "added": "sparkles"
            case "event": "calendar"
            default: "checkmark.circle"
            }
        }
    }

    public struct GiftGiven: Codable, Hashable, Identifiable, Sendable {
        public var itemId: String
        public var title: String
        public var at: String?
        public var id: String { itemId }
        enum CodingKeys: String, CodingKey { case itemId = "item_id", title, at }
    }

    public struct ChatMessage: Codable, Hashable, Identifiable, Sendable {
        public var eventId: String
        public var text: String
        public var fromMe: Bool
        public var at: String
        public var status: String
        public var id: String { eventId }

        enum CodingKeys: String, CodingKey {
            case eventId = "event_id", text, fromMe = "from_me", at, status
        }
    }
}

public struct ItemsPage: Codable, Hashable, Sendable {
    public var tab: String
    public var counts: [String: Int]
    public var items: [Item]
    public var groups: [Group]
    public var upcoming: [AgendaEntry]

    public struct Group: Codable, Hashable, Identifiable, Sendable {
        public var key: String
        public var label: String?
        public var people: [PersonItems]
        public var id: String { key }
    }

    public struct PersonItems: Codable, Hashable, Identifiable, Sendable {
        public var person: String
        public var items: [Item]
        public var id: String { person }
    }
}

public struct Proposal: Codable, Hashable, Identifiable, Sendable {
    public var commandId: String
    public var op: String
    public var title: String
    public var due: String?
    public var dueTime: String?
    public var start: String?
    public var allDay: Bool
    public var list: String?
    public var collection: String?
    public var person: String?
    public var summary: String?
    /// "gift_ideas", "someday" … for things saved to a collection (who it's about can be changed).
    public var collectionKey: String?
    /// The title's short form (≤ 21) for where the whole title can't wrap; nil = the title fits. Brain ≥ 0.32.
    public var shortTitle: String?
    public var id: String { commandId }

    public var isGiftIdea: Bool { collectionKey == "gift_ideas" }
    public var isSaved: Bool { collectionKey != nil }
    /// The title, then its short form when there is one (longest first).
    public var titleForms: [String] { TitleForms.of(title, shortTitle, nil) }

    enum CodingKeys: String, CodingKey {
        case commandId = "command_id", op, title, due, dueTime = "due_time", start, allDay = "all_day"
        case list, collection, person, summary, collectionKey = "collection_key", shortTitle = "short_title"
    }
}

/// A change to a proposal before it's approved.
public struct ProposalEdit: Hashable, Sendable {
    public var person: String?
    public var title: String?

    public init(person: String? = nil, title: String? = nil) {
        self.person = person
        self.title = title
    }

    public var isEmpty: Bool { (person ?? "").isEmpty && (title ?? "").isEmpty }
}

public struct ReviewEntry: Codable, Hashable, Identifiable, Sendable {
    public var event: Message
    public var proposals: [Proposal]
    /// The planner's own wording ("confidence 0.55 < 0.75"); cards show `why`.
    public var reasons: [String]
    /// Why it's asking, in plain words ("Not sure this is a to-do"). Brain ≥ 0.32; nil before, or with nothing to say.
    public var reasonsText: String?
    public var id: String { event.id }

    /// The line a card shows: the brain's plain words, or its older reasons as they are.
    public var why: String? {
        if let t = reasonsText?.trimmingCharacters(in: .whitespaces), !t.isEmpty { return t }
        let old = reasons.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " · ")
        return old.isEmpty ? nil : old.prefix(1).uppercased() + String(old.dropFirst())
    }

    enum CodingKeys: String, CodingKey {
        case event, proposals, reasons, reasonsText = "reasons_text"
    }
}

public struct ReviewList: Codable, Hashable, Sendable {
    public var items: [ReviewEntry]
}

public struct Activity: Codable, Hashable, Sendable {
    public var events: [Message]
    public var counts: [String: Int]
    public var statuses: [StatusOption]
    /// Messages the model couldn't read in the last 14 days (brain ≥ 0.30; nil before).
    public var failedReads: Int?

    enum CodingKeys: String, CodingKey {
        case events, counts, statuses, failedReads = "failed_reads"
    }

    public struct StatusOption: Codable, Hashable, Identifiable, Sendable {
        public var key: String
        public var label: String
        public var id: String { key }
    }
}

public struct EventDetail: Codable, Hashable, Sendable {
    public var event: Message
    public var context: [String]
    public var can: Can
    public var trace: [TraceStep]
    public var commands: [Command]
    public var items: [Item]
    public var proposals: [Proposal]
    public var reasons: [String]
    public var reasoning: String?
    public var promptVersion: String?
    public var extraction: String
    public var lastError: String?
    /// Which model read it, and how hard it thought (brain ≥ 0.30).
    public var readBy: ReadBy?

    public struct ReadBy: Codable, Hashable, Sendable {
        public var model: String
        public var thinking: String?
        /// "Glimmer · thinking low" / "qwen · no thinking".
        public var text: String {
            guard let t = thinking, t != "default" else { return model }
            return t == "off" ? "\(model) · no thinking" : "\(model) · thinking \(t)"
        }
    }

    public struct Can: Codable, Hashable, Sendable {
        public var approve: Bool
        public var reject: Bool
        public var undo: Bool
        public var retry: Bool
    }

    public struct TraceStep: Codable, Hashable, Identifiable, Sendable {
        public var step: String
        public var label: String
        public var summary: String?
        public var durationMs: Int?
        public var at: String
        public var id: String { "\(step)|\(at)" }

        enum CodingKeys: String, CodingKey {
            case step, label, summary, durationMs = "duration_ms", at
        }
    }

    public struct Command: Codable, Hashable, Identifiable, Sendable {
        public var commandId: String
        public var op: String
        public var status: String
        public var purpose: String?
        public var title: String?
        public var error: String?
        public var undo: Bool
        public var generation: Int
        public var itemId: String?
        public var id: String { commandId }

        enum CodingKeys: String, CodingKey {
            case commandId = "command_id", op, status, purpose, title, error, undo, generation
            case itemId = "item_id"
        }
    }

    enum CodingKeys: String, CodingKey {
        case event, context, can, trace, commands, items, proposals, reasons, reasoning
        case promptVersion = "prompt_version", extraction, lastError = "last_error", readBy = "read_by"
    }
}

public struct SystemStatus: Codable, Hashable, Sendable {
    public var version: String
    public var health: Health
    public var today: [String: Int]
    public var review: Int
    public var failed24h: Int
    public var funnel: [String: Int]
    public var latency: Latency
    public var daily: [Day]
    public var alerts: [Alert]
    public var commands: [OpenCommand]
    public var lastBackup: JSONValue?
    public var db: DBInfo
    public var settingsVersion: Int
    public var pushDevices: Int

    public struct Health: Codable, Hashable, Sendable {
        public var agent: [String: JSONValue]
        public var llm: LLM
        public var mail: [String: JSONValue]?
        public var queueDepth: Int
        public var brainUptimeS: Int

        public var agentOnline: Bool { agent["online"]?.bool ?? false }
        public var agentVersion: String? { agent["agent_version"]?.string }
        public func agentFlag(_ key: String) -> Bool? { agent[key]?.bool }

        enum CodingKeys: String, CodingKey {
            case agent, llm, mail, queueDepth = "queue_depth", brainUptimeS = "brain_uptime_s"
        }
    }

    public struct LLM: Codable, Hashable, Sendable {
        public var baseUrl: String
        public var model: String
        public var reachable: Bool
        public var latencyMs: Int?
        public var failStreak: Int
        public var lastError: String?

        enum CodingKeys: String, CodingKey {
            case baseUrl = "base_url", model, reachable, latencyMs = "latency_ms"
            case failStreak = "fail_streak", lastError = "last_error"
        }
    }

    public struct Latency: Codable, Hashable, Sendable {
        public var avg: Int?
        public var p50: Int?
        public var p90: Int?
        public var n: Int?
    }

    public struct Day: Codable, Hashable, Identifiable, Sendable {
        public var date: String
        public var messages: Int
        public var actionable: Int
        public var created: Int
        public var id: String { date }
    }

    public struct Alert: Codable, Hashable, Identifiable, Sendable {
        public var kind: String
        public var message: String
        public var delivered: Int
        public var createdAt: String
        public var id: String { "\(kind)|\(createdAt)|\(message.prefix(20))" }

        enum CodingKeys: String, CodingKey {
            case kind, message, delivered, createdAt = "created_at"
        }
    }

    public struct OpenCommand: Codable, Hashable, Identifiable, Sendable {
        public var commandId: String
        public var op: String
        public var status: String
        public var title: String?
        public var sender: String?
        public var createdAt: String
        public var id: String { commandId }

        enum CodingKeys: String, CodingKey {
            case commandId = "command_id", op, status, title, sender, createdAt = "created_at"
        }
    }

    public struct DBInfo: Codable, Hashable, Sendable {
        public var sizeBytes: Int?
        public var counts: [String: Int]?

        enum CodingKeys: String, CodingKey {
            case sizeBytes = "size_bytes", counts
        }
    }

    enum CodingKeys: String, CodingKey {
        case version, health, today, review, failed24h = "failed_24h", funnel, latency, daily, alerts
        case commands, lastBackup = "last_backup", db, settingsVersion = "settings_version"
        case pushDevices = "push_devices"
    }
}

public struct NotificationFeed: Codable, Hashable, Sendable {
    public var items: [Entry]
    public var lastId: Int
    public var badge: Int

    public struct Entry: Codable, Hashable, Identifiable, Sendable {
        public var id: Int
        public var kind: String
        public var title: String?
        public var body: String?
        public var url: String?
        public var at: String
    }

    enum CodingKeys: String, CodingKey {
        case items, lastId = "last_id", badge
    }
}

/// /api/settings: every editable setting by dotted path ("daily.morning_time"), secrets masked.
public struct SettingsSnapshot: Codable, Hashable, Sendable {
    public var values: [String: JSONValue]
    public var sources: [String: String]
    public var version: Int
}

// MARK: - Actions

public struct SnoozeOptions: Codable, Hashable, Sendable {
    public var kind: String
    public var title: String
    public var options: [Option]
    public var due: String?
    public var dueTime: String?
    public var start: String?

    public struct Option: Codable, Hashable, Identifiable, Sendable {
        public var key: String
        public var label: String
        public var sub: String
        public var due: String
        public var dueTime: String
        public var id: String { key }

        enum CodingKeys: String, CodingKey {
            case key, label, sub, due, dueTime = "due_time"
        }
    }

    enum CodingKeys: String, CodingKey {
        case kind, title, options, due, dueTime = "due_time", start
    }
}

/// GET /api/v1/move-options: the Move presets with no item to ask about, for your own reminders. The same
/// rule as an item's `SnoozeOptions`. Brain ≥ 0.32.
public struct MoveOptions: Codable, Hashable, Sendable {
    public var options: [SnoozeOptions.Option]
    /// The to-do's own time ("HH:MM"), which Tomorrow and Next Week keep; nil = they use the morning time.
    public var dueTime: String?
    /// The brain's clock when it worked these out.
    public var now: String?

    /// One preset by its key: "later", "tonight", "tomorrow", "weekend", "nextweek" (nil = not offered right now).
    public func option(_ key: String) -> SnoozeOptions.Option? { options.first { $0.key == key } }

    enum CodingKeys: String, CodingKey {
        case options, dueTime = "due_time", now
    }
}

public struct FocusDetail: Codable, Hashable, Sendable {
    public var itemId: String
    public var title: String
    public var kind: String
    public var status: String
    public var category: String?
    public var person: String?
    public var firstStep: String?
    public var steps: [String]
    public var context: String?
    public var due: String?
    public var url: String?
    public var timer: FocusTimer?
    public var next: NextSuggestion?

    public struct NextSuggestion: Codable, Hashable, Sendable {
        public var itemId: String
        public var title: String
        public var why: String

        enum CodingKeys: String, CodingKey {
            case itemId = "item_id", title, why
        }
    }

    enum CodingKeys: String, CodingKey {
        case itemId = "item_id", title, kind, status, category, person, firstStep = "first_step", steps
        case context, due, url, timer, next
    }
}

public struct FocusTimer: Codable, Hashable, Sendable {
    public var itemId: String
    public var title: String
    public var minutes: Int
    public var endsAt: String
    public var startedAt: String?

    enum CodingKeys: String, CodingKey {
        case itemId = "item_id", title, minutes, endsAt = "ends_at", startedAt = "started_at"
    }
}

public struct Breakdown: Codable, Hashable, Sendable {
    public var firstStep: String
    public var steps: [String]

    enum CodingKeys: String, CodingKey {
        case firstStep = "first_step", steps
    }
}

/// Generic reply of the action endpoints: {"ok": true, ...}. Extra fields are kept loosely.
public struct ActionReply: Codable, Hashable, Sendable {
    public var ok: Bool?
    public var error: String?
    public var status: String?
    public var label: String?
    public var due: String?
    public var dueTime: String?
    public var timer: FocusTimer?
    public var result: String?

    enum CodingKeys: String, CodingKey {
        case ok, error, status, label, due, dueTime = "due_time", timer, result
    }
}

// MARK: - Round 2: Today timeline, "Show on Today" sources

private extension KeyedDecodingContainer {
    /// Lenient read: a missing or null key gives `fallback` (older brains don't send new fields).
    func lenient<T: Decodable>(_ key: Key, _ fallback: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback
    }
}

/// How a reminder repeats: every `interval` days / weeks / months / years.
public struct RepeatRule: Codable, Hashable, Sendable {
    public var freq: String        // daily | weekly | monthly | yearly
    public var interval: Int

    public init(freq: String, interval: Int = 1) {
        self.freq = freq
        self.interval = interval
    }

    enum CodingKeys: String, CodingKey { case freq, interval }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        freq = try c.lenient(.freq, "weekly")
        interval = max(1, try c.lenient(.interval, 1))
    }

    /// "Every week", "Every 2 weeks", "Every 3 months".
    public var label: String {
        let unit = ["daily": "day", "weekly": "week", "monthly": "month", "yearly": "year"][freq] ?? freq
        return interval == 1 ? "Every \(unit)" : "Every \(interval) \(unit)s"
    }
}

/// GET /api/v1/mail — the mailboxes the brain watches.
public struct MailSettings: Codable, Hashable, Sendable {
    public var enabled: Bool
    public var accounts: [MailAccountInfo]
    public var readAll: Bool
    public var skipMarketing: Bool
    public var allowSenders: [String]
    public var blockSenders: [String]
    /// Recently skipped emails (sender, subject, why — never the body), newest first.
    public var skipped: [SkippedMail]

    enum CodingKeys: String, CodingKey {
        case enabled, accounts, readAll = "read_all", skipMarketing = "skip_marketing"
        case allowSenders = "allow_senders", blockSenders = "block_senders", skipped
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.lenient(.enabled, false)
        accounts = try c.lenient(.accounts, [])
        readAll = try c.lenient(.readAll, false)
        skipMarketing = try c.lenient(.skipMarketing, false)
        allowSenders = try c.lenient(.allowSenders, [])
        blockSenders = try c.lenient(.blockSenders, [])
        skipped = try c.lenient(.skipped, [])
    }
}

public struct SkippedMail: Codable, Hashable, Identifiable, Sendable {
    public var at: String?
    public var sender: String
    public var subject: String?
    public var reason: String
    public var account: String?
    public var id: String { (at ?? "") + sender + (subject ?? "") }
}

public struct MailAccountInfo: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var provider: String          // icloud | gmail | other
    public var username: String
    public var host: String
    public var port: Int
    public var folders: [String]
    public var enabled: Bool
    public var hasPassword: Bool
    public var state: String?            // idle | connecting | error | off | starting
    public var error: String?

    enum CodingKeys: String, CodingKey {
        case id, name, provider, username, host, port, folders, enabled, hasPassword = "has_password", state, error
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.lenient(.name, "")
        provider = try c.lenient(.provider, "other")
        username = try c.lenient(.username, "")
        host = try c.lenient(.host, "")
        port = try c.lenient(.port, 993)
        folders = try c.lenient(.folders, ["INBOX"])
        enabled = try c.lenient(.enabled, true)
        hasPassword = try c.lenient(.hasPassword, false)
        state = try c.decodeIfPresent(String.self, forKey: .state)
        error = try c.decodeIfPresent(String.self, forKey: .error)
    }
}

/// POST /api/v1/mail/test
public struct MailCheck: Codable, Hashable, Sendable {
    public var ok: Bool
    public var error: String?
}

/// GET /api/v1/widget — what the Home Screen widgets show: the rest of today's schedule and the
/// to-dos with no time (or no date at all).
public struct WidgetData: Codable, Hashable, Sendable {
    public var now: String
    public var date: String
    public var next: TimelineEntry?
    public var schedule: [TimelineEntry]
    public var todos: [TimelineEntry]
    /// Overdue to-dos tied to someone else that have faded off the widget (Today still shows them).
    public var faded: [TimelineEntry] = []
    public var allDay: [TimelineEntry]
    public var counts: Counts
    /// Messages waiting for a yes or no.
    public var review: Int = 0
    /// The header's "☀︎ 31°" (nil without a home location).
    public var weather: WidgetWeather?

    /// Every open to-do, faded ones included (the section header's count).
    public var todoTotal: Int { todos.count + max(counts.faded, faded.count) }

    /// Every reminder for today on one list — the ones with a time later today too: overdue first, then
    /// the timed ones by time, then the rest. Brain ≥ 0.29 sends them all in `todos`; an older brain kept
    /// the timed ones in `schedule` only, so they're merged in here.
    public var todayTodos: [TimelineEntry] {
        let ids = Set(todos.map(\.id))
        let timed = schedule.filter { !$0.isEvent && !ids.contains($0.id) }
        guard !timed.isEmpty else { return todos }
        return todos.filter(\.late) + timed.sorted { ($0.at ?? "") < ($1.at ?? "") } + todos.filter { !$0.late }
    }

    /// `todoTotal` for `todayTodos`.
    public var todayTodoTotal: Int { todayTodos.count + max(counts.faded, faded.count) }

    public struct Counts: Codable, Hashable, Sendable {
        public var schedule: Int
        public var todos: Int
        public var overdue: Int
        public var doneToday: Int
        public var faded: Int = 0

        enum CodingKeys: String, CodingKey { case schedule, todos, overdue, doneToday = "done_today", faded }

        public init(schedule: Int = 0, todos: Int = 0, overdue: Int = 0, doneToday: Int = 0, faded: Int = 0) {
            self.schedule = schedule; self.todos = todos; self.overdue = overdue; self.doneToday = doneToday
            self.faded = faded
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            schedule = try c.lenient(.schedule, 0)
            todos = try c.lenient(.todos, 0)
            overdue = try c.lenient(.overdue, 0)
            doneToday = try c.lenient(.doneToday, 0)
            faded = try c.lenient(.faded, 0)
        }
    }

    enum CodingKeys: String, CodingKey {
        case now, date, next, schedule, todos, faded, allDay = "all_day", counts, review, weather
    }

    public init(now: String, date: String, next: TimelineEntry? = nil, schedule: [TimelineEntry] = [],
                todos: [TimelineEntry] = [], allDay: [TimelineEntry] = [], counts: Counts = Counts(),
                faded: [TimelineEntry] = [], weather: WidgetWeather? = nil) {
        self.now = now; self.date = date; self.next = next; self.schedule = schedule
        self.todos = todos; self.allDay = allDay; self.counts = counts
        self.faded = faded; self.weather = weather
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        now = try c.lenient(.now, "")
        date = try c.lenient(.date, "")
        next = try c.decodeIfPresent(TimelineEntry.self, forKey: .next)
        schedule = try c.lenient(.schedule, [])
        todos = try c.lenient(.todos, [])
        allDay = try c.lenient(.allDay, [])
        counts = try c.lenient(.counts, Counts())
        review = try c.lenient(.review, 0)
        faded = try c.lenient(.faded, [])
        weather = try? c.decodeIfPresent(WidgetWeather.self, forKey: .weather)
    }
}

/// Today's weather for the widget header: the temperature this hour, plus today's high/low and rain.
public struct WidgetWeather: Codable, Hashable, Sendable {
    public var temp: Int?
    public var high: Int?
    public var low: Int?
    public var rainPct: Int
    public var code: Int?
    public var summary: String

    enum CodingKeys: String, CodingKey { case temp, high, low, rainPct = "rain_pct", code, summary }

    public init(temp: Int? = nil, high: Int? = nil, low: Int? = nil, rainPct: Int = 0, code: Int? = nil, summary: String = "") {
        self.temp = temp; self.high = high; self.low = low; self.rainPct = rainPct; self.code = code; self.summary = summary
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        temp = try? c.decodeIfPresent(Int.self, forKey: .temp)
        high = try? c.decodeIfPresent(Int.self, forKey: .high)
        low = try? c.decodeIfPresent(Int.self, forKey: .low)
        rainPct = (try? c.decodeIfPresent(Int.self, forKey: .rainPct)) ?? 0
        code = try? c.decodeIfPresent(Int.self, forKey: .code)
        summary = (try? c.decodeIfPresent(String.self, forKey: .summary)) ?? ""
    }
}

/// GET /api/v1/widget/week — the iPad Week widget: today and the next six days.
public struct WeekWidgetData: Codable, Hashable, Sendable {
    public var now: String
    public var date: String
    public var days: [Day]

    public struct Day: Codable, Hashable, Identifiable, Sendable {
        public var date: String
        public var allDay: [TimelineEntry]
        public var entries: [TimelineEntry]
        public var count: Int
        public var weather: WeatherDay?
        public var id: String { date }

        enum CodingKeys: String, CodingKey { case date, allDay = "all_day", entries, count, weather }

        public init(date: String, allDay: [TimelineEntry] = [], entries: [TimelineEntry] = [], count: Int = 0,
                    weather: WeatherDay? = nil) {
            self.date = date; self.allDay = allDay; self.entries = entries; self.count = count; self.weather = weather
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            date = try c.lenient(.date, "")
            allDay = try c.lenient(.allDay, [])
            entries = try c.lenient(.entries, [])
            count = try c.lenient(.count, entries.count + allDay.count)
            weather = try? c.decodeIfPresent(WeatherDay.self, forKey: .weather)
        }
    }

    enum CodingKeys: String, CodingKey { case now, date, days }

    public init(now: String, date: String, days: [Day]) {
        self.now = now; self.date = date; self.days = days
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        now = try c.lenient(.now, "")
        date = try c.lenient(.date, "")
        days = try c.lenient(.days, [])
    }
}

/// GET /api/v1/timeline — one day as a timeline of events and reminders.
public struct Timeline: Codable, Hashable, Sendable {
    public var date: String
    public var today: String
    public var now: String
    public var week: [WeekDay]
    public var addedToday: Int
    public var banner: ReviewBanner?
    public var allDay: [TimelineEntry]
    public var entries: [TimelineEntry]
    /// Outdoor reminders on rainy / freezing / very hot days, with a better day (today: the next 7 days').
    public var weatherSuggestions: [WeatherSuggestion]
    /// Today's weather right now, for the line under the title and the light behind it (brain ≥ 0.33;
    /// nil on another day, or with no forecast).
    public var weather: WidgetWeather?

    enum CodingKeys: String, CodingKey {
        case date, today, now, week, addedToday = "added_today", banner, allDay = "all_day", entries
        case weatherSuggestions = "weather_suggestions", weather
    }

    public init(date: String, today: String, now: String, week: [WeekDay] = [], addedToday: Int = 0,
                banner: ReviewBanner? = nil, allDay: [TimelineEntry] = [], entries: [TimelineEntry] = [],
                weatherSuggestions: [WeatherSuggestion] = [], weather: WidgetWeather? = nil) {
        self.date = date
        self.today = today
        self.now = now
        self.week = week
        self.addedToday = addedToday
        self.banner = banner
        self.allDay = allDay
        self.entries = entries
        self.weatherSuggestions = weatherSuggestions
        self.weather = weather
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weather = try? c.decodeIfPresent(WidgetWeather.self, forKey: .weather)
        date = try c.decode(String.self, forKey: .date)
        today = try c.lenient(.today, date)
        now = try c.lenient(.now, "")
        week = try c.lenient(.week, [])
        addedToday = try c.lenient(.addedToday, 0)
        banner = try c.decodeIfPresent(ReviewBanner.self, forKey: .banner)
        allDay = try c.lenient(.allDay, [])
        entries = try c.lenient(.entries, [])
        weatherSuggestions = try c.lenient(.weatherSuggestions, [])
    }

    public var isToday: Bool { date == today }
    public var nowDate: Date? { BrainDate.parse(now) }
}

public struct WeekDay: Codable, Hashable, Identifiable, Sendable {
    public var date: String
    public var count: Int
    public var id: String { date }
    public var day: Date? { BrainDate.day(date) }

    enum CodingKeys: String, CodingKey { case date, count }

    public init(date: String, count: Int) {
        self.date = date
        self.count = count
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(String.self, forKey: .date)
        count = try c.lenient(.count, 0)
    }
}

/// The one-line "check this" card at the top of Today; `entry` is the first message waiting for review.
public struct ReviewBanner: Codable, Hashable, Sendable {
    public var count: Int
    public var entry: ReviewEntry
}

/// Who an item came from (faces on the timeline). `photo` is an avatar path on the brain.
public struct PersonRef: Codable, Hashable, Sendable {
    public var key: String
    public var label: String
    public var photo: String?
}

public struct TimelineEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: String                // "item:<item_id>" or "apple:<apple_id>"
    public var kind: String              // "event" | "reminder"
    public var title: String
    public var at: String?               // where it sits; carried items get "now"
    public var start: String?
    public var end: String?
    public var due: String?
    public var dueTime: String?
    public var allDay: Bool
    public var done: Bool
    public var late: Bool
    public var carried: Bool             // already due, pulled up to the now line
    public var past: Bool                // event already ended (faded)
    public var ours: Bool                // made by Second Brain (sparkle)
    public var itemId: String?
    public var appleId: String?
    public var color: String?
    public var calendar: String?         // calendar or list name
    public var location: String?
    public var category: String?
    public var person: PersonRef?
    public var originEventId: String?
    public var sourceAt: String?
    /// A one-line title for the Lock Screen widgets (≤ 21; nil = the title fits).
    public var shortTitle: String?
    /// The tightest form (≤ 12) for inline Lock Screen and narrow columns (nil = the title fits). Brain ≥ 0.25.
    public var tinyTitle: String?
    /// Outdoor events only: a heads-up like "70% rain at 5 PM", "28° at 7 AM" (nil = fine / not outdoors).
    public var weather: String?
    /// Overdue and tied to someone else for a while: the widget leaves it out (counted in "N more").
    public var faded: Bool = false
    /// Second Brain's event whose twin on a shared calendar was left out ("Family"). Brain ≥ 0.26.
    public var alsoOn: [String]?

    enum CodingKeys: String, CodingKey {
        case id, kind, title, at, start, end, due, dueTime = "due_time", allDay = "all_day", done, late, carried, past
        case ours, itemId = "item_id", appleId = "apple_id", color, calendar, location, category, person
        case originEventId = "origin_event_id", sourceAt = "source_at", shortTitle = "short_title"
        case tinyTitle = "tiny_title", weather, faded, alsoOn = "also_on"
    }

    public init(id: String, kind: String, title: String, at: String? = nil, start: String? = nil, end: String? = nil,
                due: String? = nil, dueTime: String? = nil, allDay: Bool = false, done: Bool = false,
                late: Bool = false, carried: Bool = false, past: Bool = false, ours: Bool = false,
                itemId: String? = nil, appleId: String? = nil, color: String? = nil, calendar: String? = nil,
                location: String? = nil, category: String? = nil, person: PersonRef? = nil,
                originEventId: String? = nil, sourceAt: String? = nil, weather: String? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.at = at
        self.start = start
        self.end = end
        self.due = due
        self.dueTime = dueTime
        self.allDay = allDay
        self.done = done
        self.late = late
        self.carried = carried
        self.past = past
        self.ours = ours
        self.itemId = itemId
        self.appleId = appleId
        self.color = color
        self.calendar = calendar
        self.location = location
        self.category = category
        self.person = person
        self.originEventId = originEventId
        self.sourceAt = sourceAt
        self.weather = weather
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.lenient(.kind, "reminder")
        title = try c.lenient(.title, "")
        at = try c.decodeIfPresent(String.self, forKey: .at)
        start = try c.decodeIfPresent(String.self, forKey: .start)
        end = try c.decodeIfPresent(String.self, forKey: .end)
        due = try c.decodeIfPresent(String.self, forKey: .due)
        dueTime = try c.decodeIfPresent(String.self, forKey: .dueTime)
        allDay = try c.lenient(.allDay, false)
        done = try c.lenient(.done, false)
        late = try c.lenient(.late, false)
        carried = try c.lenient(.carried, false)
        past = try c.lenient(.past, false)
        ours = try c.lenient(.ours, false)
        itemId = try c.decodeIfPresent(String.self, forKey: .itemId)
        appleId = try c.decodeIfPresent(String.self, forKey: .appleId)
        color = try c.decodeIfPresent(String.self, forKey: .color)
        calendar = try c.decodeIfPresent(String.self, forKey: .calendar)
        location = try c.decodeIfPresent(String.self, forKey: .location)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        person = try c.decodeIfPresent(PersonRef.self, forKey: .person)
        originEventId = try c.decodeIfPresent(String.self, forKey: .originEventId)
        sourceAt = try c.decodeIfPresent(String.self, forKey: .sourceAt)
        shortTitle = try c.decodeIfPresent(String.self, forKey: .shortTitle)
        tinyTitle = try c.decodeIfPresent(String.self, forKey: .tinyTitle)
        weather = try c.decodeIfPresent(String.self, forKey: .weather)
        faded = try c.lenient(.faded, false)
        alsoOn = try? c.decodeIfPresent([String].self, forKey: .alsoOn)
    }

    public var isEvent: Bool { kind == "event" }
    /// "Also on Family" / "Also on Family & Extended" (nil when it isn't).
    public var alsoOnText: String? {
        guard let a = alsoOn, !a.isEmpty else { return nil }
        return "Also on " + a.joined(separator: " & ")
    }
    /// The title, then the short and tiny forms (only those that differ), longest first — for ViewThatFits.
    public var titleForms: [String] { TitleForms.of(title, shortTitle, tinyTitle) }
    public var atDate: Date? { BrainDate.parse(at) }
    public var startDate: Date? { BrainDate.parse(start) }
    public var endDate: Date? { BrainDate.parse(end) }
}

/// GET /api/v1/sources — calendars and reminder lists, and which are shown on Today.
public struct Sources: Codable, Hashable, Sendable {
    public var calendars: [SourceEntry]
    public var lists: [SourceEntry]
    /// Leave out a shared-calendar event that duplicates one Second Brain made (nil = older brain).
    public var hideDuplicates: Bool?

    enum CodingKeys: String, CodingKey { case calendars, lists, hideDuplicates = "hide_duplicates" }

    public init(calendars: [SourceEntry] = [], lists: [SourceEntry] = []) {
        self.calendars = calendars
        self.lists = lists
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        calendars = try c.lenient(.calendars, [])
        lists = try c.lenient(.lists, [])
        hideDuplicates = try? c.decodeIfPresent(Bool.self, forKey: .hideDuplicates)
        for i in calendars.indices { calendars[i].kind = "calendar" }
        for i in lists.indices { lists[i].kind = "list" }
    }
}

public struct SourceEntry: Codable, Hashable, Identifiable, Sendable {
    public var name: String
    public var color: String?
    public var ours: Bool
    public var shown: Bool
    public var account: String?
    public var count: Int
    /// "calendar" | "list" — set by `Sources` from the section it came in (not sent by the brain).
    public var kind: String = ""
    public var id: String { kind + ":" + name }

    enum CodingKeys: String, CodingKey { case name, color, ours, shown, account, count }

    public init(name: String, color: String? = nil, ours: Bool = false, shown: Bool = true, account: String? = nil,
                count: Int = 0, kind: String = "") {
        self.name = name
        self.color = color
        self.ours = ours
        self.shown = shown
        self.account = account
        self.count = count
        self.kind = kind
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        color = try c.decodeIfPresent(String.self, forKey: .color)
        ours = try c.lenient(.ours, false)
        shown = try c.lenient(.shown, true)
        account = try c.decodeIfPresent(String.self, forKey: .account)
        count = try c.lenient(.count, 0)
    }
}

/// POST /api/v1/people reply.
public struct AddedPerson: Codable, Hashable, Sendable {
    public var person: Person
}

// MARK: - Round 3: editing, you, Ask

struct ItemReply: Codable, Sendable { var item: Item }
struct PersonReply: Codable, Sendable { var person: Person }

/// GET /api/v1/me — your name and photo.
public struct Profile: Codable, Hashable, Sendable {
    public var name: String?
    public var photo: String?

    public init(name: String? = nil, photo: String? = nil) {
        self.name = name
        self.photo = photo
    }
}

/// POST /api/v1/ask
public struct AskAnswer: Codable, Hashable, Sendable {
    public var answer: String
    public var sources: [AskSource]
    public var ok: Bool

    enum CodingKeys: String, CodingKey { case answer, sources, ok }

    public init(answer: String, sources: [AskSource] = [], ok: Bool = true) {
        self.answer = answer
        self.sources = sources
        self.ok = ok
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        answer = try c.lenient(.answer, "")
        sources = try c.lenient(.sources, [])
        ok = try c.lenient(.ok, true)
    }
}

public struct AskSource: Codable, Hashable, Identifiable, Sendable {
    public var kind: String          // item | message | profile
    public var id: String
    public var title: String
    public var subtitle: String?
    public var eventId: String?
    public var person: String?

    enum CodingKeys: String, CodingKey { case kind, id, title, subtitle, eventId = "event_id", person }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.lenient(.kind, "item")
        id = try c.decode(String.self, forKey: .id)
        title = try c.lenient(.title, "")
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle)
        eventId = try c.decodeIfPresent(String.self, forKey: .eventId)
        person = try c.decodeIfPresent(String.self, forKey: .person)
    }
}

// MARK: - Round 5: nightly learning (lessons from your corrections, people profiles)

/// A house rule learned from your corrections ("Untimed chores from Sarah are for the evening."), or one you wrote.
public struct Lesson: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var text: String
    /// How many nights the corrections confirmed it (yours start at 1).
    public var seen: Int
    /// "night" (learned) | "you" (typed in the app — the night job never changes those).
    public var source: String
    public var firstSeen: String?
    public var lastSeen: String?

    public var isYours: Bool { source == "you" }

    public init(id: String, text: String, seen: Int = 1, source: String = "night", firstSeen: String? = nil, lastSeen: String? = nil) {
        self.id = id
        self.text = text
        self.seen = seen
        self.source = source
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
    }

    enum CodingKeys: String, CodingKey { case id, text, seen, source, firstSeen = "first_seen", lastSeen = "last_seen" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.lenient(.id, "")
        text = try c.lenient(.text, "")
        seen = try c.lenient(.seen, 1)
        source = try c.lenient(.source, "night")
        firstSeen = try c.decodeIfPresent(String.self, forKey: .firstSeen)
        lastSeen = try c.decodeIfPresent(String.self, forKey: .lastSeen)
    }
}

/// GET /api/v1/learning (also what the lesson edits and "Run now" return).
public struct Learning: Codable, Hashable, Sendable {
    public var enabled: Bool
    /// Local "HH:MM" the nightly run starts at.
    public var time: String
    public var lastRun: String?
    /// Most-confirmed first.
    public var lessons: [Lesson]
    public var learnedLast: LearnedNight?
    /// Only from POST /learning/run, when your model couldn't be reached (it tries again the next night).
    public var error: String?
    /// What the nights learned that's waiting for you to keep or ignore (oldest first). Nothing here is used yet.
    public var pending: [LearnedProposal] = []

    public init(enabled: Bool = true, time: String = "03:00", lastRun: String? = nil, lessons: [Lesson] = [],
                learnedLast: LearnedNight? = nil, error: String? = nil, pending: [LearnedProposal] = []) {
        self.enabled = enabled
        self.time = time
        self.lastRun = lastRun
        self.lessons = lessons
        self.learnedLast = learnedLast
        self.error = error
        self.pending = pending
    }

    enum CodingKeys: String, CodingKey {
        case enabled, time, lastRun = "last_run", lessons, learnedLast = "learned_last", error, pending
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.lenient(.enabled, true)
        time = try c.lenient(.time, "03:00")
        lastRun = try c.decodeIfPresent(String.self, forKey: .lastRun)
        lessons = try c.lenient(.lessons, [])
        learnedLast = try c.decodeIfPresent(LearnedNight.self, forKey: .learnedLast)
        error = try c.decodeIfPresent(String.self, forKey: .error)
        pending = try c.lenient(.pending, [])
    }
}

/// What the last nightly run changed.
public struct LearnedNight: Codable, Hashable, Sendable {
    public var at: String
    public var lessonsAdded: [Lesson]
    public var lessonsRevised: [Lesson]
    /// Texts of rules dropped (contradicted, or not seen again in 45 days).
    public var lessonsRemoved: [String]
    public var profiles: [ProfileChange]
    /// How many corrections it looked at.
    public var signals: Int

    /// Added + revised rules + profile changes (what the "Learned N things" card counts).
    public var count: Int { lessonsAdded.count + lessonsRevised.count + profiles.reduce(0) { $0 + $1.changes.count } }

    public init(at: String, lessonsAdded: [Lesson] = [], lessonsRevised: [Lesson] = [], lessonsRemoved: [String] = [],
                profiles: [ProfileChange] = [], signals: Int = 0) {
        self.at = at
        self.lessonsAdded = lessonsAdded
        self.lessonsRevised = lessonsRevised
        self.lessonsRemoved = lessonsRemoved
        self.profiles = profiles
        self.signals = signals
    }

    enum CodingKeys: String, CodingKey {
        case at, lessonsAdded = "lessons_added", lessonsRevised = "lessons_revised", lessonsRemoved = "lessons_removed"
        case profiles, signals
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        at = try c.lenient(.at, "")
        lessonsAdded = try c.lenient(.lessonsAdded, [])
        lessonsRevised = try c.lenient(.lessonsRevised, [])
        lessonsRemoved = try c.lenient(.lessonsRemoved, [])
        profiles = try c.lenient(.profiles, [])
        signals = try c.lenient(.signals, 0)
    }
}

/// One person's profile changes last night ("Nick is your brother-in-law", "likes “water bottles”").
public struct ProfileChange: Codable, Hashable, Identifiable, Sendable {
    /// The person key (for GET /api/v1/people/{key}).
    public var key: String
    public var label: String
    public var changes: [String]
    public var id: String { key }

    public init(key: String, label: String, changes: [String]) {
        self.key = key
        self.label = label
        self.changes = changes
    }

    enum CodingKeys: String, CodingKey { case key, label, changes }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.lenient(.key, "")
        label = try c.lenient(.label, "")
        changes = try c.lenient(.changes, [])
    }
}

/// Who someone is to you, what else they're called, what they like as gifts. `pinned` marks fields you edited.
public struct PersonProfile: Codable, Hashable, Sendable {
    public var relationship: String?
    public var alsoCalled: [String]
    public var giftLikes: [String]
    public var facts: [String]
    public var summary: String?
    /// "Anniversary: 06-14", "Surgery: 2027-01-08" (brain ≥ 0.24)
    public var dates: [String] = []
    public var pinned: [String: Bool]
    public var updatedAt: String?

    public var isEmpty: Bool { relationship == nil && alsoCalled.isEmpty && giftLikes.isEmpty && facts.isEmpty && summary == nil && dates.isEmpty }
    /// `field` is one of relationship / also_called / gift_likes / facts / summary (the API's names).
    public func isPinned(_ field: String) -> Bool { pinned[field] == true }

    public init(relationship: String? = nil, alsoCalled: [String] = [], giftLikes: [String] = [], facts: [String] = [],
                summary: String? = nil, pinned: [String: Bool] = [:], updatedAt: String? = nil) {
        self.relationship = relationship
        self.alsoCalled = alsoCalled
        self.giftLikes = giftLikes
        self.facts = facts
        self.summary = summary
        self.pinned = pinned
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case relationship, alsoCalled = "also_called", giftLikes = "gift_likes", facts, summary, dates, pinned, updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        relationship = try c.decodeIfPresent(String.self, forKey: .relationship)
        alsoCalled = try c.lenient(.alsoCalled, [])
        giftLikes = try c.lenient(.giftLikes, [])
        facts = try c.lenient(.facts, [])
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        dates = try c.lenient(.dates, [])
        pinned = try c.lenient(.pinned, [:])
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
    }
}

/// `info.learned`: something new was learned last night.
public struct LearnedBadge: Codable, Hashable, Sendable {
    public var count: Int
    public var at: String

    public init(count: Int, at: String) {
        self.count = count
        self.at = at
    }

    enum CodingKeys: String, CodingKey { case count, at }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        count = try c.lenient(.count, 0)
        at = try c.lenient(.at, "")
    }
}

struct ProfileEnvelope: Codable, Sendable {
    var profile: PersonProfile
}

// MARK: - Weather (round 6)

/// GET /api/v1/weather — the forecast for home and what to move.
public struct WeatherInfo: Codable, Hashable, Sendable {
    public var enabled: Bool
    public var home: WeatherHome?
    public var updatedAt: String?
    public var days: [WeatherDay]
    public var suggestions: [WeatherSuggestion]

    enum CodingKeys: String, CodingKey { case enabled, home, updatedAt = "updated_at", days, suggestions }

    public init(enabled: Bool = true, home: WeatherHome? = nil, updatedAt: String? = nil, days: [WeatherDay] = [],
                suggestions: [WeatherSuggestion] = []) {
        self.enabled = enabled
        self.home = home
        self.updatedAt = updatedAt
        self.days = days
        self.suggestions = suggestions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.lenient(.enabled, true)
        home = try c.decodeIfPresent(WeatherHome.self, forKey: .home)
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        days = try c.lenient(.days, [])
        suggestions = try c.lenient(.suggestions, [])
    }

    public var updatedDate: Date? { BrainDate.parse(updatedAt) }
}

public struct WeatherHome: Codable, Hashable, Sendable {
    public var lat: Double
    public var lon: Double
    public var label: String?

    enum CodingKeys: String, CodingKey { case lat, lon, label }

    public init(lat: Double, lon: Double, label: String? = nil) {
        self.lat = lat
        self.lon = lon
        self.label = label
    }
}

/// One day of the forecast (°F).
public struct WeatherDay: Codable, Hashable, Identifiable, Sendable {
    public var date: String          // YYYY-MM-DD
    public var high: Int?
    public var low: Int?
    public var rainPct: Int
    public var code: Int?            // WMO weather code
    public var summary: String       // "Rain", "Partly cloudy" …
    public var id: String { date }

    enum CodingKeys: String, CodingKey { case date, high, low, rainPct = "rain_pct", code, summary }

    public init(date: String, high: Int? = nil, low: Int? = nil, rainPct: Int = 0, code: Int? = nil, summary: String = "") {
        self.date = date
        self.high = high
        self.low = low
        self.rainPct = rainPct
        self.code = code
        self.summary = summary
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(String.self, forKey: .date)
        high = try c.decodeIfPresent(Int.self, forKey: .high)
        low = try c.decodeIfPresent(Int.self, forKey: .low)
        rainPct = try c.lenient(.rainPct, 0)
        code = try c.decodeIfPresent(Int.self, forKey: .code)
        summary = try c.lenient(.summary, "")
    }
}

/// "Mow the lawn" is on a rainy day: move it to `suggestDue`? Accept / dismiss with
/// `BrainAPI.weatherSuggestion(_:accept:)`.
public struct WeatherSuggestion: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var itemId: String?       // Second Brain's reminder …
    public var appleId: String?      // … or one of yours
    public var title: String
    public var due: String?          // YYYY-MM-DD it's on now
    public var dueTime: String?
    public var reason: String        // "Rain 70% Saturday"
    public var suggestDue: String    // YYYY-MM-DD
    public var suggestReason: String // "Friday — dry, 61°"

    enum CodingKeys: String, CodingKey {
        case id, itemId = "item_id", appleId = "apple_id", title, due, dueTime = "due_time", reason
        case suggestDue = "suggest_due", suggestReason = "suggest_reason"
    }

    public init(id: String, itemId: String? = nil, appleId: String? = nil, title: String, due: String? = nil,
                dueTime: String? = nil, reason: String, suggestDue: String, suggestReason: String) {
        self.id = id
        self.itemId = itemId
        self.appleId = appleId
        self.title = title
        self.due = due
        self.dueTime = dueTime
        self.reason = reason
        self.suggestDue = suggestDue
        self.suggestReason = suggestReason
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        itemId = try c.decodeIfPresent(String.self, forKey: .itemId)
        appleId = try c.decodeIfPresent(String.self, forKey: .appleId)
        title = try c.lenient(.title, "")
        due = try c.decodeIfPresent(String.self, forKey: .due)
        dueTime = try c.decodeIfPresent(String.self, forKey: .dueTime)
        reason = try c.lenient(.reason, "")
        suggestDue = try c.lenient(.suggestDue, "")
        suggestReason = try c.lenient(.suggestReason, "")
    }
}

/// One thing a night learned — a house rule, a change to one, or a fact about someone. It isn't used until kept.
public struct LearnedProposal: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    /// "lesson" | "lesson_change" | "lesson_drop" | "person"
    public var kind: String
    /// The night it came from (ISO).
    public var at: String?
    public var text: String
    public var detail: String?
    public var person: PersonRef?
    /// For people: relationship | summary | also_called | gift_likes | facts
    public var field: String?
    public var value: String?
    public var lessonId: String?

    enum CodingKeys: String, CodingKey { case id, kind, at, text, detail, person, field, value, lessonId = "lesson_id" }

    /// The words you may change before keeping it: the fact, like, name or rule itself, without the
    /// sentence around it ("About Sara: …"). Nil for "stop using a rule", which has nothing to reword.
    public var editable: String? {
        switch kind {
        case "lesson_drop": return nil
        case "lesson": return text
        default: return value ?? text
        }
    }

    public init(id: String, kind: String, at: String? = nil, text: String, detail: String? = nil, person: PersonRef? = nil,
                field: String? = nil, value: String? = nil, lessonId: String? = nil) {
        self.id = id; self.kind = kind; self.at = at; self.text = text; self.detail = detail
        self.person = person; self.field = field; self.value = value; self.lessonId = lessonId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.lenient(.kind, "lesson")
        at = try c.decodeIfPresent(String.self, forKey: .at)
        text = try c.lenient(.text, "")
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        person = try? c.decodeIfPresent(PersonRef.self, forKey: .person)
        field = try c.decodeIfPresent(String.self, forKey: .field)
        value = try c.decodeIfPresent(String.self, forKey: .value)
        lessonId = try c.decodeIfPresent(String.self, forKey: .lessonId)
    }
}

/// Someone you removed from People (GET /api/v1/people/removed). Restore brings them back.
public struct RemovedPerson: Codable, Hashable, Identifiable, Sendable {
    public var label: String
    public var key: String?
    public var at: String?
    public var watched: Bool
    public var untied: Int
    public var id: String { label }

    enum CodingKeys: String, CodingKey { case label, key, at, watched, untied }

    public init(label: String, key: String? = nil, at: String? = nil, watched: Bool = false, untied: Int = 0) {
        self.label = label; self.key = key; self.at = at; self.watched = watched; self.untied = untied
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.lenient(.label, "")
        key = try c.decodeIfPresent(String.self, forKey: .key)
        at = try c.decodeIfPresent(String.self, forKey: .at)
        watched = try c.lenient(.watched, false)
        untied = try c.lenient(.untied, 0)
    }
}

struct RemovedPeople: Codable, Sendable {
    var removed: [RemovedPerson]
}

/// GET /api/v1/plan — Plan my day: every loose to-do as a card, with a suggested free time today.
public struct PlanCards: Codable, Hashable, Sendable {
    public var date: String
    public var now: String
    public var cards: [PlanSuggestion]

    public init(date: String, now: String, cards: [PlanSuggestion]) {
        self.date = date; self.now = now; self.cards = cards
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.lenient(.date, "")
        now = try c.lenient(.now, "")
        cards = try c.lenient(.cards, [])
    }

    enum CodingKeys: String, CodingKey { case date, now, cards }
}

public struct PlanSuggestion: Codable, Hashable, Identifiable, Sendable {
    public var entry: TimelineEntry
    /// "due today", "you promised Sarah, 3 days late" …
    public var why: String?
    public var firstStep: String?
    /// A free half hour today (nil = "Anytime today").
    public var suggestAt: String?
    /// "10:00 AM · before Lunch with Nick"
    public var suggestLabel: String
    /// A keep-in-touch card ("Call Mom"): accepting it makes the reminder via /people/{key}/checkin.
    public var checkinKey: String?
    /// The same nudge as in People's Needs attention, for Snooze / Dismiss on the card. Brain ≥ 0.25.
    public var nudgeId: String?
    public var id: String { entry.id }

    enum CodingKeys: String, CodingKey {
        case entry, why, firstStep = "first_step", suggestAt = "suggest_at", suggestLabel = "suggest_label"
        case checkinKey = "checkin_key", nudgeId = "nudge_id"
    }

    public init(entry: TimelineEntry, why: String? = nil, firstStep: String? = nil, suggestAt: String? = nil,
                suggestLabel: String = "Anytime today") {
        self.entry = entry; self.why = why; self.firstStep = firstStep; self.suggestAt = suggestAt
        self.suggestLabel = suggestLabel
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entry = try c.decode(TimelineEntry.self, forKey: .entry)
        why = try c.decodeIfPresent(String.self, forKey: .why)
        firstStep = try c.decodeIfPresent(String.self, forKey: .firstStep)
        suggestAt = try c.decodeIfPresent(String.self, forKey: .suggestAt)
        suggestLabel = try c.lenient(.suggestLabel, "Anytime today")
        checkinKey = try c.decodeIfPresent(String.self, forKey: .checkinKey)
        nudgeId = try c.decodeIfPresent(String.self, forKey: .nudgeId)
    }

    public var suggestDate: Date? { BrainDate.parse(suggestAt) }
}


// MARK: - Lists v2 (brain ≥ 0.24)

/// GET /api/v1/lists
public struct ListsHome: Codable, Hashable, Sendable {
    public var smart: [SmartList]
    /// Your lists in the order to show them: shopping lists first, then the order you set (A–Z until you
    /// do), hidden ones last. Never by how much is on them (brain ≥ 0.32).
    public var mine: [MyList]
    public var saved: [SavedCollection]
    /// Ticked today in Second Brain: its own to-dos and your reminders ticked in the app ("5 today").
    /// nil = older brain. Brain ≥ 0.32.
    public var doneToday: Int?

    enum CodingKeys: String, CodingKey { case smart, mine, saved, doneToday = "done_today" }

    public struct SmartList: Codable, Hashable, Identifiable, Sendable {
        /// today | upcoming | waiting | someday
        public var key: String
        public var title: String
        /// Someday counts what has no date and is not on a shopping list (brain ≥ 0.32).
        public var count: Int
        /// How many of them are overdue ("2 overdue" on the Today tile). nil = older brain. Brain ≥ 0.32.
        public var overdue: Int?
        /// Faces for the tile, two at most; the brain fills it for Waiting On only. Brain ≥ 0.32.
        public var people: [PersonRef]?
        public var id: String { key }

        public var symbol: String {
            switch key {
            case "today": "sun.max"
            case "upcoming": "calendar"
            case "waiting": "hourglass"
            default: "tray"
            }
        }
    }

    /// One of your Apple Reminders lists.
    public struct MyList: Codable, Hashable, Identifiable, Sendable {
        public var name: String
        public var color: String?
        public var count: Int
        /// How many came from messages.
        public var fromMessages: Int
        /// A shopping list: the brain's guess from whole words in the name, or your own choice
        /// (`setListShopping`), which wins.
        public var shopping: Bool
        /// Second Brain's own waiting list starts hidden (brain ≥ 0.32) and is shown with `setListHidden`.
        public var hidden: Bool
        /// Second Brain's own Reminders list (its waiting list). nil = older brain. Brain ≥ 0.32.
        public var system: Bool?
        /// The name to show: `name`, without the leading emoji on Second Brain's own list. `name` stays the
        /// key for every call. nil = older brain. Brain ≥ 0.32.
        public var title: String?
        public var id: String { name }
        public var isSystem: Bool { system ?? false }
        public var displayName: String { title ?? name }
        enum CodingKeys: String, CodingKey {
            case name, color, count, fromMessages = "from_messages", shopping, hidden, system, title
        }
    }

    public struct SavedCollection: Codable, Hashable, Identifiable, Sendable {
        public var key: String
        public var label: String
        public var count: Int
        public var preview: [String]
        /// False for facts about people: no ring, no heart, no Loved or Done groups. nil = older brain.
        public var tracksStatus: Bool?
        public var id: String { key }
        public var hasStatus: Bool { tracksStatus ?? (key != "about_person") }
        enum CodingKeys: String, CodingKey { case key, label, count, preview, tracksStatus = "tracks_status" }
    }
}

/// A to-do on a list: the timeline's entry plus where it came from and (shopping lists) its aisle.
public struct ListLine: Codable, Hashable, Identifiable, Sendable {
    /// `entry.shortTitle` / `entry.tinyTitle` are filled on list entries from brain 0.32.
    public var entry: TimelineEntry
    public var list: String?
    /// Who or what it came from; nil = you typed it yourself (no sparkle).
    public var fromLabel: String?
    public var fromAt: String?
    public var aisle: String?
    /// Your own note on it, and its link: search looks in both. Brain ≥ 0.32.
    public var notes: String?
    public var url: String?
    public var id: String { entry.id }

    enum CodingKeys: String, CodingKey { case list, fromLabel = "from_label", fromAt = "from_at", aisle, notes, url }

    public init(entry: TimelineEntry, list: String? = nil, fromLabel: String? = nil, fromAt: String? = nil,
                aisle: String? = nil, notes: String? = nil, url: String? = nil) {
        self.entry = entry; self.list = list; self.fromLabel = fromLabel; self.fromAt = fromAt; self.aisle = aisle
        self.notes = notes; self.url = url
    }

    public init(from decoder: Decoder) throws {
        entry = try TimelineEntry(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        list = try c.decodeIfPresent(String.self, forKey: .list)
        fromLabel = try c.decodeIfPresent(String.self, forKey: .fromLabel)
        fromAt = try c.decodeIfPresent(String.self, forKey: .fromAt)
        aisle = try c.decodeIfPresent(String.self, forKey: .aisle)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        url = try c.decodeIfPresent(String.self, forKey: .url)
    }

    public func encode(to encoder: Encoder) throws {
        try entry.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(list, forKey: .list)
        try c.encodeIfPresent(fromLabel, forKey: .fromLabel)
        try c.encodeIfPresent(fromAt, forKey: .fromAt)
        try c.encodeIfPresent(aisle, forKey: .aisle)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeIfPresent(url, forKey: .url)
    }

    /// "from Sarah · Tue" for things that came from a message.
    public var fromText: String? {
        guard let fromLabel else { return nil }
        if let d = BrainDate.parse(fromAt) { return "from \(fromLabel) · \(BrainDate.relativeDay(d))" }
        return "from \(fromLabel)"
    }
}

/// GET /api/v1/lists/smart/{key}
public struct SmartListPage: Codable, Hashable, Sendable {
    public var key: String
    public var entries: [ListLine]
}

/// GET /api/v1/lists/mine/{name}
public struct ListDetail: Codable, Hashable, Sendable {
    public var name: String
    /// The name to show (see `ListsHome.MyList.title`). nil = older brain. Brain ≥ 0.32.
    public var title: String?
    public var color: String?
    /// The brain's guess from the name, or your own choice (`setListShopping`), which wins.
    public var shopping: Bool
    /// Second Brain's own waiting list. nil = older brain. Brain ≥ 0.32.
    public var system: Bool?
    public var count: Int
    public var hidden: Bool
    public var sections: [Section]
    /// Ticked off in the last two days, newest first (30 at most): Second Brain's own, and from brain 0.32
    /// your reminders ticked in the app.
    public var checked: [Checked]
    /// The aisles you can move something to (shopping lists).
    public var aisles: [String]

    public var displayName: String { title ?? name }
    public var isSystem: Bool { system ?? false }

    public struct Section: Codable, Hashable, Identifiable, Sendable {
        public var title: String?
        public var entries: [ListLine]
        public var id: String { title ?? "" }
    }

    public struct Checked: Codable, Hashable, Identifiable, Sendable {
        /// One of Second Brain's: put it back with `setDone(_, false)`.
        public var itemId: String?
        /// One of your own reminders (no `itemId`): put it back with `appleDone(_:done: false)`. Brain ≥ 0.32.
        public var appleId: String?
        public var title: String
        public var at: String?
        /// Ticked today by the brain's clock ("In Cart"); false = before ("Bought Earlier"). nil = older
        /// brain. Brain ≥ 0.32.
        public var today: Bool?
        public var id: String { (itemId ?? appleId ?? "") + title }
        enum CodingKeys: String, CodingKey { case itemId = "item_id", appleId = "apple_id", title, at, today }
    }
}

/// POST /api/v1/lists/mine/{name}/items
public struct ListAddReply: Codable, Hashable, Sendable {
    public var ok: Bool
    /// "merged" when something like it was already on the list (nothing added).
    public var status: String?
    public var existing: ListLine?
    public var aisle: String?
    public var merged: Bool { status == "merged" }
}

/// GET /api/v1/lists/saved/{key}
public struct SavedCards: Codable, Hashable, Sendable {
    public var key: String
    public var label: String
    public var cards: [SavedCard]
    /// False for facts about people: no ring, no heart, no groups. nil = older brain. Brain ≥ 0.32.
    public var tracksStatus: Bool?

    public var hasStatus: Bool { tracksStatus ?? (key != "about_person") }

    enum CodingKeys: String, CodingKey { case key, label, cards, tracksStatus = "tracks_status" }
}

public struct SavedCard: Codable, Hashable, Identifiable, Sendable {
    public var itemId: String
    public var title: String
    public var url: String?
    public var image: String?
    public var site: String?
    public var linkTitle: String?
    /// Who sent it.
    public var who: String?
    /// Who it is about or for (a gift idea's "For Sarah").
    public var person: String?
    /// The message, cut by the brain at 140 characters: for the sheet. A row shows `rowQuote`.
    public var quote: String?
    public var at: String?
    /// want | done | loved
    public var status: String
    public var notes: String?
    /// `who` and `person` as people, with a photo and the key of their page; nil = not one of your people
    /// (or an older brain). Brain ≥ 0.32.
    public var whoRef: PersonRef?
    public var personRef: PersonRef?
    /// The opening sentence or sentences of the message, links removed, 70 characters at most; nil when
    /// the first sentence is longer. Brain ≥ 0.32.
    public var quoteShort: String?
    /// Its collection's key and label (search results name the collection). Brain ≥ 0.32.
    public var collection: String?
    public var collectionLabel: String?
    public var id: String { itemId }

    /// The most a row's quote may hold: two lines of the text column.
    public static let rowQuoteLimit = 70

    /// The quote a row shows, whole or not at all. From an older brain: `quote` with its links removed,
    /// when 70 characters or fewer remain.
    public var rowQuote: String? {
        if let q = quoteShort?.trimmingCharacters(in: .whitespaces), !q.isEmpty { return q }
        guard let quote else { return nil }
        let plain = quote.replacingOccurrences(of: #"(?:https?://|www\.)\S+"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .split(separator: " ").joined(separator: " ")
        return plain.isEmpty || plain.count > Self.rowQuoteLimit ? nil : plain
    }

    enum CodingKeys: String, CodingKey {
        case itemId = "item_id", title, url, image, site, linkTitle = "link_title", who, person, quote, at, status, notes
        case whoRef = "who_ref", personRef = "person_ref", quoteShort = "quote_short"
        case collection, collectionLabel = "collection_label"
    }
}

/// GET /api/v1/lists/all (brain ≥ 0.32): everything open in one payload. Each client keeps it and searches
/// it on the device, by title, person, list, note and link.
public struct ListsAll: Codable, Hashable, Sendable {
    /// Every open to-do, Second Brain's and your own reminders, soonest first.
    public var entries: [ListLine]
    /// Every saved thing, each with its `collection` and `collectionLabel`.
    public var saved: [SavedCard]
    /// Second Brain's events ("Calendar").
    public var events: [Item]
    /// What is waiting for review ("To Review").
    public var review: [Item]

    enum CodingKeys: String, CodingKey { case entries, saved, events, review }

    public init(entries: [ListLine] = [], saved: [SavedCard] = [], events: [Item] = [], review: [Item] = []) {
        self.entries = entries; self.saved = saved; self.events = events; self.review = review
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entries = try c.lenient(.entries, [])
        saved = try c.lenient(.saved, [])
        events = try c.lenient(.events, [])
        review = try c.lenient(.review, [])
    }
}

/// PUT /api/v1/lists/mine/{name}: how the list stands after the change. Brain ≥ 0.32 sends `shopping`.
public struct ListSettingReply: Codable, Hashable, Sendable {
    public var ok: Bool?
    public var hidden: Bool?
    /// What the list is now: your choice, or the brain's guess from its name after nil.
    public var shopping: Bool?
}

/// PUT /api/v1/lists/order (brain ≥ 0.32)
public struct ListOrderReply: Codable, Hashable, Sendable {
    public var ok: Bool?
    /// The order as stored (shopping lists still come first on the home).
    public var names: [String]?
}
