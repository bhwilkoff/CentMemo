import XCTest

/// The empty state, seen with a real empty account: the synthetic stranger has
/// no transactions (tools/test_rls.mjs keeps it that way). Unexamined must say
/// so and offer the next action, import (universal-feature-states).
final class EmptyStateUITests: DeviceTestCase {
    func testEmptyAccountOffersImport() {
        let runner = ProcessInfo.processInfo.environment
        guard let email = runner["APP_TEST_STRANGER_EMAIL"], let password = runner["APP_TEST_STRANGER_PASSWORD"] else {
            XCTFail("stranger credentials not handed to the runner"); return
        }
        let app = launch(["APP_TEST_EMAIL": email, "APP_TEST_PASSWORD": password, "APP_START_TAB": "unexamined"])
        XCTAssertTrue(app.staticTexts["Nothing in your Narrative yet"].waitForExistence(timeout: 30), "empty Unexamined says so")
        XCTAssertTrue(text(app, matching: "Import a CSV from|reads your Apple Card").exists, "and says what to do, or what Wallet would read")
        XCTAssertTrue(app.buttons["wallet-sync"].exists || text(app, matching: "Import a CSV from").exists, "Wallet first, where there is one")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Import'")).firstMatch.exists, "with the import action")
        shot(app, "empty-unexamined")
        // A person with no file yet learns where their bank keeps one, without leaving.
        app.buttons["export-paths-first"].tap()
        XCTAssertTrue(app.staticTexts["Your bank"].waitForExistence(timeout: 5), "where to get a CSV")
        XCTAssertTrue(app.buttons["choose-a-file"].isHittable, "and brings the file in from here, with no scrolling")
        shot(app, "empty-export-paths")
        app.buttons["Done"].tap()
        app.terminate()

        // Control: the owner (back on the next launch) sees purchases, not the empty state.
        let owner = launch(["APP_START_TAB": "unexamined"])
        XCTAssertTrue(text(owner, matching: "A big one still waiting|Your first visit|A busy day|A year ago you wrote").waitForExistence(timeout: 30),
                      "the owner sees purchases again (the door switched back)")
        XCTAssertFalse(owner.staticTexts["Nothing in your Narrative yet"].exists)
    }
}
