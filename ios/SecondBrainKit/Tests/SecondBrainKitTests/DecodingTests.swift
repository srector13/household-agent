import Foundation
import XCTest
@testable import SecondBrainKit

/// Decodes real responses saved by the brain's tests (brain/tests/test_api_v1.py, WRITE_FIXTURES=1),
/// so a change on either side that breaks the app fails here.
extension XCTestCase {
    /// A saved brain response (every test class can use them).
    func fixture<T: Decodable>(_ name: String, as: T.Type = T.self) throws -> T {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try BrainAPI.decoder.decode(T.self, from: Data(contentsOf: url))
    }
}

final class DecodingTests: XCTestCase {

    func testInfoAndHome() throws {
        let info: Info = try fixture("info")
        XCTAssertEqual(info.appName, "Second Brain")
        XCTAssertEqual(info.reviewCount, 1)
        let home: Home = try fixture("home")
        XCTAssertEqual(home.picks.first?.title, "Call the plumber")
        XCTAssertEqual(home.picks.first?.firstStep, "Find the card")
        XCTAssertEqual(home.attention.reviews.first?.titles, ["Maybe paint the fence"])
        XCTAssertTrue(home.agenda.contains { $0.external && $0.title == "Dentist" })
        XCTAssertFalse(home.recent.isEmpty)
    }

    func testTimelineAndSources() throws {
        let t: Timeline = try fixture("timeline")
        XCTAssertTrue(t.isToday)
        XCTAssertEqual(t.week.count, 7)
        XCTAssertNotNil(t.nowDate)
        let banner = try XCTUnwrap(t.banner)
        XCTAssertEqual(banner.count, 1)
        XCTAssertTrue(banner.entry.event.text.hasPrefix("maybe get the plumber"))
        let carried = t.entries.filter(\.carried)
        XCTAssertTrue(carried.contains { $0.ours && $0.person?.photo != nil })
        XCTAssertTrue(carried.contains { !$0.ours && $0.appleId == "R-late" && $0.late })
        let swim = try XCTUnwrap(t.entries.first { $0.title == "Early swim" })
        XCTAssertTrue(swim.isEvent && swim.past && !swim.ours)
        XCTAssertEqual(swim.color, "#0A7AFF")
        XCTAssertNotNil(swim.startDate)
        XCTAssertNotNil(swim.endDate)
        XCTAssertTrue(t.entries.allSatisfy { $0.atDate != nil })

        let s: Sources = try fixture("sources")
        XCTAssertEqual(s.calendars.first?.name, "Family")
        XCTAssertTrue(s.calendars.first?.ours ?? false)
        XCTAssertEqual(s.calendars.first?.kind, "calendar")
        let groceries = try XCTUnwrap(s.lists.first { $0.name == "Groceries" })
        XCTAssertEqual(groceries.id, "list:Groceries")
        XCTAssertFalse(groceries.ours)
        XCTAssertTrue(groceries.shown)
    }

    func testProposalKnowsItsCollection() throws {
        let json = ##"{"command_id":"c1","op":"create_reminder","title":"Lego Titanic","due":null,"due_time":null,"start":null,"all_day":false,"list":"🎁 Gift ideas","collection":"Gift ideas","collection_key":"gift_ideas","person":"Wife","summary":null}"##
        let p = try BrainAPI.decoder.decode(Proposal.self, from: Data(json.utf8))
        XCTAssertTrue(p.isGiftIdea && p.isSaved)
        XCTAssertEqual(p.person, "Wife")
        let old = ##"{"command_id":"c2","op":"create_reminder","title":"Milk","all_day":false}"##
        XCTAssertFalse(try BrainAPI.decoder.decode(Proposal.self, from: Data(old.utf8)).isSaved)
    }

    func testMailAccounts() throws {
        let json = ##"{"enabled":true,"accounts":[{"id":"me-me-com","name":"iCloud","provider":"icloud","username":"me@me.com","host":"imap.mail.me.com","port":993,"folders":["INBOX"],"enabled":true,"has_password":true,"state":"idle","error":null}],"read_all":true,"skip_marketing":true,"allow_senders":["*@school.org"],"block_senders":["linkedin.com"],"skipped":[{"at":"2026-11-29T10:00:00+00:00","sender":"news@shop.com","subject":"New arrivals","reason":"newsletter or marketing","account":"iCloud"}],"providers":[]}"##
        let m = try BrainAPI.decoder.decode(MailSettings.self, from: Data(json.utf8))
        XCTAssertEqual(m.accounts.first?.provider, "icloud")
        XCTAssertTrue(m.accounts.first?.hasPassword ?? false)
        XCTAssertTrue(m.readAll && m.skipMarketing)
        XCTAssertEqual(m.blockSenders, ["linkedin.com"])
        XCTAssertEqual(m.skipped.first?.reason, "newsletter or marketing")
        let info: Info = try fixture("info")
        XCTAssertEqual(info.apns, false)
    }

