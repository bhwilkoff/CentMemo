import Foundation
#if canImport(FinanceKit) && os(iOS)
import BackgroundTasks
import FinanceKit
#endif

/// Where transactions come from on this device. CentMemo designs against this
/// protocol so everything else can be built while Apple reviews the FinanceKit
/// entitlement (finance-app-foundations section 1).
protocol FinanceSource {
    /// Why this source can't be used right now, in words for the person; nil when it can.
    var unavailableReason: String? { get }
    /// The person's own Wallet, not a sample: never synced into a test account.
    var isWallet: Bool { get }
    func requestAccess() async throws -> Bool
    /// Changes since the saved history token (nil = everything shared).
    func changes(since token: Data?) async throws -> FinanceChanges
    /// Accounts this device synced before and the person no longer shares.
    func unshared(since token: Data?) async -> Set<String>
}

extension FinanceSource {
    var isWallet: Bool { false }
    func unshared(since token: Data?) async -> Set<String> { [] }
}

struct FinanceChanges: Sendable {
    var accounts: [FinanceAccount] = []
    var inserted: [ImportRow] = []
    var deletedSourceIDs: [String] = []
    var newToken: Data?

    /// One row per purchase, in its latest state. FinanceKit's history reports a
    /// purchase as inserted and then updated (pending, then booked), and one upsert
    /// may not touch a row twice ("ON CONFLICT DO UPDATE command cannot affect row a
    /// second time": Ben's real sync, 2026-11-22).
    func normalized() -> FinanceChanges {
        let deleted = Set(deletedSourceIDs)
        var latest: [String: ImportRow] = [:], order: [String] = []
        for row in inserted where !deleted.contains(row.sourceID) {
            if latest[row.sourceID] == nil { order.append(row.sourceID) }
            latest[row.sourceID] = row            // a later report is the newer state
        }
        var seen = Set<String>()
        return FinanceChanges(accounts: accounts.filter { seen.insert($0.sourceID).inserted },
                              inserted: order.compactMap { latest[$0] },
                              deletedSourceIDs: Array(deleted).sorted(), newToken: newToken)
    }
}

extension FinanceChanges {
    /// Of the purchases the bank removed, which to delete and which to keep for their story.
    static func removal(of ids: [String], storied: Set<String>) -> (delete: [String], keep: [String]) {
        (ids.filter { !storied.contains($0) }, ids.filter { storied.contains($0) })
    }
}

struct FinanceAccount: Sendable, Hashable {
    var sourceID: String
    var kind: String          // "asset" or "liability"
    var displayName: String
    var institution: String
    var currency: String
    var creditLimitMinor: Int?
}

enum FinanceSources {
    /// The source this build should use. FinanceKit only when the device has
    /// Wallet data AND this build carries the entitlement; calling FinanceKit
    /// otherwise terminates the app ("Process is not entitled").
    static var current: FinanceSource {
        #if DEBUG
        if ProcessInfo.processInfo.environment["APP_SAMPLE_FINANCE"] == "1" { return SampleFinanceSource() }
        #endif
        #if canImport(FinanceKit) && os(iOS)
        return FinanceKitSource()
        #else
        return UnavailableFinanceSource()
        #endif
    }

    /// The saved history token, per signed-in person.
    static func tokenKey(_ email: String?) -> String { "financeToken-" + (email ?? "anon") }

    /// Where the next sync starts: the saved token, unless the server holds nothing for it.
    static func startToken(_ key: String) async throws -> Data? {
        guard let token = Shared.financeToken(key) else { return nil }
        return try await APIClient.shared.hasFinanceAccounts() ? token : nil
    }

    /// What changed since `token`. Once, everything is read again (`redating`): earlier builds
    /// dated evening purchases a day late. A reading from the start never says what the bank
    /// removed, so that still comes from the saved token.
    static func read(_ source: FinanceSource, since token: Data?, redating: Bool) async throws -> FinanceChanges {
        let changes = try await source.changes(since: token)
        guard token != nil, redating else { return changes }
        var all = try await source.changes(since: nil)
        all.deletedSourceIDs += changes.deletedSourceIDs
        return all
    }

    /// Reads, writes to the server, and only then moves the saved token on.
    static func sync(_ source: FinanceSource, key: String) async throws -> (result: APIClient.ImportResult, accounts: Int) {
        let changes = try await read(source, since: startToken(key), redating: !Shared.datedLocally(key))
        let result = try await APIClient.shared.syncFinance(changes)
        if let token = changes.newToken { Shared.setFinanceToken(token, key); Shared.setDatedLocally(key) }
        return (result, changes.accounts.count)
    }
}

