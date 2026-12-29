import Foundation

/// Any bank's CSV (Decision 078), one algorithm with js/money/money.js (goldens:
/// tests/fixtures/bank-files.json, read by both suites). What the file does not settle
/// (which number is the day, the currency, which sign is spending) is asked of the person
/// before anything is kept, never guessed in silence.
enum BankFile {
    enum DateOrder: String, Sendable { case dmy, mdy }

    enum ReadError: Error, LocalizedError, Equatable {
        case threeDecimals(String)
        var errorDescription: String? {
            switch self { case .threeDecimals(let c): "CentMemo can’t keep \(c) amounts yet." }
        }
    }

    struct Record: Sendable { let date: String, amount: Int, currency: String?, name: String, note: String, category: String }

    /// What the person says about a file, starting from what the file says itself.
    struct Answers: Sendable {
        var account = ""
        var order: DateOrder?
        var currency: String?
        /// A plain number is money spent, as some cards write it.
        var plainIsSpent: Bool?
    }

    private static let columns: [String: [String]] = [
        "date": ["transaction date", "date", "trans date", "date of transaction", "booking date", "date completed", "completed date", "posting date", "posted date", "started date", "value date",
                 "buchungstag", "buchungsdatum", "buchung", "datum", "transaktionsdatum", "transactiedatum", "boekdatum", "fecha", "fecha operacion", "fecha de operacion", "fecha de la operacion", "date operation", "date de l operation", "date de comptabilisation", "date comptable",
                 "data", "data operazione", "data contabile", "data movimento", "data mov", "bokforingsdag", "bokforingsdatum", "bokforingsdato", "dato"],
        "amount": ["amount", "transaction amount", "value", "gross", "betrag", "umsatz", "brutto", "montant", "brut", "importe", "importo", "valor", "bedrag", "belopp", "belop", "beloeb", "cad", "suma"],
        "out": ["debit", "debit amount", "money out", "paid out", "withdrawal", "withdrawals", "withdrawal amount", "withdrawal amt", "soll", "cargo", "cargos", "debito", "addebiti", "uscite", "dare"],
        "in": ["credit", "credit amount", "money in", "paid in", "deposit", "deposits", "deposit amount", "deposit amt", "haben", "abono", "abonos", "credito", "accrediti", "entrate", "avere"],
        "side": ["af bij", "debit credit", "credit debit", "dr cr", "cr dr", "direction"],
        "name": ["merchant", "merchant name", "payee", "counter party", "counterparty", "beguenstigter zahlungspflichtiger", "begunstigter zahlungspflichtiger", "auftraggeber empfanger", "zahlungsempfanger", "empfanger", "naam omschrijving", "name", "description", "transaction description", "description 1", "details", "transaction details", "narrative", "narration", "particulars", "text", "tekst",
                 "libelle", "libelle operation", "concepto", "descripcion", "descrizione", "causale", "descricao", "omschrijving", "beskrivning", "verwendungszweck", "buchungstext", "mededelingen", "description 2", "memo", "reference", "remarks", "notes"],
        "currency": ["currency", "ccy", "wahrung", "waehrung", "devise", "divisa", "moneda", "valuta", "munt", "moeda"],
        "category": ["category", "kategorie", "categorie", "categoria"],
    ]
    private static let symbols: [(Character, String)] = [("£", "GBP"), ("€", "EUR"), ("₹", "INR"), ("₩", "KRW"), ("₪", "ILS"), ("₺", "TRY"), ("₱", "PHP")]
    private static let threeDecimals: Set<String> = ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]

    static func headerWords(_ h: String) -> String {
        // NFD and its marks, as the web does it: folding would also change letters like ø and ß.
        let plain = String(String.UnicodeScalarView(h.decomposedStringWithCanonicalMapping.unicodeScalars.filter { !(0x300...0x36F).contains($0.value) }))
        return plain.lowercased().replacing(/\([^)]*\)/, with: " ").replacing(/[^a-z0-9]+/, with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// "-1.234,56", "1,234.56-", "(12.00)", "£5", "4 200 kr", "12.34 CR" -> hundredths. The last
    /// separator is the decimal one when one or two digits follow it.
    static func amount(_ text: String) throws -> Int {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines).replacing("\u{2212}", with: "-")
        let word = s.firstMatch(of: /\b([Cc][Rr]|[Dd][Rr])\b\.?$/).map { String($0.1).lowercased() }
        let neg = (s.hasPrefix("(") && s.hasSuffix(")")) || s.firstMatch(of: /^[^0-9]*-/) != nil || s.hasSuffix("-") || word == "dr"
        var d = s.filter { "0123456789.,".contains($0) }
        while let last = d.last, last == "." || last == "," { d.removeLast() }
        var whole = d[...], cents = ""
        if let i = d.lastIndex(where: { $0 == "." || $0 == "," }), (1...2).contains(d.distance(from: i, to: d.endIndex) - 1) {
            cents = String(d[d.index(after: i)...]); whole = d[..<i]
            if whole.contains(d[i]) { throw Money.ParseError.notAnAmount(text) }
        }
        let shape = /[0-9]{1,3}(,[0-9]{3})*|[0-9]{1,3}(\.[0-9]{3})*|[0-9]+|[0-9]{1,2}(,[0-9]{2})*,[0-9]{3}/
        guard !d.isEmpty, whole.isEmpty || whole.wholeMatch(of: shape) != nil,
              let w = whole.isEmpty ? 0 : Int(whole.filter(\.isNumber)), w < 90_000_000_000_000 else { throw Money.ParseError.notAnAmount(text) }
        let minor = w * 100 + (Int(cents.padding(toLength: 2, withPad: "0", startingAt: 0)) ?? 0)
        return neg ? -minor : minor
    }

    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    /// A date's numbers: settled, or two that only an order can tell apart.
    private enum Parts { case known(y: Int, m: Int, d: Int), either(a: Int, b: Int, y: Int) }

    private static func parts(_ text: String) -> Parts? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        func n(_ x: Substring) -> Int { Int(x) ?? 0 }
        func year(_ y: Substring) -> Int { y.count == 2 ? 2000 + n(y) : n(y) }
        func month(_ m: Substring) -> Int? { months.firstIndex(of: m.lowercased()).map { $0 + 1 } }
        if let m = s.firstMatch(of: /^([0-9]{4})[-\/.]([0-9]{1,2})[-\/.]([0-9]{1,2})(?![0-9])/) { return .known(y: n(m.1), m: n(m.2), d: n(m.3)) }
        if let m = s.wholeMatch(of: /([0-9]{4})([0-9]{2})([0-9]{2})/) { return .known(y: n(m.1), m: n(m.2), d: n(m.3)) }
        if let m = s.firstMatch(of: /^([0-9]{1,2})\.\s?([0-9]{1,2})\.\s?([0-9]{4}|[0-9]{2})(?![0-9])/) { return .known(y: year(m.3), m: n(m.2), d: n(m.1)) }
        if let m = s.firstMatch(of: /^([0-9]{1,2})[-\/ ]([0-9]{1,2})[-\/ ]([0-9]{4}|[0-9]{2})(?![0-9])/) { return .either(a: n(m.1), b: n(m.2), y: year(m.3)) }
        if let m = s.firstMatch(of: /^([0-9]{1,2})[- ]([A-Za-z]{3})[A-Za-z]*\.?,?[- ]([0-9]{4}|[0-9]{2})(?![0-9])/), let mo = month(m.2) { return .known(y: year(m.3), m: mo, d: n(m.1)) }
        if let m = s.firstMatch(of: /^([A-Za-z]{3})[A-Za-z]*\.? ([0-9]{1,2}),? ([0-9]{4})(?![0-9])/), let mo = month(m.1) { return .known(y: n(m.3), m: mo, d: n(m.2)) }
        return nil
    }

    /// nil when every date could be read both ways; day first too when none needs an order.
    static func dateOrder(_ texts: [String]) -> DateOrder? {
        let open = texts.compactMap { t -> (Int, Int)? in if case .either(let a, let b, _)? = parts(t) { (a, b) } else { nil } }
        if open.isEmpty || open.contains(where: { $0.0 > 12 }) { return .dmy }
        return open.contains { $0.1 > 12 } ? .mdy : nil
    }

    static func date(_ text: String, _ order: DateOrder?) throws -> String {
        let y: Int, m: Int, d: Int
        switch parts(text) {
        case .known(let ky, let km, let kd)?: (y, m, d) = (ky, km, kd)
        case .either(let a, let b, let ey)?: (y, m, d) = order == .mdy ? (ey, a, b) : (ey, b, a)
        case nil: throw Money.ParseError.notADate(text)
        }
        let leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
        guard (1...12).contains(m), (1...[31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1]).contains(d) else { throw Money.ParseError.notADate(text) }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    /// The file, read as far as the file settles it.
    struct Read: Sendable {
        let records: [Record]
        let order: DateOrder?
        let currency: String?
        /// nil when the file says which way each amount went.
        let plainIsSpent: Bool?
        var everyRowHasCurrency: Bool { !records.isEmpty && records.allSatisfy { $0.currency != nil } }
    }

    static func read(_ text: String) throws -> Read {
        func at(_ k: String, _ words: [String]) -> Int? { columns[k]!.first(where: words.contains).flatMap { words.firstIndex(of: $0) } }
        var found: ([[String]], Int)?
        for delimiter in [",", ";", "\t"] as [Unicode.Scalar] where found == nil {
            let rows = Money.parseCSV(text, delimiter: delimiter)
            if let i = rows.prefix(40).firstIndex(where: { r in
                let w = r.map(headerWords)
                return at("date", w) != nil && (at("amount", w) != nil || at("out", w) != nil)
            }) { found = (rows, i) }
        }
        guard let (rows, i) = found else { throw Money.ParseError.notAnExport }
        let words = rows[i].map(headerWords)
        let date = at("date", words), amountAt = at("amount", words), out = at("out", words), into = at("in", words)
        let side = at("side", words), currency = at("currency", words), category = at("category", words)
        let names = columns["name"]!.compactMap { words.firstIndex(of: $0) }
        let split = out != nil && (into != nil || amountAt == nil)
        func cell(_ r: [String], _ k: Int?) -> String { k.flatMap { $0 < r.count ? r[$0].trimmingCharacters(in: .whitespacesAndNewlines) : nil } ?? "" }
        func hasDigit(_ s: String) -> Bool { s.contains { "0123456789".contains($0) } }
        func code(_ t: String) -> String? {
            if let m = t.firstMatch(of: /\b([A-Z]{3})\b/), m.1 != "AMT" { return String(m.1) }
            return symbols.first { t.contains($0.0) }?.1
        }
        var records: [Record] = [], shown: String?
        for r in rows[(i + 1)...] {
            let day = cell(r, date), raw = split ? [cell(r, out), cell(r, into)] : [cell(r, amountAt)]
            guard hasDigit(day), raw.contains(where: hasDigit) else { continue }
            var amount: Int
            if split { amount = abs(hasDigit(raw[1]) ? try Self.amount(raw[1]) : 0) - abs(hasDigit(raw[0]) ? try Self.amount(raw[0]) : 0) }
            else {
                amount = try Self.amount(raw[0])
                if side != nil { amount = abs(amount) * (["debit", "dr", "d", "af", "out", "soll", "s"].contains(cell(r, side).lowercased()) ? -1 : 1) }
            }
            guard amount != 0 else { continue }
            let own = cell(r, currency)
            shown = shown ?? code(raw.joined(separator: " "))
            var said: [String] = []
            for k in names { let w = cell(r, k); if !w.isEmpty { said.append(w) } }
            var note: [String] = []
            for w in said where !note.contains(w) { note.append(w) }
            records.append(Record(date: day, amount: amount, currency: own.wholeMatch(of: /[A-Z]{3}/) != nil ? own : nil,
                                  name: said.first ?? "", note: note.joined(separator: " "), category: cell(r, category)))
        }
        let less = records.filter { $0.amount < 0 }.count
        return Read(records: records, order: dateOrder(records.map(\.date)), currency: code(cell(rows[i], split ? out : amountAt)) ?? shown,
                    plainIsSpent: split || side != nil ? nil : less * 2 < records.count)
    }

    static func rows(_ file: Read, _ a: Answers) throws -> [ImportRow] {
        var seen: [String: Int] = [:]
        let account = a.account.trimmingCharacters(in: .whitespaces)
        let order = a.order ?? file.order, flip = (a.plainIsSpent ?? file.plainIsSpent) == true
        return try file.records.map { r in
            let currency = r.currency ?? a.currency ?? file.currency ?? "USD"
            guard !threeDecimals.contains(currency) else { throw ReadError.threeDecimals(currency) }
            let day = try date(r.date, order), amount = flip ? -r.amount : r.amount
            let key = [account.lowercased(), day, String(amount), currency, r.note].joined(separator: "|")
            let n = seen[key, default: 0]
            seen[key] = n + 1
            return ImportRow(sourceID: "bank:" + Money.sha256Hex(key).prefix(32) + ":\(n)", txnDate: day, postedDate: nil, amountMinor: amount, currency: currency,
                             description: String(r.note.prefix(500)), merchant: String(r.name.prefix(200)), category: String(r.category.prefix(80)), txnType: "", status: "booked", mcc: nil)
        }
    }

    static func accountID(_ name: String) -> String { "bank:" + Money.sha256Hex(name.trimmingCharacters(in: .whitespaces).lowercased()).prefix(32) }

    /// UTF-8, UTF-16 with its mark, or the older encoding many banks still use.
    static func text(_ data: Data) -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]), let s = String(data: data, encoding: .utf16) { return s }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? String(decoding: data, as: UTF8.self)
    }
}

