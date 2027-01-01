import XCTest

/// Every main screen, drawn with the synthetic owner's data: Apple's own accessibility
/// audit runs on each, and its frame is kept for the design review and the store.
/// tools/sim_uitest.py runs it light, dark, and at the largest text size.
final class ScreensUITests: DeviceTestCase {
    private func screen(_ name: String, _ env: [String: String], _ ready: String, then: ((XCUIApplication) -> Void)? = nil) throws {
        executionTimeAllowance = 900
        var app = launch(env)
        XCTAssertTrue(text(app, matching: ready).waitForExistence(timeout: 30), "\(name): /\(ready)/")
        then?(app)
        sleep(2)
        shot(app, "screen-" + name)
        // A load the page dropped for a newer one once showed as this (2026-12-28).
        XCTAssertFalse(app.staticTexts["Canceled."].exists, "\(name): no message about the app's own work")
        var found: [String] = []
        // The audit's text-size half never returns on an iPad now and then: it lays out the system's own
        // floating tab bar without end (samples of 2026-12-29, iOS 26.5; none of our code is in the loop).
        // The iPhone keeps that half, and the largest-text pictures show the same screens on an iPad.
        let kinds: XCUIAccessibilityAuditType = UIDevice.current.userInterfaceIdiom == .pad ? .all.subtracting([.dynamicType, .textClipped]) : .all
        func audit() throws { found = []; try app.performAccessibilityAudit(for: kinds) { issue in
            found.append("\(issue.compactDescription) | \(issue.element?.elementType.rawValue ?? 0) | \(issue.element?.label.prefix(60) ?? "-") | \(issue.element?.identifier ?? "")")
            return true
        } }
        // Apple's audit can lock up inside the app it looks at (2026-12-29: its AXBinaryMonitor waiting
        // on the loader, our main thread idle) and give up after 5 minutes. A new launch frees it.
        do { try audit() } catch {
            print("A11Y \(name): the audit locked up, \(error.localizedDescription). Once more, in a new launch")
            app.terminate()
            app = launch(env)
            XCTAssertTrue(text(app, matching: ready).waitForExistence(timeout: 30), "\(name) again: /\(ready)/")
            then?(app)
            sleep(2)
            try audit()
        }
        let list = XCTAttachment(string: found.joined(separator: "\n"))
        list.name = "audit-" + name; list.lifetime = .keepAlways
        add(list)
        for f in found { print("A11Y \(name): \(f)") }
        app.terminate()
    }

    private static let picks = "A big one still waiting|Your first visit|A busy day|A year ago you wrote"

    func testUnexamined() throws { try screen("unexamined", ["APP_START_TAB": "unexamined"], Self.picks) }
    func testNarrative() throws { try screen("narrative", ["APP_START_TAB": "ledger"], "Spent|Paid or credited") }
    func testStory() throws { try screen("story", ["APP_START_TAB": "story"], "^\\d+ memos?$") }
    func testPurchase() throws { try screen("purchase", ["APP_START_ITEM": Fixture.withMemo], Fixture.withMemoTitle) }
    func testBlankPurchase() throws { try screen("purchase-blank", ["APP_START_ITEM": Fixture.unexamined], Fixture.unexaminedTitle) }
    func testSetting() throws { try screen("setting", ["APP_START_SETTING": "Denver Zoo"], "Denver Zoo") }
    func testSettingsThemes() throws { try screen("settings-themes", ["APP_START_TAB": "settings", "APP_START_PANE": "themes"], "Starter themes") }
    func testSettingsMoney() throws { try screen("settings-money", ["APP_START_TAB": "settings", "APP_START_PANE": "moneyIn"], "^Bring in purchases$|Import") }
    func testSettingsClaude() throws {
        try screen("settings-claude", ["APP_START_TAB": "settings", "APP_START_PANE": "claude"], "^Bring in purchases$|Connect Claude") { app in
            let address = self.text(app, matching: "mcp\\.centmemo\\.com")
            for _ in 0..<8 where !(address.exists && address.isHittable) { app.swipeUp(velocity: .slow) }
        }
    }
    func testShare() throws {
        try screen("share", ["APP_START_ITEM": Fixture.withMemo], Fixture.withMemoTitle) { app in
            let share = app.buttons["share-memo"]
            if share.waitForExistence(timeout: 10) { share.tap() }
            _ = app.segmentedControls["share-kind"].waitForExistence(timeout: 5)
        }
    }
    func testWalletExplained() throws {
        try screen("wallet-offer", ["APP_START_TAB": "settings", "APP_START_PANE": "moneyIn", "APP_SAMPLE_FINANCE": "1"], "^Bring in purchases$|Import") { app in
            let sync = app.buttons["wallet-sync"]
            for _ in 0..<8 where !(sync.exists && sync.isHittable) { app.swipeUp(velocity: .slow) }
        }
    }
    func testSignedOut() throws {
        let app = launch(["APP_TEST_EMAIL": "", "APP_TEST_PASSWORD": ""])
        _ = app.buttons["Sign in with Apple"].waitForExistence(timeout: 20)
        shot(app, "screen-signed-out")
    }
}