struct UnavailableFinanceSource: FinanceSource {
    var unavailableReason: String? {
        #if os(macOS)
        "Connect Apple Wallet in CentMemo on your iPhone, and your purchases appear here too."
        #else
        "Apple Wallet isn't available here. Import an Apple Card export instead."
        #endif
    }
    func requestAccess() async throws -> Bool { false }
    func changes(since token: Data?) async throws -> FinanceChanges { FinanceChanges() }
}

#if DEBUG
/// DEBUG only (APP_SAMPLE_FINANCE=1): plausible Apple Card activity so the sync
/// path can be exercised in the simulator, which has no Wallet data.
struct SampleFinanceSource: FinanceSource {
    var unavailableReason: String? { nil }
    func requestAccess() async throws -> Bool { true }
    /// APP_SAMPLE_UNSHARED=1: as if the person stopped sharing the sample Apple Cash.
    func unshared(since token: Data?) async -> Set<String> {
        ProcessInfo.processInfo.environment["APP_SAMPLE_UNSHARED"] == "1" ? ["sample-cash"] : []
    }
    func changes(since token: Data?) async throws -> FinanceChanges {
        // Shaped like a real Wallet: two accounts, one without a credit limit, and a
        // pending purchase with no posted date (the mix that broke the first real sync).
        let rows: [(String, String, Int, String, String, Bool, String)] = [
            ("sample-1", "2026-11-20", -2450, "Little Man Ice Cream", "Restaurants", true, "sample-card"),
            ("sample-2", "2026-11-20", -6800, "Denver Botanic Gardens", "Entertainment", true, "sample-card"),
            ("sample-3", "2026-11-19", 25000, "Payment", "Payment", true, "sample-card"),
            ("sample-4", "2026-11-21", -1200, "Sent to a friend", "", false, "sample-cash"),
            // The same purchase reported again once it posts (inserted, then updated).
            ("sample-4", "2026-11-21", -1200, "Sent to a friend", "", true, "sample-cash"),
        ]
        return FinanceChanges(
            accounts: [FinanceAccount(sourceID: "sample-card", kind: "liability", displayName: "Apple Card (sample)",
                                      institution: "Apple", currency: "USD", creditLimitMinor: 1_000_000),
                       FinanceAccount(sourceID: "sample-cash", kind: "asset", displayName: "Apple Cash (sample)",
                                      institution: "Apple", currency: "USD", creditLimitMinor: nil)],
            inserted: rows.map { ImportRow(sourceID: $0.0, txnDate: $0.1, postedDate: $0.5 ? $0.1 : nil, amountMinor: $0.2, currency: "USD",
                                           description: $0.3, merchant: $0.3, category: $0.4,
                                           txnType: $0.2 < 0 ? "pointOfSale" : "billPayment", status: $0.5 ? "booked" : "pending",
                                           mcc: $0.5 ? 5812 : nil, accountSourceID: $0.6) },
            newToken: Data("sample".utf8))
    }
}
#endif

#if canImport(FinanceKit) && os(iOS)
/// The real source (entitlement granted 2026-11-22). isDataAvailable is the
/// only FinanceKit call made before checking it: the others terminate the app
/// where Wallet data doesn't exist (iPad, the simulator).
struct FinanceKitSource: FinanceSource {
    var isWallet: Bool { true }
    var unavailableReason: String? {
        FinanceStore.isDataAvailable(.financialData) ? nil
            : "Apple Wallet's financial data isn't on this device. Import an Apple Card export instead."
    }

    /// True when the person turned CentMemo's Wallet access off (Settings,
    /// Privacy & Security, Financial Data). The entitlement request promised the
    /// synced data is then deleted (FinanceRevocation).
    static func accessRevoked() async -> Bool {
        guard FinanceStore.isDataAvailable(.financialData) else { return false }
        return (try? await FinanceStore.shared.authorizationStatus()) == .denied
    }

    func requestAccess() async throws -> Bool {
        try await FinanceStore.shared.requestAuthorization() == .authorized
    }

    /// The saved token names every account THIS device synced (ids differ by device, so
    /// another phone's accounts are never taken for unshared ones). Any doubt answers none.
    func unshared(since token: Data?) async -> Set<String> {
        guard let token, FinanceStore.isDataAvailable(.financialData),
              (try? await FinanceStore.shared.authorizationStatus()) == .authorized,
              let synced = try? JSONDecoder().decode([String: FinanceStore.HistoryToken].self, from: token),
              let shared = try? await FinanceStore.shared.accounts(query: AccountQuery()) else { return [] }
        return Set(synced.keys).subtracting(shared.map(\.id.uuidString))
    }

