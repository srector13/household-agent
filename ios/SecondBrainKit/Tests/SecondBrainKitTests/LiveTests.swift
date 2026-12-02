import Foundation
import XCTest
@testable import SecondBrainKit

/// Runs the client against a real brain when BRAIN_URL is set (CI and local dev only):
///   BRAIN_URL=http://127.0.0.1:8080 swift test
final class LiveTests: XCTestCase {
    var api: BrainAPI!

    override func setUpWithError() throws {
        guard let s = ProcessInfo.processInfo.environment["BRAIN_URL"], let cfg = ServerConfig.parse(s) else {
            throw XCTSkip("BRAIN_URL not set")
        }
        api = BrainAPI(config: cfg)
    }

    func testEveryScreenDecodes() async throws {
        _ = try await api.info()
        _ = try await api.home()
        _ = try await api.today()
        _ = try await api.weekly()
        let people = try await api.people()
        if let p = people.first { _ = try await api.person(p.key) }
        for tab in ["todos", "collections", "history"] { _ = try await api.items(tab: tab) }
        _ = try await api.review()
        let act = try await api.activity()
        if let e = act.events.first { _ = try await api.event(e.id) }
        _ = try await api.system()
        _ = try await api.notifications(after: 0)
        _ = try await api.settings()
        _ = try await api.timeline()
        _ = try await api.widget()
        _ = try await api.mail()
        let todos = try await api.items(tab: "todos").items
        if let it = todos.first(where: { !$0.steps.isEmpty }) {
            let once = try await api.steps(it.id, toggle: 0)
            XCTAssertNotEqual(once.stepsDone.contains(0), it.stepsDone.contains(0))
            _ = try await api.steps(it.id, toggle: 0)        // back as it was
        }
        if let it = todos.first(where: { $0.kind == "reminder" && $0.collection == nil && $0.repeatRule == nil }) {
            let rep = try await api.setRepeat(it.id, RepeatRule(freq: "weekly", interval: 2))
            XCTAssertEqual(rep.repeatRule?.interval, 2)
            _ = try await api.setRepeat(it.id, nil)
        }
        _ = try await api.me()
        let answer = try await api.ask("When is the plumber coming?")
        XCTAssertFalse(answer.answer.isEmpty)
        _ = try await api.sources()
    }

    func testTimelineSourcesAndPeople() async throws {
        let t = try await api.timeline()
        XCTAssertEqual(t.week.count, 7)
        _ = try await api.timeline(day: t.week.first?.date)
        let s = try await api.sources()
        if let other = s.calendars.first(where: { !$0.ours }) {
            let hidden = try await api.setSource(kind: "calendar", name: other.name, shown: false)
            XCTAssertEqual(hidden.calendars.first { $0.name == other.name }?.shown, false)
            try await api.setSource(kind: "calendar", name: other.name, shown: true)
        }
        if let r = t.entries.first(where: { !$0.ours && !$0.isEvent }), let id = r.appleId {
            try await api.appleDone(id, done: true)
            try await api.appleDone(id, done: false)
            try await api.appleMove(id, due: t.date, dueTime: "21:30")
        }
        let p = try await api.addPerson(name: "Test Person", label: "Tester", handle: "+13125550123", photo: nil, isMe: false)
        XCTAssertEqual(p.label, "Tester")
        try await api.removePerson(p.key)
    }

    func testActionsRoundTrip() async throws {
        try await api.capture("remind me to water the plants tomorrow")
        let page = try await api.items(tab: "todos")
        guard let it = page.items.first(where: { $0.isOpen && $0.isReminder }) else { throw XCTSkip("no open reminder") }
        let opts = try await api.snoozeOptions(it.id)
        XCTAssertFalse(opts.options.isEmpty)
        let r = try await api.snooze(it.id, key: opts.options[0].key)
        XCTAssertNotNil(r.label)
        try await api.reschedule(it.id, due: BrainDate.dayString(Date().addingTimeInterval(86400 * 3)), dueTime: "08:15")
        let f = try await api.focus(it.id)
        XCTAssertEqual(f.itemId, it.id)
        try await api.startTimer(it.id, minutes: 10)
        try await api.stopTimer()
        try await api.setDone(it.id, true)
        try await api.setDone(it.id, false)
        try await api.delete(it.id)
        try await api.restore(it.id)
        if let e = try await api.activity().events.first {
            let d = try await api.event(e.id)
            if d.can.retry { try await api.eventAction("retry", e.id) }
        }
        do {
            try await api.eventAction("approve", "nope:1")
            XCTFail("expected an error")
        } catch let BrainError.server(status, _) {
            XCTAssertTrue(status == 404 || status == 409)
        }
    }
    func testLearningRoundTrip() async throws {
        let before = try await api.learning()
        let added = try await api.addLesson("Live test rule: keep it short.")
        let mine = try XCTUnwrap(added.lessons.first { $0.text == "Live test rule: keep it short." })
        XCTAssertTrue(mine.isYours)
        let gone = try await api.deleteLesson(mine.id)
        XCTAssertEqual(gone.lessons.count, before.lessons.count)
        let ran = try await api.runLearning()
        XCTAssertNotNil(ran.lastRun)
        _ = try await api.info().learned
        let people = try await api.people()
        if let p = people.first(where: { $0.label != "Me" }) {
            let old = try await api.person(p.key).profile
            let set = try await api.setProfile(p.key, ["facts": ["Live test fact"]])
            XCTAssertEqual(set.facts, ["Live test fact"])
            XCTAssertTrue(set.isPinned("facts"))
            let back = try await api.person(p.key).profile
            XCTAssertEqual(back?.facts, ["Live test fact"])
            _ = try await api.setProfile(p.key, ["facts": .array((old?.facts ?? []).map(JSONValue.string))])
        }
    }

    func testWeather() async throws {
        let w = try await api.weather()
        _ = try await api.timeline().weatherSuggestions
        if let home = w.home {
            // same place again: re-fetches (devhost's forecast is fake) without moving anything
            let again = try await api.setHome(lat: home.lat, lon: home.lon, label: home.label)
            XCTAssertEqual(again.home, home)
            XCTAssertEqual(again.suggestions.map(\.id), w.suggestions.map(\.id))
        }
        do {
            _ = try await api.weatherSuggestion("wx_not_a_real_one", accept: false)
            XCTFail("unknown suggestion should be refused")
        } catch let BrainError.server(status, _) {
            XCTAssertEqual(status, 404)
        }
    }
}
