import Foundation

/// Whether the Claude connector shares Apple Wallet (FinanceKit) data. Mirrors
/// SHARE_FINANCEKIT in supabase/functions/mcp/index.ts; tests/connector_policy.test.mjs
/// fails if the two, or any page that promises either way, disagree. Turn on only
/// with Apple's written permission (Addendum 3.2; docs/store/WALLET-IN-CONNECTOR.md).
enum ConnectorPolicy {
    static let sharesWallet = false

    /// Shown before FinanceKit access is asked (Addendum 3.3).
    static var walletDisclosure: String {
        sharesWallet
            ? "If you connect Claude, it can read them too, and never change them."
            : "Claude never sees them."
    }

    /// The whole notice, the same wherever Wallet is offered: what is read, where it
    /// is kept and used (3.4), what turning access off does (3.5), and the policy.
    static var walletNotice: String {
        "CentMemo reads your Apple Card, Apple Cash, and Savings accounts and transactions and keeps them in your CentMemo account on our server, so you can write memos here, on your other devices, and at centmemo.com. \(walletDisclosure) If you turn off access in iOS Settings, CentMemo deletes them and the memos you wrote on them. [Privacy](https://centmemo.com/privacy/)"
    }

    /// Under Connect Claude, on every Apple device.
    static var claudeReads: String {
        sharesWallet
            ? "Claude can read your Narrative and memos but can never change them."
            : "Claude can read the purchases you imported and your memos on them, but can never change them. It never sees purchases from Apple Wallet."
    }
}