    func changes(since token: Data?) async throws -> FinanceChanges {
        let store = FinanceStore.shared
        var out = FinanceChanges()
        let accounts = try await store.accounts(query: AccountQuery())
        // One history per account; the saved token is a map of account id -> token.
        var tokens = token.flatMap { try? JSONDecoder().decode([String: FinanceStore.HistoryToken].self, from: $0) } ?? [:]
        for account in accounts {
            out.accounts.append(Self.account(account))
            let key = account.id.uuidString
            do {
                try await Self.collect(store, account.id, since: tokens[key], into: &out, token: &tokens[key])
            } catch let error as FinanceError where Self.isInvalidToken(error) {
                // The history was compacted past the saved token: start this account over
                // (upserts on source_id make the replay harmless).
                try await Self.collect(store, account.id, since: nil, into: &out, token: &tokens[key])
            }
        }
        out.newToken = try? JSONEncoder().encode(tokens)
        return out
    }

    private static func collect(_ store: FinanceStore, _ id: UUID, since: FinanceStore.HistoryToken?,
                                into out: inout FinanceChanges, token: inout FinanceStore.HistoryToken?) async throws {
        for try await changes in store.transactionHistory(forAccountID: id, since: since, isMonitoring: false) {
            out.inserted += changes.inserted.map(Self.row)
            out.inserted += changes.updated.map(Self.row)
            out.deletedSourceIDs += changes.deleted.map { (id: UUID) in id.uuidString }
            token = changes.newToken
        }
    }

    private static func isInvalidToken(_ e: FinanceError) -> Bool {
        if case .historyTokenInvalid = e { return true }
        return false
    }

    /// Fits the accounts table's checks (display_name 1-120, institution <= 120,
    /// currency three capitals): one out-of-range value would fail the whole sync.
    private static func name(_ s: String, or fallback: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return String((t.isEmpty ? fallback : t).prefix(120))
    }
    private static func currency(_ c: String) -> String {
        let u = c.uppercased()
        return u.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil ? u : "USD"
    }

    private static func account(_ a: Account) -> FinanceAccount {
        switch a {
        case .asset(let x):
            FinanceAccount(sourceID: x.id.uuidString, kind: "asset", displayName: name(x.displayName, or: x.institutionName.isEmpty ? "Account" : x.institutionName),
                           institution: String(x.institutionName.prefix(120)), currency: currency(x.currencyCode), creditLimitMinor: nil)
        case .liability(let x):
            FinanceAccount(sourceID: x.id.uuidString, kind: "liability", displayName: name(x.displayName, or: x.institutionName.isEmpty ? "Account" : x.institutionName),
                           institution: String(x.institutionName.prefix(120)), currency: currency(x.currencyCode),
                           // Addendum 3.1, the minimum needed: no screen shows a credit limit, so it
                           // isn't read. The null clears one an earlier build stored.
                           creditLimitMinor: nil)
        @unknown default:
            FinanceAccount(sourceID: UUID().uuidString, kind: "asset", displayName: "Account", institution: "", currency: "USD")
        }
    }

    /// FinanceKit amounts are always positive; the sign is creditDebitIndicator.
    private static func row(_ t: FinanceKit.Transaction) -> ImportRow {
        let amount = minor(t.transactionAmount.amount)
        let iso = { (d: Date) in LedgerDate.day(of: d) }
        let status: String = switch t.status {
        case .authorized: "authorized"
        case .pending: "pending"
        case .booked: "booked"
        case .memo: "memo"
        case .rejected: "rejected"
        @unknown default: "booked"
        }
        return ImportRow(sourceID: t.id.uuidString, txnDate: iso(t.transactionDate), postedDate: t.postedDate.map(iso),
                         amountMinor: t.creditDebitIndicator == .debit ? -amount : amount,
                         currency: currency(t.transactionAmount.currencyCode),
                         description: String(t.transactionDescription.prefix(500)),
                         merchant: String((t.merchantName ?? "").prefix(200)), category: "",
                         txnType: String(describing: t.transactionType).prefix(40).description, status: status,
                         mcc: t.merchantCategoryCode.map { Int($0.rawValue) },
                         accountSourceID: t.accountID.uuidString)
    }

