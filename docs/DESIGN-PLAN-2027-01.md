# Design plan, January 2027

A full design pass on every platform CentMemo ships on: iPhone, iPad, iPhone Duo, Mac, and centmemo.com.
Written January 1, 2027, from 124 pictures, the code on `fix/design-pass-3` (pull request 72), and the
binding documents. It lists only what pull requests 62, 66, 69, and 72 do not already do.

The pictures were taken before those four pull requests, so each finding was checked against the code of 72.

## What the pass found

CentMemo writes well and reads back poorly. The memo page is good on every device. What a person cannot do is
find something again: there is no search, no year, no way past the newest 200 unexamined purchases, and no way
to take their own words with them. Claude can search the purchases and the person who made them cannot.

`docs/WHAT-CENTMEMO-IS.md`, in Ben's words: "I also want a better way to tell the story of my finances to myself
and others. There are far too many charges on my card that go unexamined." Steps 2 to 6 serve those two sentences.

## Order

Merge 62, 66, 69, and 72 first, in that order. Step 1 touches nothing they touch and can go now. Each step is its
own pull request. Everything here is for the version after 1.0: do not change the build that App Review has.

| Step | What | Size | Needs |
| --- | --- | --- | --- |
| 1 | Take the Cast page off the site | small | nothing |
| 2 | Server reads that stay right on a long history | medium | 72 |
| 3 | Search, on every platform | large | 2 |
| 4 | Every unexamined purchase can be reached | small | 72 |
| 5 | The Story by year, and a theme within a time | large | 2 |
| 6 | Save a copy | large | 72 |
| 7 | iPad sideways: the bar under the clock | unknown until measured | 72 |
| 8 | Drawing fills the screen | small | 72 |
| 9 | Choose a month in the Narrative | small | 72 |
| 10 | The Mac's menu bar, and dropping a file | medium | 3, 9 |
| 11 | Layout on iPad, Duo, and a phone held sideways | medium | 72 |
| 12 | The web's controls and words | small | 72 |
| 13 | Pictures of the screens nobody has seen | small | 1, 3, 5 |

Each step updates, in the same change: its row in `PARITY.md`, its section in `docs/SCREENS.md`, and `DECISIONS.md`
where a decision is named below (take the next free number).

---

## Step 1. Take the Cast page off the site

**Why.** `docs/SCREENS.md` says the page is for "nothing yet: the scaffold of a platform ruled out". It is live at
`centmemo.com/cast/` and loads a script from `www.gstatic.com`. Decision 072: "No script, font or style from another
company on a page with a session." The sign-in library keeps the session in the browser's storage, which belongs to
the whole site, so a script on that page could read it. `tests/web_security.test.mjs` passes because its list of pages leaves this one out.

**Files.** Delete `cast/index.html` and `js/cast-sender.js`. Remove the references in `tools/design_tokens.mjs` (the
`cast/index.html` target near line 436), `.github/workflows/design-tokens.yml` (lines 19 and 39),
`tv/build-tv-packages.sh` (line 32), and `README.md` (line 145). Remove the "Cast receiver" section of
`docs/SCREENS.md` and the two `page cast` findings in `docs/fix-list.json`.

**The check.** Extend `tests/web_security.test.mjs`: every published `.html` file in the repository is read, and a
`<script src>` on another host fails unless it is Apple's sign-in script. Run it once before deleting the page; it must fail
on `cast/index.html`. After the deploy, `https://centmemo.com/cast/` answers 404.

**Skills.** app-platforms:web-platform-patterns, app-shipping:secrets-without-bookkeeping.

---

## Step 2. Server reads that stay right on a long history

**Why.** `StoryViews.swift` says "The server hands out 1,000 rows at most". These reads ask for more, or are cut without a word:

