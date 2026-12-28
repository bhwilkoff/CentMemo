# App Review notes (CentMemo 1.0)

`tools/asc_listing.py` puts what stands below the line in App Store Connect. The
contact is Ben Wilkoff, hello@centmemo.com, and a phone that is never written in
this public repository. Demo account: not required (Sign in with Apple).

---

Sign in: Sign in with Apple only, with your own Apple Account. There is no password account to give you.

Sample data: a new account starts empty. On the iPhone or iPad, save this made-up Apple Card export to Files: https://centmemo.com/review/applecard-sample.csv (22 invented purchases). Then in CentMemo choose Import a CSV on the first screen, or in Settings, and pick it. You can also import it at https://centmemo.com with the same Apple Account, and the app shows the same data.

Apple Wallet (FinanceKit): Settings, Connect Apple Wallet, on iPhone. It needs an Apple Card, Apple Cash, or Savings account in Wallet on the review device. With none, CentMemo says that no account is shared with it. On iPad and Mac, Settings says Apple Wallet isn't available there. What is read is explained before access is asked. CentMemo reads accounts and transactions, never balances or credit limits. Turning access off in iOS Settings deletes the synced Wallet data when CentMemo next opens, or in its daily background check. Settings can also delete it at any time.

Claude connector (optional, set up at https://centmemo.com/connect/): a person may let their own Claude read their imported purchases and the memos on them. It is read-only, off until the person connects it, and never includes Apple Wallet (FinanceKit) purchases or the memos written on them: the server's code leaves them out, and the database refuses them to any assistant's sign-in.

Photos: the photo library is asked for only when the person adds a photo, or taps to show one added from another device. A photo stays in the library unless the person chooses Keep a copy in CentMemo. Location: used once, only when the person taps Current Location to find a store, and never saved.

Sharing: a person can share one memo, or the memos of one theme, as a picture or a link. There is no feed, search, comment, or contact between people. Links are unlisted and can be turned off in Settings.

Account deletion: Settings, Delete account, confirmed in an alert. It removes everything at once and ends the Sign in with Apple link.