/// Any file a person brings, with only what the file left open to ask about.
struct OpenedFile: Sendable {
    enum Kind: Sendable { case known(Money.ExportKind), bank }
    let kind: Kind
    private let text: String
    private let bank: BankFile.Read?
    /// A date to show with the question, when every date could be read both ways.
    let askOrder: String?
    let askCurrency: Bool
    /// The starting answer, when the file doesn't say which sign is spending.
    let askPlainIsSpent: Bool?
    var asksAccount: Bool { if case .bank = kind { true } else { false } }
    var first: BankFile.Record? { bank?.records.first }
    /// The file's own lines, as it writes them.
    var records: [BankFile.Record] { bank?.records ?? [] }

    init(_ text: String) throws {
        self.text = text
        if let known = Money.detectExport(text) {
            kind = .known(known); bank = nil; askCurrency = false; askPlainIsSpent = nil
            askOrder = known == .paypal ? try Money.payPalOrder(text).undecided : nil
        } else {
            let file = try BankFile.read(text)
            kind = .bank; bank = file
            askOrder = file.order == nil ? file.records.first?.date : nil
            askCurrency = !file.everyRowHasCurrency && file.currency == nil
            askPlainIsSpent = file.plainIsSpent
        }
    }

    func rows(_ a: BankFile.Answers) throws -> [ImportRow] {
        if let bank { return try BankFile.rows(bank, a) }
        if case .known(.paypal) = kind { return try Money.parsePayPalCSV(text, order: a.order) }
        return try Money.parseAnyExport(text).1
    }
}
