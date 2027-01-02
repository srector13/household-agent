import UIKit
import XCTest

/// Walks the app against a running devhost (ios/ci/devhost.py on 127.0.0.1:8080) and attaches a
/// screenshot of each screen. CI exports them as the secondbrain-screenshots-N artifact.
final class ScreenshotTests: XCTestCase {
    private let server = "http://127.0.0.1:8080"

    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    func testScreenshots() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone walk-through (iPad has its own)")
        let app = XCUIApplication()
        app.launchEnvironment["TZ"] = "America/Chicago"  // the devhost's day is in Chicago time

        // 1. First launch: connect.
        app.launchArguments = ["-SecondBrainReset", "-SecondBrainScreenshots"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Connect to Your Brain"].waitForExistence(timeout: 30))
        shot("01-connect")

        // 2. Connected: Today (the timeline).
        app.terminate()
        app.launchArguments = ["-SecondBrainReset", "-SecondBrainServer", server, "-SecondBrainScreenshots"]
        app.launch()
        dismissAlerts(app)
        XCTAssertTrue(app.scrollViews["timeline"].waitForExistence(timeout: 40), "Today didn't load")
        XCTAssertTrue(app.staticTexts["hero-title"].waitForExistence(timeout: 10), "Today has no hero title")
        sleep(2)
        shot("02-today")
        // The cards under the hero are one stack; a tap on its caption fans them out and back.
        if tap(app.buttons["cards-more"]) {
            sleep(1)
            shot("02b-today-cards-open")
            tap(app.buttons["cards-more"])
            sleep(1)
        }
        app.swipeUp()
        sleep(1)
        shot("03-today-scrolled")   // the bar is down to the Today icon here
        app.swipeDown()
        sleep(1)
        shot("53-bar-back-after-scrolling-up")
        app.swipeDown()
        sleep(1)

        // 2b. The review banner opens a sheet over Today.
        if tap(app.buttons["review-banner"]) {
            sleep(2)
            shot("14-review-sheet")
            if app.buttons["Close"].exists { app.buttons["Close"].tap() } else { app.swipeDown() }
            sleep(1)
        }

        // 2c. Which calendars and lists show on Today.
        if tap(app.buttons["calendar-button"]), tap(app.buttons["sources-button"]) {
            sleep(2)
            shot("29-sources")
            if !tap(app.buttons["sources-done"]) { app.swipeDown() }
            sleep(1)
        }

        // 2c'. Ask your brain.
        if tap(app.buttons["ask-button"]) {
            sleep(1)
            shot("35-ask")
            let field = app.textFields["ask-field"].exists ? app.textFields["ask-field"] : app.textViews["ask-field"]
            if field.waitForExistence(timeout: 3) {
                field.tap()
                field.typeText("What am I waiting on?\n")
                sleep(4)
                shot("36-ask-answer")
            }
            if app.buttons["Close"].exists { app.buttons["Close"].tap() } else { app.swipeDown() }
            sleep(1)
        }

        // 2d. The week strip: tomorrow.
        let days = app.scrollViews["timeline"].buttons.matching(NSPredicate(format: "label CONTAINS ','"))
        if days.count >= 7 {
            let todayIndex = (0..<days.count).first { days.element(boundBy: $0).isSelected } ?? 6
            if todayIndex < 6 {
                days.element(boundBy: todayIndex + 1).tap()
                sleep(2)
                shot("30-tomorrow")
                if app.navigationBars.buttons["Today"].exists { app.navigationBars.buttons["Today"].tap(); sleep(2) }
            }
        }

        // 3. A to-do's sheet: tap its row. Edit, Move and Focus are all in there.
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'row-'"))
        if rows.firstMatch.waitForExistence(timeout: 5) {
            let id = rows.firstMatch.identifier
            let row = app.descendants(matching: .any)[id].firstMatch
            row.tap()
            sleep(2)
            shot("31-todo-sheet")
            if tap(app.buttons["detail-edit"]) {
                sleep(2)
                shot("37-edit-item")
                if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
                sleep(1)
            }
            if tap(app.buttons["sheet-move"]) {
                sleep(1)
                shot("31b-move")
                closeSheet(app)
            }
        }
        // Focus needs one of Second Brain's own.
        let own = app.descendants(matching: .any)["row-Pack a bag for the kids"].firstMatch
        if own.waitForExistence(timeout: 3) {
            own.tap()
            sleep(2)
            let focus = app.descendants(matching: .any)["action-Focus on This"].firstMatch
            if focus.waitForExistence(timeout: 3) {
                focus.tap()
                if app.staticTexts["focus-title"].waitForExistence(timeout: 15) {
                    sleep(1)
                    shot("04-focus")
                    if tap(app.buttons["focus-start"]) { sleep(2); shot("05-focus-timer") }
                    if tap(app.buttons["focus-done"]) { sleep(1); shot("06-focus-done") }
                    if app.buttons["Take a break"].exists { app.buttons["Take a break"].tap() }
                    else if app.buttons["Back to my day"].exists { app.buttons["Back to my day"].tap() }
                    else if app.buttons["Close"].exists { app.buttons["Close"].tap() }
                    sleep(1)
                }
            } else {
                closeSheet(app)
            }
        }

        // 4. Capture: the round + beside the tab capsule opens the sheet. (A sheet left open by the step
        // above would cover the bar, so drag any away first.)
        for _ in 0..<2 where !app.buttons["capture-button"].isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99)))
            sleep(1)
        }
        shot("52-bottom-bar")
        if tap(app.buttons["capture-button"]) {
            sleep(2)
            shot("07-capture")   // whatever the + shows, even if the field below isn't found
            let field = app.textViews["capture-text"].exists ? app.textViews["capture-text"] : app.textFields["capture-text"]
            if field.exists {
                field.typeText("Book the car service next week")
                if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap(); sleep(1) }
                shot("50-capture-typed")
            }
            if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
            sleep(1)
        }

        // 4b. The Control Center / Lock Screen route: open capture already listening.
        app.open(URL(string: "secondbrain://capture?dictate=1")!)
        sleep(3)
        shot("28-capture-listening")
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        sleep(1)

        // 5. People: faces, a person, and adding someone from Contacts.
        tab(app, "People")
        sleep(2)
        shot("08-people")
        if tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sarah'")).firstMatch) {
            sleep(2)
            shot("09-person")
            if tap(app.buttons["person-menu"]), tap(app.buttons["Rename or Merge…"]) {
                sleep(2)
                shot("38-rename-merge")
                if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
                sleep(1)
            }
            if tap(app.buttons["person-ask"]) {
                sleep(2)
                shot("39-ask-person")
                if app.buttons["Close"].exists { app.buttons["Close"].tap() } else { app.swipeDown() }
                sleep(1)
            }
            app.swipeUp()
            sleep(1)
            shot("10-person-scrolled")
            app.swipeUp()
            sleep(1)
            shot("10b-person-timeline")
            app.swipeUp()
            sleep(1)
            shot("10c-person-history")
            for _ in 0..<4 { app.swipeDown() }
            if reach(app, app.descendants(matching: .any)["about-edit"].firstMatch) {
                app.descendants(matching: .any)["about-edit"].firstMatch.tap()
                sleep(2)
                shot("54-edit-details")
                if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
                sleep(1)
            }
            back(app)
            sleep(1)
        }
        if tap(app.buttons["Gifts"].firstMatch) {
            sleep(2)
            shot("55-gifts")
            closeSheet(app)
        }
        if tap(app.buttons["people-search"]) {
            sleep(1)
            app.typeText("ni")
            sleep(1)
            shot("56-people-search")
            _ = tap(app.buttons["Cancel"].firstMatch)
            sleep(1)
        }
        // (The Contacts picker for "add person" runs in another process the test can't close, so it isn't shot.)

        // 6. Lists: tiles, a list (with swipe actions), a collection.
        tab(app, "Lists")
        sleep(2)
        shot("11-lists")
        if tap(app.buttons["tile-upcoming"]) {
            sleep(2)
            shot("12-list-upcoming")
            let cell = app.descendants(matching: .any)["line-Do our taxes"].firstMatch
            if reach(app, cell) {
                cell.swipeRight()
                sleep(1)
                shot("12b-list-swipe")
                app.tap()
            }
            back(app)
            sleep(1)
        }
        for (id, name) in [("mylist-Household", "12c-household"), ("mylist-Groceries", "13b-groceries"),
                           ("saved-watch_read", "13-saved"), ("saved-places", "13c-saved-places"),
                           ("lists-completed", "57-completed")] {
            let row = app.descendants(matching: .any)[id].firstMatch
            guard reach(app, row) else { continue }
            row.tap()
            sleep(2)
            shot(name)
            if id == "saved-places" {
                let place = app.descendants(matching: .any)["saved-row"].firstMatch
                if place.exists { place.tap(); sleep(2); shot("13d-saved-sheet"); closeSheet(app) }
            }
            back(app)
            sleep(1)
        }
        for _ in 0..<2 { app.swipeDown() }
        if tap(app.buttons["lists-edit"]) {
            sleep(2)
            shot("58-edit-lists")
            closeSheet(app)
        }
        if tap(app.buttons["lists-search"]) {
            sleep(1)
            app.typeText("ta")
            sleep(2)
            shot("59-lists-search")
            _ = tap(app.buttons["Cancel"].firstMatch)
            sleep(1)
        }

        // 8. More → everything else.
        tab(app, "Settings")
        sleep(1)
        shot("15-settings")
        // Waiting for You: the same swipe cards for approvals and learned things.
        for (id, name) in [("settings-review", "14b-review-cards"), ("settings-learned", "37-learned-cards")] {
            guard tap(app.buttons[id].firstMatch) else { continue }
            sleep(2)
            shot(name)
            // A learned thing can be reworded before it is kept: Edit puts its words in a field.
            if id == "settings-learned", tap(app.buttons["learned-edit"].firstMatch) {
                sleep(1)
                shot("37b-learned-edit")
                tap(app.buttons["learned-cancel"].firstMatch)
                sleep(1)
            }
            if app.buttons["Close"].exists { app.buttons["Close"].tap() }
            else if doneButton(app).exists { doneButton(app).tap() } else { app.swipeDown() }
            sleep(1)
        }
        // Settings is ten rows now; everything else is one level down (Routines, What It Reads, What It
        // Makes, Advanced). Each visit taps down the path, takes the picture and comes back.
        visit(app, ["Notifications"], "40-notifications")
        visit(app, ["Routines"], "18-routines") {
            if self.tap(app.buttons["Plan Today"].firstMatch) {
                sleep(2)
                self.shot("18b-plan-today")
                if self.doneButton(app).exists { self.doneButton(app).tap() }
                sleep(1)
            }
            if self.tap(app.buttons["Wrap Up Today"].firstMatch) {
                sleep(2)
                self.shot("18c-wrap-up")
                if self.doneButton(app).exists { self.doneButton(app).tap() }
                sleep(1)
            }
        }
        visit(app, ["Routines", "Start the Weekly Reset"], "19-weekly")
        visit(app, ["Routines", "Nightly Learning"], "41-nightly-learning")
        visit(app, ["What It Reads"], "42-reads")
        visit(app, ["What It Reads", "Messages"], "21-settings")
        visit(app, ["What It Reads", "Mail"], "43-mail")
        visit(app, ["What It Makes"], "44-makes")
        visit(app, ["What It Makes", "Reminders & Calendar"], "45-rules")
        visit(app, ["Widgets & Share"], "34-widget-setup")
        visit(app, ["Assistants & Glasses"], "46-assistants")
        visit(app, ["App Updates"], "47-app-updates")
        visit(app, ["Advanced"], "48-advanced")
        visit(app, ["Advanced", "Model"], "39-model")
        visit(app, ["Advanced", "Fine-Tuning"], "49-fine-tuning")
        visit(app, ["Advanced", "Connection"], "23-server")
        visit(app, ["Advanced", "Status"], "20-status")
        visit(app, ["Advanced", "Activity"], "16-activity") {
            if self.tap(app.cells.element(boundBy: 1)) {
                sleep(2)
                self.shot("17-message")
                self.back(app)
            }
        }

        // 9. Dark mode.
        app.terminate()
        app.launchArguments = ["-SecondBrainServer", server, "-SecondBrainScreenshots", "-SecondBrainDark"]
        app.launch()
        XCTAssertTrue(app.scrollViews["timeline"].waitForExistence(timeout: 40))
        sleep(3)
        shot("24-today-dark")
        tab(app, "People")
        sleep(2)
        shot("24b-people-dark")
        if tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sarah'")).firstMatch) {
            sleep(2)
            shot("24c-person-dark")
            back(app)
            sleep(1)
        }
        tab(app, "Lists")
        sleep(2)
        shot("25-lists-dark")
        tab(app, "Settings")
        sleep(1)
        shot("26-settings-dark")
        visit(app, ["Routines"], "27-routines-dark")
        visit(app, ["Advanced"], "27b-advanced-dark")
    }

    // MARK: helpers

    /// iPad: a to-do opens in the panel on the right and the day beside it does not move, not even by a
    /// point; closing the panel brings the cards back.
    @MainActor
    func testIPadPanelLeavesTheDayAlone() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        let app = XCUIApplication()
        app.launchEnvironment["TZ"] = "America/Chicago"
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-SecondBrainReset", "-SecondBrainServer", server, "-SecondBrainScreenshots"]
        app.launch()
        dismissAlerts(app)
        XCTAssertTrue(app.scrollViews["timeline"].waitForExistence(timeout: 30))
        sleep(3)
        let tick = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tick-'")).element(boundBy: 0)
        XCTAssertTrue(tick.waitForExistence(timeout: 15))
        let id = tick.identifier
        let before = app.buttons[id].firstMatch.frame.minX
        app.descendants(matching: .any)["row-" + String(id.dropFirst("tick-".count))].firstMatch.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10))
        sleep(2)
        shot("70-ipad-panel-open")
        XCTAssertEqual(app.buttons[id].firstMatch.frame.minX, before, accuracy: 1, "the day moved when the panel opened")
        app.buttons["Close"].tap()
        sleep(2)
        shot("71-ipad-panel-closed")
        XCTAssertEqual(app.buttons[id].firstMatch.frame.minX, before, accuracy: 1, "the day moved when the panel closed")
    }

    /// The iPad layouts (CI runs this on an iPad simulator): sidebar, inspector, portrait, split views.
    @MainActor
    func testIPadScreenshots() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        let app = XCUIApplication()
        app.launchEnvironment["TZ"] = "America/Chicago"
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-SecondBrainReset", "-SecondBrainServer", server, "-SecondBrainScreenshots"]
        app.launch()
        dismissAlerts(app)
        _ = app.scrollViews["timeline"].waitForExistence(timeout: 30)
        sleep(3)
        shot("60-ipad-today")

        // A reminder opens in the inspector on the right.
        let ticks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tick-'"))
        if ticks.count > 0 {
            let title = String(ticks.element(boundBy: 0).identifier.dropFirst("tick-".count))
            let label = app.descendants(matching: .any)["row-" + title].firstMatch
            if label.exists { label.tap(); sleep(2); shot("61-ipad-inspector") }
            if app.buttons["Close"].exists { app.buttons["Close"].tap(); sleep(1) }
        }

        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        shot("62-ipad-portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)

        for (name, file) in [("People", "63-ipad-people"), ("Lists", "65-ipad-lists"), ("Review", "67-ipad-review"),
                             ("Settings", "68-ipad-settings")] {
            // Sidebar rows are cells (landscape) or buttons (the tab bar along the top).
            let candidates = [app.cells[name].firstMatch, app.buttons[name].firstMatch,
                              app.staticTexts[name].firstMatch]
            guard let b = candidates.first(where: { $0.waitForExistence(timeout: 2) }) else { continue }
            b.tap()
            if name == "People" {
                _ = app.descendants(matching: .any)["person-page"].firstMatch.waitForExistence(timeout: 10)
            }
            sleep(2)
            shot(file)
            if name == "People" {
                let faces = app.buttons.matching(NSPredicate(format: "label CONTAINS ' open'"))
                if faces.count > 0 { faces.element(boundBy: 0).tap(); sleep(2); shot("64-ipad-person") }
            }
            if name == "Lists" {
                let row = app.descendants(matching: .any)["mylist-Household"].firstMatch
                if row.waitForExistence(timeout: 5) { row.tap(); sleep(2); shot("66-ipad-list") }
            }
        }

        // Hold ⌘: the menu bar's Item and Go menus.
        if app.cells["Today"].firstMatch.exists { app.cells["Today"].firstMatch.tap(); sleep(1) }
        if tap(app.buttons["sidebar-capture"]) { sleep(2); shot("69-ipad-capture"); app.swipeDown() }
    }

    @MainActor
    private func shot(_ name: String) {
        // The simulator sometimes times out taking a screenshot; that's not the app's fault.
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        XCTExpectFailure("simulator screenshot timeouts are tolerated", options: options) {
            let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            a.name = name
            a.lifetime = .keepAlways
            add(a)
        }
    }

    @MainActor
    @discardableResult
    private func tap(_ e: XCUIElement) -> Bool {
        guard e.waitForExistence(timeout: 6) else { return false }
        e.tap()
        return true
    }

    /// Closes the sheet in front, whichever button it has; a drag down when it has none.
    @MainActor
    private func closeSheet(_ app: XCUIApplication) {
        for name in ["sheet-close", "Close", "Cancel"] where app.buttons[name].firstMatch.exists {
            app.buttons[name].firstMatch.tap()
            sleep(1)
            return
        }
        if doneButton(app).exists {
            doneButton(app).tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99)))
        }
        sleep(1)
    }

    /// A sheet's Done, in its navigation bar (a list tile can be called "Done" too).
    @MainActor
    private func doneButton(_ app: XCUIApplication) -> XCUIElement {
        app.navigationBars.buttons["Done"].firstMatch
    }

    /// Taps down a path of rows from the Settings root (scrolling to each), takes the picture, runs `then`,
    /// and comes back the same number of levels.
    @MainActor
    private func visit(_ app: XCUIApplication, _ path: [String], _ name: String, then: (() -> Void)? = nil) {
        var depth = 0
        for label in path {
            guard reach(app, app.staticTexts[label].firstMatch) else { break }
            app.staticTexts[label].firstMatch.tap()
            depth += 1
            sleep(1)
        }
        if depth == path.count {
            sleep(1)
            shot(name)
            // The page must be on top of the menu it came from, not underneath it.
            if path.count > 1, let menu = path.first {
                XCTAssertFalse(app.navigationBars[menu].exists,
                               "\(path.joined(separator: " → ")) left \(menu) on top")
            }
            then?()
        }
        for _ in 0..<depth {
            back(app)
            sleep(1)
        }
    }

    /// Scrolls until the element is on screen and tappable (rows below the fold aren't built yet).
    @MainActor
    private func reach(_ app: XCUIApplication, _ e: XCUIElement) -> Bool {
        // A row behind our bottom bar counts as hittable, but the tap would land on the bar.
        let bar = app.buttons["capture-button"]
        func clear() -> Bool {
            e.exists && e.isHittable && !(bar.exists && e.frame.maxY > bar.frame.minY - 4)
        }
        for _ in 0..<4 {
            if e.waitForExistence(timeout: 2), clear() { return true }
            app.swipeUp()
        }
        return clear()
    }

    @MainActor
    private func tab(_ app: XCUIApplication, _ name: String) {
        // iPhone: our own bottom bar (buttons "tab-Today"…). iPad keeps the system tab bar / sidebar.
        // Scrolled down, it's only the current tab's icon: tap that for the rest.
        let collapsed = app.buttons["tab-bar-collapsed"]
        if collapsed.exists { collapsed.tap(); usleep(600_000) }
        let ours = app.buttons["tab-\(name)"]
        if ours.waitForExistence(timeout: 3) { ours.tap(); return }
        var b = app.tabBars.buttons[name]
        if !b.waitForExistence(timeout: 3) {
            // The tab bar collapses to one icon while scrolling: tap it to expand, or scroll back up.
            let visible = app.tabBars.buttons.firstMatch
            if visible.exists { visible.tap() } else { app.swipeDown(); app.swipeDown() }
            b = app.tabBars.buttons[name]
        }
        if b.waitForExistence(timeout: 5) { b.tap() } else if app.buttons[name].firstMatch.exists { app.buttons[name].firstMatch.tap() }
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        let b = app.navigationBars.buttons.element(boundBy: 0)
        if b.exists { b.tap() }
    }

    @MainActor
    private func dismissAlerts(_ app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "Don’t Allow", "OK"] {
            let b = springboard.buttons[label]
            if b.waitForExistence(timeout: 2) { b.tap(); break }
        }
    }
}
