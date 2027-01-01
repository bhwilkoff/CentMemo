import XCTest

/// Skip (Decision 065) by swipe: an event leaves Unexamined, waits in the
/// Narrative's "skipped" group, and swipes back. Leaves the fixture as found.
final class SkipUITests: DeviceTestCase {
    func testSwipeSkipThenBringBack() {
        let app = launch(["APP_START_TAB": "unexamined"])
        XCTAssertTrue(text(app, matching: "A big one still waiting|Your first visit|A busy day|A year ago you wrote").waitForExistence(timeout: 30))
        // The one of Nov 17: an iPad is tall enough to show October's King Soopers below it. And beside
        // the list it may still show the purchase it had open: that heading is not the row.
        let king = NSPredicate(format: "label CONTAINS 'King Soopers' AND label CONTAINS 'Nov 17' AND identifier != 'every-visit'")
        let row = app.buttons.matching(king).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "King Soopers waits in Unexamined")
        reveal(row)
        // Not the bar's own Skip, which on an iPad is for the purchase open beside the list.
        let skip = app.buttons.matching(NSPredicate(format: "label == 'Skip' AND identifier != 'skip-event'")).firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "the swipe offers Skip")
        skip.tap()
        let gone = waitGone(row)
        let left = app.buttons.matching(NSPredicate(format: "label CONTAINS 'King Soopers'")).allElementsBoundByIndex.map { "\($0.identifier) \($0.label.prefix(60)) \($0.frame)" }.joined(separator: " | ")
        XCTAssertTrue(gone, "King Soopers left Unexamined. Still here: \(left)")
        shot(app, "skipped-unexamined")

        openTab(app, "Narrative")
        let group = app.buttons.matching(NSPredicate(format: "label CONTAINS 'skipped'")).firstMatch
        // The group closes the month, below the rows: scroll to it.
        XCTAssertTrue(text(app, matching: "Spent|Paid or credited").waitForExistence(timeout: 30))
        let list = app.collectionViews.firstMatch
        // Clear of the floating glass tab bar too: a tap at the bottom edge lands on
        // the bar (it once opened Story instead of the group).
        let clearY = app.frame.height * 0.7
        for _ in 0..<14 where !(group.exists && group.isHittable && group.frame.maxY < clearY) { list.swipeUp(velocity: .slow); usleep(400_000) }
        XCTAssertTrue(group.exists, "the Narrative gathers it under \"skipped\"")
        group.tap()
        let skipped = app.buttons.matching(NSPredicate(format: "label CONTAINS 'King Soopers' AND identifier != 'every-visit'")).firstMatch
        XCTAssertTrue(skipped.waitForExistence(timeout: 5))
        for _ in 0..<6 where !(skipped.isHittable && skipped.frame.maxY < clearY) { list.swipeUp(velocity: .slow); usleep(400_000) }
        reveal(skipped)
        shot(app, "narrative-after-reveal")
        let back = app.buttons.matching(NSPredicate(format: "label == 'Bring back' AND identifier != 'skip-event'")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "a skipped event swipes back")
        back.tap()
        shot(app, "brought-back")

        openTab(app, "Unexamined")
        XCTAssertTrue(app.buttons.matching(king).firstMatch.waitForExistence(timeout: 15),
                      "King Soopers is back in Unexamined (fixture left as found)")
    }

    /// A partial swipe that reveals the action (a fast swipeLeft is a full swipe,
    /// which fires the action at once and leaves no button to tap).
    private func reveal(_ e: XCUIElement) {
        e.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: e.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)))
    }

    private func waitGone(_ e: XCUIElement) -> Bool {
        for _ in 0..<40 where e.exists { usleep(250_000) }
        return !e.exists
    }
}