| Read | Where | What goes wrong |
| --- | --- | --- |
| `themeCounts` (limit 10000) | `APIClient.swift:413`, `js/api.js` | a theme's count is too low once there are 1,000 theme marks in all |
| `month` (limit 2000) | `APIClient.swift:450`, `js/api.js` | Spent is too low in a month with over 1,000 rows |
| `stories(.value)` | `APIClient.swift:495`, `js/api.js` | every id goes in the address (`id=in.(…)`), which fails for a long theme, and stops at 1,000 |
| `atSetting` (limit 1000) | `APIClient.swift:460`, `js/api.js` | the oldest visits are missing |

A wrong total breaks money-story-design, "totals as facts", and DESIGN K1, "It adds up to Spent".

First measure the limit: with the test owner, ask `transactions` for `limit=5000` with `Prefer: count=exact` and compare the rows with the
count. Record the number in the pull request. If it is not 1,000, use the number found everywhere below.

**Server.** One migration, `supabase/migrations/<date>_reads_for_search_and_story.sql`. All three are `stable`, `security invoker`,
`set search_path = ''`, revoked from `public` and `anon`, and granted to `authenticated`, as `memo_suggestions` is. As the
caller's own reads they keep every row policy, including the one that keeps Wallet rows from agents (Decision 068).

```sql
theme_counts(from_date date default null, to_date date default null)
  returns table (value_id uuid, memos bigint)

story_transactions(from_date date default null, to_date date default null, theme uuid default null)
  returns setof public.transactions   -- only those with a memo

search_transactions(term text, place_patterns text[] default '{}')
  returns setof public.transactions
```

`search_transactions` returns a row when any of these holds `lower(term)` (use `strpos`, so `%` and `_` are ordinary letters):
merchant, description, memo body, or the name of a theme on it; or when merchant or description is `ilike any (place_patterns)`.
A trimmed term shorter than two characters returns nothing. The last two return rows of `public.transactions`, so the clients keep their
present `select` with `memos(body,memo_values(value_id,life_values(name)))`, `order`, `limit`, and `offset`.

**Clients.** `themeCounts(from:to:)` calls the first. `stories` calls the second. `month` and `atSetting` read pages of 1,000,
ordered by `txn_date.desc,id.desc`, until a page is short. The same four changes go in `js/api.js`, and each new function is exported there.

**The checks.**
- `tests/long_history.test.mjs` runs the shipped `js/api.js` against a stub that never gives more than 1,000 rows: a month of 2,300 rows gives
  2,300, and a theme of 1,500 memos gives 1,500 with no address over 2,000 characters. It fails on today's file.
- A Swift test with the same stub (`apple/Core/Shots/ShotsServer.swift` shows the way) in `apple/Tests/LedgerRuleTests.swift`.
- `tools/test_rls.mjs`: the stranger gets nothing from each function; the owner gets rows (the control).
- In `tools/test_connector.mjs`: with an agent's token, `search_transactions` on a word found only in a Wallet row gives
  nothing while the Claude and Wallet switch is off.

**Skills.** app-data:zero-cost-hosted-backend, app-data:finance-app-foundations, app-platforms:cross-platform-parity-discipline.

---

## Step 3. Search

**What it is for.** Someone remembers a place or a word they wrote, and wants that purchase. They do it some weeks, often with another person beside
them. Today they press the month arrow once for every month back.

**The rules.** mobile-first-density, rule 4: "Show the data; filter it. A persistent search field is denser than a category picker … Search beats nav levels at
scale (~50+ items)." Parity: "Same verb, native idiom."

**What is searched.** The bank's name for the place, the person's own name for it, the words of the memo, and the person's themes. Newest first, 50 at a time.
Amounts are not searched. Skipped purchases are found, since the person is looking for something they know is there.

**Each platform.**
- *iPhone, iPad, and Duo* (`apple/iOS/ContentView_iOS.swift`, new `apple/iOS/Views/SearchView.swift`): a fifth tab, `Tab("Search", systemImage:
  "magnifyingglass", value: "search", role: .search)`, holding `TwoPane(list: { SearchView() }, destinations: wrap)`. The system draws the field and places the tab.
  Use `.searchable(text:prompt:)` with the prompt "A place, or a word you wrote".
