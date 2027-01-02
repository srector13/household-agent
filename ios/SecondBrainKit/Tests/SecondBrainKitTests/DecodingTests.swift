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

    /// Brain 0.32: the review card gets a short form of the proposal's title and the reason in plain words.
    func testReviewCardFields() throws {
        let t: Timeline = try fixture("timeline")
        let entry = try XCTUnwrap(t.banner?.entry)
        let p = try XCTUnwrap(entry.proposals.first)
        XCTAssertEqual(p.title, "Call the plumber about the sink")
        XCTAssertEqual(p.shortTitle, "Call plumber re: sink")
        XCTAssertEqual(p.titleForms, ["Call the plumber about the sink", "Call plumber re: sink"])
        XCTAssertEqual(entry.reasonsText, "Not sure this is a to-do")
        XCTAssertEqual(entry.why, "Not sure this is a to-do")
        XCTAssertEqual(entry.reasons.first?.hasPrefix("confidence"), true)   // the planner's wording is still there

        let review: ReviewList = try fixture("review")
        let fence = try XCTUnwrap(review.items.first)
        XCTAssertEqual(fence.reasonsText, "The date is in the past")
        let fits = try XCTUnwrap(fence.proposals.first)
        XCTAssertNil(fits.shortTitle)
        XCTAssertEqual(fits.titleForms, ["Maybe paint the fence"])

        // an older brain sends neither: the card falls back to the reasons as they are
        let message = ##"{"id":"imessage:1","source":"imessage","from_me":false,"text":"maybe","received_at":"2026-12-26T14:12:00-06:00","status":"needs_review","status_label":"Needs review","actions":[]}"##
        let old = ##"{"event":\##(message),"proposals":[{"command_id":"c1","op":"create_reminder","title":"Call the plumber about the sink","all_day":false}],"reasons":["confidence 0.55 < 0.75"]}"##
        let e = try BrainAPI.decoder.decode(ReviewEntry.self, from: Data(old.utf8))
        XCTAssertNil(e.reasonsText)
        XCTAssertEqual(e.why, "Confidence 0.55 < 0.75")
        XCTAssertEqual(e.proposals.first?.titleForms, ["Call the plumber about the sink"])
        let quiet = ##"{"event":\##(message),"proposals":[],"reasons":[]}"##
        let nothing = try BrainAPI.decoder.decode(ReviewEntry.self, from: Data(quiet.utf8))
        XCTAssertNil(nothing.why)
    }

    /// Brain 0.32: the Move presets with no item (GET /api/v1/move-options), for your own reminders.
    func testMoveOptions() throws {
        let m: MoveOptions = try fixture("move_options")
        XCTAssertNil(m.dueTime)
        XCTAssertNotNil(BrainDate.parse(m.now))
        let tomorrow = try XCTUnwrap(m.option("tomorrow"))
        XCTAssertNotNil(BrainDate.day(tomorrow.due))
        XCTAssertNotNil(BrainDate.clock(tomorrow.dueTime))
        XCTAssertEqual(m.options.last?.key, "nextweek")
        XCTAssertNil(m.option("nope"))
        // a reminder with a time of its own keeps it
        let json = ##"{"due_time":"13:00","options":[{"key":"tomorrow","label":"Tomorrow","sub":"1:00 PM","due":"2026-12-27","due_time":"13:00"}]}"##
        let own = try BrainAPI.decoder.decode(MoveOptions.self, from: Data(json.utf8))
        XCTAssertEqual(own.dueTime, "13:00")
        XCTAssertNil(own.now)
        XCTAssertEqual(own.option("tomorrow")?.dueTime, "13:00")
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

    /// Brain 0.32: pins, what is open between you, call-backs and late promises, short questions.
    func testPeopleV3() throws {
        let home: PeopleList = try fixture("people_v3")
        let wife = try XCTUnwrap(home.people.first { $0.label == "Wife" })
        XCTAssertTrue(wife.isPinned)
        XCTAssertEqual(wife.pinOrder, 0)
        XCTAssertEqual(wife.betweenYou, 3)
        XCTAssertEqual(wife.relationship, "wife")
        XCTAssertEqual(wife.relationshipShort, "Wife")
        XCTAssertEqual(wife.sectionLabel, "Family")
        XCTAssertEqual(wife.whoCaption, "Wife")
        XCTAssertEqual(wife.canMessage, true)
        XCTAssertEqual(wife.canCall, true)
        let office = try XCTUnwrap(home.people.first { $0.label == "Dr. Lee's office" })
        XCTAssertFalse(office.isPinned)
        XCTAssertNil(office.pinOrder)
        XCTAssertEqual(office.betweenYou, 1)
        XCTAssertEqual(office.whoCaption, "Provider")
        XCTAssertEqual(office.canMessage, false)
        XCTAssertEqual(office.canCall, false)
        XCTAssertNil(office.lastTalked)      // a missed call is not talking

        let att = try XCTUnwrap(home.attention)
        XCTAssertEqual(att.map(\.kind), ["date", "callback", "reply", "promise", "waiting", "date", "checkin"])
        XCTAssertEqual(att.compactMap(\.rank), [0, 1, 2, 3, 4, 5, 6])
        let soon = att[0]
        XCTAssertEqual(soon.days, 1)
        XCTAssertEqual(soon.dateLabel, "Birthday")
        XCTAssertEqual(soon.giftCount, 1)
        XCTAssertNotNil(BrainDate.day(soon.on))
        let call = att[1]
        XCTAssertEqual(call.label, "Dr. Lee's office")
        XCTAssertEqual(call.handle, "+15552013000")
        XCTAssertEqual(call.canCall, true)
        XCTAssertEqual(call.canMessage, false)
        XCTAssertEqual(call.nudgeId, "callback:" + (call.itemId ?? "?"))
        XCTAssertTrue(call.eventId?.hasPrefix("call:") ?? false)
        XCTAssertNotNil(BrainDate.parse(call.at))
        XCTAssertEqual(call.itemTitle, "Call back Dr. Lee's office")
        XCTAssertEqual(call.symbol, "phone")
        let reply = att[2]
        XCTAssertEqual(reply.questionShort, "Can you get Emma from piano at 5?")
        XCTAssertEqual(reply.eventId, "imessage:q1")
        XCTAssertNotNil(BrainDate.parse(reply.at))
        XCTAssertEqual(reply.canMessage, true)
        let promise = att[3]
        XCTAssertEqual(promise.lateDays, 2)
        XCTAssertNotNil(BrainDate.day(promise.due))
        XCTAssertEqual(promise.nudgeId, "promise:" + (promise.itemId ?? "?"))
        XCTAssertEqual(promise.itemTitleForms, ["Send Wife the photos from the lake trip", "Send Wife photos lake"])
        XCTAssertEqual(promise.symbol, "checkmark.circle")
        let waiting = att[4]
        XCTAssertEqual(waiting.lateDays, 3)
        XCTAssertEqual(waiting.itemTitle, "Babysitter answer")
        XCTAssertNil(waiting.itemShortTitle)
        XCTAssertEqual(waiting.itemTitleForms, ["Babysitter answer"])
        XCTAssertEqual(att[5].days, 9)
        XCTAssertEqual(att[5].dateLabel, "Anniversary")
        let checkin = att[6]
        XCTAssertEqual(checkin.gapDays, 2)
        XCTAssertEqual(checkin.cadenceDays, 1)
        XCTAssertEqual(checkin.at, reply.at)   // when you last talked

        let pin: PinReply = try fixture("pin")
        XCTAssertTrue(pin.ok && pin.pinned)
        XCTAssertEqual(pin.pins?.count, 5)

        // older brains: none of it is there
        let oldPerson = ##"{"key":"k","label":"Nick","handle":null,"group":false,"photo":null,"contact_name":null,"mentioned":true,"last":null,"promises":0,"waiting":0,"gifts":0,"facts":0,"todos":0,"relationship":"brother-in-law","section":"family"}"##
        let nick = try BrainAPI.decoder.decode(Person.self, from: Data(oldPerson.utf8))
        XCTAssertFalse(nick.isPinned)
        XCTAssertNil(nick.pinOrder)
        XCTAssertNil(nick.betweenYou)
        XCTAssertNil(nick.whoCaption)
        XCTAssertNil(nick.canMessage)
        XCTAssertNil(nick.canCall)
        let oldAttention = ##"{"kind":"waiting","key":"k","label":"Nick","title":"Nick owes you: Invoice","subtitle":"2 days late","action":"Nudge","rank":1,"id":"waiting:itm_1"}"##
        let a = try BrainAPI.decoder.decode(PeopleAttention.self, from: Data(oldAttention.utf8))
        XCTAssertNil(a.itemId)
        XCTAssertNil(a.lateDays)
        XCTAssertNil(a.questionShort)
        XCTAssertNil(a.handle)
        XCTAssertEqual(a.itemTitleForms, ["Nick owes you: Invoice"])
        XCTAssertNil(try BrainAPI.decoder.decode(PinReply.self, from: Data(##"{"ok":true,"pinned":false}"##.utf8)).pins)

        XCTAssertEqual(TitleForms.capitalFirst("wife"), "Wife")
        XCTAssertEqual(TitleForms.capitalFirst("brother-in-law (Sarah’s brother)"), "Brother-in-law (Sarah’s brother)")
        XCTAssertEqual(TitleForms.capitalFirst("iPad repair guy"), "iPad repair guy")
        XCTAssertEqual(TitleForms.capitalFirst("Piano teacher"), "Piano teacher")
        XCTAssertEqual(TitleForms.capitalFirst(""), "")
    }

    /// Brain 0.32: a person's page says what is open, lists each thing once, and its history has pages.
    func testPersonV3() throws {
        let p: PersonDetail = try fixture("person_v3")
        XCTAssertEqual(p.person.betweenYou, 3)
        XCTAssertEqual(p.owesReply?.questionShort, "Can you get Emma from piano at 5?")
        XCTAssertEqual(p.openTodos?.map(\.title), ["Pay the water bill", "Pick up eggs", "Do our taxes"])
        XCTAssertEqual(p.todos.count, 4)                 // older apps: the event is still in here
        XCTAssertEqual(p.callbacks?.count, 0)
        XCTAssertEqual(p.timelineMore, false)
        XCTAssertEqual(p.gifts.first?.origin?.sender, "Wife")
        XCTAssertEqual(p.gifts.first?.origin?.fromMe, false)
        XCTAssertEqual(p.comingUp?.compactMap(\.dateLabel), ["Birthday", "Anniversary"])
        let dentist = try XCTUnwrap(p.comingUp?.first { $0.kind == "event" })
        XCTAssertEqual(dentist.days, 45)
        XCTAssertNotNil(dentist.itemId)
        XCTAssertEqual(dentist.allDay, false)
        XCTAssertEqual(dentist.color, "#FF9500")
        XCTAssertNil(dentist.dateLabel)
        XCTAssertNotNil(BrainDate.parse(dentist.on))

        let moments = try XCTUnwrap(p.timeline)
        let text = try XCTUnwrap(moments.first { $0.eventId == "imessage:q1" })
        XCTAssertEqual(text.kind, "message")
        XCTAssertEqual(text.preview, "Running late. Can you get Emma from piano at 5? 😊")
        XCTAssertEqual(text.status, "skipped")
        XCTAssertNil(text.sentBy)
        let event = try XCTUnwrap(moments.first { $0.kind == "event" })
        XCTAssertEqual(event.sentBy, "Wife")
        XCTAssertEqual(event.source, "imessage")
        XCTAssertEqual(event.allDay, false)
        XCTAssertNotNil(BrainDate.parse(event.start))
        XCTAssertEqual(moments.filter { $0.eventId == "imessage:t1" && $0.itemId != nil }.count, 4)
        let mine = try XCTUnwrap(moments.first { $0.kind == "added" && $0.eventId == "imessage:p1" })
        XCTAssertNil(mine.sentBy)                        // your own text

        let page: PersonTimeline = try fixture("person_timeline")
        XCTAssertTrue(page.more)
        XCTAssertEqual(page.timeline.filter { $0.eventId == "imessage:t1" }.count, 4)   // a text's things stay together
        XCTAssertNotNil(BrainDate.parse(page.timeline.last?.at))

        let office: PersonDetail = try fixture("person_callback")
        XCTAssertEqual(office.person.betweenYou, 1)
        let back = try XCTUnwrap(office.callbacks?.first)
        XCTAssertEqual(back.item.title, "Call back Dr. Lee's office")
        XCTAssertEqual(back.id, back.item.id)
        XCTAssertEqual(back.handle, "+15552013000")
        XCTAssertEqual(back.canCall, true)
        XCTAssertNotNil(BrainDate.parse(back.at))
        XCTAssertEqual(office.openTodos?.count, 0)
        XCTAssertEqual(office.timeline?.first?.source, "call")

        // older brains: the page and its pieces decode without any of it
        let oldJSON = """
        {"person": {"key": "k", "label": "Nick", "handle": null, "group": false, "photo": null, "contact_name": null,
                    "mentioned": false, "last": null, "promises": 0, "waiting": 0, "gifts": 0, "facts": 0, "todos": 0},
         "promises": [], "waiting": [], "todos": [], "gifts": [], "facts": [], "other": [], "done": [], "messages": [],
         "owes_reply": {"event_id": "imessage:1", "text": "Free Saturday?", "at": "2026-12-26T09:00:00-06:00"},
         "coming_up": [{"kind": "event", "title": "Dentist", "on": "2026-12-28T15:30:00-06:00", "days": 2,
                        "detail": "Mon 3:30 PM", "item_id": "itm_1"}],
         "timeline": [{"kind": "message", "title": "Free Saturday?", "at": "2026-12-26T09:00:00-06:00",
                       "event_id": "imessage:1", "item_id": null}]}
        """
        let old = try BrainAPI.decoder.decode(PersonDetail.self, from: Data(oldJSON.utf8))
        XCTAssertNil(old.openTodos)
        XCTAssertNil(old.callbacks)
        XCTAssertNil(old.timelineMore)
        XCTAssertEqual(old.owesReply?.text, "Free Saturday?")
        XCTAssertNil(old.owesReply?.questionShort)
        XCTAssertEqual(old.comingUp?.first?.itemId, "itm_1")   // sent since 0.24, decoded from 0.32
        XCTAssertNil(old.comingUp?.first?.allDay)
        XCTAssertNil(old.comingUp?.first?.color)
        XCTAssertNil(old.timeline?.first?.preview)
        XCTAssertNil(old.timeline?.first?.status)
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

    /// Brain 0.32: the Lists home says what is overdue and done today, keeps your order, and knows its own list.
    func testListsHomeV3() throws {
        let home: ListsHome = try fixture("lists_v2")
        let today = try XCTUnwrap(home.smart.first { $0.key == "today" })
        XCTAssertEqual(today.count, 3)
        XCTAssertEqual(today.overdue, 1)
        XCTAssertEqual(today.people?.count, 0)
        let waiting = try XCTUnwrap(home.smart.first { $0.key == "waiting" })
        XCTAssertEqual(waiting.people?.map(\.label), ["Wife"])
        XCTAssertNotNil(waiting.people?.first?.key)
        XCTAssertEqual(home.smart.first { $0.key == "someday" }?.count, 2)     // the groceries are not in it
        XCTAssertEqual(home.doneToday, 0)
        // shopping lists first, then A–Z (Work holds more than Household), Second Brain's own list hidden
        XCTAssertEqual(home.mine.map(\.name), ["Groceries", "Household", "Work", "⏳ Waiting on"])
        let own = try XCTUnwrap(home.mine.last)
        XCTAssertTrue(own.isSystem)
        XCTAssertTrue(own.hidden)
        XCTAssertEqual(own.displayName, "Waiting on")
        XCTAssertEqual(own.id, "⏳ Waiting on")                                 // the name is still the key
        XCTAssertEqual(home.mine.first?.system, false)
        XCTAssertEqual(home.mine.first?.displayName, "Groceries")
        XCTAssertEqual(home.saved.first { $0.key == "someday" }?.label, "Ideas")
        XCTAssertEqual(home.saved.first { $0.key == "places" }?.tracksStatus, true)
        XCTAssertEqual(home.saved.first { $0.key == "about_person" }?.tracksStatus, false)
        XCTAssertEqual(home.saved.first { $0.key == "about_person" }?.hasStatus, false)

        // older brains: none of it is there
        let oldJSON = ##"{"smart":[{"key":"today","title":"Today","count":2}],"mine":[{"name":"⏳ Waiting on","color":null,"count":1,"from_messages":1,"shopping":false,"hidden":false}],"saved":[{"key":"about_person","label":"Things to remember","count":1,"preview":["Loves fly fishing"]},{"key":"places","label":"Places to try","count":0,"preview":[]}]}"##
        let old = try BrainAPI.decoder.decode(ListsHome.self, from: Data(oldJSON.utf8))
        XCTAssertNil(old.doneToday)
        XCTAssertNil(old.smart[0].overdue)
        XCTAssertNil(old.smart[0].people)
        XCTAssertNil(old.mine[0].system)
        XCTAssertFalse(old.mine[0].isSystem)
        XCTAssertEqual(old.mine[0].displayName, "⏳ Waiting on")
        XCTAssertNil(old.saved[0].tracksStatus)
        XCTAssertFalse(old.saved[0].hasStatus)                                // the one key the app knows itself
        XCTAssertTrue(old.saved[1].hasStatus)

        let set = try BrainAPI.decoder.decode(ListSettingReply.self, from: Data(##"{"ok":true,"hidden":false,"shopping":true}"##.utf8))
        XCTAssertEqual(set.shopping, true)
        XCTAssertEqual(set.hidden, false)
        XCTAssertNil(try BrainAPI.decoder.decode(ListSettingReply.self, from: Data(##"{"ok":true,"hidden":true}"##.utf8)).shopping)
        let order = try BrainAPI.decoder.decode(ListOrderReply.self, from: Data(##"{"ok":true,"names":["Work","Household"]}"##.utf8))
        XCTAssertEqual(order.names, ["Work", "Household"])
    }

    /// Brain 0.32: your own ticked reminders are in a list's `checked` and in Completed.
    func testCheckedAndCompletedHoldYourOwnReminders() throws {
        let d: ListDetail = try fixture("list_checked")
        XCTAssertEqual(d.displayName, "Groceries")
        XCTAssertFalse(d.isSystem)
        XCTAssertEqual(d.checked.map(\.title), ["Bananas", "Milk"])            // newest first
        XCTAssertNotNil(d.checked[0].itemId)
        XCTAssertNil(d.checked[0].appleId)
        XCTAssertNil(d.checked[1].itemId)
        XCTAssertEqual(d.checked[1].appleId, "R-milk")
        XCTAssertEqual(d.checked.compactMap(\.today), [true, true])
        XCTAssertEqual(d.checked[1].id, "R-milkMilk")
        XCTAssertNotNil(BrainDate.parse(d.checked[1].at))

        let done: ItemsPage = try fixture("items_completed")
        XCTAssertEqual(done.items.map(\.title), ["Bananas", "Milk"])
        let milk = try XCTUnwrap(done.items.last)
        XCTAssertEqual(milk.id, "apple:R-milk")
        XCTAssertEqual(milk.appleId, "R-milk")
        XCTAssertTrue(milk.isDone)
        XCTAssertEqual(milk.list, "Groceries")
        XCTAssertNotNil(BrainDate.parse(milk.completedAt))
        XCTAssertEqual(milk.rowTitleForms, ["Milk"])
        XCTAssertNil(done.items.first?.appleId)                               // one of Second Brain's

        // older brains: a ticked row is always one of Second Brain's
        let oldJSON = ##"{"name":"Groceries","color":null,"shopping":true,"count":0,"hidden":false,"sections":[],"checked":[{"item_id":"itm_1","title":"Milk","at":"2026-12-26T09:00:00+00:00"}],"aisles":[]}"##
        let old = try BrainAPI.decoder.decode(ListDetail.self, from: Data(oldJSON.utf8))
        XCTAssertNil(old.title)
        XCTAssertNil(old.system)
        XCTAssertEqual(old.displayName, "Groceries")
        XCTAssertNil(old.checked[0].appleId)
        XCTAssertNil(old.checked[0].today)
        XCTAssertEqual(old.checked[0].id, "itm_1Milk")
        let history: ItemsPage = try fixture("items_history")
        XCTAssertTrue(history.items.allSatisfy { $0.appleId == nil })
    }

    /// Brain 0.32: GET /lists/all, what search runs over on the device.
    func testListsAll() throws {
        let all: ListsAll = try fixture("lists_all")
        XCTAssertEqual(all.entries.first?.entry.title, "Return library books")   // soonest first
        XCTAssertNil(all.entries.last?.entry.due)                               // no date last
        let milk = try XCTUnwrap(all.entries.first { $0.entry.title == "Milk" })
        XCTAssertEqual(milk.list, "Groceries")
        XCTAssertEqual(milk.entry.appleId, "R-milk")
        XCTAssertNil(milk.entry.itemId)
        XCTAssertNil(milk.fromLabel)
        let plumber = try XCTUnwrap(all.entries.first { $0.entry.title == "Call the plumber" })
        XCTAssertEqual(plumber.fromLabel, "Wife")
        XCTAssertEqual(plumber.notes, "Ask about the water heater")
        XCTAssertNil(plumber.url)
        // list entries carry the short forms: a row stops at the short one, a widget line goes on to the tiny one
        let reg = try XCTUnwrap(all.entries.first { $0.entry.title == "Renew car registration" })
        XCTAssertEqual(reg.rowTitleForms, ["Renew car registration", "Renew car"])
        let gutters = try XCTUnwrap(all.entries.first { $0.entry.title == "Clean the gutters" })
        XCTAssertEqual(gutters.rowTitleForms, ["Clean the gutters"])
        XCTAssertEqual(gutters.titleForms, ["Clean the gutters", "Gutters"])
        let place = try XCTUnwrap(all.saved.first)
        XCTAssertEqual(place.title, "Taqueria El Sol on Main St")
        XCTAssertEqual(place.collection, "places")
        XCTAssertEqual(place.collectionLabel, "Places to try")
        XCTAssertEqual(all.events.map(\.title), ["Piano lesson"])
        XCTAssertEqual(all.events.first?.kind, "event")
        XCTAssertEqual(all.review.first?.status, "proposed")
        XCTAssertEqual(all.review.first?.origin?.sender, "Wife")
        // an entry survives the device's own copy with its new fields
        let again = try BrainAPI.decoder.decode(ListLine.self, from: try JSONEncoder().encode(plumber))
        XCTAssertEqual(again, plumber)

        let empty = try BrainAPI.decoder.decode(ListsAll.self, from: Data("{}".utf8))
        XCTAssertTrue(empty.entries.isEmpty && empty.saved.isEmpty && empty.events.isEmpty && empty.review.isEmpty)
        let old = try BrainAPI.decoder.decode(ListLine.self, from: Data(##"{"id":"apple:R","title":"Milk","list":"Groceries"}"##.utf8))
        XCTAssertNil(old.notes)
        XCTAssertNil(old.url)
        XCTAssertEqual(old.rowTitleForms, ["Milk"])
    }

    /// Brain 0.32: saved things say who sent them and who they are for, and carry a quote that fits whole.
    func testSavedCardsV3() throws {
        let s: SavedCards = try fixture("saved_cards")
        XCTAssertEqual(s.tracksStatus, true)
        XCTAssertTrue(s.hasStatus)
        let bear = try XCTUnwrap(s.cards.first)
        XCTAssertEqual(bear.quoteShort, "You have to watch The Bear")
        XCTAssertEqual(bear.rowQuote, "You have to watch The Bear")           // the link is gone
        XCTAssertEqual(bear.whoRef?.label, "Wife")
        XCTAssertEqual(bear.personRef?.key, bear.whoRef?.key)
        XCTAssertEqual(bear.collection, "watch_read")
        XCTAssertEqual(bear.collectionLabel, "Watch & read")

        let facts: SavedCards = try fixture("saved_facts")
        XCTAssertEqual(facts.tracksStatus, false)
        XCTAssertFalse(facts.hasStatus)
        let fact = try XCTUnwrap(facts.cards.first)
        XCTAssertEqual(fact.personRef?.label, "Nick")                         // who the fact is about
        XCTAssertEqual(fact.whoRef?.label, "Wife")                            // who said it

        // older brains: the app strips links itself, and shows a quote only when it fits whole
        let oldJSON = ##"{"item_id":"itm_2","title":"Taqueria El Sol on Main St","url":"https://example.com/sol","image":null,"site":"example.com","link_title":null,"who":"Sarah","person":null,"quote":"We should try the new taco place on Main https://example.com/sol","at":null,"status":"want","notes":null}"##
        var old = try BrainAPI.decoder.decode(SavedCard.self, from: Data(oldJSON.utf8))
        XCTAssertNil(old.quoteShort)
        XCTAssertNil(old.whoRef)
        XCTAssertNil(old.personRef)
        XCTAssertNil(old.collection)
        XCTAssertEqual(old.rowQuote, "We should try the new taco place on Main")
        old.quote = String(repeating: "word ", count: 20)
        XCTAssertNil(old.rowQuote)                                            // 99 characters: not on the row
        old.quote = "https://example.com/only-a-link"
        XCTAssertNil(old.rowQuote)
        old.quote = nil
        XCTAssertNil(old.rowQuote)
        let page = try BrainAPI.decoder.decode(SavedCards.self, from: Data(##"{"key":"about_person","label":"Things to remember","cards":[]}"##.utf8))
        XCTAssertNil(page.tracksStatus)
        XCTAssertFalse(page.hasStatus)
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

    func testLearnedThingsCanBeReworded() throws {
        let json = ##"[{"id":"LP1","kind":"person","text":"About Sara: Loves coffee","field":"facts","value":"Loves coffee"},{"id":"LP2","kind":"lesson","text":"Skip store receipts."},{"id":"LP3","kind":"lesson_drop","text":"Old rule","lesson_id":"L1"},{"id":"LP4","kind":"lesson_change","text":"Chores after 6.","value":"Chores after 6.","lesson_id":"L2"}]"##
        let all = try BrainAPI.decoder.decode([LearnedProposal].self, from: Data(json.utf8))
        XCTAssertEqual(all.map(\.editable), ["Loves coffee", "Skip store receipts.", nil, "Chores after 6."])
        XCTAssertEqual(BrainAPI.learnedBody(keep: true, text: "  Loves good coffee \n"), ["action": .string("keep"), "text": .string("Loves good coffee")])
        XCTAssertEqual(BrainAPI.learnedBody(keep: true, text: " "), ["action": .string("keep")])
        XCTAssertEqual(BrainAPI.learnedBody(keep: false, text: "ignored"), ["action": .string("ignore")])
    }

    func testTimelineIsLenient() throws {
        let json = ##"{"date":"2026-11-28","entries":[{"id":"item:x","title":"Milk"}]}"##
        let t = try BrainAPI.decoder.decode(Timeline.self, from: Data(json.utf8))
        XCTAssertEqual(t.today, "2026-11-28")
        XCTAssertNil(t.banner)
        XCTAssertNil(t.weather)   // brain < 0.33, or another day
        let warm = ##"{"date":"2026-11-28","weather":{"temp":61,"high":63,"low":48,"rain_pct":5,"code":1,"summary":"Mostly clear"}}"##
        let w = try BrainAPI.decoder.decode(Timeline.self, from: Data(warm.utf8)).weather
        XCTAssertEqual(w?.temp, 61)
        XCTAssertEqual(w?.summary, "Mostly clear")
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

    /// A day for a title: weekday and date, or the date alone, and never a year.
    func testShortDayNeverSaysTheYear() throws {
        let now = try XCTUnwrap(BrainDate.parse("2026-12-26T14:46"))
        let wed = try XCTUnwrap(BrainDate.day("2026-12-30"))
        XCTAssertEqual(BrainDate.shortDay(wed), "Wed, Dec 30")
        XCTAssertEqual(BrainDate.shortDay(wed, weekday: false), "Dec 30")
        let nextYear = try XCTUnwrap(BrainDate.day("2027-01-01"))
        XCTAssertEqual(BrainDate.niceDay(nextYear, now: now), "Fri Jan 1, 2027")   // the form a title can't use
        XCTAssertEqual(BrainDate.shortDay(nextYear), "Fri, Jan 1")
        XCTAssertEqual(BrainDate.shortDay(nextYear, weekday: false), "Jan 1")
        XCTAssertEqual(BrainDate.dayTitles(nextYear, now: now), ["Fri, Jan 1", "Jan 1"])
        XCTAssertEqual(BrainDate.dayTitles(wed, now: now), ["Wed, Dec 30", "Dec 30"])
        XCTAssertEqual(BrainDate.dayTitles(now, now: now), ["Today"])
        let sunday = try XCTUnwrap(BrainDate.day("2026-12-27"))
        let friday = try XCTUnwrap(BrainDate.day("2026-12-25"))
        XCTAssertEqual(BrainDate.dayTitles(sunday, now: now), ["Tomorrow"])
        XCTAssertEqual(BrainDate.dayTitles(friday, now: now), ["Yesterday"])
        XCTAssertEqual(BrainDate.shortDay("2026-12-10"), "Dec 10")                 // the day-string form is unchanged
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
        XCTAssertEqual(try api.url("/api/v1/lists/mine/" + BrainAPI.seg("⏳ Waiting on")).absoluteString,
                       "https://b.ts.net/sb/api/v1/lists/mine/%E2%8F%B3%20Waiting%20on")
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
