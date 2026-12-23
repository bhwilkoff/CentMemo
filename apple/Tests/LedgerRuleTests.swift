import Foundation
import Testing

/// Rules for purchases that come from Wallet and from exports.
@MainActor
struct LedgerRuleTests {
    private let denver = TimeZone(identifier: "America/Denver")!

    // MEASURES (function): an evening purchase stays on the day, and in the month, they made it
    // IF RED (1): fix LedgerDate.day before the build ships
    // SEEN RED: apple/Core/Models/Ledger.swift: `return string(d.addingTimeInterval(TimeInterval(zone.secondsFromGMT(for: d))))` -> `return string(d)`
    @Test func aSixPMPurchaseInDenverIsThatDay() throws {
        let evening = try #require(ISO8601DateFormatter().date(from: "2026-12-01T01:00:00Z"))
        #expect(LedgerDate.day(of: evening, in: denver) == "2026-11-30")
    }

    // MEASURES (function): a date with no time of day is not moved to the day before
    // IF RED (1): keep date-only values as they are
    // SEEN RED: apple/Core/Models/Ledger.swift: `if d.timeIntervalSince1970.truncatingRemainder(dividingBy: 86_400) == 0 { return string(d) }` -> ``
    @Test func aDateAloneKeepsItsDay() throws {
        let date = try #require(LedgerDate.date("2026-12-01"))
        #expect(LedgerDate.day(of: date, in: denver) == "2026-12-01")
    }

    // MEASURES (function): a purchase the bank removes keeps the memo they wrote on it
    // IF RED (1): do not ship the Wallet sync
    // SEEN RED: apple/Core/Finance/FinanceSource.swift: `(ids.filter { !storied.contains($0) }, ids.filter { storied.contains($0) })` -> `(ids, [])`
    @Test func aRemovedPurchaseWithAStoryIsKept() {
        let split = FinanceChanges.removal(of: ["memo", "bare"], storied: ["memo"])
        #expect(split.delete == ["bare"])
        #expect(split.keep == ["memo"])
    }

    // MEASURES (function): a bank file with Windows line endings imports its purchases
    // IF RED (1): fix parseCSV before the build ships
    // SEEN RED: apple/Core/Money/Money.swift: `var chars = Array(text.unicodeScalars.drop(while: { $0 == "\u{FEFF}" }))` -> `var chars = Array(text.map { $0 == "\r\n" ? " " : $0.unicodeScalars.first! }.drop(while: { $0 == "\u{FEFF}" }))`
    @Test func aCRLFExportImportsEveryRow() throws {
        let lf = MoneyTests.fixture
        let crlf = lf.replacingOccurrences(of: "\n", with: "\r\n")
        let rows = try Money.parseAppleCardCSV(crlf)
        #expect(rows.count == 7)
        #expect(rows == (try Money.parseAppleCardCSV(lf)))
    }

    // MEASURES (function): a 100 euro purchase is not shown to them as 100 dollars
    // IF RED (1): fix byCurrency before the build ships
    // SEEN RED: apple/Core/Money/Money.swift: `Dictionary(amounts.map { ($0.currency, $0.minor) }, uniquingKeysWith: +)` -> `Dictionary(amounts.map { ("USD", $0.minor) }, uniquingKeysWith: +)`
    @Test func currenciesAreNeverAdded() {
        let sums = Money.byCurrency([(currency: "USD", minor: 100), (currency: "EUR", minor: 10_000), (currency: "USD", minor: 50)])
        #expect(sums.map(\.currency) == ["EUR", "USD"])
        #expect(sums.map(\.minor) == [10_000, 150])
    }

    private struct Bank: FinanceSource {
        var unavailableReason: String? { nil }
        func requestAccess() async throws -> Bool { true }
        /// As FinanceKit does: only a reading from a token reports what was removed.
        func changes(since token: Data?) async throws -> FinanceChanges {
            FinanceChanges(deletedSourceIDs: token == nil ? [] : ["dropped"], newToken: Data((token == nil ? "all" : "some").utf8))
        }
    }

    // MEASURES (function): a pending charge the bank dropped does not stay in their Narrative after the update
    // IF RED (1): do not ship the Wallet sync
    // SEEN RED: apple/Core/Finance/FinanceSource.swift: `all.deletedSourceIDs += changes.deletedSourceIDs` -> ``
    @Test func readingEverythingAgainStillRemovesWhatTheBankRemoved() async throws {
        let again = try await FinanceSources.read(Bank(), since: Data("old".utf8), redating: true)
        #expect(again.newToken == Data("all".utf8))
        #expect(again.deletedSourceIDs == ["dropped"])
        let usual = try await FinanceSources.read(Bank(), since: Data("old".utf8), redating: false)
        #expect(usual.newToken == Data("some".utf8))
    }
}
