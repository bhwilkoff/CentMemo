import Foundation
import CryptoKit

/// The money core, ported from js/money/money.js (Decision 057). Amounts are
/// signed integer minor units: negative left the account. Never Double.
/// apple/Tests/MoneyTests.swift holds the same goldens as tests/money.test.mjs,
/// including the web parser's exact source IDs, so the two stay one algorithm.
enum Money {
    enum ParseError: Error, LocalizedError, Equatable {
        case notAnAmount(String), notADate(String), empty, notAppleCard(String), notAnExport
        var errorDescription: String? {
            switch self {
            case .notAnAmount(let s): "Not an amount: \(s)"
            case .notADate(let s): "Not a date: \(s)"
            case .empty: "The file is empty."
            case .notAppleCard(let col): "This is not an Apple Card export: no \"\(col)\" column."
            case .notAnExport: "CentMemo couldn’t find a date and an amount in this file. It reads CSV files from a bank, Apple Card, Venmo, PayPal, or Cash App."
            }
        }
    }

    /// "12.34", "-1,234.5", "$7" -> integer cents.
    static func toMinor(_ text: String) throws -> Int {
        let s = text.trimmingCharacters(in: .whitespaces).filter { !"$, ".contains($0) }
        let pattern = /^([-+])?(\d+)(?:\.(\d{0,2}))?$/
        guard let m = s.wholeMatch(of: pattern), let whole = Int(m.2) else { throw ParseError.notAnAmount(text) }
        let fraction = String(m.3 ?? "").padding(toLength: 2, withPad: "0", startingAt: 0)
        let minor = whole * 100 + (Int(fraction) ?? 0)
        return m.1 == "-" ? -minor : minor
    }

    static func format(_ minor: Int, currency: String = "USD") -> String {
        let sign = minor < 0 ? "-" : ""
        let abs = Swift.abs(minor)
        let whole = (abs / 100).formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US")))
        let cents = String(format: "%02d", abs % 100)
        let symbol = currency == "USD" ? "$" : currency + " "
        // Every amount is kept in hundredths; a currency with no cents is shown without them.
        return "\(sign)\(symbol)\(whole)" + (noCents.contains(currency) && cents == "00" ? "" : ".\(cents)")
    }
    private static let noCents: Set<String> = ["JPY", "KRW", "VND", "CLP", "ISK", "PYG", "UGX", "RWF", "XAF", "XOF", "XPF"]

