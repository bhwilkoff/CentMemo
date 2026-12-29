import XCTest

/// Deletes the account signed in on this phone, for real. It never runs by
/// itself: CENTMEMO_DELETE_REAL=1, with the person's own say-so each time
/// (Ben's, 2026-11-24). It sends no test sign-in.
final class DeleteAccountUITests: DeviceTestCase {
    func testDeleteAccount() throws {
        guard ProcessInfo.processInfo.environment["CENTMEMO_DELETE_REAL"] == "1" else {
            throw XCTSkip("deletes a real account; set CENTMEMO_DELETE_REAL=1 with the person's say-so")
        }
        let app = XCUIApplication()
        app.launchEnvironment = ["APP_MUTE": "1", "APP_START_TAB": "settings", "APP_START_PANE": "account"]
        app.launch()
        let button = app.buttons["Delete account"]
        if !button.waitForExistence(timeout: 15) { reach(app, button, swipes: 14) }
        XCTAssertTrue(button.exists, "signed in, with Delete account in Settings")
        guard button.exists else { return }
        XCTAssertFalse(text(app, matching: "test-.*@centmemo\\.com|review@centmemo\\.com").exists, "not a test account")
        shot(app, "delete-1-settings")
        // The way back works first.
        button.tap()
        let keep = app.alerts.buttons["Keep my account"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5), "a visible way back")
        shot(app, "delete-2-alert")
        guard keep.exists else { return }
        keep.tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5), "still signed in")
        button.tap()
        let really = app.alerts.buttons["Delete everything, permanently"]
        XCTAssertTrue(really.waitForExistence(timeout: 5))
        really.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sign in with Apple'")).firstMatch.waitForExistence(timeout: 30),
                      "deleted: the sign-in screen")
        shot(app, "delete-3-signed-out")
    }

    /// The same buttons with a made-up person, on the stand-in server alone (tools/local_stack).
    /// The server runs the shipped delete-account function; the Apple sheet needs a real account.
    func testDeleteThrowawayAccount() async throws {
        let runner = ProcessInfo.processInfo.environment
        guard TestServer.base.hasPrefix("http://127.0.0.1"), let email = runner["APP_TEST_LEAVER_EMAIL"], let password = runner["APP_TEST_LEAVER_PASSWORD"] else {
            throw XCTSkip("a throwaway person exists only on the stand-in server")
        }
        let before = try await signIn(email, password)
        XCTAssertEqual(before, 200, "the throwaway person exists")
        let app = launch(["APP_START_TAB": "settings", "APP_START_PANE": "account", "APP_TEST_EMAIL": email, "APP_TEST_PASSWORD": password])
        let button = app.buttons["Delete account"]
        XCTAssertTrue(reach(app, button, swipes: 14), "Delete account in Settings")
        guard button.exists else { return }
        button.tap()
        let keep = app.alerts.buttons["Keep my account"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5), "a visible way back")
        shot(app, "delete-alert")
        keep.tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5), "still signed in")
        let kept = try await signIn(email, password)
        XCTAssertEqual(kept, 200, "Keep my account keeps it")
        button.tap()
        let really = app.alerts.buttons["Delete everything, permanently"]
        XCTAssertTrue(really.waitForExistence(timeout: 5))
        really.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sign in with Apple'")).firstMatch.waitForExistence(timeout: 30), "deleted: the sign-in screen")
        shot(app, "deleted-signed-out")
        let after = try await signIn(email, password)
        XCTAssertEqual(after, 400, "the account is gone from the server")
    }

    private func signIn(_ email: String, _ password: String) async throws -> Int {
        var req = URLRequest(url: URL(string: TestServer.base + "/auth/v1/token?grant_type=password")!)
        req.httpMethod = "POST"
        req.setValue(TestServer.key, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])
        return (try await URLSession.shared.data(for: req).1 as? HTTPURLResponse)?.statusCode ?? 0
    }
}
