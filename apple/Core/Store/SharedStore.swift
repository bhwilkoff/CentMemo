import Foundation

/// What the app and its Wallet extension both read (F2): the App Group's
/// defaults hold each person's FinanceKit history tokens, and the session's
/// Keychain item lives in the same group (Keychain.swift). Builds before F2
/// kept the tokens in standard defaults; the first read moves them over.
nonisolated enum Shared {
    static let group = "group.com.learningischange.centmemo"

    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func financeToken(_ key: String) -> Data? {
        if let d = defaults.data(forKey: key) { return d }
        guard let old = UserDefaults.standard.data(forKey: key) else { return nil }
        defaults.set(old, forKey: key)
        if defaults !== UserDefaults.standard { UserDefaults.standard.removeObject(forKey: key) }
        return old
    }

    /// Whether every purchase from Wallet was read by a build that dates it where the person is.
    static func datedLocally(_ key: String) -> Bool { defaults.bool(forKey: "localDates-" + key) }
    static func setDatedLocally(_ key: String) { defaults.set(true, forKey: "localDates-" + key) }

    /// The purchases with a memo not yet sent: ids only, for the Wallet extension.
    static var unsentIDs: [String] { defaults.stringArray(forKey: "unsent-ids") ?? [] }
    static func setUnsentIDs(_ ids: [String]) { defaults.set(ids, forKey: "unsent-ids") }

    static func setFinanceToken(_ data: Data?, _ key: String) {
        if let data { defaults.set(data, forKey: key) } else { defaults.removeObject(forKey: key) }
        UserDefaults.standard.removeObject(forKey: key)
    }
}