    /// RFC 4180 CSV: quoted fields, doubled quotes, CRLF or LF.
    static func parseCSV(_ text: String, delimiter: Unicode.Scalar = ",") -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = ""
        var quoted = false
        // Scalars, as the web reads code units: Swift's Characters join "\r\n" into one,
        // which matched neither case, and a CRLF file became a single row.
        var chars = Array(text.unicodeScalars.drop(while: { $0 == "\u{FEFF}" }))
        chars.append("\n")
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" && i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 2; continue }
                if c == "\"" { quoted = false; i += 1; continue }
                field.unicodeScalars.append(c); i += 1; continue
            }
            switch c {
            case "\"": quoted = true
            case delimiter: row.append(field); field = ""
            case "\r": break
            case "\n": row.append(field); rows.append(row); row = []; field = ""
            default: field.unicodeScalars.append(c)
            }
            i += 1
        }
        return rows.filter { $0.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }

    /// Amounts in each currency, never added across them.
    static func byCurrency(_ amounts: [(currency: String, minor: Int)]) -> [(currency: String, minor: Int)] {
        Dictionary(amounts.map { ($0.currency, $0.minor) }, uniquingKeysWith: +).sorted { $0.key < $1.key }.map { (currency: $0.key, minor: $0.value) }
    }

    /// MM/DD/YYYY -> YYYY-MM-DD
    static func isoDate(_ text: String) throws -> String {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: "/")
        guard parts.count == 3, let mo = Int(parts[0]), let d = Int(parts[1]), parts[2].count == 4 else {
            throw ParseError.notADate(text)
        }
        return String(format: "%@-%02d-%02d", String(parts[2]), mo, d)
    }

    static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static let appleCardColumns = ["Transaction Date", "Clearing Date", "Description", "Merchant",
                                   "Category", "Type", "Amount (USD)"]

    /// Apple Card CSV export -> rows ready to upsert. Purchases are positive in
    /// the export; CentMemo flips them so spending is negative.
    static func parseAppleCardCSV(_ text: String) throws -> [ImportRow] {
        let rows = parseCSV(text)
        guard let header = rows.first?.map({ $0.trimmingCharacters(in: .whitespaces) }) else { throw ParseError.empty }
        var col: [String: Int] = [:]
        for name in appleCardColumns {
            guard let idx = header.firstIndex(of: name) else { throw ParseError.notAppleCard(name) }
            col[name] = idx
        }
        var seen: [String: Int] = [:]
        var out: [ImportRow] = []
        for f in rows.dropFirst() {
            func get(_ name: String) -> String {
                let i = col[name]!
                return i < f.count ? f[i].trimmingCharacters(in: .whitespaces) : ""
            }
            let clearing = get("Clearing Date")
            let exportAmount = try toMinor(get("Amount (USD)"))
            var row = ImportRow(
                sourceID: "",
                txnDate: try isoDate(get("Transaction Date")),
                postedDate: clearing.isEmpty ? nil : try isoDate(clearing),
                amountMinor: -exportAmount,
                currency: "USD",
                description: String(get("Description").prefix(500)),
                merchant: String(get("Merchant").prefix(200)),
                category: String(get("Category").prefix(80)),
                txnType: String(get("Type").prefix(40)),
                status: clearing.isEmpty ? "pending" : "booked",
                mcc: nil)
            let key = [row.txnDate, String(exportAmount), row.description, row.merchant, row.txnType].joined(separator: "|")
            let n = seen[key, default: 0]
            seen[key] = n + 1
            row.sourceID = "applecard:" + sha256Hex(key).prefix(32) + ":\(n)"
            out.append(row)
        }
        return out
    }

    // MARK: Other sources (S1/S2): Venmo, PayPal, Cash App. One algorithm with
    // js/money/money.js; goldens: tests/fixtures/{venmo,paypal,cashapp}-sample.csv,
    // read by both suites. Formats: docs/research/p2p-csv-export-paths.md.

    enum ExportKind: String, Sendable { case applecard, venmo, paypal, cashapp
        var displayName: String {
            switch self { case .applecard: "Apple Card"; case .venmo: "Venmo"; case .paypal: "PayPal"; case .cashapp: "Cash App" }
        }
        var accountKind: String { self == .applecard ? "liability" : "asset" }
        var institution: String {
            switch self { case .applecard: "Apple"; case .venmo: "Venmo"; case .paypal: "PayPal"; case .cashapp: "Block" }
        }
    }

    /// "- $65.00", "+ $10.00", "-$2.90", "($2.90)", "-6.99", "1,234.50" -> cents.
    static func looseMinor(_ text: String) throws -> Int {
        var s = text.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { throw ParseError.notAnAmount("(empty)") }
        let paren = s.hasPrefix("(") && s.hasSuffix(")")
        s = s.filter { !"()$, ".contains($0) }
        let neg = paren || s.hasPrefix("-")
        if s.hasPrefix("-") || s.hasPrefix("+") { s.removeFirst() }
        let n = try toMinor(s)
        return neg ? -n : n
    }

    private static func header(_ rows: [[String]], _ must: [String]) throws -> (Int, [String: Int]) {
        guard let i = rows.firstIndex(where: { r in must.allSatisfy { m in r.contains { $0.trimmingCharacters(in: .whitespaces) == m } } }) else {
            throw ParseError.notAppleCard(must.joined(separator: "\", \""))
        }
        var col: [String: Int] = [:]
        for (k, c) in rows[i].enumerated() {
            let t = c.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty, col[t] == nil { col[t] = k }
        }
        return (i, col)
    }

    private static func cell(_ r: [String], _ col: [String: Int], _ name: String) -> String {
        guard let k = col[name], k < r.count else { return "" }
        return r[k].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func row(_ id: String, _ date: String, _ amount: Int, _ currency: String, note: String,
                            merchant: String, type: String, booked: Bool) -> ImportRow {
        ImportRow(sourceID: id, txnDate: date, postedDate: nil, amountMinor: amount, currency: currency,
                  description: String(note.prefix(500)), merchant: String(merchant.prefix(200)), category: "",
                  txnType: String(type.prefix(40)), status: booked ? "booked" : "pending", mcc: nil)
    }

    static func parseVenmoCSV(_ text: String) throws -> [ImportRow] {
        let rows = parseCSV(text)
        let (i, col) = try header(rows, ["ID", "Datetime", "Amount (total)"])
        return try rows.dropFirst(i + 1).compactMap { r in
            let id = cell(r, col, "ID")
            guard id.count >= 6, id.allSatisfy(\.isNumber) else { return nil }
            let amount = try looseMinor(cell(r, col, "Amount (total)"))
            let status = cell(r, col, "Status").lowercased()
            return row("venmo:" + id, String(cell(r, col, "Datetime").prefix(10)), amount, "USD",
                       note: cell(r, col, "Note"), merchant: cell(r, col, amount < 0 ? "To" : "From"),
                       type: cell(r, col, "Type"), booked: status == "complete" || status == "completed")
        }
    }

    /// PayPal writes dates and amounts the way the account's own country does. The order is
    /// read from the file; one with only dollars in it is a US report when its dates don't
    /// say. `undecided` is a date to ask about when nothing settles it.
    static func payPalOrder(_ text: String) throws -> (order: BankFile.DateOrder?, undecided: String?) {
        let rows = parseCSV(text)
        let (i, col) = try header(rows, ["Date", "Gross", "Transaction ID"])
        let body = rows.dropFirst(i + 1).filter { !cell($0, col, "Transaction ID").isEmpty }
        let dates = body.map { cell($0, col, "Date") }
        if let order = BankFile.dateOrder(dates) { return (order, nil) }
        return body.allSatisfy { ["", "USD"].contains(cell($0, col, "Currency")) } ? (.mdy, nil) : (nil, dates.first)
    }

    static func parsePayPalCSV(_ text: String, order: BankFile.DateOrder? = nil) throws -> [ImportRow] {
        let rows = parseCSV(text)
        let (i, col) = try header(rows, ["Date", "Gross", "Transaction ID"])
        let by = try order ?? payPalOrder(text).order ?? .mdy
        return try rows.dropFirst(i + 1).compactMap { r in
            let id = cell(r, col, "Transaction ID")
            guard !id.isEmpty, cell(r, col, "Balance Impact").lowercased() != "memo" else { return nil }
            let note = [cell(r, col, "Note"), cell(r, col, "Subject"), cell(r, col, "Item Title")].first { !$0.isEmpty } ?? ""
            let currency = cell(r, col, "Currency")
            return row("paypal:" + id, try BankFile.date(cell(r, col, "Date"), by), try BankFile.amount(cell(r, col, "Gross")),
                       currency.isEmpty ? "USD" : currency, note: note, merchant: cell(r, col, "Name"),
                       type: cell(r, col, "Type"), booked: cell(r, col, "Status").lowercased() == "completed")
        }
    }

    static func parseCashAppCSV(_ text: String) throws -> [ImportRow] {
        let rows = parseCSV(text)
        let (i, col) = try header(rows, ["Transaction ID", "Date", "Amount"])
        return try rows.dropFirst(i + 1).compactMap { r in
            let id = cell(r, col, "Transaction ID"), status = cell(r, col, "Status"), type = cell(r, col, "Transaction Type")
            guard !id.isEmpty, status.lowercased() != "failed", !type.lowercased().contains("notification") else { return nil }
            let name = cell(r, col, "Name of sender/receiver"), notes = cell(r, col, "Notes")
            let currency = cell(r, col, "Currency")
            // On Cash Card purchases Notes holds the store, not a note.
            return row("cashapp:" + id, String(cell(r, col, "Date").prefix(10)), try looseMinor(cell(r, col, "Amount")),
                       currency.isEmpty ? "USD" : currency, note: name.isEmpty ? "" : notes,
                       merchant: name.isEmpty ? notes : name, type: type,
                       booked: !(status.lowercased().contains("refund") || status.lowercased().contains("fail")))
        }
    }

    /// Which export a file is, by its header.
    static func detectExport(_ text: String) -> ExportKind? {
        let head = parseCSV(String(text.prefix(20000))).prefix(12).map { $0.map { $0.trimmingCharacters(in: .whitespaces) } }
        func has(_ names: String...) -> Bool { head.contains { r in names.allSatisfy(r.contains) } }
        if has("Transaction Date", "Clearing Date", "Amount (USD)") { return .applecard }
        if has("ID", "Datetime", "Amount (total)") { return .venmo }
        if has("Gross", "Balance Impact") { return .paypal }
        if has("Transaction ID", "Name of sender/receiver") { return .cashapp }
        return nil
    }

    static func parseAnyExport(_ text: String) throws -> (ExportKind, [ImportRow]) {
        switch detectExport(text) {
        case .applecard: return (.applecard, try parseAppleCardCSV(text))
        case .venmo: return (.venmo, try parseVenmoCSV(text))
        case .paypal: return (.paypal, try parsePayPalCSV(text))
        case .cashapp: return (.cashapp, try parseCashAppCSV(text))
        case nil: throw ParseError.notAnExport
        }
    }

    // MARK: Store names (D8), one algorithm with js/money/money.js
    // (golden: tests/fixtures/merchant-names.json, read by both suites).

    private static func replacing(_ s: String, _ pattern: String, with t: String = "", options: NSRegularExpression.Options = []) -> String {
        let rx = try! NSRegularExpression(pattern: pattern, options: options)
        return rx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: t)
    }

    /// The bank's descriptor cleaned for people, conservatively; the raw string is
    /// kept beside it and a rename the person makes wins.
    static func cleanMerchant(_ raw: String) -> String {
        var s = replacing(raw, #"\s+"#, with: " ").trimmingCharacters(in: .whitespaces)
        s = replacing(s, #"^(?:SQ|TST|SP|PP|PAYPAL|DD|GOOGLE|IC|POS|PY|BT)\s*\*\s*"#, options: .caseInsensitive)
        s = replacing(s, #"\s*\*.*$"#)
        s = replacing(s, #"\s+(?:#\s*)?\d{3,}$"#)
        s = replacing(s, #"\s+#\d+$"#).trimmingCharacters(in: .whitespaces)
        if !s.isEmpty, s.rangeOfCharacter(from: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz")) == nil {
            var out = "", prev: Character? = nil
            for c in s.lowercased() {
                let boundary = prev == nil || " -/&('".contains(prev!)
                out.append(boundary && c.isLowercase && c.isASCII ? Character(c.uppercased()) : c)
                prev = c
            }
            // "Joe'S" -> "Joe's": a capital after an apostrophe at a word's end.
            while let m = out.range(of: #"'[A-Z](?=\s|$)"#, options: .regularExpression) {
                out.replaceSubrange(m, with: out[m].lowercased())
            }
            s = out
        }
        return s
    }

    /// One or two letters for the tile ("King Soopers" -> "KS"), skipping a leading "The".
    static func merchantInitials(_ name: String) -> String {
        let trimmed = replacing(name, #"\.(?:com|net|org)$"#, options: .caseInsensitive)
        var words = trimmed.split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) }).map(String.init)
        if words.count > 1, words[0].lowercased() == "the" { words.removeFirst() }
        let s = words.prefix(2).map { $0.prefix(1).uppercased() }.joined()
        return s.isEmpty ? "?" : s
    }

    /// D8: the ilike pattern that finds every raw descriptor a Setting's name came
    /// from ("Blue Bottle Coffee" -> "*Blue*Bottle*Coffee*"), as the web's settingPattern.
    static func settingPattern(_ name: String) -> String {
        let words = name.split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) })
        return words.isEmpty ? "" : "*" + words.joined(separator: "*") + "*"
    }

    /// Decision 080: which of six kinds a category is, for the store tile's mark. Only the
    /// category's own words count; anything else is no kind (never read from the store's name).
    enum CategoryFamily: String, CaseIterable, Sendable { case food, travel, home, health, fun, shopping }
    static func categoryFamily(_ category: String) -> CategoryFamily? {
        switch category.trimmingCharacters(in: .whitespaces).lowercased() {
        case "restaurants", "grocery", "groceries", "food & drink", "alcohol": .food
        case "gas", "transportation", "airlines", "hotels", "travel", "automotive": .travel
        case "utilities", "insurance", "services", "home", "bills & utilities": .home
        case "medical", "health", "health & wellness": .health
        case "entertainment": .fun
        case "shopping": .shopping
        default: nil
        }
    }

    /// FNV-1a (32-bit) of the lowercased name, mod `count`: which tile hue a store wears.
    static func merchantHue(_ name: String, count: Int = 6) -> Int {
        var h: UInt32 = 0x811c9dc5
        for b in name.lowercased().utf8 { h ^= UInt32(b); h = h &* 0x01000193 }
        return Int(h % UInt32(count))
    }
}