    func testAskAndProfile() throws {
        let a: AskAnswer = try fixture("ask")
        XCTAssertTrue(a.ok)
        XCTAssertEqual(a.answer, "Her ring size is 6.")
        XCTAssertEqual(a.sources.first?.title, "Ring size 6")
        XCTAssertEqual(a.sources.first?.kind, "item")
        XCTAssertEqual(a.sources.first?.person, "Wife")
        let p = try BrainAPI.decoder.decode(Profile.self, from: Data(#"{"name":"Steve","photo":"/avatars/pp-1.jpg?v=a"}"#.utf8))
        XCTAssertEqual(p.name, "Steve")
        let empty = try BrainAPI.decoder.decode(Profile.self, from: Data(#"{"name":null,"photo":null}"#.utf8))
        XCTAssertNil(empty.name)
        let info: Info = try fixture("info")
        XCTAssertNotNil(info.me)
    }

    func testRepeatAndSteps() throws {
        let s: Item = try fixture("item_steps")
        XCTAssertEqual(s.steps, ["Sweep", "Sort shelves"])
        XCTAssertEqual(s.stepsDone, [1])
        let r: Item = try fixture("item_repeat")
        XCTAssertEqual(r.repeatRule, RepeatRule(freq: "weekly", interval: 1))
        XCTAssertEqual(r.repeatRule?.label, "Every week")
        XCTAssertEqual(RepeatRule(freq: "monthly", interval: 3).label, "Every 3 months")
        let page: ItemsPage = try fixture("items_todos")
        XCTAssertTrue(page.items.allSatisfy { $0.repeatRule == nil || $0.repeatRule?.interval ?? 0 >= 1 })
        let old = ##"{"freq":"daily"}"##
        XCTAssertEqual(try BrainAPI.decoder.decode(RepeatRule.self, from: Data(old.utf8)).interval, 1)
    }

    func testShortTitles() throws {
        let json = ##"{"id":"item:1","kind":"reminder","title":"Check rattling noise in the car","short_title":"Car rattling noise"}"##
        let e = try BrainAPI.decoder.decode(TimelineEntry.self, from: Data(json.utf8))
        XCTAssertEqual(e.shortTitle, "Car rattling noise")
        XCTAssertEqual(e.titleForms, ["Check rattling noise in the car", "Car rattling noise"])   // older brain: no tiny
        let old = try BrainAPI.decoder.decode(TimelineEntry.self, from: Data(##"{"id":"x","title":"Milk"}"##.utf8))
        XCTAssertNil(old.shortTitle)
        XCTAssertEqual(old.titleForms, ["Milk"])
        let v2 = ##"{"id":"i","title":"Call the plumber about the sink","short_title":"Call plumber re: sink","tiny_title":"Plumber sink"}"##
        let t = try BrainAPI.decoder.decode(TimelineEntry.self, from: Data(v2.utf8))
        XCTAssertEqual(t.titleForms, ["Call the plumber about the sink", "Call plumber re: sink", "Plumber sink"])
        XCTAssertEqual(TitleForms.of("Soccer practice", nil, "Soccer"), ["Soccer practice", "Soccer"])
    }

    func testCalendarDuplicates() throws {
        let json = ##"{"id":"item:1","kind":"event","title":"Luca's haircut","also_on":["Family"]}"##
        let e = try BrainAPI.decoder.decode(TimelineEntry.self, from: Data(json.utf8))
        XCTAssertEqual(e.alsoOnText, "Also on Family")
        let old = try BrainAPI.decoder.decode(TimelineEntry.self, from: Data(##"{"id":"x","title":"Milk"}"##.utf8))
        XCTAssertNil(old.alsoOnText)
        let s: Sources = try fixture("sources")
        XCTAssertEqual(s.hideDuplicates, true)
    }

    func testConnectorAndModelPerMessage() throws {
        let c: ConnectorStatus = try fixture("connector")
        XCTAssertTrue(c.enabled)
        XCTAssertTrue(c.url?.contains("/mcp/") ?? false)
        XCTAssertEqual(c.tools.first, "What's on my day")
        XCTAssertEqual(c.lastTool, "complete_todo")
        let e: EventDetail = try fixture("event")
        XCTAssertEqual(e.readBy?.text, "qwen · no thinking")
        let a: Activity = try fixture("activity")
        XCTAssertEqual(a.failedReads, 0)
    }

    func testTodayTodosHoldEveryReminder() throws {
        let w: WidgetData = try fixture("widget")
        let titles = w.todayTodos.map(\.title)
        XCTAssertTrue(titles.contains { $0.hasPrefix("Take out the trash") }, "\(titles)")
        XCTAssertTrue(w.todayTodos.first?.late ?? false)
        XCTAssertEqual(Set(titles).count, titles.count, "no reminder twice")
        // An older brain: timed reminders only in schedule — merged in after the overdue ones.
        var old = w
        old.todos = w.todos.filter { $0.dueTime == nil || $0.late }
        let merged = old.todayTodos.map(\.title)
        XCTAssertTrue(merged.contains { $0.hasPrefix("Take out the trash") }, "\(merged)")
        XCTAssertFalse(old.todayTodos.contains { $0.isEvent })
    }

    func testAppBuild() throws {
        let b: AppBuild = try fixture("app_build")
        XCTAssertTrue(b.available)
        XCTAssertEqual(b.version, "1.0.40")
        XCTAssertTrue(b.installUrl?.hasPrefix("itms-services://") ?? false)
        XCTAssertTrue(b.isNewer(than: "1.0.9"))
        XCTAssertFalse(b.isNewer(than: "1.0.40"))
        let off = ##"{"available":false,"problem":"not_set_up","install_url":null}"##
        let o = try BrainAPI.decoder.decode(AppBuild.self, from: Data(off.utf8))
        XCTAssertEqual(o.problem, "not_set_up")
        XCTAssertFalse(o.isNewer(than: "1.0.1"))
    }

    func testModelSettings() throws {
        let m: ModelSettings = try fixture("llm")
        XCTAssertEqual(m.model, "Glimmer")
        XCTAssertEqual(m.thinking, "low")
        XCTAssertEqual(ModelSettings.label(m.thinking), "Low")
        XCTAssertEqual(m.modelFound, true)
        XCTAssertTrue(m.choices.contains("qwen3-32b"))
        let down = ##"{"model":"qwen","thinking":"off","levels":["off"],"models":[],"reachable":false,"model_found":null,"latency_ms":null,"error":"refused"}"##
        let d = try BrainAPI.decoder.decode(ModelSettings.self, from: Data(down.utf8))
        XCTAssertFalse(d.reachable)
        XCTAssertEqual(d.choices, ["qwen"])
    }

    func testPeopleV2() throws {
        let home: PeopleList = try fixture("people_v2")
        let wife = try XCTUnwrap(home.people.first { $0.label == "Wife" })
        XCTAssertEqual(wife.section, "family")
        XCTAssertEqual(wife.nextDate?.label, "Birthday")
        XCTAssertEqual(wife.nextDate?.days, 5)
        XCTAssertEqual(wife.nextDate?.whenText, "in 5 days")
        XCTAssertEqual(home.attention?.first?.kind, "date")
        XCTAssertTrue(home.attention?.first?.nudgeId?.hasPrefix("date:") ?? false)   // brain ≥ 0.25
        XCTAssertEqual(home.sections?.first?.key, "family")
        let reply = try BrainAPI.decoder.decode(NudgeReply.self, from: Data(##"{"ok":true,"id":"checkin:mom","hidden_until":"2026-12-29"}"##.utf8))
        XCTAssertEqual(reply.hiddenUntil, "2026-12-29")
        let oldAttention = ##"{"kind":"checkin","key":"k","label":"Mom","title":"Call Mom?"}"##
        let a = try BrainAPI.decoder.decode(PeopleAttention.self, from: Data(oldAttention.utf8))
        XCTAssertNil(a.nudgeId)
        XCTAssertEqual(a.id, "checkin:k:Call Mom?")
        let p: PersonDetail = try fixture("person_v2")
        XCTAssertEqual(p.dates?.first?.label, "Birthday")
        XCTAssertEqual(p.comingUp?.first?.kind, "date")
        XCTAssertFalse(p.timeline?.isEmpty ?? true)
        XCTAssertNotNil(p.giftsGiven)
        // older brains: the v2 fields are just missing
        let oldJSON = """
        {"person": {"key": "k", "label": "Nick", "handle": null, "group": false, "photo": null, "contact_name": null,
                    "mentioned": false, "last": null, "promises": 0, "waiting": 0, "gifts": 0, "facts": 0, "todos": 0},
         "promises": [], "waiting": [], "todos": [], "gifts": [], "facts": [], "other": [], "done": [], "messages": []}
        """
        let old = try BrainAPI.decoder.decode(PersonDetail.self, from: Data(oldJSON.utf8))
        XCTAssertNil(old.timeline)
        XCTAssertNil(old.person.section)
    }

    func testListsV2() throws {
        let home: ListsHome = try fixture("lists_v2")
        XCTAssertEqual(home.smart.map(\.key), ["today", "upcoming", "waiting", "someday"])
        XCTAssertEqual(home.mine.first?.name, "Groceries")
        XCTAssertTrue(home.mine.first?.shopping ?? false)
        XCTAssertTrue(home.saved.contains { $0.key == "gift_ideas" })
        let d: ListDetail = try fixture("list_detail")
        XCTAssertTrue(d.shopping)
        XCTAssertEqual(d.sections.first?.entries.first?.aisle, d.sections.first?.title)
        XCTAssertFalse(d.aisles.isEmpty)
        let line = try XCTUnwrap(d.sections.flatMap(\.entries).first { $0.entry.title == "Milk" })
        XCTAssertEqual(line.list, "Groceries")
        XCTAssertEqual(line.entry.appleId, "R-milk")
        let s: SavedCards = try fixture("saved_cards")
        XCTAssertEqual(s.cards.first?.site, "FX")
        XCTAssertEqual(s.cards.first?.who, "Wife")
        XCTAssertEqual(s.cards.first?.status, "want")
    }

    func testPlanCards() throws {
        let p: PlanCards = try fixture("plan")
        XCTAssertFalse(p.cards.isEmpty)
        XCTAssertTrue(p.cards.contains { $0.entry.title.hasPrefix("Call the plumber") })
        XCTAssertTrue(p.cards.allSatisfy { !$0.suggestLabel.isEmpty })
    }

    func testLearningPending() throws {
        let l: Learning = try fixture("learning_pending")
        XCTAssertEqual(l.pending.count, 2)
        XCTAssertEqual(l.pending[0].kind, "lesson")
        XCTAssertEqual(l.pending[1].kind, "person")
        XCTAssertEqual(l.pending[1].field, "relationship")
        XCTAssertEqual(l.pending[1].person?.label, "Wife")
        let done: Learning = try fixture("learning")
        XCTAssertTrue(done.pending.isEmpty)
    }

    func testWidgetFaded() throws {
        let w: WidgetData = try fixture("widget-faded")
        XCTAssertEqual(w.counts.faded, 1)
        XCTAssertEqual(w.faded.first?.faded, true)
        XCTAssertTrue(w.faded.first?.title.hasPrefix("Save big boxes") ?? false)
        XCTAssertEqual(w.todoTotal, w.todos.count + 1)
        XCTAssertFalse(w.todos.contains { $0.faded })
    }

    func testWeekWidget() throws {
        let w: WeekWidgetData = try fixture("widget-week")
        XCTAssertEqual(w.days.count, 7)
        XCTAssertTrue(w.days[2].entries.contains { $0.title.hasPrefix("Pick up the cake") })
    }

    func testWidget() throws {
        let w: WidgetData = try fixture("widget")
        XCTAssertFalse(w.todos.isEmpty)
        XCTAssertTrue(w.todos.first?.late ?? false)
        XCTAssertTrue(w.todos.contains { $0.ours && $0.due == nil })
        XCTAssertTrue(w.schedule.contains { $0.dueTime != nil })
        XCTAssertEqual(w.counts.todos, w.todos.count)
        let empty = try BrainAPI.decoder.decode(WidgetData.self, from: Data(#"{"date":"2026-11-28"}"#.utf8))
        XCTAssertTrue(empty.todos.isEmpty && empty.next == nil)
    }

    func testWeather() throws {
        let w: WeatherInfo = try fixture("weather")
        XCTAssertTrue(w.enabled)
        XCTAssertEqual(w.home, WeatherHome(lat: 39.05, lon: -95.68, label: "Home"))
        XCTAssertNotNil(w.updatedDate)
        XCTAssertEqual(w.days.count, 7)
        XCTAssertEqual(w.days[0].high, 61)
        XCTAssertEqual(w.days[2].rainPct, 80)
        XCTAssertEqual(w.days[2].summary, "Rain")
        let s = try XCTUnwrap(w.suggestions.first)
        XCTAssertEqual(s.title, "Mow the lawn")
        XCTAssertEqual(s.appleId, "R-mow")
        XCTAssertNil(s.itemId)
        XCTAssertTrue(s.reason.hasPrefix("Rain 80% "))
        XCTAssertEqual(s.suggestReason, "Tomorrow — dry, 61°")
        XCTAssertEqual(s.id, s.id.trimmingCharacters(in: .whitespaces))
        XCTAssertFalse(s.suggestDue.isEmpty)

        let t: Timeline = try fixture("timeline_weather")
        XCTAssertEqual(t.entries.first { $0.title == "Soccer practice" }?.weather, "80% rain at 5 PM")
        XCTAssertNil(t.entries.first { $0.title == "Dentist" }?.weather)
        XCTAssertEqual(t.weatherSuggestions.map(\.id), [s.id])

        // older brains: no weather anywhere
        let old: Timeline = try fixture("timeline")
        XCTAssertTrue(old.weatherSuggestions.isEmpty || old.weatherSuggestions.allSatisfy { !$0.title.isEmpty })
        XCTAssertTrue(old.entries.allSatisfy { $0.weather == nil })
        let bare = try BrainAPI.decoder.decode(WeatherInfo.self, from: Data(#"{"home":null,"days":[{"date":"2026-12-02"}]}"#.utf8))
        XCTAssertNil(bare.home)
        XCTAssertEqual(bare.days.first?.rainPct, 0)
        XCTAssertTrue(bare.suggestions.isEmpty)
    }

    func testTimelineIsLenient() throws {
        let json = ##"{"date":"2026-11-28","entries":[{"id":"item:x","title":"Milk"}]}"##
        let t = try BrainAPI.decoder.decode(Timeline.self, from: Data(json.utf8))
        XCTAssertEqual(t.today, "2026-11-28")
        XCTAssertNil(t.banner)
        XCTAssertEqual(t.entries.first?.kind, "reminder")
        XCTAssertFalse(t.entries.first?.done ?? true)
    }

    func testNextUpDecodesTheInKey() throws {
        let json = ##"{"kind":"event","title":"Dentist","at":"2026-11-22T09:00:00-06:00","end":null,"ongoing":false,"in":"in 25 min","where":"Home","event_id":null,"item_id":null,"color":"#34C759"}"##
        let n = try BrainAPI.decoder.decode(Home.NextUp.self, from: Data(json.utf8))
        XCTAssertEqual(n.inLabel, "in 25 min")
        XCTAssertEqual(n.where, "Home")
    }

    func testOtherScreens() throws {
        let today: Today = try fixture("today")
        XCTAssertEqual(today.picks.count, 1)
        let people: PeopleList = try fixture("people")
        XCTAssertTrue(people.people.contains { $0.contactName == "Sarah Smith" && $0.photo != nil })
        let person: PersonDetail = try fixture("person")
        XCTAssertEqual(person.gifts.first?.url, "https://example.com/k")
        XCTAssertFalse(person.messages.isEmpty)
        let todos: ItemsPage = try fixture("items_todos")
        XCTAssertTrue(todos.items.contains { $0.title == "Call the plumber" && $0.dueTime == "15:00" })
        XCTAssertNotNil(todos.items.first?.log)
        let cols: ItemsPage = try fixture("items_collections")
        XCTAssertEqual(cols.groups.first?.people.first?.items.first?.title, "Kindle")
        _ = try fixture("items_history", as: ItemsPage.self)
        let review: ReviewList = try fixture("review")
        XCTAssertEqual(review.items.first?.proposals.first?.title, "Maybe paint the fence")
        let activity: Activity = try fixture("activity")
        XCTAssertEqual(activity.events.count, 3)
        let event: EventDetail = try fixture("event")
        XCTAssertTrue(event.can.undo)
        XCTAssertEqual(event.trace.first?.label, "Received")
        let system: SystemStatus = try fixture("system")
        XCTAssertEqual(system.funnel["received"], 3)
        XCTAssertFalse(system.daily.isEmpty)
        let weekly: Weekly = try fixture("weekly")
        XCTAssertTrue(weekly.cards.isEmpty)
        let feed: NotificationFeed = try fixture("notifications")
        XCTAssertEqual(feed.items.last?.url, "/review")
        let settings: SettingsSnapshot = try fixture("settings")
        XCTAssertEqual(settings.values["daily.weekly_day"]?.string, "sun")
        XCTAssertNotNil(settings.values["watch.imessage.allow"]?.array?.first?["label"])
    }

    func testWeeklyCardShape() throws {
        let json = #"{"cards":[{"item_id":"itm_1","title":"Fix the fence","kind":"reminder","category":"todo","person":"Wife","why":"no date · added 10 days ago","rank":1,"due":null,"age":10,"quote":"the fence is falling","from_me":false}],"last":{"at":"2026-11-15T23:00:00+00:00","counts":{"keep":1}},"due":true}"#
        let w = try BrainAPI.decoder.decode(Weekly.self, from: Data(json.utf8))
        XCTAssertEqual(w.cards.first?.age, 10)
        XCTAssertEqual(w.last?.counts["keep"], 1)
    }

    func testFocusShape() throws {
        let json = #"{"ok":true,"item_id":"itm_1","title":"Call the plumber","kind":"reminder","status":"active","category":"todo","person":"Wife","first_step":"Find the card","steps":["Find the number","Call"],"context":"The sink leaks","due":"2026-11-22","url":null,"timer":{"item_id":"itm_1","title":"Call the plumber","minutes":10,"ends_at":"2026-11-22T03:24:05.719+00:00","started_at":"2026-11-22T03:14:05.719+00:00"},"next":{"item_id":"itm_2","title":"Buy stamps","why":"up next"}}"#
        let f = try BrainAPI.decoder.decode(FocusDetail.self, from: Data(json.utf8))
        XCTAssertEqual(f.timer?.minutes, 10)
        XCTAssertNotNil(BrainDate.parse(f.timer?.endsAt))
        XCTAssertEqual(f.next?.title, "Buy stamps")
    }
}

final class HelperTests: XCTestCase {
    func testDates() throws {
        let a = try XCTUnwrap(BrainDate.parse("2026-11-21T21:14:05.737999-06:00"))
        let b = try XCTUnwrap(BrainDate.parse("2026-11-22T03:14:05+00:00"))
        XCTAssertEqual(a.timeIntervalSince(b), 0, accuracy: 1)
        XCTAssertNotNil(BrainDate.parse("2026-11-22T03:14:05.719+00:00"))
        XCTAssertNotNil(BrainDate.parse("2026-11-24T14:00"))
        XCTAssertEqual(BrainDate.dayString(try XCTUnwrap(BrainDate.parse("2026-11-24"))), "2026-11-24")
        XCTAssertEqual(BrainDate.clock("15:00"), "3:00 PM")
        let now = try XCTUnwrap(BrainDate.parse("2026-11-24T10:00"))
        XCTAssertEqual(BrainDate.due("2026-11-25", "09:30", now: now), "Tomorrow, 9:30 AM")
        XCTAssertEqual(BrainDate.due("2026-11-24", nil, now: now), "Today")
        XCTAssertEqual(BrainDate.ago("2026-11-24T09:55", now: now), "5 min ago")
        XCTAssertNil(BrainDate.parse("soon"))
    }

    func testLearning() throws {
        let l: Learning = try fixture("learning")
        XCTAssertTrue(l.enabled)
        XCTAssertEqual(l.time, "03:00")
        XCTAssertNotNil(l.lastRun)
        XCTAssertEqual(l.lessons.count, 2)
        XCTAssertTrue(l.lessons.contains { $0.isYours && $0.text == "Put school stuff on the Kids list." })
        let night = try XCTUnwrap(l.learnedLast)
        XCTAssertEqual(night.lessonsAdded.first?.text, "Untimed chores from Wife are for the evening.")
        XCTAssertEqual(night.lessonsAdded.first?.seen, 1)          // {id, text} only: lenient
        XCTAssertEqual(night.profiles.first?.label, "Wife")
        XCTAssertEqual(night.profiles.first?.changes, ["Wife is your wife"])
        XCTAssertEqual(night.count, 2)
        XCTAssertNil(l.error)

        let person: PersonDetail = try fixture("person")
        let p = try XCTUnwrap(person.profile)
        XCTAssertEqual(p.relationship, "wife")
        XCTAssertEqual(p.giftLikes, ["insulated water bottles"])
        XCTAssertTrue(p.alsoCalled.contains("Mom (by Emma)"))
        XCTAssertTrue(p.isPinned("summary"))
        XCTAssertFalse(p.isPinned("gift_likes"))
        XCTAssertFalse(p.isEmpty)

        let info: Info = try fixture("info")
        XCTAssertNil(info.learned)
        let badge = ##"{"app_name":"Second Brain","version":"0.18.0","timezone":"America/Chicago","now":"2026-12-02T08:00:00-06:00","badge":0,"review_count":0,"agent_online":true,"llm_ok":true,"public_url":null,"morning_time":"07:30","evening_time":"20:30","learned":{"count":3,"at":"2026-12-02T09:00:00+00:00"}}"##
        XCTAssertEqual(try BrainAPI.decoder.decode(Info.self, from: Data(badge.utf8)).learned?.count, 3)

        // older/partial shapes decode
        let bare = try BrainAPI.decoder.decode(Learning.self, from: Data(#"{"lessons":[{"id":"L1","text":"x"}],"learned_last":{"at":"2026-12-02T09:00:00+00:00"},"error":"couldn't reach your model"}"#.utf8))
        XCTAssertEqual(bare.lessons.first?.source, "night")
        XCTAssertEqual(bare.learnedLast?.count, 0)
        XCTAssertEqual(bare.error, "couldn't reach your model")
        let empty = try BrainAPI.decoder.decode(PersonProfile.self, from: Data(#"{"relationship":null}"#.utf8))
        XCTAssertTrue(empty.isEmpty && empty.pinned.isEmpty)
    }

    func testServerConfig() throws {
        XCTAssertEqual(ServerConfig.parse("brain:8080")?.baseURL.absoluteString, "http://brain:8080")
        XCTAssertEqual(ServerConfig.parse(" https://b.tail1234.ts.net/ ")?.baseURL.absoluteString, "https://b.tail1234.ts.net")
        XCTAssertNil(ServerConfig.parse("ftp://x"))
        XCTAssertNil(ServerConfig.parse(""))
        XCTAssertNil(ServerConfig.parse("brain:8080", password: "")?.password)
    }

    func testURLs() throws {
        let api = BrainAPI(config: ServerConfig(baseURL: URL(string: "https://b.ts.net/sb")!))
        XCTAssertEqual(try api.url("/api/v1/events/" + BrainAPI.seg("imessage:1")).absoluteString, "https://b.ts.net/sb/api/v1/events/imessage:1")
        XCTAssertEqual(BrainAPI.seg("E1/2026"), "E1%2F2026")
        XCTAssertEqual(try api.url("/avatars/k.jpg?v=abc").absoluteString, "https://b.ts.net/sb/avatars/k.jpg?v=abc")
        XCTAssertEqual(try api.url("/api/v1/activity", query: ["q": "eggs & milk", "status": nil]).absoluteString,
                       "https://b.ts.net/sb/api/v1/activity?q=eggs%20%26%20milk")
        let r = try BrainAPI(config: ServerConfig(baseURL: URL(string: "http://b:8080")!, password: "pw")).request("GET", "/x")
        XCTAssertEqual(r.value(forHTTPHeaderField: "Authorization"), "Basic " + Data("app:pw".utf8).base64EncodedString())
        XCTAssertEqual(r.value(forHTTPHeaderField: "X-Requested-With"), "fetch")
    }

    func testJSONValue() throws {
        let patch = JSONValue.nested("daily.weekly_day", "fri").merged(with: .nested("daily.weekly_time", "09:00"))
        let data = try JSONEncoder().encode(patch)
        let back = try JSONSerialization.jsonObject(with: data) as? [String: [String: String]]
        XCTAssertEqual(back?["daily"], ["weekly_day": "fri", "weekly_time": "09:00"])
        XCTAssertEqual(JSONValue.number(3).display, "3")
        XCTAssertEqual(String(data: try JSONEncoder().encode(JSONValue.number(3)), encoding: .utf8), "3")
    }
}
