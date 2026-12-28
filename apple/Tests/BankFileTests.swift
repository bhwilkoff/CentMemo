import Foundation
import Testing

/// Any bank's CSV (Decision 078), held to the web's own fixture (tests/fixtures/bank-files.json),
/// source IDs included, so a file imported on the phone and at centmemo.com is never kept twice.
@MainActor
struct BankFileTests {
    private struct Fixture: Decodable {
        struct File: Decodable { let name: String, text: String, ask: [String], answers: [String: String], rows: [Row] }
        struct Row: Decodable, Equatable {
            let day: String, minor: Int, currency: String, merchant: String
            init(day: String, minor: Int, currency: String, merchant: String) { (self.day, self.minor, self.currency, self.merchant) = (day, minor, currency, merchant) }
            init(from decoder: Decoder) throws {
                var c = try decoder.unkeyedContainer()
                day = try c.decode(String.self); minor = try c.decode(Int.self); currency = try c.decode(String.self); merchant = try c.decode(String.self)
            }
        }
        struct Amount: Decodable {
            let text: String, minor: Int
            init(from decoder: Decoder) throws { var c = try decoder.unkeyedContainer(); text = try c.decode(String.self); minor = try c.decode(Int.self) }
        }
        let amounts: [Amount], notAmounts: [String], dates: [[String?]], notDates: [[String]], files: [File], firstSourceIDs: [String], refused: [String]
    }
    private static let fixture: Fixture = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../tests/fixtures/bank-files.json").standardized
        return try! JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }()

    @Test func amountsAsBanksWriteThem() throws {
        for a in Self.fixture.amounts { #expect(try BankFile.amount(a.text) == a.minor, "\(a.text)") }
        for t in Self.fixture.notAmounts { #expect(throws: Money.ParseError.self, "\(t)") { try BankFile.amount(t) } }
    }

    @Test func dates() throws {
        for d in Self.fixture.dates { #expect(try BankFile.date(d[0]!, d[1].flatMap(BankFile.DateOrder.init)) == d[2]!, "\(d[0]!)") }
        for d in Self.fixture.notDates { #expect(throws: Money.ParseError.self, "\(d[0])") { try BankFile.date(d[0], BankFile.DateOrder(rawValue: d[1])) } }
        #expect(BankFile.dateOrder(["03/11/2026", "23/11/2026"]) == .dmy)
        #expect(BankFile.dateOrder(["03/11/2026", "11/23/2026"]) == .mdy)
        #expect(BankFile.dateOrder(["03/11/2026", "04/11/2026"]) == nil)
    }

    @Test func filesReadAsTheWebReadsThem() throws {
        for (f, id) in zip(Self.fixture.files, Self.fixture.firstSourceIDs) {
            let file = try OpenedFile(f.text)
            let asked = [file.asksAccount ? "account" : nil, file.askCurrency ? "currency" : nil, file.askOrder != nil ? "order" : nil, file.askPlainIsSpent != nil ? "spending" : nil].compactMap { $0 }
            #expect(asked == f.ask, "\(f.name)")
            let answers = BankFile.Answers(account: f.answers["account"] ?? "", order: f.answers["order"].flatMap(BankFile.DateOrder.init), currency: f.answers["currency"])
            let rows = try file.rows(answers)
            #expect(rows.map { Fixture.Row(day: $0.txnDate, minor: $0.amountMinor, currency: $0.currency, merchant: $0.merchant) } == f.rows, "\(f.name)")
            #expect(Set(rows.map(\.sourceID)).count == rows.count, "\(f.name)")
            #expect(rows.first?.sourceID == id, "\(f.name)")
        }
    }

    @Test func notAStatement() {
        for t in Self.fixture.refused { #expect(throws: Money.ParseError.notAnExport) { try OpenedFile(t) } }
    }

    @Test func encodingsAndCurrencies() throws {
        #expect(BankFile.text(Data([0x42, 0xE4, 0x63])) == "Bäc")
        #expect(Money.format(-120000, currency: "JPY") == "-JPY 1,200")
        let f = try OpenedFile("Date,Description,Amount\n2026-11-03,Sample,-1.50\n")
        #expect(throws: BankFile.ReadError.threeDecimals("KWD")) { try f.rows(.init(account: "A", currency: "KWD")) }
    }
}
