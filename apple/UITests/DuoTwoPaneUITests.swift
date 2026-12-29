import XCTest

/// The open Duo (regular width): the list stays on the left and a tapped
/// purchase opens on the right, never pushing the list away. On a compact
/// phone this test skips itself: the push is MemoUITests' job.
final class DuoTwoPaneUITests: DeviceTestCase {
    func testTapOpensOnTheRight() throws {
        let app = launch(["APP_START_TAB": "ledger"])
        XCTAssertTrue(text(app, matching: "Spent|Paid or credited").waitForExistence(timeout: 30))
        // Regular width shows the first purchase already open on the right.
        let detail = app.textViews.firstMatch
        guard detail.waitForExistence(timeout: 10) else {
            throw XCTSkip("compact width: no second pane (the iPhone 12 pushes instead)")
        }
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Nov'"))
        XCTAssertGreaterThan(rows.count, 2, "the list's rows are buttons at regular width")
        // One with a memo: two purchases with none look the same on the right.
        let written = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", Fixture.withMemoTitle)).firstMatch
        XCTAssertTrue(reach(app, written), "a purchase with a memo is in the list")
        let before = detail.value as? String
        written.tap()
        XCTAssertTrue(text(app, matching: "Spent|Paid or credited").waitForExistence(timeout: 5), "the list is still on screen (no push)")
        var after = before
        for _ in 0..<20 where after == before { sleep(1); after = app.textViews.firstMatch.value as? String }
        XCTAssertNotEqual(after, before, "the right side shows the purchase that was pressed")
        XCTAssertEqual(app.state, .runningForeground)
    }
}
