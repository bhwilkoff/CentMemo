import XCTest
import os

/// Connect Apple Wallet with the DEBUG sample source (APP_SAMPLE_FINANCE=1):
/// the explanation shows before access is asked (FinanceKit Addendum 3.3), the
/// sync writes rows, a second sync adds no duplicates (Decision 057), and the
/// sample account is removed afterward so the data is left as found.
final class WalletSyncUITests: DeviceTestCase {
    func testSampleSyncIsIdempotent() {
        let app = launch(["APP_START_TAB": "settings", "APP_SAMPLE_FINANCE": "1", "APP_START_PANE": "moneyIn"])
        let button = app.buttons["wallet-sync"]
        XCTAssertTrue(text(app, matching: "^(Color|Bring in purchases)$").waitForExistence(timeout: 25))
        XCTAssertTrue(reach(app, button), "Connect Apple Wallet")
        XCTAssertTrue(reach(app, text(app, matching: "Claude never sees them"), swipes: 2), "disclosure shown before access is asked")
        button.tap()
        let result = app.staticTexts["wallet-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 20))
        XCTAssertTrue(result.label.hasPrefix("4 new or changed events from 2 accounts"), result.label)
        shot(app, "wallet-synced")
        button.tap()
        sleep(3)
        XCTAssertTrue(result.label.hasPrefix("4 new or changed events"), "upsert, not duplicate: \(result.label)")
        XCTAssertTrue(removeSampleAccount(), "sample account removed")
    }

    /// DESIGN K2: an account no longer shared is named with its own delete, then
    /// everything from Wallet goes; each asks first.
    func testDeleteWalletPurchases() {
        let app = launch(["APP_START_TAB": "settings", "APP_SAMPLE_FINANCE": "1", "APP_SAMPLE_UNSHARED": "1", "APP_START_PANE": "moneyIn"])
        addTeardownBlock { @MainActor in _ = self.removeSampleAccount() }
        let sync = app.buttons["wallet-sync"]
        XCTAssertTrue(text(app, matching: "^(Color|Bring in purchases)$").waitForExistence(timeout: 25))
        XCTAssertTrue(reach(app, sync))
        sync.tap()
        XCTAssertTrue(app.staticTexts["wallet-result"].waitForExistence(timeout: 20))
        let one = app.buttons["wallet-delete-one"], all = app.buttons["wallet-delete"]
        XCTAssertTrue(one.waitForExistence(timeout: 15), "the unshared account has its own delete")
        shot(app, "wallet-unshared")
        one.tap()
        XCTAssertTrue(app.alerts.buttons["Keep them"].waitForExistence(timeout: 5), "a way back")
        shot(app, "wallet-delete-asks")
        app.alerts.buttons["Delete purchases and memos"].tap()
        XCTAssertTrue(one.waitForNonExistence(timeout: 15), "that account is gone")
        XCTAssertTrue(all.exists, "the other stays")
        all.tap()
        app.alerts.buttons["Delete purchases and memos"].tap()
        XCTAssertTrue(all.waitForNonExistence(timeout: 15), "nothing from Wallet is left")
        XCTAssertEqual(sync.label, "Connect Apple Wallet")
    }

    /// Deletes the sample FinanceKit account (its transactions cascade) as the
    /// synthetic owner, through the same REST API the app uses.
    private func removeSampleAccount() -> Bool {
        let env = ProcessInfo.processInfo.environment
        guard let email = env["APP_TEST_EMAIL"], let password = env["APP_TEST_PASSWORD"] else { return false }
        let base = "https://qucsmmazfalbyduxlavl.supabase.co", key = "sb_publishable_XuubuEBTUKXkzttN2MUdzw_Aq7-q6YT"
        func call(_ req: URLRequest) -> (Int, Data) {
            let done = expectation(description: "http")
            let out = OSAllocatedUnfairLock(initialState: (0, Data()))
            URLSession.shared.dataTask(with: req) { d, r, _ in
                let answer = ((r as? HTTPURLResponse)?.statusCode ?? 0, d ?? Data())
                out.withLock { $0 = answer }
                done.fulfill()
            }.resume()
            wait(for: [done], timeout: 20)
            return out.withLock { $0 }
        }
        var signIn = URLRequest(url: URL(string: base + "/auth/v1/token?grant_type=password")!)
        signIn.httpMethod = "POST"; signIn.setValue(key, forHTTPHeaderField: "apikey"); signIn.setValue("application/json", forHTTPHeaderField: "Content-Type")
        signIn.httpBody = try? JSONSerialization.data(withJSONObject: ["email": email, "password": password])
        let (_, body) = call(signIn)
        guard let token = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["access_token"] as? String else { return false }
        var del = URLRequest(url: URL(string: base + "/rest/v1/accounts?source=eq.financekit&source_id=in.(sample-card,sample-cash)")!)
        del.httpMethod = "DELETE"; del.setValue(key, forHTTPHeaderField: "apikey"); del.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        return (200..<300).contains(call(del).0)
    }
}