- *Mac* (`apple/macOS/ContentView_macOS.swift`): `.searchable` on the split view, in the toolbar. While it holds words, the list column shows the results; clearing it
  brings the section back. Command F puts the cursor in it (step 10).
- *Web* (`js/app.js`, `index.html`, `css/styles.css`): a `<search>` with an `<input type="search">` above the month in the Narrative, at every width. The five tabs
  stay five. The address is `#/search/<encoded words>`, a view of its own with the same field at the top, still focused. Typing waits 180 ms, then replaces the
  address without adding to the history. Back returns to the Narrative.

**A result** is the existing row (`EntryRow`, and the web's own row), so a memo's first lines show. When the match is in the memo beyond what shows, the
line shown is the part around the match. No count, no total, and no color on the match.

**Ask** with the words in the body of a POST, never in the address of the request, so that what a person looks for is not in the server's logs. `place_patterns` are the
`Money.settingPattern` (Swift) and `CentMoney.settingPattern` (web) of each renamed place whose new name contains the words, as the connector does in
`supabase/functions/mcp/index.ts:170`. Results are never written to the sealed copy the apps keep.

**States.**

| State | What shows |
| --- | --- |
| Nothing typed | the person's themes as rows; a tap puts that name in the field. With no themes, only the field |
| Waiting | the last results stay; the first time, a spinner after 300 ms |
| Nothing found | "Nothing matches “kayak”." |
| Offline | "Search needs a connection." and Try again |
| Refused | the page's usual error and Try again |

A slow answer to an earlier word never replaces the answer to a later one.

**The checks.**
- `apple/UITests/SearchUITests.swift`: as the test owner, a word that appears only in an old memo opens that memo; a renamed place is found by its new name and by the
  bank's; "%" finds nothing. Hold the first answer back 2 seconds and type again: the later word's results stay.
- `tools/test_web_states.mjs`: the same three searches at 375 wide, then reload on the search address and see the same results.
- A test reads both clients and the connector and fails if one of them stops looking at the renamed places.

**Decision to record.** "A person can search everything Claude can, and their own words too."

**Skills.** app-method:native-platform-first, app-method:mobile-first-density-design, app-data:money-story-design, app-method:universal-feature-states,
app-platforms:ios-production-gotchas, app-platforms:macos-platform-patterns, app-platforms:web-platform-patterns, app-platforms:cross-platform-parity-discipline.

---

## Step 4. Every unexamined purchase can be reached

**What it is for.** "write about one purchase they have not thought about yet" (`docs/SCREENS.md`).

Two faults. The list ends at 200: the apps say nothing, and the web says "Showing the newest 200." with no way on. And the suggested purchase is also the first row
under its own card, so the same purchase fills the top of the screen twice, and three times at regular width, where it is also open on the right.

**Files.** `apple/iOS/Views/LedgerViews.swift` (`UnexaminedView`), `apple/Core/Networking/APIClient.swift` (`unexamined`), `js/app.js` (`unexaminedView`), `js/api.js`.

**Behavior.**
- Show more at the foot of the list brings the next 200, with the words and the look it has in the Story. It is gone when there are no more.
- Ask for what comes after the last row (`txn_date`, then `id`), not by counting rows: a memo written or a purchase skipped shifts a count and would
  hide a purchase.
- The row of the suggestion now on the card is left out of the list. Another suggestion puts the first back in its place by date. At regular width the open purchase
  keeps its row, unless it is the one on the card.
- No count of what is left. DESIGN C3.1: "The Unexamined screen shows no count and no mark: every row there is waiting."
- The web's caption goes.

**The checks.** With 450 waiting purchases in the stub, two presses reach the oldest one, and skipping three rows between presses loses none. A test counts the rows with the
suggestion's id while its card shows: zero. Both fail today. Put them in `tools/test_web_states.mjs` and `apple/UITests/SkipUITests.swift`.

**Skills.** app-data:money-story-design, app-method:universal-feature-states.

---

## Step 5. The Story by year, and a theme within a time

**What it is for.** "read their memos together, as a story". In January the natural thing to read is last year, and the Story offers one month or everything.
A theme can only be read whole. In the one picture read by newcomers for this pass (iPad sideways), readers after one part of their life did not find Themes.

**The rules.** DESIGN W4: "The Story is read, not managed. At medium and wide its themes and months are a shelf on the left". money-story-design: "memos for a month or
a value, in date order, as a page you read". web-platform-patterns: "Facets are computed against the OTHER facet's selection."

**Behavior.** A Story is a time and, if the person wants, one theme.
- **The time** is the first row, above the themes, where it is last today: a native menu (web: `<select>`) that lists Every memo, each year with a memo, then each month under its year. It opens on this month, as now.
- **Themes** come next, under their heading. Each count is of the time chosen, from `theme_counts(from, to)`. A theme with no memo in that time is not shown, except the one chosen.
  A tap on the chosen theme lets go of it.
- "4 memos" (`model.countLine`) leaves the shelf, where it reads as a row to tap, and stands at the head of the reading column beside the title.
- The title is what is being read: "2026", "December 2026", "Time with my kids", or "Time with my kids, 2026".
- In a year, a month's name heads its memos. No amounts anywhere, as 72 has it.
- It stays when a theme is chosen. Today choosing a theme replaces the month with an Every memo button.
- On the phone the themes are 72's one sliding row, under the time. At least one memo shows on an iPhone held upright without scrolling.

**Addresses on the web.** `#/story/2026`, `#/story/2026-12`, and `#/story/all` as now, each with an optional `/value:<id>` after it. `#/story/value:<id>` still opens the whole
theme: that address has been out in the world.

**Share.** Share this theme sends what is on the page, so a theme read within 2026 shares those memos. A year with no theme chosen can't be shared yet: Share is disabled there, as it is
for a month. S1 holds: "The card is never given an amount."

**Files.** `apple/iOS/Views/StoryViews.swift`, `apple/iOS/Components/ShareTheme.swift`, the `StoryScope` type in Core, `APIClient.swift`, `js/app.js` (`storyView`),
`js/api.js`, `css/styles.css`, `index.html`.

**States.** A time with no memos: "No memos here yet." and the themes row is absent. Loading keeps the shelf and replaces only the reading column. Offline shows the last Story kept.

**The checks.**
- `apple/Tests/StoryScopeTests.swift` and its twin in `tests/`: a year and a theme give the right first and last day, and the address turns back into the same choice.
- `tools/test_web_states.mjs`: with memos in two years, 2025 shows none of 2026's; no theme shown has a count of 0; each count is the number of memos a tap then shows.
- `apple/UITests/ThemesUITests.swift`: choose 2026, then a theme, and read the title.
- Read the new iPhone and iPad sideways pictures with `purpose.py`: Themes is found.

**Skills.** app-data:money-story-design, app-method:mobile-first-density-design, KUI:screen, app-platforms:ios-production-gotchas, app-platforms:macos-platform-patterns,
app-platforms:web-platform-patterns.

---

## Step 6. Save a copy

**What it is for.** The memos are the person's writing, and the only thing they can do with all of them today is delete them. Someone careful, or about to leave, wants them in a file.
money-story-design asks "Is the person the author of every word saved?" The terms say "What you write is yours."

**Where.** Settings, in Account, first: a plain row, **Save a copy**. Delete account stays last.

**What it makes.** `CentMemo 2027-01-01.zip` with:
- `purchases.csv`: date, place, the bank's name for it, category, amount, currency, account, themes, memo. Every purchase, oldest first. UTF-8. A cell that begins with `=`, `+`, `-`, or `@`
  and is not an amount gets a leading apostrophe, so a spreadsheet never runs it.
- `memos.md`: only what was written, a heading for each month, then the place and date, the themes, and the memo as it is kept. No amounts.
- `files/`: the drawings, files, and photo copies CentMemo holds, named by date and place. A photo kept only on the phone is not in it; its caption is in `memos.md`.

**Each platform.** iPhone, iPad, and Duo open the system's file exporter. The Mac opens the system's save panel. The web downloads the file.
Apple: write the folder to the temporary directory and zip it with `NSFileCoordinator`'s `.forUploading`; delete both when the exporter closes, whatever the person chose.
Web: a small writer of uncompressed zip files, `js/zip.js`, with no library. Nothing is made or kept on the server.

**States.** While it is made, the row says "Saving a copy…" with a spinner and the page can be left. A file that can't be fetched stops it: "The copy wasn't saved. Try again." It never saves part of it
silently. With nothing brought in yet the row is disabled. DESIGN Q2: "A refused change says so where it was made".

**Wallet.** Decision 072 allows Wallet purchases to be used "only to show a person their own purchases", and a file on their own device is that. In the same change, the privacy page's "What you
can do" list gets "Save a copy of everything you wrote and your purchases, in Settings", and `docs/store/FINANCEKIT-COMPLIANCE.md` gets a line on it. Read the addendum's text there first. If it does not allow
it, leave the rows from Wallet with no memo out of `purchases.csv`, and say so in the decision.

**Files.** `apple/iOS/Views/SettingsView.swift` (72 changes this file: start from it), new `apple/Core/Export/StoryCopy.swift`, new `js/zip.js`, `js/app.js` (`settingsView`), `js/api.js`, `index.html`, `privacy/index.html`.

**The checks.**
- One fixture, two writers: the Swift and the web `purchases.csv` and `memos.md` are the same bytes, for a memo with commas, quotes, line breaks, bold, and a currency with no cents.
- The web zip opens with `unzip -t`.
- With 2,300 purchases there are 2,300 rows (it reads in pages, as in step 2).
- A memo that begins with `=1+1` is written with the apostrophe.
- After the exporter closes, the temporary folder is empty.

**Skills.** app-data:finance-app-foundations, app-method:native-platform-first, app-data:money-story-design, app-store-review:app-store-review.

---

## Step 7. iPad sideways: the bar under the clock

**What was seen.** In the iPad sideways pictures of Unexamined, the purchase page, the Narrative, and the Setting page, the app's top bar shares a line with the status bar. Back lies over the clock and date;
Share, the three dots, and the pencil lie over Wi-Fi and the battery. The same screens upright are fine, and an older sideways picture of another screen is fine.

**The cause is not known.** Nothing in `docs/`, `docs/fix-list.json`, or the scratchpad mentions it. The app appears in a window with a resize corner in those pictures, so it may be the window and not the app.
Settings sideways has no buttons in its bar and shows the tab bar itself has risen to the status bar's line; upright, it sits below. Do not fix it by adding padding.

1. Check out the iPad, open the released build sideways, full screen and then in a window, and look. Record the iPadOS version and both pictures.
2. If it only happens in the capture, fix the capture (`tools/shots.json` and its runner) and take the pictures again. No app change.
3. If a person would see it, find the layer that ignores the safe area. Candidates to measure, not assume: `ColumnTitle` and `toolbar(removing: .title)` in `TwoPane.swift`, and the floating tab bar's row.

**The check.** In `apple/UITests/TwoColumnUITests.swift`, sideways on the iPad: no button in the navigation bar meets the status bar's frame, on those four screens. It fails on the build that shows the fault.

**Skills.** app-platforms:ios-production-gotchas, app-shipping:device-observation-harness, app-shipping:concurrent-agent-device-leases.

---

## Step 8. Drawing fills the screen

**What it is for.** "add a drawing or handwriting to one memo". The iPad with a Pencil is the best place to do it, and there the page is a small sheet in the middle of the screen, about a third of its area,
with the pens far below it. On a phone held sideways and on the closed Duo, part of the sheet beside or above the paper is a different white.

**Files.** `apple/iOS/Views/EntryDetailView.swift` (`.sheet(item: $inking)`), `apple/iOS/Components/InkViews.swift`, `docs/DESIGN.md` E4.

**Behavior.** `fullScreenCover(item: $inking)` on iPhone, iPad, and Duo, at every width. One presentation everywhere means folding the Duo never closes a drawing (ios-production-gotchas: "Choose a presentation once, when it opens").
The paper reaches all four edges and the bar sits on it. Cancel and Done stay, with the question before strokes are lost. In E4, "The canvas is a sheet" becomes "The canvas is the whole screen".
A drawing keeps its own size when it is opened again: a wide drawing opened on a phone scrolls and is never cropped.

**The checks.** `apple/UITests/InkUITests.swift`: on the iPad the canvas is at least 90% of the window both ways; draw at the far right edge, press Done, and open it again: the stroke count is the same and the picture holds the stroke.

**Skills.** app-method:native-platform-first, app-platforms:ios-production-gotchas.

---

## Step 9. Choose a month in the Narrative

**What it is for.** "read a month of their money in order". Going back a year is twelve presses. The Story already has the list of months.

**Files.** `apple/iOS/Views/LedgerViews.swift` (the month row, near line 156), `js/app.js` (`ledgerView`), `css/styles.css`.

**Behavior.** The month's name between the arrows becomes a menu (web: `<select>` drawn as the title, with its arrow): a year, then its months, newest first, from the first purchase to this month. The arrows stay. The row keeps its
44 pt height and its place. The name carries the small up and down arrows of a native menu, so nothing needs explaining.

**The checks.** `apple/UITests/FilterUITests.swift` and `tools/test_web_states.mjs`: choose the first month there is; the title, the address (web), and the first row are of that month, and Previous month is disabled.

**Skills.** app-method:native-platform-first, app-method:mobile-first-density-design.

---

## Step 10. The Mac's menu bar, and dropping a file

**The rule.** macos-platform-patterns, rule 12: "Every command is in the menu bar", "Disable, never hide", and "Help points somewhere real". Today it holds the three sections, Reload, and Format.

| Menu | Item | Key | Enabled when |
| --- | --- | --- | --- |
| File | Import a CSV… | Command O | signed in |
| File | Save a Copy… | Shift Command S | signed in, after step 6 |
| File | Share… | none | a purchase with a memo, or a theme, is open |
| Edit | Find | Command F | signed in, after step 3 |
| Go | Unexamined, Narrative, and Story | Command 1 to 3 | signed in |
| Go | Previous Month, and Next Month | Option Command left and right | the Narrative is showing |
| Go | Back | Command [ | there is something to go back to |
| Purchase | Skip, or Bring Back | Shift Command K | a purchase is open |
| Help | CentMemo Help | the system's | always; opens `centmemo.com/support/` |

**Skip says its name.** In the Mac's toolbar it is a lone ">>". Rule 13: "A button says what it does at every window width". Give it its title there, and in the iPad's three-dot menu keep it as it is.

**Dropping.** A CSV dropped on the window of the Mac, or on the iPad app, starts the same check as Choose a file. An image or a PDF dropped on an open purchase is added to it. Anything else is refused with the system's own sign. Use `dropDestination`.
The web already takes a file dropped on its Import box.

**Files.** `apple/macOS/ContentView_macOS.swift` (`MacCommands`), `apple/iOS/Components/SkipAction.swift`, `apple/iOS/Views/EntryDetailView.swift`, `apple/iOS/Views/SettingsView.swift` (the import it already has). Pass what is open with `focusedSceneValue`.

**The checks.** `tools/mac_uitest.py` reads the menu bar through Accessibility: every item above is there in every window, in this order, and pressing Import, Next Month, and Skip does it. With the cursor in a memo, Command left still moves the cursor.

**Skills.** app-platforms:macos-platform-patterns, app-method:native-platform-first.

---

## Step 11. Layout on iPad, Duo, and a phone held sideways

Take new pictures after 72 merges, and drop any row below that is no longer true.

| Screen | What is wrong | What to do | Rule |
| --- | --- | --- | --- |
| Narrative, iPad and open Duo | Filter, which belongs to the list, shares one capsule at the far right with the three dots, which belong to the open memo | put Filter at the right end of the "Narrative" title, in the list's own column | W8: "A column's title belongs to its column." |
| Share, Link, and Share a theme, iPad and open Duo | the card floats half way down with 300 to 600 pixels empty above it, while the choices start at the top | align the card with the first choice | L2, and W5: "the room is left empty on purpose" is about width |
| Setting, phone held sideways | the map fills the screen and hides the visits, which are the point of it | at compact height, the map stands beside the visits, as W6 has it at wide | W6 |
| Purchase, all | the heading's arrow and Every visit go to the same page; on the closed Duo and a phone sideways the place's name also shows twice at rest | keep Every visit, drop the arrow. Show the bar's title only after the heading scrolls away | mobile-first-density, rule 7: "Only essential words on screen" |
| Link, closed Duo | the preview is cut through the place's tile | let the preview scroll, or scale it to the width it has | S9 |
| Link, all | its choices stand on pure white cards; the Picture half's stand on the app's surface | use `Color.brandSurface` on both | C1 |
| Setting, Mac | Back stands over the list's column, though it belongs to the page on the right | put it over the page it leaves, as the Story's Back is | W8 |
| Sign in, Mac | the button is narrower than the sentence above it | give both one width | L2: "Two edges in the column" |
| Settings, Mac | a 640 by 520 window that is mostly empty | size it to its section | W1 to W3: "Every width, designed on purpose" |

**The checks.** `tools/design_shots.py` on the open Duo and the iPad, with guide lines: Filter ends at column−20, and the card's top is within 8 pt of the first choice's top. `apple/UITests/SettingUITests.swift` sideways on the iPhone: the first visit is on the screen without scrolling.

**Files.** `apple/iOS/Views/LedgerViews.swift`, `apple/iOS/Components/TwoPane.swift` (give `columnTitle` a trailing view), `apple/iOS/Components/ShareMemo.swift`, `MakeLink.swift`, `ShareTheme.swift`, `apple/iOS/Views/SettingPageView.swift`, `EntryDetailView.swift`, `apple/App/CentMemoApp.swift`.

**Skills.** app-method:mobile-first-density-design, KUI:review, app-platforms:ios-production-gotchas, app-platforms:macos-platform-patterns.

---

## Step 12. The web's controls and words

| Where | What is wrong | What to do |
| --- | --- | --- |
| Every `<select>` (`css/styles.css`, `.filters select` and the rest) | the browser's own arrow, tight against the edge, beside controls drawn in the app's style | one `select` rule: `appearance: none`, the app's arrow, 12px from the edge |
| Narrative | no heading, while Unexamined, Story, and Settings each have one | add the `h1` "Narrative" |
| Purchase, phone | Skip sits on its own indent, close to the tab bar | align it with the memo's edge, last on the page, with the page's usual space under it |
| Purchase, desktop | "Share this memo" is as large as a section | the size of the page's other actions, in the side column |
| Purchase and Setting | Back does not say where it goes | name the page: "Unexamined", "Narrative", or "Story" |
| Settings, phone | each theme is a large open field with Remove beside it, for a thing done rarely | a row with the theme's name; a tap opens its name and Remove. The six colors fit one line at 375 |
| Import | the dashed box reads as a paragraph | a real button, "Choose a file", inside the box; dropping still works |
| Connect Claude | the table says Claude reads "Transactions" and a "Tool" returns; the app says purchases | say "purchases", and head the columns "Claude can read" and "What it sees" |
| Brand, desktop | Aqua's name sits higher than its neighbors' (`docs/fix-list.json`) | align the rows of each swatch |
| The page for a broken share link | another typeface, and no name at the top | the app's type and its wordmark, as the consent page has |

**Support and the app give different steps** for an Apple Card export: `support/index.html` line 29 says to choose a monthly statement, and `SettingsView.swift` line 478 says Card Balance, then Export Transactions, or card.apple.com. Check on a real iPhone which is true. Keep the words once, in
`design/export-paths.json`, and test that the app, the web's Import page, and Support all match it. Support also says "(iPhone or centmemo.com)" twice; the iPad and the Mac import too.

**The checks.** `tests/web_rules.test.mjs`: every `select` has the shared rule; every signed-in view has one `h1`; the three sets of export words are equal. Change one word in one of them and see it fail.

**Skills.** app-platforms:web-platform-patterns, app-method:mobile-first-density-design, KUI:a11y.

---

## Step 13. Pictures of the screens nobody has seen

The roster has never held the first thing most people see. Add to `tools/shots.json`, `tools/shots_web.js`, and `apple/Shots/Gallery.swift`:

- centmemo.com signed out, at 375 and 1440;
- a shared memo and a shared theme as the reader sees them (now only the "no page" message is pictured);
- Unexamined with nothing brought in, and with nothing waiting; the Narrative and the Story with nothing in them;
- Search with results, and with none; the Story on a year;
- the Story on the Mac, which has no picture now.

Each new view gets its name in a `Views:` line of `docs/SCREENS.md`; the question dialog and `StarterThemeRows` are missing theirs. None of the 124 pairs has passed yet, and no picture shows 62 to 72 merged. Take them all again after step 12, not before.

**The check.** `grid.py` names no screen with "no picture" and no screen outside `docs/SCREENS.md`.

**Skills.** app-shipping:device-observation-harness, app-shipping:concurrent-agent-device-leases, app-platforms:cross-platform-parity-discipline.

---

## Parity after this plan

| Verb | Web | iPhone, iPad, and Duo | Mac | Note |
| --- | --- | --- | --- | --- |
| Search | step 3 | step 3 | step 3 | |
| Story by year, and a theme within a time | step 5 | step 5 | step 5 | |
| Choose a month | step 9 | step 9 | step 9 | |
| Save a copy | step 6 | step 6 | step 6 | |
| Drop a file in | there now | iPad, step 10 | step 10 | a phone has nowhere to drag from |
| Draw | out | there now | out | needs the system's canvas for the Pencil, which is not on the Mac or the web |
| Put photos on a shared picture or page | later | there now | built, not yet pressed | the web has no check for a picture that shows an amount, and S1 needs one |
| Open a link in the app | later | later | later | a shared page is made for someone without the app, so it should open on the web. `onOpenURL` is an empty scaffold: delete it until there is a route |
| Bring in purchases | its own tab | in Settings | in Settings and File | on purpose: a file is usually saved on a computer. On the phone, Wallet does it |

Three cells of `PARITY.md` are false today; correct them in step 2's pull request. In "Pictures on a memo's share card" and "Pictures on a memo link", Web says shipped while its
own note says "Web ⏳", and Mac says planned while the note says it is built: Web is ⏳ and Mac is 🚧. In "Drawing in a memo", Web and Mac show drawings and can't make them, so the verb
should be two rows, Show and Draw.

## Rules this plan adds to DESIGN.md

`docs/DESIGN.md` has no rule yet for three of these. Each goes in with its step, before the code:

- **F1. Search is one field that looks at everything the person could remember** (step 3): the bank's name, their own name, their words, and their themes. It shows purchases, newest first, with no count and
  no total.
- **W4, a sentence added** (step 5): "A Story is a time and, if the person wants, one theme. The time comes first; the themes and their counts are of that time."
- **Q4. What a person wrote can always leave with them** (step 6): one file, made on their own device, never kept by CentMemo, and never partly made without saying so.

## Looked at, and left alone

- **Sign in** shows nothing of the app. The main job is plain, and no text is needed. The store page carries the pictures.
- **Undo after Skip.** A skipped purchase is under "skipped" in its month, with Bring Back. That is enough.
- **A Next button after a memo.** It would turn examining into clearing (money-story-design, anti-patterns).
- **A yearly summary with totals, or anything written by a model.** The same rule. Step 5 gives the year as the person's own words.
- **Reminders.** A notification could not name the purchase, and one that doesn't is a nag.

## Questions for the owner

None. The project's rules decide each choice above.
