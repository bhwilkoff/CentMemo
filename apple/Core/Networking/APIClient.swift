import Foundation
import os

/// The one client every view goes through (AGENTS.md hard rule), the Swift twin
/// of js/api.js. Talks to Supabase's REST endpoints directly with URLSession
/// (no third-party packages). Row-level security does the scoping.
/// Money stays integer minor units end to end (Decision 057).
///
/// The JWT is refreshed before every call that is about to expire, and once
/// more on a 401 (Decision 011).
final class APIClient {
    static let shared = APIClient()

    #if SHOTS
    /// The capture build holds no address of the real server (ShotsServer answers it).
    static let projectURL = ShotsServer.url
    static let publishableKey = "shots"
    #else
    static let projectURL = testServer?.url ?? URL(string: "https://qucsmmazfalbyduxlavl.supabase.co")!
    /// Publishable key: safe in the app; RLS is the guard.
    static let publishableKey = testServer?.key ?? "sb_publishable_XuubuEBTUKXkzttN2MUdzw_Aq7-q6YT"
    #endif
    /// DEBUG door (APP_SERVER, APP_SERVER_KEY): the stand-in server on this same computer
    /// (tools/local_stack), for simulator tests. Any other address is ignored.
    private static let testServer: (url: URL, key: String)? = {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let url = env["APP_SERVER"].flatMap(URL.init(string:)), url.host() == "127.0.0.1", let key = env["APP_SERVER_KEY"] { return (url, key) }
        #endif
        return nil
    }()
    /// The connector's public address (workers/mcp-proxy on Cloudflare); the old Supabase address still works.
    static let mcpURL = "https://mcp.centmemo.com"

    struct Session: Codable {
        var accessToken: String
        var refreshToken: String
        var expiresAt: Double
        var userID: String
        var email: String?
    }

    enum APIError: Error, LocalizedError {
        case server(String), refused(String, code: Int), signedOut, decoding(String)
        var errorDescription: String? {
            switch self {
            case .server(let m): m
            case .refused(let m, _): m
            case .signedOut: "You're signed out. Sign in again."
            case .decoding(let m): "CentMemo couldn't read the answer: \(m)"
            }
        }
    }

    /// Each memo's last send and the one on its way (MemoOutbox).
    var delivered: [String: MemoDelivery] = [:]
    var sending: [String: Task<Void, Error>] = [:]

    private(set) var session: Session? {
        didSet {
            #if !SHOTS
            if let session, let data = try? JSONEncoder().encode(session) { Keychain.save(data, account: "session") }
            else { Keychain.delete(account: "session") }
            #endif
            // Nothing one person named is read by the next, however the session ended.
            Self.signedInID.withLock { [id = session?.userID] in $0 = id }
            if oldValue?.userID != session?.userID {
                settingNames = nil
                settingPlaces = nil
                Themes.current = [:]
                ReadStore.wipeReads()
            }
        }
    }

    /// No URLCache and no cookies: answers are kept only by ReadStore, encrypted.
    private let web: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    /// Inside `kept`, reads answer from this device and nothing goes to the network.
    @TaskLocal private static var onDevice = false

    /// What the server last said, or nil. For the first picture of a screen, before the
    /// real read arrives.
    func kept<T>(_ read: () async throws -> T) async -> T? {
        try? await Self.$onDevice.withValue(true) { try await read() }
    }

    private init() {
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
        ReadStore.tidy()
        #if SHOTS
        session = ShotsServer.signedOut ? nil : Session(accessToken: "shots", refreshToken: "shots", expiresAt: 4_000_000_000,
                                                        userID: ShotsServer.userID, email: ShotsServer.email)
        #else
        session = Keychain.load(account: "session").flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
        #endif
        Self.signedInID.withLock { [id = session?.userID] in $0 = id }
    }

    var isSignedIn: Bool { session != nil }
    var email: String? { session?.email }

    // MARK: - Auth

    /// Sign in with Apple: the identity token Apple signed, exchanged for a
    /// CentMemo session. `nonce` is the raw value whose SHA-256 went to Apple.
    func signInWithApple(idToken: String, nonce: String) async throws {
        struct Body: Encodable { let provider = "apple"; let id_token: String; let nonce: String }
        let data = try await raw("auth/v1/token", query: [URLQueryItem(name: "grant_type", value: "id_token")],
                                 method: "POST", body: Body(id_token: idToken, nonce: nonce), authed: false)
        try adoptAuthResponse(data)
    }

    #if DEBUG
    /// DEBUG only: the synthetic test accounts sign in with a password so the
    /// simulator harness can reach signed-in screens (APP_TEST_EMAIL/PASSWORD).
    func signInForTesting(email: String, password: String) async throws {
        let data = try await raw("auth/v1/token", query: [URLQueryItem(name: "grant_type", value: "password")],
                                 method: "POST", body: ["email": email, "password": password], authed: false)
        try adoptAuthResponse(data)
    }
    #endif

    func signOut() async {
        // This device only: the server's default ends the person's sign-in everywhere.
        discardUnsent()
        _ = try? await raw("auth/v1/logout", query: [.init(name: "scope", value: "local")], method: "POST", body: [String: String](), authed: true)
        session = nil
    }

    struct Deletion: Decodable, Equatable {
        let deleted: Bool
        let revoked: Bool
        let reason: String?
        /// Apple still lists CentMemo under Sign in with Apple, so the person should hear it.
        var appleLinkRemains: Bool { !revoked && reason != "not_apple" }
    }

    /// In-app account deletion (Decisions 035, 075): the server ends the Sign in
    /// with Apple link with `appleCode`, then every row cascades.
    func deleteAccount(appleCode: String?) async throws -> Deletion {
        struct Body: Encodable { let code: String?; let client = "app" }
        let data = try await raw("functions/v1/delete-account", method: "POST", body: Body(code: appleCode))
        discardUnsent()
        session = nil
        return (try? JSONDecoder().decode(Deletion.self, from: data)) ?? Deletion(deleted: true, revoked: false, reason: nil)
    }