    private static func minor(_ d: Decimal) -> Int {
        var value = d * 100, rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}
#endif

/// Keeps the entitlement request's promise: when the person turns CentMemo's
/// Wallet access off, the Wallet data synced to CentMemo is deleted (their own
/// memos on those purchases go with it; imported exports are untouched).
/// F2: FinanceKit wakes the Wallet extension when Wallet data changes, and the
/// extension runs the same sync the app's Connect Apple Wallet runs, with no screen. It
/// never syncs into a synthetic account, and stops when access is turned off.
enum FinanceBackgroundSync {
    static func run() async {
        #if canImport(FinanceKit) && os(iOS)
        await APIClient.shared.reloadStoredSession()
        guard let email = await APIClient.shared.email, !SessionStore.isSynthetic(email),
              FinanceStore.isDataAvailable(.financialData),
              (try? await FinanceStore.shared.authorizationStatus()) == .authorized else { return }
        let key = FinanceSources.tokenKey(email)
        do {
            // Deleted from CentMemo (here or on the web): only the person's own tap on
            // Connect brings Wallet back, never a background wake.
            guard Shared.financeToken(key) != nil else { return }
            guard try await APIClient.shared.hasFinanceAccounts() else {
                Shared.setFinanceToken(nil, key)
                disable()
                return
            }
            _ = try await FinanceSources.sync(FinanceKitSource(), key: key)
        } catch {
            print("FinanceBackgroundSync: \(error)")
        }
        #endif
    }

    /// After the person connects Wallet: hourly, for new purchases and accounts.
    static func enable() {
        #if canImport(FinanceKit) && os(iOS)
        if #available(iOS 26.0, *) {
            FinanceStore.shared.enableBackgroundDelivery(for: [.transactions, .accounts], frequency: .hourly)
        }
        #endif
    }

    /// Someone who connected before delivery existed gets it without reconnecting;
    /// for everyone else this only restates the frequency.
    static func enableIfConnected(email: String?) async {
        #if canImport(FinanceKit) && os(iOS)
        guard let email, !SessionStore.isSynthetic(email), Shared.financeToken(FinanceSources.tokenKey(email)) != nil,
              FinanceStore.isDataAvailable(.financialData),
              (try? await FinanceStore.shared.authorizationStatus()) == .authorized else { return }
        enable()
        #endif
    }

    static func disable() {
        #if canImport(FinanceKit) && os(iOS)
        if #available(iOS 26.0, *) { FinanceStore.shared.disableAllBackgroundDelivery() }
        #endif
    }
}

enum FinanceRevocation {
    @MainActor
    static func check(email: String?) async {
        #if canImport(FinanceKit) && os(iOS)
        let key = FinanceSources.tokenKey(email)
        guard Shared.financeToken(key) != nil, await FinanceKitSource.accessRevoked() else { return }
        FinanceBackgroundSync.disable()
        do {
            try await APIClient.shared.deleteFinanceKitData()
            Shared.setFinanceToken(nil, key)
        } catch {
            print("FinanceRevocation: delete failed, will retry next launch: \(error)")
        }
        #endif
    }
}

/// Looks once a day, with the app closed, whether Wallet access was turned off, so the
/// deletion doesn't wait for the person to come back. iOS chooses the moment.
enum WalletAccessCheck {
    static let id = "com.learningischange.centmemo.walletaccess"

    static func schedule(email: String?) {
        #if canImport(FinanceKit) && os(iOS)
        guard Shared.financeToken(FinanceSources.tokenKey(email)) != nil else { return }
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 24 * 3600)
        do { try BGTaskScheduler.shared.submit(request) } catch { print("WalletAccessCheck: \(error)") }
        #endif
    }

    static func run() async {
        await APIClient.shared.reloadStoredSession()
        let email = await APIClient.shared.email
        await FinanceRevocation.check(email: email)
        schedule(email: email)
    }
}

/// The person deletes what CentMemo holds from Wallet without deleting their account
/// (Addendum 3.5 and 3.6): everything, or one account they stopped sharing.
enum WalletRemoval: Identifiable {
    case everything, account(WalletAccount)
    var id: String { if case .account(let a) = self { a.id } else { "everything" } }

    func perform(email: String?) async throws {
        let key = FinanceSources.tokenKey(email)
        switch self {
        case .everything:
            FinanceBackgroundSync.disable()
            try await APIClient.shared.deleteFinanceKitData()
            Shared.setFinanceToken(nil, key)
        case .account(let a):
            try await APIClient.shared.deleteFinanceKitData(account: a.id)
            // Without its token, sharing the account again starts from its beginning.
            if let data = Shared.financeToken(key), var tokens = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                tokens[a.sourceID] = nil
                if let rest = try? JSONSerialization.data(withJSONObject: tokens) { Shared.setFinanceToken(rest, key) }
            }
        }
    }
}

struct WalletAccount: Decodable, Hashable, Identifiable, Sendable {
    let id: String, sourceID: String, displayName: String
    enum CodingKeys: String, CodingKey { case id, sourceID = "source_id", displayName = "display_name" }
}
