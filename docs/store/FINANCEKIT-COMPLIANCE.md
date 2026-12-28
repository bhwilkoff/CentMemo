# FinanceKit: what Apple requires, and where CentMemo stands

Checked 2026-12-09, after Developer Support's reply (Saurabh, case 103023652799).
Sources: that email; its two links (Implementing a background delivery extension; Meet
FinanceKit, WWDC24); developer.apple.com/financekit; the FinanceKit APIs Addendum
(LYL169, 2024-04-15). A reading of the terms, not legal advice.

**The reply does not answer the Section 3.2 question.** The switch stays off
(`WALLET-IN-CONNECTOR.md`). Ben's follow-up is a Gmail draft in that thread.

## Met

| Requirement | Evidence |
|---|---|
| Finance is the primary category (2.1) | App Store Connect API, 2026-12-09: FINANCE |
| Organization account, Account Holder, entitlement | Team L2G756LY8N; granted for the app (23676235) and the extension (23709013) |
| `NSFinancialDataUsageDescription` | `project.yml`, both targets |
| Extension and app in one App Group | Both entitlements files |
| `isDataAvailable` before any other call | `FinanceKitSource` |
| History tokens saved, an invalid token restarts, deletions applied | `FinanceSource.swift`, `APIClient.syncFinance` |
| No third party without the person's own choice (3.2, open with App Review) | Off until the person turns it on, SQL policies per person, one switch for everyone (Decision 077); `tools/test_connector.mjs` |
| Encrypted in transit and at rest (3.7) | HTTPS; Supabase |
| New-device sign-in with two factors (3.7) | Sign in with Apple, and since 2026-12-09 no other session opens an Apple person's data; that this satisfies 3.7 is our reading |
| Use on the web (3.4) and a hosted server (3.2, Developer Agreement 2.9) | `docs/SECURITY-PROGRAM.md`, with the quotes |
| A written security program and incident plan (3.7, 3.8) | `docs/SECURITY-PROGRAM.md`; Ben has not yet approved it |

## Fixed 2026-12-09 (1.0.44 (45))

- Credit limits were read and stored, and no screen shows them (3.1). No longer read; the
  next sync that runs clears a stored one.
- The notice before access now says the data is kept on our server, used at centmemo.com
  too (3.4), and that turning access off deletes it and its memos.
- The privacy page said balances come from FinanceKit (they are never read) and did not
  say what turning access off does (3.6).
- Settings (apps and web) and the consent page implied Claude reads everything. They now
  say it reads Apple Wallet only if the person turns that on (since 2026-12-28, Decision
  077). `tests/connector_policy.test.mjs` holds the pages.
- Restricted Wallet data (`FinanceError.dataRestricted`) is said in plain words.

- Spending by category, each beside the month before, on web, iPhone and Mac (2.1;
  DESIGN K1). The entitlement request had told Apple this existed.
- Delete Apple Wallet purchases, without deleting the account, in the apps and at
  centmemo.com (3.5, 3.6). It also removes copied photos and links' pictures, which a
  revocation used to leave in storage. A background wake never brings Wallet back after it.
- Access turned off is now checked about once a day with the app closed, not only when it
  opens.
- An account no longer shared is named in Settings with its own delete. CentMemo does not
  delete it alone: the person's memos would go with it.

- Found and closed: the auth server would also open an Apple person's account to an emailed
  link, one factor. Seen in SQL (7,072 purchases readable), then 0 after the migration.
- The web app ran a library from a public CDN with no integrity check, had no
  Content-Security-Policy, and could be framed by another site. All three closed. The font
  is ours too, so a page visit tells no one else.

## Open

1. **Not on the App Store.** Version 1.0 is Prepare for Submission and no availability
   came back from the API. It must be available in the United States or United Kingdom.
2. **The entitlement request named balances and payment due dates**, which CentMemo does
   not read, and promised deletion within 30 days of revocation. With the app removed from
   the phone, nothing can notice a revocation. A correction (2.3) is a Gmail draft in the
   Wallet Entitlements thread, for Ben to send.
3. **Not seen on real Wallet data**: a revocation, the daily check, an unshared account.
