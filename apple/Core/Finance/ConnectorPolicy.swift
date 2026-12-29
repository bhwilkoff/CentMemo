import Foundation

/// Whether a person may let Claude read Apple Wallet (FinanceKit) data (Decision 077).
/// Mirrors SHARE_FINANCEKIT in supabase/functions/mcp/index.ts; tests/connector_policy.test.mjs
/// fails if the two, or any page that says either way, disagree. The server offers the
/// choice too (claude_wallet), so it can be withdrawn without a new version of the app.
enum ConnectorPolicy {
    static let sharesWallet = true

    /// Shown before FinanceKit access is asked (Addendum 3.3).
    static var walletDisclosure: String {
        sharesWallet
            ? "Claude can read them only if you turn that on under Connect Claude, and can never change them."
            : "Claude never sees them."
    }

    /// The whole notice, the same wherever Wallet is offered: what is read, where it
    /// is kept and used (3.4), what turning access off does (3.5), and the policy.
    static var walletNotice: String {
        "CentMemo reads your Apple Card, Apple Cash, and Savings accounts and transactions and keeps them in your CentMemo account on our server, so you can write memos here, on your other devices, and at centmemo.com. \(walletDisclosure) If you turn off access in the Settings app, CentMemo deletes them and the memos you wrote on them. [Privacy](https://centmemo.com/privacy/)"
    }

    /// Beside the switch itself, word for word what centmemo.com says.
    static let walletChoice = "Off until you turn it on. Claude, and any other assistant you connect, can then read your Apple Wallet accounts and purchases, and your memos and themes on them. It can never change them. What it reads is sent to the company that runs it. For Claude, that is Anthropic. When you turn this off, it can’t read them again. What it already read stays in your conversations with it."

    /// Under Connect Claude, on every Apple device.
    static var claudeReads: String {
        sharesWallet
            ? "Once you connect it, Claude can read the purchases you imported and your memos on them, but can never change them. It reads purchases from Apple Wallet only if you turn that on."
            : "Once you connect it, Claude can read the purchases you imported and your memos on them, but can never change them. It never sees purchases from Apple Wallet."
    }
    /// Where the switch isn't shown yet (an iPad with no Wallet purchases in the account), how it comes.
    static let switchComesLater = "That choice appears here once you connect Apple Wallet on your iPhone."
}