/// The account an imported file goes into.
struct ImportAccount: Sendable {
    let sourceID: String, kind: String, displayName: String, institution: String, currency: String
    init(_ k: Money.ExportKind) {
        (sourceID, kind, displayName, institution, currency) = (k.rawValue, k.accountKind, k.displayName, k.institution, "USD")
    }
    init(bank name: String, rows: [ImportRow], card: Bool) {
        let name = String(name.trimmingCharacters(in: .whitespaces).prefix(120))
        (sourceID, kind, displayName, institution, currency) = (BankFile.accountID(name), card ? "liability" : "asset", name, "", rows.first?.currency ?? "USD")
    }
}

/// One transaction on its way into the ledger, from a CSV export or FinanceKit.
struct ImportRow: Codable, Equatable, Sendable {
    var sourceID: String
    var txnDate: String
    var postedDate: String?
    var amountMinor: Int
    var currency: String
    var description: String
    var merchant: String
    var category: String
    var txnType: String
    var status: String
    var mcc: Int?
    /// FinanceKit only: which account the row belongs to (not sent as a column).
    var accountSourceID: String? = nil

    enum CodingKeys: String, CodingKey {
        case sourceID = "source_id", txnDate = "txn_date", postedDate = "posted_date", amountMinor = "amount_minor"
        case currency, description, merchant, category, txnType = "txn_type", status, mcc
    }

