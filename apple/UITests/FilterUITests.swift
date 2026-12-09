import XCTest

/// D9: the Narrative's filter menu shows only some kinds of events.
final class FilterUITests: DeviceTestCase {
    func testWrittenOnly() {
        let app = launch(["APP_START_TAB": "ledger"])
        XCTAssertTrue(text(app, matching: "Spent|Paid or credited").waitForExistence(timeout: 30))
        let waiting = text(app, matching: "King Soopers")
        XCTAssertTrue(waiting.waitForExistence(timeout: 10), "an unwritten event shows by default")
        let menu = app.buttons["narrative-filter"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "the filter menu")
        menu.tap()
        let written = app.buttons["Written"]
        XCTAssertTrue(written.waitForExistence(timeout: 5), "Show: Written")
        written.tap()
        XCTAssertTrue(text(app, matching: "penguins").waitForExistence(timeout: 5), "a written memo stays")
        XCTAssertFalse(text(app, matching: "King Soopers").exists, "the unwritten event is filtered out")
        shot(app, "filter-written")
    }

    /// DESIGN K1: the month by category beside the month before; a tap shows its purchases.
    func testByCategory() {
        let app = launch(["APP_START_TAB": "ledger"])
        let open = app.buttons["by-category"]
        XCTAssertTrue(open.waitForExistence(timeout: 30))
        open.tap()
        XCTAssertTrue(app.buttons["category-All spending"].waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, matching: "\\$[0-9.,]+ in [A-Z][a-z]+").waitForExistence(timeout: 15), "the month before")
        shot(app, "by-category")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'category-'"))
        XCTAssertGreaterThan(rows.count, 1)
        rows.element(boundBy: 1).tap()
        XCTAssertTrue(rows.element(boundBy: 1).isSelected, "the chosen category is marked")
        shot(app, "by-category-chosen")
    }
}
