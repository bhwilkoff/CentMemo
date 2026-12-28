# CentMemo: Cross-Platform Feature Parity

> **Single source of truth** for what's shipping where. Updated in
> the SAME change set as any user-facing feature.
>
> Companion to `AGENTS.md` (project context), `SCRATCHPAD.md` (active
> milestone), `DECISIONS.md` (architecture decisions). Per-platform
> design rules live in `iOS-DESIGN.md` (iOS), `macOS-DESIGN.md` (macOS),
> `tvOS-DESIGN.md` (tvOS), `WEB-DESIGN.md` (web), `ANDROID-DESIGN.md`
> (Android) when those binding docs exist. The full workflow
> (including the periodic parity audit) is the
> `cross-platform-parity-discipline` skill.

Base platforms: **web · iOS/iPadOS · macOS · tvOS · Android.** The three
Apple platforms (iOS · macOS · tvOS) are adjacent in every table because
they share one Swift Core. A Core change usually moves all three columns
at once, so verify each still builds.

Extended surfaces, added as COLUMNS when adopted (each is a form factor
of an existing build, not a new codebase; see Decision 028): **Android TV /
Fire TV** (the Android app's TV form factor) and **Web-TV** (webOS /
Tizen / Cast, the web app's additive TV layer). **Windows** (Decision
029) is an optional sixth full platform with its own column and its own
authoritative parity doc (`docs/windows/` pattern: a WINDOWS-PARITY.md
mirroring this file's rows). A feature that ships on phone/desktop but
not its TV form factor gets ⏳ with a reason, never silence. The
recurring audit finding is parity that lands on new platforms without
returning to the platform it started on.

> **Last audit: 2026-11-24** (tick 62): every row read against AUTONOMOUS_PROGRESS.md; the Mac column added. False
> cells: Wallet sync, background delivery and iPhone sign-in still 🚧 after they were
> seen working; iPad "waits on Ben" after he answered; "Share one story" 🔮 after links
> shipped. Pressing Save on the Mac found Share missing right after Save, on every
> platform. Run the audit from `cross-platform-parity-discipline` and record it here. Day-to-day updates miss silently-false cells; only a
> deliberate sweep catches them.

---

## 0. Platform set

Decision 055. Audited 2026-11-22 (tick 16): every ✅ below has a test or an
observation from 2026-11-21/22 behind it; built-but-unseen is 🚧.

- **Web** (centmemo.com): import, write, ledger, story, connector consent.
- **iOS/iPadOS**: TestFlight. The only FinanceKit source.
- **macOS** 🚧: on TestFlight through the universal target; no FinanceKit on Mac; Sign in with Apple not yet pressed there.
- **tvOS** 🚫: writing and reflection, not lean-back.
- **Android** 🚫: FinanceKit is Apple-only; a CSV-only app only if asked.

tvOS and Android columns are left out of the tables below until a platform is
added; their status is the line above. In the Mac column ✅ means seen in a frame
or pressed by `tools/mac_uitest.py`; 🚧 is the phone's code, built and not pressed.

## Legend

- ✅ **Shipped**: live in production on this platform
- 🚧 **In progress**: being built; some parts may already be in main
- ⏳ **Planned**: committed; targeted for an upcoming milestone
- 🔮 **Future**: agreed direction; no timeline yet
- 🚫 **Out of scope**: explicitly not built on this platform (with reason)
- n/a: platform-inapplicable (e.g., lock-screen controls on tvOS)

n/a and 🚫 are different claims. n/a means the verb does not apply to
this platform at all. 🚫 means it could apply and we chose not to build
it, and the Notes say why.

A ⏳ or 🚫 cell carries its reason in Notes. "Deliberately deferred,
because X" is a healthy cell; a silent blank is drift.

---

## Parity rule

When shipping any user-facing feature:

1. **Confirm the verb is identical across platforms.**
   Find = explore, Profile = identify, etc. Don't let one platform
   own a different verb for the same surface.
2. **Pick the native idiom per platform**: `<dialog showModal>` on
   web, `.sheet` on iOS, `NavigationSplitView` + AppKit on macOS,
   focus-driven full-screen on tvOS, `ModalBottomSheet` on Android.
   *Same verb, native idiom.* An inversion of another platform's rule
   (e.g. `.buttonStyle(.plain)` is wrong on tvOS but correct on
   iOS/macOS) is deliberate. Never harmonize it away.
3. **Update this table** in the SAME PR. Drift here is what causes
   "the web has X but iOS doesn't" complaints six months later.
4. **Cross-link to the binding design doc** for each platform that
   has one.

---

## 1. Navigation and views

| Verb | Web | iOS | Mac | Notes |
|---|---|---|---|---|
| Unexamined (home) | ✅ | ✅ | ✅ | Web: test_web_states. iOS: tap tier (iPhone 12), glass tier (iPhone 12, iPad Pro) |
| Ledger by month | ✅ | ✅ | ✅ | Reloading: pull on the phone, View > Reload (⌘R) on the Mac, the browser's own on the web |
| Story (month or value) | ✅ | ✅ | ✅ | |
| Purchase detail | ✅ | ✅ | ✅ | |
| Settings (color, values, connect Claude, account) | ✅ | ✅ | ✅ | iOS color choice persists across devices (GroundUITests). At regular width (the open Duo) a sidebar of sections with the chosen one on the right (Ben, 2026-11-23), seen on the Duo; the web keeps one page. Mac: one tab per section, all seven in sight (mac_uitest); a theme is removed with its minus button, where the phone swipes |
| iPad layout | n/a | 🚧 | n/a | Designed at every size (DESIGN W, Ben 2026-11-24): landscape and Settings portrait seen; taps wait on the iPad's passcode |

## 2. Money in

| Feature | Web | iOS | Mac | Notes |
|---|---|---|---|---|
| Import Apple Card CSV export | ✅ | ✅ | ✅ | Web: real file input, re-import adds 0 (test_web_states). Same source IDs on both (golden parity test). iOS: ImportUITests on the iPhone 12 as the empty stranger: "3 new", then "0 new, 3 already in CentMemo" (DEBUG door APP_IMPORT_SAMPLE feeds the same import code; tools/cleanup_stranger.mjs empties it after). The Files picker itself is the system's. |
| Import Venmo, PayPal, Cash App CSV (S1/S2) | ✅ | ✅ | ✅ | Web: auto-detected by header, own account per source, documented export paths; end-to-end import test. iOS: same parsers (Swift goldens read the same fixtures), Settings shows the paths (testExportPaths); ImportUITests.testVenmoImport on the iPhone 12: "Venmo: 3 new." (DEBUG door feeds tests/fixtures/venmo-sample.csv). PayPal and Cash App ride the same detector, golden-tested. |
| Narrative filters (D9) | ✅ | ✅ | ✅ | All / Written / Unwritten, theme, deposits and interest on request. iOS toolbar menu (FilterUITests), web selects (test_web_states) |
| Month strip by theme (D11) | ✅ | ✅ | ✅ | ThemeStrip (Core) / themeStrip (web); named legend; each theme its own color (D14) |
| The memo saves itself (W3, Decision 069) | ✅ | ✅ | ✅ | No Save button: sent after a pause, at once on leaving the page or the app; an emptied memo is removed on leaving. Kept sealed on the device (web: in the browser) until the server has it, and sent on the next opening; only a failure speaks. iOS: MemoUITests on the iOS 18.5 simulator (offline kept-then-sent too); Mac: mac_uitest memo; web: test_web_states. |
| Styled memo text (W4, Decision 069) | ✅ | ✅ | ✅ | Bold, italic, strikethrough, heading, list, quote, kept as a Markdown subset in the memo column (Claude and old memos read it as text); never underline. iOS: UITextView with a format bar over the keyboard (iPhone 12: MemoUITests/testStyleAMemo reads the stored Markdown back). Mac: NSTextView, Format menu (⌘B, ⌘I, ⇧⌘X, ⌥⌘H/L/'); typing and autosave seen by mac_uitest, the styles themselves not yet driven there. Web: textarea with a format bar writing the marks (test_web_states); the Story draws them. One reader per language, held to tests/fixtures/memo-text.json. |
| Drawing in a memo (W5, Decision 069) | ✅ | ✅ | ✅ | iPhone and iPad: PencilKit sheet with the system tool picker, sanguine pen on paper; a finger draws on iPhone, the person's Pencil setting decides on iPad; Scribble writes into the memo text (system, no code). Kept as the drawing plus a PNG on paper in the private folder; drawn on again, removed. "Add as words" reads the person's handwriting into the memo on request (Vision; not yet seen on a device). iPhone 12: InkUITests. Mac: shows drawings, cannot draw (no PKCanvasView in the macOS SDK). Web: shows them (test_web_states). Not yet with a real Pencil (iPad passcode; Ben's Duo). |
| One Share: Picture or Link (W6, Decision 069) | ✅ | ✅ | ✅ | One Share button for a memo and for a theme; inside it Picture (a card sent, nothing kept online) or Link (a page at centmemo.com you can turn off), with that fact under the switch. The two studios are unchanged inside. iPhone 12: ShareUITests (6); Mac: mac_uitest (no separate Make a link; the sheet itself not pictured yet); web: test_web_states (one Share, switch, fact). |
| Pictures on a memo's share card (W7, Decision 069) | ✅ | ✅ | ⏳ | The memo's photos and drawings offered under Pictures, each off until turned on, up to three; photos fill their frame, drawings show whole; a band across the top, or the right of a wide card. A picture whose words read as money (on-device Vision; MoneyWords, unit-tested) can't be chosen. iPhone 12: InkUITests puts a drawing on the card (frame read); a camera photo not yet (the bench declines Photos access). Mac: same code, built, not driven. Web ⏳: no on-device money check there yet, so no pictures in web shares. Link pages and theme cards: not yet. Files stay out: receipts carry amounts. |
| Pictures on a memo link (W7, Decision 069) | ✅ | ✅ | ⏳ | The same Pictures row in the link studio (memo links); the live preview shows them; on Make each is re-encoded (no metadata, at most 1600 px) into the public bucket `shared/<code>/` with a 60 s CDN life, and set_share_pictures records the count once. Turning the link off, removing the memo, or deleting the account deletes them (iOS, Mac and web). iPhone 12: InkUITests probes the public picture: 200 once made, gone after the memo's removal. test_rls: strangers can't add, remove, or count; the owner counts once. Web ⏳: no money check, so no pictures chosen there; its turn-off and memo removal clean up. Theme links: not yet. |
| Photo styles in the memo (W8, Decision 069) | ✅ | ✅ | ✅ | Photos stand in the memo's column after the ink: Plate (own shape), Mounted (paper mat, words on the mat), Strip (neighbours side by side, square, one caption); words under a photo (caption). iOS/Mac: the photo's menu; web: a style menu and a words field under each kept copy. A mounted photo keeps its mat on the share card. iPhone 12: PhotoStyleUITests (DEBUG door APP_ATTACH_SAMPLE_PHOTO: plate, mounted with words, relaunch, strip, remove; frames read). Web: test_web_states (mounted, words, reopened). Mac: built, not driven. Link pages keep each photo's look (2026-11-27: `looks` beside the count, set by set_share_pictures; mounted on its mat, a drawing whole; test_rls + test_web_states). |
| Themes as collections (D12) | ✅ | ✅ | ✅ | Story shelf with counts; tap a theme to read only its memos; ThemesUITests, test_web_states |
| Design your share (N4, DESIGN S) | ✅ | ✅ | 🚧 | Four looks, three papers, three shapes, underlined words, a PNG. iPhone 12, iPad, Mac and the open Duo seen; the closed Duo not yet. Once the memo has sent itself the share holds the words just written (test_web_states, mac_uitest; MemoUITests waits on the iPhone 12) |
| A Setting's page, every visit (D8) | ✅ | ✅ | ✅ | Web #/setting/<name> (test_web_states). iOS SettingPageView from the event header's "Every visit"; one ilike pattern (settingPattern, golden in JS + Swift) plus an exact cleaned-name match. seen on the open Duo with build 16 (Apple Store, 107 visits; the long-name header whole). The iPhone 12 tap test is still blocked by a Screen Time limit |
| Rename a Setting (D8) | ✅ | ✅ | ✅ | One `setting_names` row per place, keyed by the cleaned name; every visit shows the person's name, the statement's kept beside it; cleared, the bank's returns. Agents refused in SQL; test_rls covers it. Web: Rename on the Setting page (test_web_states renames and clears). iOS: pencil in the Setting page toolbar, an alert with the name; the page seen on the open Duo, the save not yet pressed on a device (Ben's real account). Connector (mcp v9): a renamed place reads `place: <name> (statement: ...)`, and search finds it by the person's name (test_connector) |
| Place of a Setting (D15) | ✅ | ✅ | ✅ | iOS 26: guessed from the statement (street, city, ZIP) with an on-device Apple Maps search, confirmed once per Setting (`setting_places`), small map that opens Maps; SettingUITests on the iPhone 12. Web: the confirmed place on the Setting and event pages, linked to Apple Maps (test_web_states). iOS event page: the map under the memo. No location permission. |
| Starter themes and theme colors (D14) | ✅ | ✅ | ✅ | Ben's 13 (tests/fixtures/starter-themes.json), in Settings, and in place on the memo and the Story when the person has no themes (W1, Ben 2026-11-26); theme chips wear their own color as a mark (W2); each theme its own color by one rule (js/money/themes.js = Themes.swift, golden on both). A new theme stores its color at creation (nextColor), so nothing already shown shifts. Web: test_web_states. iOS: ThemesStarterUITests on the iPhone 12. Duo (Ben's data) when it is back. |
| The chosen color sets the whole look (Decision 074) | ✅ | 🚧 | 🚧 | One recipe (tools/colorsearch/themes.mjs) gives each color its pencil, ink, page, surfaces and lines; test_grounds holds contrast and web = Apple. Web: seen in all six looks, light and dark, at 375px. iOS and Mac: built, ChosenLook + root `.id(ground)`; not yet seen on a device |
| Import any bank's CSV, asking what the file leaves out | ✅ | ✅ | 🚧 | Decision 078. Same reader and fixture on both (bank-files.json); test_web_states, ImportUITests.testBankFileAsksFirst. The Mac shares the iPhone's view, not yet seen |
| Story links (N4, DESIGN S7, Decision 067) | ✅ | ✅ | ✅ | Make, list and turn off on web, iPhone, iPad and Mac; a link always opens the web page at /s/ |
| Pencil choices on share cards (DESIGN S8) | ✅ | ✅ | ✅ | Underline, two lines, circle, highlight |
| Share a whole theme (N4, DESIGN S6) | ✅ | ✅ | 🚧 | Cover, Pages, Lines; any memo left out; the same papers, shapes and underlines; never an amount |
| Suggestions on Unexamined (D7) | ✅ | ✅ | ✅ | memo_suggestions() in the database: bills never suggested (bill MCCs, or the same charge in two earlier months), three different places, a moment per pick so the question fits (SuggestionWords / MOMENTS). One invitation card at a time with Another; no count. Seen on the open Duo and web; the iPhone 12 tap tier is blocked by Screen Time |
| Connect Apple Wallet (FinanceKit sync, history tokens) | n/a | ✅ | n/a | Ben's real syncs on his Duo (2026-11-22 on; 2026-11-24: 6,982 events). The button reads Sync once connected. A revocation deleting rows is unseen on real data |
| Spending by category, beside the month before (K1) | ✅ | ✅ | 🚧 | CategorySpending (Core) / byCategory (web), one shared fixture; a tap shows those purchases. test_web_states, FilterUITests on the iPhone 12. Mac builds, not yet seen; Duo and iPad not yet seen |
| Delete Apple Wallet purchases (K2) | ✅ | ✅ | 🚧 | Keeps the account and imported purchases; copied photos and links' pictures go too. One account no longer shared: iPhone only, where Wallet is. test_web_states (real rows and file), WalletSyncUITests with the sample Wallet |
| Wallet access turned off, noticed with the app closed | n/a | 🚧 | n/a | Daily background refresh (`WalletAccessCheck`); iOS chooses when, and no run has been observed |
| FinanceKit background delivery | n/a | ✅ | n/a | iOS 26 extension; first delivery seen on the Duo 2026-11-24 5:42pm with the app closed (server logs) |

## 3. Telling the story

| Feature | Web | iOS | Mac | Notes |
|---|---|---|---|---|
| Write and remove a memo | ✅ | ✅ | ✅ | Only the person writes (Decision 056). iOS: MemoUITests, read back after relaunch |
| Values the person names, tagged on memos | ✅ | ✅ | ✅ | |
| Attach a photo | ✅ | ✅ | 🚧 | iOS: by PhotoKit reference (PhotoAttachUITests; denied path). Web (2026-12-23): "Add a photo" keeps a new JPEG (1600 px, no camera or location details) in the person's private folder, shown in the apps from that copy; Remove takes the row and the copy (test_web_states, attach.test.mjs). Photos attached by reference are still counted, not drawn, on the web. A web-added photo not yet seen on a device |
| Keep a copy of a photo in CentMemo (item 10) | ✅ | 🚧 | 🚧 | Opt-in per photo ("Keep a copy in CentMemo"): a resized JPEG with no location or camera metadata, private bucket `attachments/<user id>/` (owner-only policies, agents refused; test_rls checks stranger and public reads). Web shows copies through hour-long signed links (test_web_states). iOS menu and the no-access message seen on the iPhone 12; the upload itself waits on a phone with Photos access (the bench declines it). Copies go with the photo and with the account. |
| Attach a file (item 10) | ✅ | ✅ | 🚧 | iOS "Add a file" (PDF or image; images re-encoded as JPEG, no metadata), kept as a private copy since a file reference works only on one device; opens through an hour-long signed link; web lists files by name with signed links, and (2026-12-23) adds a PDF or picture and removes one. FileAttachUITests (iPhone 12, DEBUG door APP_ATTACH_SAMPLE_FILE) + test_web_states. |
| Share one story | ✅ | ✅ | 🚧 | Story links and share cards, above |
| Delete account | ✅ | ✅ | 🚧 | `delete_my_account` proven (supabase/tests/delete_my_account.sql); pressed for real on the Duo 2026-11-24 (DeleteAccountUITests): every row gone, other users untouched. Ends the Sign in with Apple link (Decision 075): web and Apple ask Apple once more, `delete-account` revokes the token, then deletes; written 2026-12-21, not deployed, not yet pressed on a device |

## 4. Claude connector

| Feature | Server | Notes |
|---|---|---|
| Read-only MCP, OAuth 2.1, six tools | ✅ | tools/test_connector.mjs end to end; agent writes refused in SQL |
| Wallet (FinanceKit) rows only by the person's own choice | ✅ | Decision 077: off by default, refused in SQL, one switch for everyone; the choice is in Settings on iPhone, iPad, Mac and web, and on the consent page. test_connector, test_web_states, WalletSyncUITests. App Review is asked about Addendum 3.2; no answer yet |
| Public docs | ✅ | centmemo.com/connect/ |
| Live in Claude Duet (chat and scheduled task) | 🚧 | Waits on Ben adding the connector |

## 5. States (universal-feature-states)

| Surface | Web | iOS | Mac | Notes |
|---|---|---|---|---|
| Empty state with a next action | ✅ | ✅ | ✅ | Both seen with the empty stranger account: test_web_states, EmptyStateUITests (iPhone 12) |
| Error with Try again | ✅ | ✅ | ✅ | iOS: ErrorStateUITests on the iPhone 12 (2026-11-23): unreachable and offline each say so in plain words with Try again, retry stays alive, never URLSession's words; the control loads. |
| Offline | ✅ | ✅ | ✅ | Web banner and message tested. iOS: "Couldn't load / You're offline." with Try again (ErrorStateUITests.testOffline, frame read); no separate always-on banner. |
| Opens with the last lists, then refreshes | 🚫 | ✅ | ✅ | Apple: ReadStore, encrypted, erased at sign-out (mac_uitest). Offline shows them with a line and Try again. Web: not kept, since a browser may be shared; its requests run together |
| Hints and walkthroughs | 🚫 | 🚫 | 🚫 | The Unexamined count is the only prompt CentMemo needs (DESIGN C4) |

## 6. Sign-in

| Feature | Web | iOS | Mac | Notes |
|---|---|---|---|---|
| Sign in with Apple (only method, Decision 058) | ✅ | ✅ | ⏳ | Web and iPhone verified by Ben (the Duo, 2026-11-24). Mac: Ben's to press |

## 7. Not built, on purpose or not yet

| Feature | Status | Notes |
|---|---|---|
| Universal links / deep links | 🔮 | Web routes are hash links; iOS has DEBUG launch doors only |
| Notifications | 🔮 | Never with transaction details (Apple Developer Program License Agreement); only if a real need appears |
| Payments, subscriptions | 🚫 | Not scoped |

## 8. Platform reach

| | Web | iOS |
|---|---|---|
| Oldest served | Evergreen browsers (Safari, Chrome, Firefox) | iOS 18 (iPhone XS/XR and newer); FinanceKit needs iOS 17.4+ |
| Bench devices | Headless Chrome at 375 px | iPhone 12 (tap and glass tiers), iPad Pro 12.9 (glass tier; UI Automation waits on Ben) |

---

## Maintenance protocol

When you ship a feature:

1. Find the row in this table. Add new rows under the right section
   if needed.
2. Update each platform's status with one of the legend symbols.
3. Link to the relevant section of the platform's binding design doc.
4. Note any platform-specific deltas in the Notes column.
5. A shared-Core change usually moves all THREE Apple columns (iOS ·
   macOS · tvOS). Verify each still builds before you tick them.

When a feature ships on one platform but is meaningfully different
elsewhere, add an entry to §9 / §10 / §11 / §12 / §13.

When a platform explicitly rejects a feature, add an "Out of scope"
row in the relevant design doc and link from this table.

Keep the matrix readable, or it stops being true:

- **A cell is one sentence plus a link.** Put the evidence in the cell
  ("✅ verified on iPhone 12, YYYY-MM-DD"). Put the story in the ledger,
  design doc or DECISIONS entry the cell links to. A matrix that
  becomes a journal stops being read.
- **Name the parity test** in Notes for every row a mechanical guard
  enforces (for example `tools/test_<rule>_parity.py`).
- **One summary row per ported platform** (§7d). Never keep a second
  per-surface copy here once the port has its own ledger.
- **Scripts read columns by header name.** `line.split("|")` returns a
  leading empty element, so a fixed index lands in the wrong column
  and the table still renders. Build the index from the header row.
- **Keep §7b and §7c current** when a floor moves or a capability
  changes.

**Run a parity audit** (the `cross-platform-parity-discipline` skill,
"audit" mode) before any launch wave and roughly once per milestone:
walk the shipped feature list per platform and verify every cell is
honest. Real audits on shipped apps have found both missing rows
(features nobody recorded) AND false cells (a "synced" claim that
never actually synced). The audit is what keeps this file true.