    /// Every key on every row, nil as null: PostgREST refuses a bulk insert whose
    /// objects differ ("All object keys must match"; Ben's first FinanceKit sync,
    /// 2026-11-22). The synthesized encoder would drop nil optionals.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(sourceID, forKey: .sourceID); try c.encode(txnDate, forKey: .txnDate)
        try c.encode(postedDate, forKey: .postedDate); try c.encode(amountMinor, forKey: .amountMinor)
        try c.encode(currency, forKey: .currency); try c.encode(description, forKey: .description)
        try c.encode(merchant, forKey: .merchant); try c.encode(category, forKey: .category)
        try c.encode(txnType, forKey: .txnType); try c.encode(status, forKey: .status); try c.encode(mcc, forKey: .mcc)
    }
}

/// A FinanceKit account as CentMemo stores it, with every key on every row
/// (an Apple Cash account has no credit limit; see ImportRow.encode).
struct FinanceAccountRow: Encodable, Sendable {
    var sourceID: String, kind: String, displayName: String, institution: String, currency: String
    var creditLimitMinor: Int?
    enum CodingKeys: String, CodingKey {
        case source, sourceID = "source_id", kind, displayName = "display_name", institution, currency, creditLimitMinor = "credit_limit_minor"
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode("financekit", forKey: .source); try c.encode(sourceID, forKey: .sourceID); try c.encode(kind, forKey: .kind)
        try c.encode(displayName, forKey: .displayName); try c.encode(institution, forKey: .institution)
        try c.encode(currency, forKey: .currency); try c.encode(creditLimitMinor, forKey: .creditLimitMinor)
    }
}
