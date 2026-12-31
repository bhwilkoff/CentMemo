#if SHOTS
import Foundation

/// The capture build's whole server (tools/shots.json, docs/SCREEN-CAPTURE.md in the
/// template): invented purchases and memos, the same as tools/shots_web.js. A build made
/// with SHOTS is another app (its id ends in .shots), holds no address of the real server,
/// and answers every request here, so its pictures can show nobody's money.
nonisolated enum ShotsServer {
    static let url = URL(string: "https://shots.invalid")!
    static let signedOut = ProcessInfo.processInfo.environment["APP_SIGNED_OUT"] == "1"

    /// The fixed day the pictures are taken on (APP_NOW), so a row's date never gains a year.
    static let now: Date = ProcessInfo.processInfo.environment["APP_NOW"]
        .flatMap { ISO8601DateFormatter().date(from: $0) } ?? Date()

    static func id(_ n: Int) -> String { String(format: "a0000000-0000-4000-8000-0000000000%02d", n) }
    static let userID = "00000000-0000-4000-8000-000000000001"
    static let email = "sam.rivera@example.com"

    private static var themes: [[String: Any]] { [
        ["id": id(91), "name": "Time with my kids", "color": "sky", "created_at": "2026-02-01T00:00:00Z"],
        ["id": id(92), "name": "Great meals", "color": "apricot", "created_at": "2026-02-01T00:00:01Z"],
        ["id": id(93), "name": "Being outside", "color": "pistachio", "created_at": "2026-02-01T00:00:02Z"],
    ] }

    private static let purchases: [(String, String, Int, String)] = [
        ("2026-06-13", "Tattered Cover", 3812, "Shopping"), ("2026-06-12", "Blue Pan Pizza", 6437, "Restaurants"),
        ("2026-06-11", "King Soopers", 14286, "Grocery"), ("2026-06-10", "Denver Zoo", 8200, "Entertainment"),
        ("2026-06-08", "Shell", 5120, "Gas"), ("2026-06-07", "Water Grill", 18640, "Restaurants"),
        ("2026-06-06", "Snowbird", 31200, "Entertainment"), ("2026-06-05", "Patagonia", 12900, "Shopping"),
        ("2026-05-28", "City Park Boathouse", 2400, "Entertainment"), ("2026-05-19", "Sweet Cow", 1875, "Restaurants"),
        ("2026-05-09", "Denver Botanic Gardens", 4600, "Entertainment"), ("2026-04-18", "Mount Falcon Trail Shop", 3250, "Shopping"),
    ]

    private static let memos: [String: (String, [Int])] = [
        "Denver Zoo": ("First cold day of the year. The kids raced to the penguins and we stayed until closing.", [0, 2]),
        "Blue Pan Pizza": ("Birthday dinner. Ordered two pies because nobody could agree.", [1, 0]),
        "Water Grill": ("Anniversary. Worth every cent; we should do this more than once a year.", [1]),
        "Snowbird": ("Opening weekend lift ticket. Three runs before the wind closed the top.", [2]),
        "City Park Boathouse": ("Paddle boats. Ana steered us into the fountain twice and could not stop laughing.", [0, 2]),
        "Sweet Cow": ("Cones after the recital.", [0]),
        "Denver Botanic Gardens": ("The corpse flower had not opened yet. We are going back.", [2]),
    ]

    private static func rows(_ table: String) -> [[String: Any]] {
        let txns: [[String: Any]] = purchases.enumerated().map { i, p in
            var row: [String: Any] = [
                "id": id(i + 1), "account_id": id(80), "txn_date": p.0, "posted_date": p.0, "amount_minor": -p.2, "currency": "USD",
                "description": "\(p.1.uppercased()) DENVER CO USA", "merchant": p.1, "category": p.3, "plain_category": p.3,
                "txn_type": "purchase", "status": "booked", "source": "csv", "accounts": ["display_name": "Apple Card"],
            ]
            if let memo = memos[p.1] {
                row["memos"] = ["body": memo.0, "transaction_id": id(i + 1),
                                "memo_values": memo.1.map { ["value_id": themes[$0]["id"]!, "life_values": ["name": themes[$0]["name"]!]] }]
            }
            return row
        }
        switch table {
        case "transactions": return txns
        case "unexamined_transactions": return txns.filter { $0["memos"] == nil }
        case "life_values": return themes
        case "memos": return txns.compactMap { $0["memos"] as? [String: Any] }
        case "memo_values":
            return txns.flatMap { t -> [[String: Any]] in
                let memo = t["memos"] as? [String: Any]
                return (memo?["memo_values"] as? [[String: Any]] ?? []).map { ["transaction_id": t["id"]!, "value_id": $0["value_id"]!] }
            }
        case "accounts": return [["id": id(80), "display_name": "Apple Card", "source": "csv", "source_id": "applecard"]]
        case "profiles": return [["ground": "aqua"]]
        default: return []
        }
    }

    /// PostgREST's filters, as far as APIClient uses them.
    private static func passes(_ row: [String: Any], _ column: String, _ rule: String) -> Bool {
        let parts = rule.split(separator: ".", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return true }
        let have = row[column].map { "\($0)" } ?? ""
        let value = parts[1]
        switch parts[0] {
        case "eq": return have == value
        case "gte": return have >= value
        case "lte": return have <= value
        case "in": return value.trimmingCharacters(in: CharacterSet(charactersIn: "()")).split(separator: ",")
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }.contains(have)
        case "ilike":
            let pattern = NSRegularExpression.escapedPattern(for: value.trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
                .replacingOccurrences(of: "\\*", with: ".*").replacingOccurrences(of: "%", with: ".*")
            return have.range(of: "^\(pattern)$", options: [.regularExpression, .caseInsensitive]) != nil
        default: return true
        }
    }

    /// The names at the top level of a PostgREST select: "id,memos!inner(body,x(y))" asks for id and memos.
    private static func columns(_ select: String) -> Set<String> {
        var out: Set<String> = [], name = "", depth = 0
        for c in select + "," {
            if c == "(" { depth += 1 } else if c == ")" { depth -= 1 } else if depth == 0 {
                if c == "," { out.insert(String(name.prefix { $0 != "!" })); name = "" } else { name.append(c) }
            }
        }
        return out
    }

    static func answer(_ path: String, _ query: [URLQueryItem], _ method: String) throws -> Data {
        var out: [[String: Any]] = []
        if path == "rest/v1/rpc/memo_suggestions" {
            out = [["kind": "first_visit", "transaction_id": id(1), "moment": "find"],
                   ["kind": "biggest_month", "transaction_id": id(3), "moment": "groceries"],
                   ["kind": "busy_day", "transaction_id": id(8), "moment": "shop"]]
        } else if path == "rest/v1/rpc/claude_wallet" {
            out = [["offered": false, "allowed": false]]
        } else if method == "GET", path.hasPrefix("rest/v1/") {
            let table = String(path.dropFirst("rest/v1/".count))
            let value = { (name: String) in query.first { $0.name == name }?.value }
            out = rows(table)
            if value("select")?.contains("memos!inner") == true { out = out.filter { $0["memos"] != nil } }
            for item in query where !["select", "order", "limit", "offset", "or", "on_conflict"].contains(item.name) {
                out = out.filter { passes($0, item.name, item.value ?? "") }
            }
            if let either = value("or") {
                let parts = either.dropFirst().dropLast().split(separator: ",").map { $0.split(separator: ".", maxSplits: 1).map(String.init) }
                out = out.filter { row in parts.contains { $0.count == 2 && passes(row, $0[0], $0[1]) } }
            }
            if let order = value("order")?.split(separator: ",").first {
                let parts = order.split(separator: ".").map(String.init)
                out.sort { a, b in
                    let x = a[parts[0]].map { "\($0)" } ?? "", y = b[parts[0]].map { "\($0)" } ?? ""
                    return parts.last == "desc" ? x > y : x < y
                }
            }
            out = Array(out.dropFirst(Int(value("offset") ?? "") ?? 0))
            if let limit = value("limit").flatMap(Int.init) { out = Array(out.prefix(limit)) }
            // Only the columns asked for, as the server answers: some rows are read as text alone.
            if let select = value("select"), select != "*" {
                let asked = columns(select)
                out = out.map { row in row.filter { asked.contains($0.key) } }
            }
        }
        return try JSONSerialization.data(withJSONObject: out)
    }
}
#endif