    private static var expireDoor: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["APP_EXPIRE_SESSION"] == "1"
        #else
        false
        #endif
    }

    /// Screens ask for several things at once; one refresh serves them all.
    private var refreshing: Task<Void, Error>?

    private func refreshIfNeeded(force: Bool = false) async throws {
        adoptNewerStoredSession()
        guard let s = session else { throw APIError.signedOut }
        guard force || Self.expireDoor || s.expiresAt < Date().timeIntervalSince1970 + 60 else { return }
        if let refreshing { return try await refreshing.value }
        let task = Task { try await renew(s) }
        refreshing = task
        defer { refreshing = nil }
        try await task.value
    }

    private func renew(_ s: Session) async throws {
        do {
            try await refresh(with: s.refreshToken)
        } catch {
            // The Wallet extension (F2) may have rotated the refresh token while
            // this process held the old one; try the stored one before signing out.
            adoptNewerStoredSession()
            if let now = session, now.refreshToken != s.refreshToken, (try? await refresh(with: now.refreshToken)) != nil { return }
            guard Self.endsSession(error) else { throw error }
            session = nil
            throw APIError.signedOut
        }
    }

    /// Only the server refusing the refresh token signs the person out. No signal, a
    /// server error, or iOS stopping the Wallet extension mid-request does not: the
    /// session is shared, so the extension would sign the app out.
    nonisolated static func endsSession(_ error: Error) -> Bool {
        guard case APIError.refused(_, let code) = error else { return false }
        return code == 400 || code == 401 || code == 403
    }

    /// The Wallet extension's process can outlive a sign-out or a switch of accounts
    /// in the app: each wake starts from the session the app holds now.
    func reloadStoredSession() {
        let stored = Keychain.load(account: "session").flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
        if stored?.refreshToken != session?.refreshToken || stored?.userID != session?.userID { session = stored }
    }

    private func refresh(with token: String) async throws {
        let data = try await raw("auth/v1/token", query: [URLQueryItem(name: "grant_type", value: "refresh_token")],
                                 method: "POST", body: ["refresh_token": token], authed: false)
        try adoptAuthResponse(data)
    }

    /// The app and the Wallet extension share one Keychain session; whichever
    /// refreshed last holds the live refresh token.
    private func adoptNewerStoredSession() {
        guard let stored = Keychain.load(account: "session").flatMap({ try? JSONDecoder().decode(Session.self, from: $0) }),
              stored.userID == session?.userID, stored.expiresAt > (session?.expiresAt ?? 0) else { return }
        session = stored
    }

    private func adoptAuthResponse(_ data: Data) throws {
        struct AuthResponse: Decodable {
            let access_token: String, refresh_token: String, expires_in: Double
            let user: User
            struct User: Decodable { let id: String; let email: String? }
        }
        guard let r = try? JSONDecoder().decode(AuthResponse.self, from: data) else {
            throw APIError.decoding("sign-in response")
        }
        session = Session(accessToken: r.access_token, refreshToken: r.refresh_token,
                          expiresAt: Date().timeIntervalSince1970 + r.expires_in, userID: r.user.id, email: r.user.email)
    }

    // MARK: - Transport

    @discardableResult
    private func raw(_ path: String, query: [URLQueryItem] = [], method: String = "GET",
                     body: (any Encodable)? = nil, prefer: String? = nil, authed: Bool = true,
                     retried: Bool = false) async throws -> Data {
        #if SHOTS
        return try ShotsServer.answer(path, query, method)
        #else
        let name = readName(path, query, method)
        if Self.onDevice {
            guard let name, let data = ReadStore.load(name) else { throw APIError.server("Not on this device.") }
            return data
        }
        if authed { try await refreshIfNeeded() }
        var comps = URLComponents(url: Self.projectURL.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if authed, let token = session?.accessToken { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body { req.httpBody = try JSONEncoder().encode(body) }
        #if DEBUG
        // DEBUG door: APP_FAIL_NETWORK=offline|unreachable fails data requests
        // (sign-in still works), so the error state can be seen on a device.
        // With APP_EXPIRE_SESSION=1 the token refresh fails the same way.
        let refreshing = query.contains { $0.value == "refresh_token" } && Self.expireDoor
        // APP_FAIL_NETWORK=writes fails only what changes data (a memo written offline, W3).
        if path.hasPrefix("rest/v1"), method != "GET", ProcessInfo.processInfo.environment["APP_FAIL_NETWORK"] == "writes" {
            throw URLError(.notConnectedToInternet)
        }
        if path.hasPrefix("rest/v1") || refreshing, let fail = ProcessInfo.processInfo.environment["APP_FAIL_NETWORK"], fail != "writes", fail != "drawings" {
            throw URLError(fail == "offline" ? .notConnectedToInternet : .cannotConnectToHost)
        }
        #endif
        #if DEBUG
        // DEBUG door APP_SLOW_MS: a slow network, to see what stands before the answer comes.
        if path.hasPrefix("rest/v1"), let ms = ProcessInfo.processInfo.environment["APP_SLOW_MS"].flatMap(Int.init) {
            try await Task.sleep(for: .milliseconds(ms))
        }
        #endif
        let began = LaunchTrace.now
        let (data, response) = try await web.data(for: req)
        LaunchTrace.mark("\(method) \(path) \(data.count) bytes", since: began)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401, authed, !retried {
            try await refreshIfNeeded(force: true)
            return try await raw(path, query: query, method: method, body: body, prefer: prefer, authed: authed, retried: true)
        }
        guard (200..<300).contains(code) else {
            throw APIError.refused(Self.message(from: data, code: code), code: code)
        }
        if let name, let who = session?.userID, name.hasPrefix(who) {
            ReadStore.save(data, as: name, if: { Self.signedInID.withLock { $0 } == who })
        }
        return data
        #endif
    }

    /// The reads a screen opens with, named by person; nil for anything else.
    private func readName(_ path: String, _ query: [URLQueryItem], _ method: String) -> String? {
        guard let who = session?.userID else { return nil }
        let read = method == "GET" && path.hasPrefix("rest/v1/") || path == "rest/v1/rpc/memo_suggestions"
        return read ? ([who, path] + query.map { "\($0.name)=\($0.value ?? "")" }).joined(separator: "|") : nil
    }

    /// Who is signed in, for ReadStore's queue to ask.
    nonisolated static let signedInID = OSAllocatedUnfairLock<String?>(initialState: nil)

    private static func message(from data: Data, code: Int) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["msg", "message", "error_description", "error"] {
                if let m = obj[key] as? String { return m }
            }
        }
        return "The server answered \(code)."
    }

    private func rest<T: Decodable>(_ table: String, _ query: [URLQueryItem]) async throws -> T {
        let data = try await raw("rest/v1/" + table, query: query)
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError.decoding(String(describing: error)) }
    }

    // MARK: - Reading

    private static let txnColumns = "id,account_id,txn_date,posted_date,amount_minor,currency,description,merchant,category,plain_category,txn_type,status,skipped_at"

    // MARK: - Setting names (D8 renames): the person's name for a place, keyed by its cleaned name

    private(set) var settingNames: [String: String]?
    /// D15: confirmed places, keyed like settingNames.
    private(set) var settingPlaces: [String: SettingPlace]?

    struct SettingPlace: Codable, Hashable, Sendable {
        var setting: String
        var name: String
        var address: String?
        var lat: Double
        var lon: Double
    }

    func loadSettingNames() async throws -> [String: String] {
        if let settingNames { return settingNames }
        struct Row: Decodable { let setting: String; let name: String }
        let rows: [Row] = try await rest("setting_names", [.init(name: "select", value: "setting,name")])
        let names = Dictionary(rows.map { ($0.setting, $0.name) }, uniquingKeysWith: { a, _ in a })
        if !Self.onDevice { settingNames = names }
        return names
    }

    func loadSettingPlaces() async throws -> [String: SettingPlace] {
        if let settingPlaces { return settingPlaces }
        let rows: [SettingPlace] = try await rest("setting_places", [.init(name: "select", value: "setting,name,address,lat,lon")])
        let places = Dictionary(rows.map { ($0.setting, $0) }, uniquingKeysWith: { a, _ in a })
        if !Self.onDevice { settingPlaces = places }
        return places
    }

    /// The person confirmed where a Setting is; nil forgets it.
    func setPlace(_ setting: String, to place: SettingPlace?) async throws {
        if let place {
            struct Body: Encodable { let setting, name: String; let address: String?; let lat, lon: Double; let updated_at: String }
            try await raw("rest/v1/setting_places", query: [.init(name: "on_conflict", value: "user_id,setting")], method: "POST",
                          body: Body(setting: setting, name: place.name, address: place.address, lat: place.lat, lon: place.lon,
                                     updated_at: ISO8601DateFormatter().string(from: Date())),
                          prefer: "resolution=merge-duplicates")
            settingPlaces?[setting] = place
        } else {
            try await raw("rest/v1/setting_places", query: [.init(name: "setting", value: "eq.\(setting)")], method: "DELETE")
            settingPlaces?[setting] = nil
        }
    }

    /// An empty name, or the bank's own, clears the rename.
    func renameSetting(_ setting: String, to name: String) async throws {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty || n == setting {
            try await raw("rest/v1/setting_names", query: [.init(name: "setting", value: "eq.\(setting)")], method: "DELETE")
            settingNames?[setting] = nil
        } else {
            try await raw("rest/v1/setting_names", query: [.init(name: "on_conflict", value: "user_id,setting")], method: "POST",
                          body: ["setting": setting, "name": n, "updated_at": ISO8601DateFormatter().string(from: Date())],
                          prefer: "resolution=merge-duplicates")
            settingNames?[setting] = n
        }
    }

    /// The rows and the person's names for their places, asked for together.
    private func named(_ read: () async throws -> [LedgerEntry]) async throws -> [LedgerEntry] {
        async let asked = try? loadSettingNames()
        let rows = try await read()
        guard let names = await asked, !names.isEmpty else { return rows }
        return rows.map { var e = $0; e.placeName = names[e.settingKey]; return e }
    }

    func unexamined(limit: Int = 200) async throws -> [LedgerEntry] {
        try await named { try await rest("unexamined_transactions", [.init(name: "select", value: Self.txnColumns),
                                                   .init(name: "order", value: "txn_date.desc"),
                                                   .init(name: "limit", value: String(limit))]) }
    }

    /// D7: what to write about, chosen in the database by readable rules (memo_suggestions).
    struct Suggestion: Decodable, Hashable, Sendable {
        let kind: String
        let transactionID: String
        let memoBody: String?
        /// What kind of purchase it was (a meal, a trip...), so the question fits it.
        var moment: String? = nil
        enum CodingKeys: String, CodingKey { case kind, transactionID = "transaction_id", memoBody = "memo_body", moment }
    }

    func suggestions() async throws -> [Suggestion] {
        let data = try await raw("rest/v1/rpc/memo_suggestions", method: "POST", body: [String: String]())
        var seen = Set<String>()
        return try JSONDecoder().decode([Suggestion].self, from: data).filter { seen.insert($0.transactionID).inserted }
    }

    /// D12: how many memos each theme collects (value id -> count).
    func themeCounts() async throws -> [String: Int] {
        struct Row: Decodable { let value_id: String }
        let rows: [Row] = try await rest("memo_values", [.init(name: "select", value: "value_id"), .init(name: "limit", value: "10000")])
        return rows.reduce(into: [:]) { $0[$1.value_id, default: 0] += 1 }
    }

    func hasAnyTransactions() async throws -> Bool {
        let rows: [[String: String]] = try await rest("transactions", [.init(name: "select", value: "id"), .init(name: "limit", value: "1")])
        return !rows.isEmpty
    }

    func latestMonth() async throws -> String? {
        let rows: [[String: String]] = try await rest("transactions", [.init(name: "select", value: "txn_date"),
                                                                      .init(name: "order", value: "txn_date.desc"),
                                                                      .init(name: "limit", value: "1")])
        return rows.first?["txn_date"].map { String($0.prefix(7)) }
    }

    func firstMonth() async throws -> String? {
        let rows: [[String: String]] = try await rest("transactions", [.init(name: "select", value: "txn_date"),
                                                                      .init(name: "order", value: "txn_date.asc"),
                                                                      .init(name: "limit", value: "1")])
        return rows.first?["txn_date"].map { String($0.prefix(7)) }
    }

    /// The first and latest months that hold a memo, or nil when none does.
    func memoMonths() async throws -> (first: String, last: String)? {
        struct Row: Decodable { let txn_date: String }
        func end(_ order: String) async throws -> String? {
            let rows: [Row] = try await rest("transactions", [.init(name: "select", value: "txn_date,memos!inner(transaction_id)"),
                                                              .init(name: "order", value: "txn_date.\(order)"), .init(name: "limit", value: "1")])
            return rows.first.map { String($0.txn_date.prefix(7)) }
        }
        guard let first = try await end("asc"), let last = try await end("desc") else { return nil }
        return (first, last)
    }

    func month(_ ym: String) async throws -> [LedgerEntry] {
        try await named { try await rest("transactions", [.init(name: "select", value: Self.txnColumns + ",memos(body,memo_values(value_id,life_values(name)))"),
                                        .init(name: "txn_date", value: "gte.\(ym)-01"),
                                        .init(name: "txn_date", value: "lte.\(LedgerDate.lastDay(ym))"),
                                        .init(name: "order", value: "txn_date.desc"),
                                        .init(name: "limit", value: "2000")]) }
    }

    /// D8: every event at one Setting (as the web's atSetting): the pattern finds each
    /// raw descriptor the name came from; only exact cleaned matches are kept.
    func atSetting(_ name: String) async throws -> [LedgerEntry] {
        let p = Money.settingPattern(name)
        guard !p.isEmpty else { return [] }
        let rows: [LedgerEntry] = try await rest("transactions", [
            .init(name: "select", value: Self.txnColumns + ",memos(body,memo_values(value_id,life_values(name)))"),
            .init(name: "or", value: "(merchant.ilike.\(p),description.ilike.\(p))"),
            .init(name: "order", value: "txn_date.desc"), .init(name: "limit", value: "1000")])
        return try await named { rows.filter { $0.settingKey == name } }
    }

    func transaction(_ id: String) async throws -> LedgerEntry? {
        let rows: [LedgerEntry] = try await rest("transactions", [
            .init(name: "select", value: Self.txnColumns + ",accounts(display_name),memos(body,memo_values(value_id,life_values(name)))"),
            .init(name: "id", value: "eq.\(id)"), .init(name: "limit", value: "1")])
        return try await named { rows }.first
    }

    enum StoryScope: Hashable { case every, month(String), value(String) }
    /// Every memo comes this many at a time.
    static let storyPage = 100

    /// `limit` and `offset` page through `.every`; a month or a theme comes whole.
    func stories(_ scope: StoryScope, offset: Int = 0, limit: Int = APIClient.storyPage) async throws -> [LedgerEntry] {
        var q: [URLQueryItem] = [.init(name: "select", value: Self.txnColumns + ",memos!inner(body,memo_values(value_id,life_values(name)))"),
                                 .init(name: "order", value: "txn_date.asc,id.asc")]
        if case .every = scope {
            q += [.init(name: "offset", value: String(offset)), .init(name: "limit", value: String(limit))]
        } else {
            q.append(.init(name: "limit", value: "1000"))
        }
        switch scope {
        case .every:
            break
        case .month(let ym):
            q += [.init(name: "txn_date", value: "gte.\(ym)-01"), .init(name: "txn_date", value: "lte.\(LedgerDate.lastDay(ym))")]
        case .value(let valueID):
            struct Link: Decodable { let transaction_id: String }
            let links: [Link] = try await rest("memo_values", [.init(name: "select", value: "transaction_id"),
                                                               .init(name: "value_id", value: "eq.\(valueID)")])
            if links.isEmpty { return [] }
            q.append(.init(name: "id", value: "in.(\(links.map(\.transaction_id).joined(separator: ",")))"))
        }
        return try await named { try await rest("transactions", q) }
    }

    // MARK: - The person's ground (Decision 059)

    func ground() async throws -> Ground {
        struct Row: Decodable { let ground: String }
        let rows: [Row] = try await rest("profiles", [.init(name: "select", value: "ground"), .init(name: "limit", value: "1")])
        return rows.first.flatMap { Ground(rawValue: $0.ground) } ?? .aqua
    }

    func setGround(_ g: Ground) async throws {
        try await raw("rest/v1/profiles", query: [.init(name: "on_conflict", value: "user_id")], method: "POST",
                      body: ["ground": g.rawValue], prefer: "resolution=merge-duplicates")
    }

    /// Whether the person lets Claude read what came from Apple Wallet, and whether that
    /// is offered at all (Decision 077).
    struct ClaudeWallet: Decodable { var offered = false, allowed = false }
    func claudeWallet() async throws -> ClaudeWallet {
        let rows: [ClaudeWallet] = try await rest("rpc/claude_wallet", [])
        return rows.first ?? ClaudeWallet()
    }
    func setClaudeWallet(_ on: Bool) async throws {
        try await raw("rest/v1/rpc/set_claude_wallet", method: "POST", body: ["p_on": on])
    }

    // MARK: - Values the person names

    func values() async throws -> [LifeValue] {
        let vals: [LifeValue] = try await rest("life_values", [.init(name: "select", value: "id,name,color,created_at"), .init(name: "order", value: "name")])
        let colors = Themes.assignColors(vals.map { .init(name: $0.name, color: $0.color, createdAt: $0.createdAt ?? "") })
        await MainActor.run { Themes.current = colors }
        return vals
    }

    /// D14: a new theme stores its color now (Themes.nextColor), so adding one
    /// never shifts the colors of the themes the person already has.
    func addValue(_ name: String) async throws -> LifeValue {
        let held = try await values()
        let color = Themes.nextColor(held.map { .init(name: $0.name, color: $0.color, createdAt: $0.createdAt ?? "") }, name: name)
        let data = try await raw("rest/v1/life_values", query: [.init(name: "select", value: "id,name,color,created_at")], method: "POST",
                                 body: ["name": name.trimmingCharacters(in: .whitespaces), "color": color], prefer: "return=representation")
        guard let v = try JSONDecoder().decode([LifeValue].self, from: data).first else { throw APIError.decoding("new value") }
        return v
    }

    /// Skip (Decision 065): the event leaves the Narrative and Unexamined as a
    /// detail; false brings it back. Never a delete.
    func setSkipped(_ id: String, _ skipped: Bool) async throws {
        let at: String? = skipped ? ISO8601DateFormatter().string(from: Date()) : nil
        try await raw("rest/v1/transactions", query: [.init(name: "id", value: "eq.\(id)")], method: "PATCH",
                      body: ["skipped_at": at])
    }

    func renameValue(_ id: String, to name: String) async throws {
        try await raw("rest/v1/life_values", query: [.init(name: "id", value: "eq.\(id)")], method: "PATCH",
                      body: ["name": name.trimmingCharacters(in: .whitespaces)])
    }

    func deleteValue(_ id: String) async throws {
        try await raw("rest/v1/life_values", query: [.init(name: "id", value: "eq.\(id)")], method: "DELETE")
    }

    // MARK: - Story links (Decision 067)

    func makeShare(_ draft: StoryLinkDraft) async throws -> String {
        let data = try await raw("rest/v1/rpc/make_share", method: "POST", body: draft.request)
        guard let code = try? JSONDecoder().decode(String.self, from: data), !code.isEmpty else { throw APIError.decoding("new link") }
        return code
    }
    func shares() async throws -> [StoryLink] {
        try await rest("shares", [.init(name: "select", value: "code,title,created_at"), .init(name: "order", value: "created_at.desc")])
    }
    func turnOffShare(_ code: String) async throws {
        await dropSharedPictures([code])
        try await raw("rest/v1/shares", query: [.init(name: "code", value: "eq.\(code)")], method: "DELETE")
    }

    // MARK: - A link's pictures (W7): public under the link's code, gone with the link

    func addSharedPicture(code: String, index: Int, jpeg: Data) async throws {
        // A minute at most in the CDN, so a link turned off loses its pictures within it.
        _ = try await storage("POST", "object/shared/\(code)/\(index).jpg", body: jpeg, contentType: "image/jpeg", upsert: true, cache: "max-age=60")
    }
    func setSharePictures(code: String, looks: [String]) async throws {
        try await raw("rest/v1/rpc/set_share_pictures", method: "POST", body: SharePictures(p_code: code, p_count: looks.count, p_looks: looks))
    }
    private struct SharePictures: Encodable { let p_code: String; let p_count: Int; let p_looks: [String] }
    /// Best effort: a link with no pictures has nothing here.
    func dropSharedPictures(_ codes: [String]) async {
        for code in codes {
            for i in 0..<3 { _ = try? await storage("DELETE", "object/shared/\(code)/\(i).jpg") }
        }
    }
    /// Which of these came from Apple Wallet: their store and date are never prefilled.
    func walletIDs(among ids: [String]) async throws -> Set<String> {
        struct Row: Decodable { let id: String }
        let rows: [Row] = try await rest("transactions", [.init(name: "select", value: "id"), .init(name: "source", value: "eq.financekit"),
                                                          .init(name: "id", value: "in.(\(ids.joined(separator: ",")))")])
        return Set(rows.map(\.id))
    }

    // MARK: - Writing the memo (only the person; agents are refused in SQL)

    func saveMemo(transactionID: String, body: String, valueIDs: [String]) async throws {
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            // Deleting the memo deletes its links (memos_take_their_links); their pictures first.
            struct Code: Decodable { let code: String }
            if let links: [Code] = try? await rest("shares", [.init(name: "select", value: "code"), .init(name: "memo_ids", value: "cs.{\(transactionID)}")]) {
                await dropSharedPictures(links.map(\.code))
            }
            try await raw("rest/v1/memos", query: [.init(name: "transaction_id", value: "eq.\(transactionID)")], method: "DELETE")
            return
        }
        try await raw("rest/v1/memos", query: [.init(name: "on_conflict", value: "transaction_id")], method: "POST",
                      body: ["transaction_id": transactionID, "body": text], prefer: "resolution=merge-duplicates")
        struct Link: Decodable { let value_id: String }
        let have: [Link] = try await rest("memo_values", [.init(name: "select", value: "value_id"),
                                                          .init(name: "transaction_id", value: "eq.\(transactionID)")])
        let haveIDs = Set(have.map(\.value_id)), want = Set(valueIDs)
        let drop = haveIDs.subtracting(want), add = want.subtracting(haveIDs)
        if !drop.isEmpty {
            try await raw("rest/v1/memo_values", query: [.init(name: "transaction_id", value: "eq.\(transactionID)"),
                                                         .init(name: "value_id", value: "in.(\(drop.joined(separator: ",")))")],
                          method: "DELETE")
        }
        if !add.isEmpty {
            try await raw("rest/v1/memo_values", method: "POST",
                          body: add.map { ["transaction_id": transactionID, "value_id": $0] })
        }
    }

    // MARK: - Import (idempotent on source_id, Decision 057)

    struct ImportResult { let inserted: Int; let skipped: Int }

    /// Any exported source (S1/S2) or a bank's file (Decision 078), each into its own account.
    func importExport(_ account: ImportAccount, _ rows: [ImportRow], filename: String) async throws -> ImportResult {
        struct IDRow: Decodable { let id: String }
        let accountData = try await raw("rest/v1/accounts", query: [.init(name: "on_conflict", value: "user_id,source,source_id"),
                                                                    .init(name: "select", value: "id")], method: "POST",
                                        body: ["source": "csv", "source_id": account.sourceID, "kind": account.kind, "display_name": account.displayName,
                                               "institution": account.institution, "currency": account.currency],
                                        prefer: "return=representation,resolution=merge-duplicates")
        guard let into = try JSONDecoder().decode([IDRow].self, from: accountData).first else { throw APIError.decoding("account") }
        let batchData = try await raw("rest/v1/import_batches", query: [.init(name: "select", value: "id")], method: "POST",
                                      body: ImportBatch(source: "csv", filename: String(filename.prefix(255)), row_count: rows.count),
                                      prefer: "return=representation")
        guard let batch = try JSONDecoder().decode([IDRow].self, from: batchData).first else { throw APIError.decoding("batch") }
        var inserted = 0
        for start in stride(from: 0, to: rows.count, by: 500) {
            let chunk = rows[start..<min(start + 500, rows.count)].map { UpsertRow(row: $0, accountID: into.id, batchID: batch.id) }
            let got = try await raw("rest/v1/transactions", query: [.init(name: "on_conflict", value: "user_id,source,source_id"),
                                                                    .init(name: "select", value: "id")], method: "POST",
                                    body: chunk, prefer: "return=representation,resolution=ignore-duplicates")
            inserted += try JSONDecoder().decode([IDRow].self, from: got).count
        }
        // A later export of a purchase that was pending carries its new state; the insert
        // above ignores rows already here.
        let cleared = Dictionary(rows.filter { $0.status == "booked" }.map { ($0.sourceID, $0) }, uniquingKeysWith: { a, _ in a })
        if !cleared.isEmpty {
            struct Pending: Decodable { let id: String; let source_id: String }
            struct Now: Encodable { let status = "booked"; let posted_date: String? }
            let pending: [Pending] = try await rest("transactions", [.init(name: "select", value: "id,source_id"), .init(name: "account_id", value: "eq." + into.id),
                                                                    .init(name: "status", value: "eq.pending"), .init(name: "limit", value: "1000")])
            for p in pending {
                guard let r = cleared[p.source_id] else { continue }
                try await raw("rest/v1/transactions", query: [.init(name: "id", value: "eq." + p.id)], method: "PATCH", body: Now(posted_date: r.postedDate))
            }
        }
        try await raw("rest/v1/import_batches", query: [.init(name: "id", value: "eq.\(batch.id)")], method: "PATCH",
                      body: ["inserted_count": inserted])
        return ImportResult(inserted: inserted, skipped: rows.count - inserted)
    }

    // MARK: - Attachments (by reference; money-story-design)

    struct Attachment: Decodable, Identifiable, Hashable {
        let id: String
        let kind: String
        let deviceRef: String?
        /// Item 10: set only when the person chose to keep a copy in CentMemo.
        var storagePath: String? = nil
        var caption: String? = nil
        /// W8: plate, mounted, or strip.
        var style: String? = nil
        enum CodingKeys: String, CodingKey { case id, kind, deviceRef = "device_ref", storagePath = "storage_path", caption, style }
    }

    /// W8: how a photo stands in the memo, and the words under it.
    func setPhoto(_ id: String, style: String? = nil, caption: String? = nil) async throws {
        var body: [String: String] = [:]
        if let style { body["style"] = style }
        if let caption { body["caption"] = String(caption.prefix(500)) }
        guard !body.isEmpty else { return }
        try await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + id)], method: "PATCH", body: body)
    }

    func attachments(for transactionID: String) async throws -> [Attachment] {
        try await rest("attachments", [.init(name: "transaction_id", value: "eq." + transactionID),
                                      .init(name: "select", value: "id,kind,device_ref,storage_path,caption,style"),
                                      .init(name: "order", value: "created_at")])
    }

    /// Records a photo by its PhotoKit identifier only; no copy of the image leaves the device.
    func attachPhoto(transactionID: String, deviceRef: String) async throws -> Attachment {
        struct Row: Encodable { let transaction_id: String; let kind = "photo"; let device_ref: String }
        let data = try await raw("rest/v1/attachments", query: [.init(name: "select", value: "id,kind,device_ref,storage_path")], method: "POST",
                                 body: Row(transaction_id: transactionID, device_ref: deviceRef), prefer: "return=representation")
        guard let made = try JSONDecoder().decode([Attachment].self, from: data).first else { throw APIError.decoding("no attachment returned") }
        return made
    }

    /// Item 10: a file the person adds (a receipt, a ticket) is kept as a copy:
    /// its reference would only work on this device. `name` is shown with it.
    func attachFile(transactionID: String, name: String, data: Data, isPDF: Bool) async throws -> Attachment {
        struct Row: Encodable { let transaction_id: String; let kind = "file"; let device_ref: String; let caption: String }
        let made: Data = try await raw("rest/v1/attachments", query: [.init(name: "select", value: "id,kind,device_ref,storage_path,caption,style")], method: "POST",
                                       body: Row(transaction_id: transactionID, device_ref: String(name.prefix(300)), caption: String(name.prefix(500))),
                                       prefer: "return=representation")
        guard var a = try JSONDecoder().decode([Attachment].self, from: made).first, let uid = session?.userID else { throw APIError.decoding("no attachment returned") }
        let path = "\(uid)/\(a.id).\(isPDF ? "pdf" : "jpg")"
        do {
            _ = try await storage("POST", "object/attachments/" + path, body: data, contentType: isPDF ? "application/pdf" : "image/jpeg", upsert: true)
        } catch {
            _ = try? await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + a.id)], method: "DELETE")
            throw error
        }
        try await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + a.id)], method: "PATCH", body: ["storage_path": path])
        a.storagePath = path
        return a
    }

    // MARK: - Ink (W5, Decision 069): a drawing is a memo part

    /// Keeps a drawing: the PencilKit data (to draw on again) and a PNG of it on paper (for
    /// the Mac, the web and shares), both in the person's own folder. A new drawing makes a
    /// row; a drawing drawn on again replaces its two files.
    func saveInk(transactionID: String, existing: Attachment?, drawing: Data, png: Data) async throws -> Attachment {
        guard let uid = session?.userID else { throw APIError.signedOut }
        var a: Attachment
        if let existing { a = existing } else {
            struct Row: Encodable { let transaction_id: String; let kind = "ink"; let caption = "Drawing" }
            let made: Data = try await raw("rest/v1/attachments", query: [.init(name: "select", value: "id,kind,device_ref,storage_path,caption,style")],
                                           method: "POST", body: Row(transaction_id: transactionID), prefer: "return=representation")
            guard let row = try JSONDecoder().decode([Attachment].self, from: made).first else { throw APIError.decoding("no attachment returned") }
            a = row
        }
        let path = "\(uid)/\(a.id).png"
        do {
            _ = try await storage("POST", "object/attachments/\(uid)/\(a.id).drawing", body: drawing, contentType: "application/octet-stream", upsert: true)
            _ = try await storage("POST", "object/attachments/" + path, body: png, contentType: "image/png", upsert: true)
        } catch {
            if existing == nil { _ = try? await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + a.id)], method: "DELETE") }
            throw error
        }
        if a.storagePath != path {
            try await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + a.id)], method: "PATCH", body: ["storage_path": path])
            a.storagePath = path
        }
        return a
    }

    /// The drawing behind an ink part, to draw on again.
    func inkDrawing(_ a: Attachment) async throws -> Data {
        guard let png = a.storagePath else { throw APIError.decoding("no drawing") }
        return try await storage("GET", "object/attachments/" + png.replacingOccurrences(of: ".png", with: ".drawing"))
    }

    /// The picture of a kept copy or a drawing.
    func copyData(_ path: String) async throws -> Data {
        try await storage("GET", "object/attachments/" + path)
    }

    func removeInk(_ a: Attachment) async throws {
        if let png = a.storagePath {
            _ = try? await storage("DELETE", "object/attachments/" + png.replacingOccurrences(of: ".png", with: ".drawing"))
            _ = try? await storage("DELETE", "object/attachments/" + png)
        }
        try await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + a.id)], method: "DELETE")
    }

    /// A link to a kept copy that works for an hour.
    func copyURL(_ path: String) async throws -> URL {
        struct Signed: Decodable { let signedURL: String }
        let data = try await storage("POST", "object/sign/attachments/" + path, body: try JSONEncoder().encode(["expiresIn": 3600]), contentType: "application/json")
        let signed = try JSONDecoder().decode(Signed.self, from: data)
        guard let url = URL(string: Self.projectURL.absoluteString + "/storage/v1" + signed.signedURL) else { throw APIError.decoding("signed link") }
        return url
    }

    func removeAttachment(_ id: String, copy: String? = nil) async throws {
        if let copy { try await removeCopy(attachmentID: id, path: copy) }
        try await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + id)], method: "DELETE")
    }

    // MARK: - Photo copies (item 10): only when the person chooses one

    /// Uploads a JPEG the phone made (resized, no location metadata) to the
    /// person's own folder, and records where it is.
    func keepCopy(attachmentID: String, jpeg: Data) async throws -> String {
        guard let uid = session?.userID else { throw APIError.signedOut }
        let path = "\(uid)/\(attachmentID).jpg"
        _ = try await storage("POST", "object/attachments/" + path, body: jpeg, contentType: "image/jpeg", upsert: true)
        try await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + attachmentID)], method: "PATCH",
                      body: ["storage_path": path])
        return path
    }

    func removeCopy(attachmentID: String, path: String) async throws {
        _ = try await storage("DELETE", "object/attachments/" + path)
        try await raw("rest/v1/attachments", query: [.init(name: "id", value: "eq." + attachmentID)], method: "PATCH",
                      body: ["storage_path": Optional<String>.none])
    }

    private func storage(_ method: String, _ path: String, body: Data? = nil, contentType: String? = nil, upsert: Bool = false, cache: String? = nil) async throws -> Data {
        #if SHOTS
        throw APIError.server("The capture build keeps no files.")
        #else
        try await refreshIfNeeded()
        var req = URLRequest(url: Self.projectURL.appending(path: "storage/v1/" + path))
        req.httpMethod = method
        req.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        if let token = session?.accessToken { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if upsert { req.setValue("true", forHTTPHeaderField: "x-upsert") }
        if let cache { req.setValue(cache, forHTTPHeaderField: "cache-control") }
        req.httpBody = body
        #if DEBUG
        // DEBUG door APP_FAIL_NETWORK=drawings: a drawing's strokes can't be read (InkUITests).
        if method == "GET", path.hasSuffix(".drawing"), ProcessInfo.processInfo.environment["APP_FAIL_NETWORK"] == "drawings" {
            throw URLError(.notConnectedToInternet)
        }
        #endif
        let (data, response) = try await web.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw APIError.server(Self.message(from: data, code: code)) }
        return data
        #endif
    }

    // MARK: - FinanceKit sync (Decision 057: idempotent on source_id)

    /// Whether the server holds any Wallet account for this person. A history token
    /// means nothing without them: after a deleted account (here or on the web) the
    /// next sync must start over, or only new purchases would return.
    func hasFinanceAccounts() async throws -> Bool {
        struct Row: Decodable { let id: String }
        let rows: [Row] = try await rest("accounts", [.init(name: "source", value: "eq.financekit"),
                                                      .init(name: "select", value: "id"), .init(name: "limit", value: "1")])
        return !rows.isEmpty
    }

    func hasImportedAppleCard() async throws -> Bool {
        let rows: [[String: String]] = try await rest("accounts", [.init(name: "source", value: "eq.csv"), .init(name: "source_id", value: "eq.applecard"),
                                                                   .init(name: "select", value: "id")])
        return !rows.isEmpty
    }

    func walletAccounts() async throws -> [WalletAccount] {
        try await rest("accounts", [.init(name: "source", value: "eq.financekit"), .init(name: "select", value: "id,source_id,display_name"),
                                    .init(name: "order", value: "display_name")])
    }

    /// Deletes every account that came from FinanceKit, or one of them; its transactions,
    /// memos, attachments and links cascade. Files don't, so the copies and the links'
    /// pictures go first. Used when access is revoked or the person asks.
    func deleteFinanceKitData(account: String? = nil) async throws {
        struct Link: Decodable { let code: String; let memo_ids: [String] }
        struct Copy: Decodable { let storage_path: String }
        struct Row: Decodable { let id: String }
        // Drafts for the purchases about to go are dropped with them; every other draft stays.
        var gone: [String] = []
        let drafted = Array(unsent().keys)
        if !drafted.isEmpty {
            var mine: [URLQueryItem] = [.init(name: "select", value: "id"), .init(name: "source", value: "eq.financekit"),
                                        .init(name: "id", value: "in.(\(drafted.joined(separator: ",")))")]
            if let account { mine.append(.init(name: "account_id", value: "eq." + account)) }
            let rows: [Row] = try await rest("transactions", mine)
            gone = rows.map(\.id)
        }
        let links: [Link] = try await rest("shares", [.init(name: "select", value: "code,memo_ids")])
        for link in links {
            var query: [URLQueryItem] = [.init(name: "select", value: "id"), .init(name: "source", value: "eq.financekit"),
                                         .init(name: "id", value: "in.(\(link.memo_ids.joined(separator: ",")))"), .init(name: "limit", value: "1")]
            if let account { query.append(.init(name: "account_id", value: "eq." + account)) }
            let held: [Row] = try await rest("transactions", query)
            if !held.isEmpty { await dropSharedPictures([link.code]) }
        }
        var query: [URLQueryItem] = [.init(name: "select", value: "storage_path,transactions!inner(id)"), .init(name: "storage_path", value: "not.is.null"),
                                     .init(name: "transactions.source", value: "eq.financekit")]
        if let account { query.append(.init(name: "transactions.account_id", value: "eq." + account)) }
        let copies: [Copy] = try await rest("attachments", query)
        // A drawing keeps its ink beside its picture.
        let files = copies.flatMap { c in c.storage_path.hasSuffix(".png") ? [c.storage_path, c.storage_path.dropLast(4) + ".drawing"] : [c.storage_path] }
        if !files.isEmpty {
            _ = try await storage("DELETE", "object/attachments", body: try JSONEncoder().encode(["prefixes": files]), contentType: "application/json")
        }
        var which: [URLQueryItem] = [.init(name: "source", value: "eq.financekit")]
        if let account { which.append(.init(name: "id", value: "eq." + account)) }
        try await raw("rest/v1/accounts", query: which, method: "DELETE")
        gone.forEach(forget)
        ReadStore.wipeReads()
    }

    /// Writes one batch of FinanceKit changes: accounts upserted by their
    /// FinanceKit id, transactions upserted as `source = 'financekit'`, and
    /// deletions applied. The connector never reads these rows (Addendum 3.2).
    func syncFinance(_ reported: FinanceChanges) async throws -> ImportResult {
        let changes = reported.normalized()   // one row per purchase per upsert
        struct IDRow: Decodable { let id: String; let source_id: String }
        var accountIDs: [String: String] = [:]
        if !changes.accounts.isEmpty {
            let data = try await raw("rest/v1/accounts", query: [.init(name: "on_conflict", value: "user_id,source,source_id"),
                                                                 .init(name: "select", value: "id,source_id")], method: "POST",
                                     body: changes.accounts.map { FinanceAccountRow(sourceID: $0.sourceID, kind: $0.kind, displayName: $0.displayName,
                                                                                     institution: $0.institution, currency: $0.currency,
                                                                                     creditLimitMinor: $0.creditLimitMinor) },
                                     prefer: "return=representation,resolution=merge-duplicates")
            for r in try JSONDecoder().decode([IDRow].self, from: data) { accountIDs[r.source_id] = r.id }
        }
        guard let fallback = changes.accounts.first.flatMap({ accountIDs[$0.sourceID] }) ?? accountIDs.values.first else {
            return ImportResult(inserted: 0, skipped: 0)
        }
        var inserted = 0
        if !changes.inserted.isEmpty {
            struct Row: Encodable {
                let row: ImportRow, accountID: String
                enum K: String, CodingKey { case account_id, source }
                func encode(to e: Encoder) throws {
                    try row.encode(to: e); var c = e.container(keyedBy: K.self)
                    try c.encode(accountID, forKey: .account_id); try c.encode("financekit", forKey: .source)
                }
            }
            for start in stride(from: 0, to: changes.inserted.count, by: 500) {
                let chunk = changes.inserted[start..<min(start + 500, changes.inserted.count)]
                    .map { Row(row: $0, accountID: $0.accountSourceID.flatMap { accountIDs[$0] } ?? fallback) }
                let got = try await raw("rest/v1/transactions", query: [.init(name: "on_conflict", value: "user_id,source,source_id"),
                                                                        .init(name: "select", value: "id,source_id")], method: "POST",
                                        body: chunk, prefer: "return=representation,resolution=merge-duplicates")
                inserted += try JSONDecoder().decode([IDRow].self, from: got).count
            }
        }
        for start in stride(from: 0, to: changes.deletedSourceIDs.count, by: 100) {
            try await removeFromBank(Array(changes.deletedSourceIDs[start..<min(start + 100, changes.deletedSourceIDs.count)]))
        }
        return ImportResult(inserted: inserted, skipped: 0)
    }

    /// Wallet reported these gone. A purchase with no memo and nothing attached is deleted;
    /// one that carries the person's story is kept and marked rejected (it leaves the totals).
    private func removeFromBank(_ sourceIDs: [String]) async throws {
        struct Held: Decodable { let id: String }
        struct Part: Decodable { let transaction_id: String }
        let held: [Held] = try await rest("transactions", [.init(name: "select", value: "id"), .init(name: "source", value: "eq.financekit"),
                                                          .init(name: "source_id", value: "in.(\(sourceIDs.joined(separator: ",")))")])
        guard !held.isEmpty else { return }
        let ids = held.map(\.id)
        let among = URLQueryItem(name: "transaction_id", value: "in.(\(ids.joined(separator: ",")))")
        // The Wallet extension can't open the drafts, so the app tells it which purchases have one.
        var storied = Set(unsent().keys).union(Shared.unsentIDs)
        for table in ["memos", "attachments"] {
            let parts: [Part] = try await rest(table, [.init(name: "select", value: "transaction_id"), among])
            storied.formUnion(parts.map(\.transaction_id))
        }
        let split = FinanceChanges.removal(of: ids, storied: storied)
        if !split.keep.isEmpty {
            try await raw("rest/v1/transactions", query: [.init(name: "id", value: "in.(\(split.keep.joined(separator: ",")))")],
                          method: "PATCH", body: ["status": "rejected"])
        }
        if !split.delete.isEmpty {
            try await raw("rest/v1/transactions", query: [.init(name: "id", value: "in.(\(split.delete.joined(separator: ",")))")], method: "DELETE")
        }
    }

    private struct ImportBatch: Encodable { let source: String; let filename: String; let row_count: Int }
    private struct UpsertRow: Encodable {
        let row: ImportRow, accountID: String, batchID: String
        enum K: String, CodingKey { case account_id, import_batch_id, source }
        func encode(to encoder: Encoder) throws {
            try row.encode(to: encoder)
            var c = encoder.container(keyedBy: K.self)
            try c.encode(accountID, forKey: .account_id)
            try c.encode(batchID, forKey: .import_batch_id)
            try c.encode("csv", forKey: .source)
        }
    }
}
