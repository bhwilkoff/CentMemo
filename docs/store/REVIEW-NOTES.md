# App Review notes (CentMemo 1.0)

`tools/asc_listing.py` puts what stands below the line in App Store Connect. The
contact is Ben Wilkoff, hello@centmemo.com, and a phone that is never written in
this public repository. Demo account: not required (Sign in with Apple).

---

Sign in: Sign in with Apple only, with your own Apple Account. There is no password account to give you.

Sample data: a new account starts empty. On the iPhone or iPad, save this made-up Apple Card export to Files: https://centmemo.com/review/applecard-sample.csv (22 invented purchases). Then in CentMemo choose Import a CSV on the first screen, or in Settings, and pick it. A CSV from other banks works too; CentMemo asks about what the file leaves out, such as its currency. You can also import it at https://centmemo.com with the same Apple Account, and the app shows the same data.

Apple Wallet (FinanceKit): Settings, Connect Apple Wallet, on iPhone. It needs an Apple Card, Apple Cash, or Savings account in Wallet on the review device. With none, CentMemo says that no account is shared with it. On iPad, Settings says to connect it in CentMemo on an iPhone. Outside the countries where Apple offers Wallet accounts, a person imports a CSV instead. What is read is explained before access is asked. CentMemo reads accounts and transactions, never balances or credit limits. Turning access off in iOS Settings deletes the synced Wallet data when CentMemo next opens, or in its daily background check. Settings can also delete it at any time.

Claude connector (optional, set up at https://centmemo.com/connect/): a person may let their own Claude read their imported purchases and the memos on them. It is read-only and off until the person connects it.

For your review, Apple Wallet data in that connector (FinanceKit APIs Addendum 3.2): a person can also choose to let their own Claude read their Apple Wallet purchases. We asked how 3.2 applies to this in case 103023652799 and were told that feedback comes through App Review, so please look at it here.
- Consent: it is a separate switch, off by default, in Settings under Connect Claude ("Let Claude read Apple Wallet purchases") on an iPhone with Apple Wallet (on an iPad, once the account holds Wallet purchases), and an unticked box on the page where a person allows Claude. Connecting Claude or Apple Wallet never turns it on. The words beside it say what is read and that it is sent to Anthropic, the company that makes Claude. The notice shown before Wallet access is asked mentions it too.
- What is shared: the Wallet accounts' names, the transactions, and the person's memos and themes on them, only when that person's own Claude, or another assistant they connected, asks. Not shared: balances and credit limits, which CentMemo never reads, and photos, files, drawings, and places. Claude can never change anything.
- Turning it off: the same switch. The database refuses the next request. Deleting the Wallet data, which also happens when Wallet access ends, turns it off too.
- It is never used for advertising, marketing, credit decisions, or training by CentMemo, and it is never sold.
- We can turn this off for everyone from our server at once, with no new version. If it is not permitted, please tell us and we will do that.

Photos: the photo library is asked for only when the person adds a photo, or taps to show one added from another device. A photo stays in the library unless the person chooses Keep a copy in CentMemo. Location: used once, only when the person taps Current Location to find a store, and never saved.

Sharing: a person can share one memo, or the memos of one theme, as a picture or a link. There is no feed, search, comment, or contact between people. Links are unlisted and can be turned off in Settings.

Account deletion: Settings, Delete account, confirmed in an alert. It removes everything at once and ends the Sign in with Apple link.
