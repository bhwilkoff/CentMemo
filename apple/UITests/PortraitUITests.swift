import XCTest

/// Every main screen upright (DESIGN W7): a tablet's frames otherwise come only from
/// the way it happens to be lying. Puts the device back as it was.
final class PortraitUITests: DeviceTestCase {
    func testUpright() {
        let was = XCUIDevice.shared.orientation
        XCUIDevice.shared.orientation = .portrait
        for (tab, rx) in [("unexamined", "King Soopers"), ("ledger", "Spent"), ("story", "memos?$"), ("settings", "Bring in purchases")] {
            let app = launch(["APP_START_TAB": tab])
            XCTAssertTrue(text(app, matching: rx).waitForExistence(timeout: 25), tab)
            sleep(1)
            shot(app, "upright-\(tab)")
            app.terminate()
        }
        let app = launch(["APP_START_ITEM": Fixture.withMemo])
        XCTAssertTrue(text(app, matching: Fixture.withMemoTitle).waitForExistence(timeout: 25))
        shot(app, "upright-memo")
        app.terminate()
        XCUIDevice.shared.orientation = was == .unknown ? .portrait : was
    }

    /// MEASURES (design): a person opens a purchase on a phone and has to hunt for its themes.
    /// IF RED (1): move Themes back up under the memo (EntryDetailView.belongings).
    /// SEEN RED: apple/iOS/Views/EntryDetailView.swift: `Section(header: Text("Themes")` -> `Section { Color.clear.frame(height: 600) }; Section(header: Text("Themes")`
    /// EXPECTS: docs/DESIGN.md "what belongs to it (themes, photos, files,"
    func testThemesNeedNoSwipe() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the phone's tab bar")
        let app = launch(["APP_START_ITEM": Fixture.withMemo])
        XCTAssertTrue(text(app, matching: Fixture.withMemoTitle).waitForExistence(timeout: 25))
        let chip = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Time with my kids'")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 15), "the purchase's themes")
        shot(app, "themes-no-swipe")
        XCTAssertTrue(chip.isHittable, "themes are in reach without a swipe")
        XCTAssertLessThanOrEqual(chip.frame.maxY, app.tabBars.firstMatch.frame.minY, "and above the tab bar")
        app.terminate()
    }
}
