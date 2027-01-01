# CentMemo — Architecture & Technology Decisions

Entries capture the *why* behind choices — not the *what* (the code
already shows that). Each entry should answer: **"what would the next
developer get wrong if they didn't know this?"** Lead with the rule,
follow with `**Why:**` and `**How to apply:**`. Append-only.

When a decision affects people and not just code, add one line:
**Who was in the room, who gains, who pays:** (who took part in the
decision, who benefits, and who bears the cost, in money, effort, or
something lost).

Invoke the `architectural-decision-log` skill when adding a new entry.

---

## Where entries live

This file is loaded into every session's context, so it holds the format
rules, a one-line index of every decision, and the recent entries in full.
Older entries are archived verbatim: moved whole, never edited (Decision 033).

- 001–053 (inherited from UniversalAppTemplate) → `docs/decisions/DECISIONS-001-053.md`
- 054+ (CentMemo) → below, in full

Roll again past ~50 KB. Never trim, edit, or summarize an entry in place.

## Index

- 001 — Vanilla HTML/CSS/JS for Web
- 002 — Xcode Project at Repository Root
- 003 — Shared Apple Version Config via xcconfig
- 004 — SwiftUI + @Observable + SwiftData (Apple) — iOS 26 / tvOS 26 baseline
- 005 — Cross-Platform Feature Parity
- 006 — Kotlin + Jetpack Compose for Android (NOT KMP / CMP / Flutter / RN)
- 007 — Material 3 + M3 Expressive; brand theme default, dynamic color opt-in
- 008 — Android: Compose-only, no XML / AppCompat / ActionBar
- 009 — Android: edge-to-edge + predictive back are non-negotiable
- 010 — Universal Links / App Links: `/.well-known/` is the contract
- 011 — Refresh JWT before every Worker / Storage / Edge Function call
- 012 — Brand vs Semantic color split is binding on all platforms
- 013 — One universal Apple target serves iPhone, iPad, and Apple TV
- 014 — The platform set is a decision, not a default
- 015 — Per-ecosystem sync on the user's OWN cloud; no backend to run
- 016 — Shared data plane: published once, every client a consumer
- 017 — tvOS persistence: Caches + App Group only
- 018 — Debug/state env hooks ship in the app, as production no-ops
- 019 — macOS joins the universal Apple target (amends 013)
- 020 — Default Apple submission is a cloud build on a GitHub runner
- 021 — Android publishes to Play via the Developer API from the CLI
- 022 — Player title/metadata uses each platform's native chrome hook
- 023 — Cross-platform multiplayer rides a transport seam; the protocol + arbiter live in Core
- 024 — Online play is per-ecosystem native + a neutral backend; bot-first with honest labels
- 025 — Cross-platform-identical values use order-independent hash-rank + golden-parity tests
- 026 — Persist per-event detail, not just aggregates
- 027 — Cloud Apple builds self-revoke stale auto-created Development certs
- 028 — Smart TVs are two builds plus two zero-app routes, never six apps
- 029 — Windows is an optional first-class platform, and CI is the Windows machine
- 030 — The CI fleet runs on the split-lock / budget / guard / sweeper / auditor doctrine
- 031 — A red X is reserved for broken
- 032 — The agent is never the tester: changes ship on external observation
- 033 — DECISIONS.md stays context-sized: index + recent entries; archives are verbatim
- 034 — Markers carry their source, their timestamp, and their evidence
- 035 — Account deletion is a launch requirement, and the anonymous account is an account
- 036 — Bundled content is queried, never loaded: RAM is a shipping constraint
- 037 — A generator's output is not the shipped artifact; re-running one must be additive
- 038 — Randomness lives outside the selection pipeline
- 039 — Store billing APIs disagree in shape; port the intent, never the code
- 040 — Local persistence must never block launch: open in do/catch, fall back to in-memory
- 041 — When the native project can't live at the repo root, a root workspace shim satisfies the CI host
- 042 — Platform-free logic gets a sidecar SPM package so `swift test` runs without a simulator
- 043 — Algorithmic surfaces honor the user's own moderation and explain every ranked item
- 044 — Every user-visible affordance must control something real
- 045 — Feature gating: keep the code, gate the single UI entry point
- 046 — One canonical ID and one canonical asset per entity
- 047 — Two backend postures: sync islands OR the hosted split — choose in M0
- 048 — Next-OS APIs are adopted additively behind BOTH a runtime and a compile-time gate
- 049 — Marketplace-adjacent features never touch money
- 050 — Market data is provenance-honest, and the sold history is generated, not bought
- 051 — Every third-party data dependency is presumed revocable
- 052 — User-facing vocabulary is a render-layer contract over frozen schema names
- 053: The look has one source, and every platform's tokens are generated from it
- 054: CentMemo is a public Finance-category app, and the story is the product
- 055: Hosted split on Supabase; iOS is the only FinanceKit source; web writes and imports
- 056: Claude reads; only the person writes the story
- 057: Money is signed integer minor units, and ingestion is idempotent on the source ID
- 058: CentMemo signs in with Apple only, on iPhone and on the web
- 059: A sanguine pencil on a ground the person chooses; aqua by default
- 060: The person's color is a mark, never a background (replaces 059's full-screen ground)
- 061: The mark is a sanguine cent sign circled once in pencil, in the person's color
- 062: The connector's public address is mcp.centmemo.com, a Cloudflare Worker in front of the Edge Function
- 063: Connectors Directory reviewers sign in with one reviewer account; everyone else uses Apple (amends 058)
- 064: Reviewer credentials go in the official submission form (amends 063)
- 065: The story vocabulary: Narrative, memo, Story, plot point, Skip, Theme, Setting
- 066: Wallet data in the connector is built and off until Apple answers in writing
- 067: A story link publishes only what the server reads from the person's own memos
- 068: The database keeps Wallet from agents; the connector's code is the second lock
- 069: The memo saves itself, is styled in Markdown, and holds ink and photos as parts
- 070: Workers deploy with one Keychain Cloudflare token (tools/cf.sh), never wrangler login (owner 2026-11-30)
- 071: CentMemo reads only the Wallet data it shows, and the person can delete it without deleting their account
- 072: Wallet data stays on the server for the web app, for one purpose, behind Apple's sign-in
- 073: Sign in with Apple is the only way in, for everyone (completes 058, narrows 063)
- 074: The color a person chooses sets the whole look (replaces 060)
- 075: Deleting an account ends the Sign in with Apple link, and Apple never keeps an account from being deleted

---

## 054: CentMemo is a public Finance-category app, and the story is the product
*Date: 2026-11-21*

CentMemo ships on the US App Store for iPhone in the Finance category, under
Learning is Change, Inc., for anyone with Apple Card, Apple Cash, or Savings.
Its core is the person's own memo for each purchase. The Claude connector is
one feature, not the reason the app exists.

**Why**: FinanceKit is the only documented path to full Apple Card history.
Apple grants it only to organization accounts for App Store Finance apps that
"provide financial management tools". A pipe to Claude alone would fail that
test. It would also fail ours: it makes people more passive about their
money. Ben: "There are far too many charges on my card that go unexamined."

**How to apply**: every feature must be something a person uses to
understand their money without Claude. The connector exposes what the app
already holds. Ben's words: `docs/WHAT-CENTMEMO-IS.md`.

**Who was in the room, who gains, who pays:** Ben decided, with research
from this session. People with Apple Card gain a place to tell their money's
story. Learning is Change, Inc. takes on holding other people's financial
data, with its support duty and security bar.

---

## 055: Hosted split on Supabase; iOS is the only FinanceKit source; web writes and imports
*Date: 2026-11-21 (applies 047)*

One Supabase project (`centmemo`) holds Auth (email, Sign in with Apple, and
the OAuth 2.1 server Claude signs in through), plus Postgres with owner-only
RLS on every table. A single Edge Function `mcp` serves the connector. The
platforms:
- **iOS** syncs FinanceKit.
- **Web** (centmemo.com, GitHub Pages) imports Apple Card CSV exports and
  writes memos.
- **macOS** waits: it could be added later through the universal target,
  without FinanceKit.
- **tvOS** is excluded.
- **Android** is excluded for FinanceKit.

**Why**: Claude can only read data from a server it can reach. Shared
stories will be read by other people, which is the 047 fork. Human Shaped
already runs this exact shape (a Supabase OAuth server, a static consent
page, and read-only MCP under RLS) as a working Claude connector. FinanceKit
has no Mac or web API.

**How to apply**: no client calls the network except through its one API
client. Refresh the JWT before Edge Function calls (011). Test every RLS
policy against the deployed project as a stranger and as the owner. Account
deletion ships with sign-in (035).

---

## 056: Claude reads; only the person writes the story
*Date: 2026-11-21*

The connector's tools are all read-only (`readOnlyHint`). The database
refuses writes from any token that carries an OAuth `client_id` claim. No
memo, value, or summary in CentMemo is written by a model.

**Why**: Ben chose read-only. The memo is the person's act of examining a
purchase. If Claude wrote it, the examining would be gone. A read-only
connector also leaves an injected instruction in a merchant name with
nothing to act on.

**How to apply**: no `create_memo` tool, ever, without a new decision.
Claude may point to unexamined purchases (`unexamined_transactions`) and
help the person think. Writing stays in the app.

---

## 057: Money is signed integer minor units, and ingestion is idempotent on the source ID
*Date: 2026-11-21*

Store every amount as `amount_minor bigint` with an ISO currency code.
Negative means money left the account. Never store floats. Every
transaction row is unique on `(user_id, source, source_id)`. For FinanceKit
the source ID is the transaction's UUID. For CSV imports, which have no
IDs, it is a hash of date, amount, and description, plus an index for
identical rows on the same day.

**Why**: FinanceKit amounts are always positive, and the direction lives in
`creditDebitIndicator`. Floats round cents wrong in sums. Re-importing the
same export, or syncing again after a crash, must never duplicate a
purchase, or memos split across copies.

**How to apply**: parse with `js/money/` (golden-tested). When FinanceKit
replaces CSV data, reconcile on date, amount, and merchant so memos carry
over. Never delete and reinsert.

---

## 058: CentMemo signs in with Apple only, on iPhone and on the web
*Date: 2026-11-21*

On iPhone, CentMemo signs in only with Sign in with Apple. The app sends
Apple's identity token to Supabase (`grant_type=id_token`, provider `apple`,
with a nonce). There is no email code and no password. The website keeps its
email sign-in link, which works with Supabase's default sender.

**Why**: Ben: "Why do we need this? Neither Archive Watch nor tidbits trivia
requires this for sign in." An email code needs a custom mail sender (SMTP)
just to edit Supabase's template, and the default sender allows only a few
emails an hour. Sign in with Apple needs neither. It also brings Apple ID's
two-factor sign-in, which the FinanceKit Addendum (3.7) requires on new
devices.

**Amended the same day:**
- **The web signs in with Apple too.** The email link is removed. Ben: "Why
  aren't we using apple sign in on the web?"
- The website uses Apple's own script in popup mode, which returns a signed
  identity token. The page hands it to Supabase (`signInWithIdToken`). That
  is the same token-only shape as Tidbits on Windows and Human Shaped with
  Google.
- **There is no client secret, so nothing expires.** I had wrongly said a
  six-month secret was needed. That applies only to the server-side code
  exchange, which CentMemo doesn't use.
- The web identifier `com.learningischange.centmemo.web` is grouped under
  the CentMemo App ID. Its return URLs are `https://centmemo.com/` and
  `/oauth/consent/`.
- Because the identifier is grouped, a person gets the same Apple user ID
  on the web and on iPhone: one account.

**How to apply**:
- Keep the Apple button out of any `Form`, and show every failure on screen,
  including a cancel (Tidbits' 2.1(a) rejection).
- Bundle ID capability: `APPLE_ID_AUTH`. Supabase Apple provider client ID:
  `com.learningischange.centmemo`.
- Apple sign-in on the web works only on centmemo.com (the registered
  domain), not on localhost. Local testing signs the synthetic accounts in
  from the console.
- The full round trip is verified only on a team-signed device build.

---

## 059: A sanguine pencil on a ground the person chooses; aqua by default
*Date: 2026-11-21*

The pencil, meaning text, marks, and actions, is sanguine `#4A1520`. The
page is a bold ground the person picks in Settings: Aqua (the default), Sky,
Salmon, Apricot, Citron, or Pistachio. The choice is stored in `profiles`,
so it follows them across web and iPhone. Type is editorial: Newsreader on
the web and New York (the system serif) on Apple, for headings and memos.
The pencil appears as drawn marks (a circled count, wavy rules), never as a
handwriting font.

**Why**: Ben: "I like the sanguine color a lot and the background color(s)
should be able to be chosen by the user, but I like the aqua as a default as
long as it isn't too close to the old Twitter bird color."
- Aqua is 16 to 21 CIEDE2000 from Twitter's blues, so it is clearly distinct.
- Every ground pairs with sanguine in a way no brand uses
  (docs/research/color-search.md). Lavender was left out because it reads as
  Human Shaped's sibling.
- The usual green, red, and amber fail on bold grounds, so the semantic
  colors are deeper in light mode.
- Dark grounds stay near neutral, so the pale sanguine never sits on its
  near-opposite hue (Human Shaped's October 9 lesson).

**How to apply**:
- A new ground needs four things: a `grounds` entry in design-tokens.json, a
  CSS rule in all three blocks, a case in `apple/Core/Ground.swift`, and the
  `profiles` check constraint.
- `node tools/test_grounds.mjs` fails on any contrast or parity miss.
- Long reading and writing (memos, the story) sit on paper (surface), not
  directly on the ground.

---

## 060: The person's color is a mark, never a background (replaces 059's full-screen ground)
*Date: 2026-11-21*

Pages are paper, and text is ink. Sanguine is the pencil: titles, actions,
selection, and drawn marks. The person's chosen color (aqua by default) has
exactly two jobs: what still needs a memo, and the values they name. The
binding rules are in `docs/DESIGN.md`, sections C1 to C6.

**Why**: Ben: "I like the colors as strong color pops, but having an entire
background of an app be aqua (or any of the other colors) reads as too much
color. It also makes the text harder to read. You need to use an actual
design skill to determine where to use the good colors in the app." Human
Shaped had learned the same thing on October 6: pages stay near-white, and
color appears in highlights and buttons. `mobile-first-density-design` gives
the rule: color carries meaning or an action, never chrome, and each screen
gets one focal point.

**How to apply**:
- Quote `docs/DESIGN.md` before placing color.
- `tools/test_grounds.mjs` fails if a chosen color becomes a page background,
  if ink can't be read on it, or if web and Apple drift apart.
- When everything has a memo, a screen has no bold color. That is the reward.

---

## 061: The mark is a sanguine cent sign circled once in pencil, in the person's color
*Date: 2026-11-21*

CentMemo's mark is a serif cent sign (Newsreader) in sanguine. Around it is
one drawn pencil circle in the person's color (aqua by default) that runs a
little past its start. It sits on paper, and in dark mode on near-black with
a pale sanguine cent sign. The wordmark is the mark plus "CentMemo" in
Newsreader 700. Every asset renders from `branding/brand.html` through
`tools/render_brand.sh`, and none is hand-exported. The brand page is at
`/brand/`.

**Why**: Ben asked for "branding/logos, etc. for us to work from." The mark
uses the app's own gesture: the circle around what still needs you
(DESIGN C3.1, M1). Three concepts were drawn at real home-screen sizes:
- A, the circled cent, was the only one legible at 29 px.
- B, a highlighter band, turned muddy below 60 px.
- C, a memo slip, read as a generic notes app.

A's loop is not Duet's: Duet draws a squiggle on a terracotta disc, and
CentMemo draws a circle around a glyph in its own colors.

**How to apply**:
- Change the mark in `branding/brand.html`, re-run the render script, and
  look at every size, light and dark.
- The icon stays paper with one aqua circle. Color stays a mark, even on the
  icon.
- No handwriting fonts anywhere (memory `no-handwriting-fonts`).

---

## 062: The connector's public address is mcp.centmemo.com, a Cloudflare Worker in front of the Edge Function
*Date: 2026-11-22*

People add `https://mcp.centmemo.com`. A Cloudflare Worker (`workers/mcp-proxy`)
forwards every request, streamed, to the Supabase Edge Function. It sends
`x-centmemo-public-host`, which makes the function name the public address in its
OAuth metadata, and it rewrites the 401 challenge, so a client that comes in
through mcp.centmemo.com only ever sees that address. The old Supabase address
keeps working, and keeps advertising itself, for connections already made.
centmemo.com's DNS moved from WordPress.com to Cloudflare for this
(docs/DNS.md); WordPress.com is still the registrar.

**Why**: Ben, after the first real Duet connection: "I do think that the link
needs to get cleaned up for other people to want to use it." He chose
Cloudflare over a Vercel proxy and over Supabase's custom domain (about $35 a
month). Supabase's gateway overwrites `x-forwarded-host`, hence the
CentMemo-only header; the challenge is written by a later layer than the
metadata option reaches, hence the rewrite in the Worker.

**How to apply**:
- A change to the Worker is made in `workers/mcp-proxy/index.js` and then
  deployed (the dashboard editor, or `wrangler deploy` once signed in).
- `node tools/test_connector.mjs` tests the public address by default;
  `CONNECTOR_MCP_URL=<Supabase URL>` tests the old one. Both must pass.
- The function honors only `mcp.centmemo.com`; never widen that to whatever
  host a request names.
- GitHub Pages records stay DNS only in Cloudflare.

---

## 063: Connectors Directory reviewers sign in with one reviewer account; everyone else uses Apple (amends 058)
*Date: 2026-11-22*

The consent page has a collapsed "Reviewer sign-in" (email and password) that
accepts only `review@centmemo.com`, a dedicated account seeded with the
synthetic sample data (`node tools/seed_demo.mjs reviewer`). Its credentials
live in `~/.centmemo/test-users.json` (never in git) and go to Anthropic by
email, never in the portal. Every other person still signs in with Apple
(Decision 058).

**Why**: Ben chose "Reviewer-only sign-in" when the directory's requirement
(a reviewer test account with sample data) met Apple-only sign-in. The
reviewer account is separate from the test owner, so reviewers holding its
password cannot disturb the RLS and device-test fixture.

**How to apply**:
- The allowlist is in `js/consent.js` (REVIEWER). The page refuses other
  emails and points to Apple; the server would accept any password account,
  and the only password accounts are the synthetic ones.
- `tools/test_web_states.mjs` drives the reviewer path end to end (a real
  authorization, sign-in, approval, the code back) with a refusal control.
- Rotate the reviewer password after a review if it was shared widely:
  change it in Supabase, update test-users.json, and re-send it.

## 064: Reviewer credentials go in the official submission form (amends 063)

*Date: 2026-11-22*

The reviewer account's email and password go in the Connectors Directory
form's Additional notes, as test credentials go into every App Store
submission. Not by a separate email.

**Why**: Ben: "Test credentials that cannot do anything within the app mean
that they are harmless to have in a chat transcript, to be sent via this
form... This is not sensitive materials." The account holds only synthetic
data, and the database refuses writes from agent tokens. 063's "by email,
never in the portal" was a precaution from the connector skill, not a rule
Anthropic states.

**How to apply**:
- The agent fills the form and leaves the cursor after "Reviewer password: ",
  with the password on the clipboard. The agent does not type passwords into
  third-party fields itself; the owner's part is one paste.
- Real secrets (API keys, live tokens) still never leave the Keychain.

## 065: The story vocabulary: Narrative, memo, Story, plot point, Skip, Theme, Setting (Ben, 2026-11-22)

*Date: 2026-11-22*

On screen, every charge is an event in the **Narrative**. A person writes a
**memo** on an event. All memos put together are the **Story**. Events worth a
memo are **plot points**. **Skip** swipes an event away as a detail that stays
out of the Story. **Themes** are the collections. Where an event happened is
its **Setting**. "Unexamined" stays. The design base is the Chronicle mockup
(direction C), with parts of A and B.

**Why**: Ben: "The word Memo is literally in our app name ... the sum of all
of the memos is the story of your life, not that you are turning a single
memo into a story." "'Narrative' is probably the best word to describe all
of the events as they come in from your Apple Card." "The 'places' that a
story happens is generally known as the Setting." His full words are in
docs/design/STORY-DESIGN-BRIEF.md.

**How to apply**:
- New screen words come from the brief's vocabulary table. "Ledger",
  "Chronicle", "merchant", "vendor" and "transaction" never reach a screen;
  code identifiers may keep their old names.
- A skipped event is never deleted, and Skip is undoable.
- The connector's tool names stay as they are (an external contract), but
  their descriptions use the vocabulary where it helps the reader.

## 066: Wallet data in the connector is built and off until Apple answers in writing (Ben, 2026-11-22)

*Date: 2026-11-22*

The connector can share Apple Wallet (FinanceKit) events. It is built
complete and stays off until Apple answers the question in Case-ID 23676235.
One commit turns it on, flipping the server switch and the iPhone switch and
rewriting every promise together (docs/store/WALLET-IN-CONNECTOR.md).

**Why**: Ben: "let's build everything as if we can send the apple wallet data
to claude, but let's draft the email and see what they say rather than
turning it on before any kind of response." An adversarial read of the
FinanceKit Addendum found the server, not the app, discloses to Anthropic
(3.2); consent does not override it (3.3); and App Review approval is not
"separate written permission". Losing the entitlement would cost the app its
core, while waiting costs only Wallet rows in Claude.

**How to apply**:
- `tests/connector_policy.test.mjs` fails unless SHARE_FINANCEKIT,
  ConnectorPolicy.sharesWallet and every page's promise agree.
- Never flip one switch alone. Quote Apple's reply in the turn-on commit.
- If Apple permits only memos, add a memo-only read and leave the switch off.

---

## 067: A story link publishes only what the server reads from the person's own memos
*Date: 2026-11-24*

`make_share` builds the published page in the database: memo bodies and theme names
come from the person's rows, the place and the time are what they typed, and what the
page hides is left out of the payload. Clients cannot insert or edit a `shares` row.
`get_share` is the one public read, by a 128-bit code.

**Why**: Ben: "No amount of money should ever be shared", and Apple's FinanceKit
Addendum 3.2 bars CentMemo from disclosing Wallet data on a page it hosts, whatever
the person consents to. A payload sent by a client could carry an amount, a store
name, or words that are not a memo; hiding a place with CSS would still publish it.

**How to apply**:
- Add a field to a link only inside `make_share`, with a check in `tools/test_shares.mjs`.
- A Wallet purchase's store and date are never prefilled in the link form.
- A link is a snapshot and never changes; turning it off deletes the row.

---

## 068: The database keeps Wallet from agents; the connector's code is the second lock
*Date: 2026-11-24*

Restrictive select policies hide every Wallet row, and what hangs off one, from any
token with a `client_id`. Tables the connector never reads (attachments, imports,
setting places, shares, stored copies) are closed to agents outright.

**Why**: `SHARE_FINANCEKIT` and `guarded()` filter inside the MCP function, but the
token Claude holds also works against the data API. A test that asked directly with a
real connector token reached Wallet rows 11 ways; the app says "Claude never sees
them", and Addendum 3.2 does not turn on which door was used.

**How to apply**:
- A new table gets an agent select policy in the migration that creates it, and a way
  in `tools/test_connector.mjs` (seen to fail first).
- If Apple permits sharing (case 103023652799), these policies and `SHARE_FINANCEKIT`
  change together, by a decision.


## 068. The apps keep what they last showed, sealed, and draw it first

**Why:** Ben, 2026-11-25: "it takes multiple seconds to load all of the items in my
account on the app. It should be instantaneous when you open the app." Measured on the
Duo: 4.7 to 5.4 s, of which 4.3 s was one database query the list waited for; the rest was
the network. Fixing the query gave 0.5 to 0.75 s; only drawing from the device gives 0.14 s.
Looking also found that URLSession.shared had kept answers, sign-in tokens included, in a
cleartext Cache.db.

**How to apply:** Reads are kept by `ReadStore` only: AES-GCM with a Keychain key, in
Caches, named by person, erased whenever the person changes. A screen calls
`APIClient.kept { ... }` first and the real read second, and assigns only what differs; a
page with a person's unsaved words takes the server's words only while theirs are unchanged.
Never use `URLSession.shared` for CentMemo's server. Never make a list wait for a garnish.
Measure with `APP_LAUNCH_DIAG=1`; see what stands before an answer with `APP_SLOW_MS`.


## 069. The memo saves itself, is styled in Markdown, and holds ink and photos as parts

**Why:** Ben, 2026-11-26: "Do we need a "save" button on a memo? Why not just have it
autosave? Also, can we allow for fully text styling in the memo? Why are "share" and "make
a link" different things? When I add images or files, shouldn't they also come into the
shared memo?" Research (`docs/research/memo-writing.md`): no writing app people know has a
Save button; SwiftUI's styled TextEditor is iOS 26 only and the floor is 18; Markdown has
no underline; the Mac SDK cannot draw PencilKit ink.

**How to apply:** No Save button or "Saved" label; only a failure to send speaks. The memo
column holds a Markdown subset (bold, italic, strikethrough, one heading, lists, quote),
never HTML, so Claude, the web and old memos read it as text; a golden round-trip test
guards the writer. No underline in a memo: underline is the share's pencil mark. Ink and
photos are parts after the words, each with its own style, never inline attachments in
the text. One Share button with Picture or Link inside; chosen photos travel with it, a
link's copies are deleted when the link is turned off, and no share carries money.

## 070. Workers deploy with one Keychain Cloudflare token (tools/cf.sh), never wrangler login (owner 2026-11-30)

*Date: 2026-11-30*

**Rule**: Deploy this repository's Worker with `tools/cf.sh wrangler deploy`, never `wrangler login`. The script hands wrangler the owner's one Cloudflare API token ("Claude Code deploys (humanshaped workers)": the Edit Cloudflare Workers template, the owner's account, All zones, no expiration), kept in the login Keychain as `cloudflare:CLOUDFLARE_API_TOKEN` and shared by every repository on the account. The token moves only through pipes: never echoed, on a command line, or in a file.

**Why**: wrangler's OAuth login expired on 2026-11-30, though its key was in the Keychain, and every deploy stopped at "You are not authenticated." The owner: "The whole reason why we were using the keychain version of the Wrangler login was so that this wouldn't happen again ... I don't wanna have to keep doing this"; then "Can all of my repositories use that token easily?" and "Yes, please do that." Also: "I definitely don't mess around in the creation of workers ... you need to be responsible for creating and deploying workers."

**How to apply**:
- `tools/cf.sh check` says whether the token is active, never showing it; `tools/cf.sh wrangler <command>` runs any wrangler command with it, in the Worker folder (`--dir` for another).
- Agents create and deploy Workers themselves; the owner is never asked to log in or to create a Worker.
- A new computer: create the token as above, copy it with Cloudflare's own Copy button, then `pbpaste | tools/cf.sh store && pbcopy < /dev/null`.
- Revoking the token stops deploys in every repository at once. A brand-new token can be refused (code 10500) for about a minute.
- Source: UniversalAppTemplate's `tools/cf.sh` and its `secrets-without-bookkeeping` skill (one-time steps).

## 071. CentMemo reads only the Wallet data it shows, and the person can delete it without deleting their account

*Date: 2026-12-09*

**Rule**: Read a FinanceKit field only when a screen shows it. Every notice says what is read, where it is kept, and what turning access off does. Wallet data can be deleted on its own, in the apps and on the web. CentMemo deletes by itself only when all Wallet access is off; for one account no longer shared it asks, because the memos go too.

**Why**: Apple's reply on case 103023652799 restated consent and data minimization. Checking against the Addendum found credit limits stored and never shown (3.1), a privacy page naming balances nobody reads, and files left in storage after a revocation (3.6). Ben: "You should make those updates, push a new version, and complete any extra work we would need to do in order to reply to that email."

**How to apply**:
- A new FinanceKit field needs its screen, the notice (`ConnectorPolicy.walletNotice`) and the privacy page in the same change.
- Deleting Wallet rows goes through `deleteFinanceKitData` / `deleteWallet`, never a bare row delete: files don't cascade.
- Account ids differ by device: an account is "no longer shared" only against this device's own saved token.
- What Apple requires and where CentMemo stands: `docs/store/FINANCEKIT-COMPLIANCE.md`.

## 072. Wallet data stays on the server for the web app, for one purpose, behind Apple's sign-in

*Date: 2026-12-09*

**Rule**: CentMemo keeps Wallet purchases on its server so people can use the web app. They are used only to show a person their own purchases. Only a Sign in with Apple session opens an Apple person's data. A page that can hold a session runs only our code and Apple's sign-in script.

**Why**: Ben: "The goal is to ensure that we are using it for the right purposes (for both compliance reasons and to align with our values) and to ensure we are keeping it fully secure (encrypted, etc.) I'd like people to be able to use the web app, but not if it means compromising the financial data of our users or running afoul of the compliance for the app store." Apple's terms allow a web app and a hosted server, with consent, encryption and two-factor sign-in. Checking found that an emailed link also opened an account, and that a script from a public CDN could have read a session.

**How to apply**:
- A new table gets the `apple_sign_in_only` policy in the migration that creates it. A `security definer` function that reads or writes a person's rows calls `private.came_through_apple()`.
- No script, font or style from another company on a page with a session. After changing an inline script: `node tests/web_security.test.mjs --write`.
- Say "financial data" for Wallet and imported purchases and "stories" for what people add.
- The program and the incident plan: `docs/SECURITY-PROGRAM.md`.

## 073. Sign in with Apple is the only way in, for everyone (completes 058, narrows 063)

*Date: 2026-12-09*

**Rule**: No session opens CentMemo's data unless it came through Sign in with Apple. The exceptions are three named accounts that are no one's: `test-owner`, `test-stranger` and `review` at centmemo.com. They use a password, never an emailed link, and hold made-up data.

**Why**: Ben: "I think we should probably just disable any login except for login with Apple since the whole project is dependent upon having Apple Wallet data." Supabase's email provider cannot simply be turned off: the device and connector tests and Anthropic's directory reviewers sign in through it.

**How to apply**:
- One rule, `private.may_enter`, answers for the policies and for both auth hooks. A fourth account is a new migration.
- In the dashboard (Authentication, Hooks), Before User Created is `private.only_apple_accounts` and Customize Access Token is `private.only_apple_sessions`. Both on since 2026-12-09; `tools/test_rls.mjs` sees them refuse.
- After changing either: run `tools/test_all.sh`, and open CentMemo on a phone signed in with Apple. A broken token hook locks everyone out; turning it off in the same place undoes it.
- When the directory review is over, remove `review@centmemo.com` from the list if Anthropic no longer needs it.

## 074. The color a person chooses sets the whole look (replaces 060)
*Date: 2026-12-10*

Each of the six colors is a complete look in light and dark: pencil (titles,
actions, selection, drawn marks), ink, page tint, surfaces and lines, all in
that color's hue. The bold color itself still marks what needs a memo. The
default (aqua) look is the brand tokens; the brand's sanguine stays in the
icon and on shared images only.

**Why**: Ben: "The whole point of choosing a color is to fundamentally shift
the appearance of the app. Only having it as the accent color for a few items
does nothing and it makes it seem as though you have no customization for the
app." Under 060 picking a color changed one highlighter stroke, and the pale
sanguine pencil was the color he saw everywhere. His November objection still
stands: the saturated color is never the page behind text.

**How to apply**:
- Looks are derived, not hand-picked: `node tools/colorsearch/themes.mjs
  --write` puts each color's hue through one OKLCH recipe (fixed lightness and
  chroma per token), so every look clears the same contrast floors (ink 7:1,
  pencil and muted 4.5:1, both modes). Tune the recipe, never one hex.
- Web: the generator writes an `html[data-ground]` block per look; the inline
  script in index.html sets the attribute before first paint.
- Apple: brand colors resolve through `ChosenLook.current` when drawn; the
  root view carries `.id(session.ground)` so a new color redraws everything
  (the tab and inbox path live in the store and survive).
- `tools/test_grounds.mjs` fails on a look that misses a floor, drifts from
  the recipe, or differs between web and Apple.

## 075. Deleting an account ends the Sign in with Apple link, and Apple never keeps an account from being deleted
*Date: 2026-12-21*

**Rule**: Deleting an account goes through the `delete-account` Edge Function,
never straight to `delete_my_account`. The app (iPhone, iPad, Mac) and the web
ask Apple once more for a fresh authorization code; the function trades it for
Apple's token, revokes it at `appleid.apple.com/auth/revoke`, and then calls
`delete_my_account` with the person's own session. No Apple token is ever
stored. If the link can't be ended (no code, Apple refuses, the key isn't set),
the account is still deleted and the person is told that Apple still lists
CentMemo. The one refusal is a code from a different Apple ID.

**Why:** App Review 5.1.1(v) and Apple's TN3194 expect an app with Sign in with
Apple to revoke the person's tokens when they delete their account; 1.0 can't
be submitted without it (Tick 45 found it). Asking at deletion keeps CentMemo
from holding an Apple refresh token for every person just in case, and the
second Apple prompt doubles as the confirmation. Blocking a deletion on Apple
would keep someone's financial data against their wish, which is worse than an
Apple listing they can remove themselves.

**How to apply:**
- Secrets in Supabase (Edge Functions, Secrets): `APPLE_TEAM_ID`,
  `APPLE_SIWA_KEY_ID`, and `APPLE_SIWA_PRIVATE_KEY` (the `.p8` text of a key
  with Sign in with Apple enabled, primary App ID `com.learningischange.centmemo`,
  the web Services ID `com.learningischange.centmemo.web` grouped under it).
  Without them every deletion answers `revoked: false, reason: not_configured`.
- Deploy: `npx -y supabase@latest functions deploy delete-account --project-ref qucsmmazfalbyduxlavl --no-verify-jwt --use-api --yes`
  (the function checks the session with Auth itself). The function must be live
  before an app build that calls it ships; older builds still call the RPC.
- The code's client must match the identifier that asked Apple: `app` uses the
  bundle ID, `web` the Services ID plus the popup's redirect `https://centmemo.com/`.
- On the web, the Apple popup must open first in the click, before any await,
  or Safari blocks it; a blocked popup deletes without a code (and says so).
- The synthetic accounts (`review`, `test-*` at centmemo.com) never reach Apple.
- `tests/apple_revoke.test.mjs` holds the order (token, revoke, delete), each
  fallback, the Apple ID check, and the signed client secret.

**Deployed December 21, 2026 (the account-deletion Apple link).** A Sign in with Apple key for CentMemo exists (ID 5H58HXJ7KT, primary App ID com.learningischange.centmemo), with a copy only in the login Keychain as `centmemo:APPLE_SIWA_P8_5H58HXJ7KT`. The three `APPLE_*` secrets are set on the Supabase project and `delete-account` is deployed. Apple accepts the key for both clients (a fake code returns invalid_grant). Not yet observed: a real Apple account deleted from the app or the website.

## 076. What a person wrote outlives a sign-out, a refusal, and a bank's deletion (2026-12-23)

**Rule.** An unsent memo is kept, sealed and named by its person, until the
server has it or the person says to discard it. A purchase Wallet reports
deleted is deleted only when nothing was written or attached; otherwise it is
kept and marked `rejected`. Account deletion removes files on the server, after
the account is gone.

**Why.** An audit found a sign-out, a refused refresh, a Wallet removal, a
pending-charge deletion, and a refused account deletion each destroying words
or files the person never asked to lose.

**How to apply.** `ReadStore.wipeReads` never touches the unsent folder. Sign
out sends first and asks. `delete-account` must be deployed before a client
that no longer removes files itself.
While a memo is being sent, or after a send failed, nothing written counts as
already sent (`MemoDelivery`). The app tells the Wallet extension which purchases
have an unsent memo, by id only (`Shared.unsentIDs`).

## 077. A person can let their own Claude read their Apple Wallet purchases, and App Review is asked about it (2026-12-28)

**Rule.** Claude reads what came from Apple Wallet only while the person's own switch is
on. It is off by default, is a separate choice from connecting Claude and from connecting
Wallet, and is offered in Settings (every platform) and, unticked, on the page where a
person allows Claude. A connection made before this never widens by itself. Turning the
switch off, deleting the Wallet data, or ending Wallet access closes it at the next
request. Claude is never given balances, credit limits, photos, files, drawings, or
places, and can never change anything. `private.wallet_sharing_open()` turns it off for
everyone at once. This replaces Decision 066's wait for an answer and the part of 068
that keeps Wallet out of the connector; both entries stay as they were written.

**Why.** Apple, 2026-12-28, case 103023652799: "We can't provide preapproval or guidance
on ideas or concepts. After your submission, we'll provide feedback during the review
process." Ben, the same day: "The whole point of the email is saying that they cannot give
advice about the feature unless I submit it with the feature turned on." Apple has not
given permission under Addendum 3.2, so nothing may say that it has: the review notes
describe the feature and ask.

**How to apply.**
- The database decides, not the tool list: `profiles.claude_wallet_at`, set only through
  `set_claude_wallet`, which an assistant's own sign-in can't call. The policies read it
  on every query.
- Release order: pages and the switch first, then the migration, then the function, so no
  page's promise is ever false. Undo in the reverse order.
- The words beside the switch are the same in the app and on the web
  (`tests/connector_policy.test.mjs`), name Anthropic, and say what is read.
- If Apple objects: run the one line in `docs/store/WALLET-IN-CONNECTOR.md`, then change
  the pages.

## 078. Any bank's CSV can be imported, and what the file leaves open is asked first (2026-12-28)

**Rule.** Import reads a CSV from any bank that has a date and an amount per row, in any
currency and common date and number formats. What the file doesn't say (the account's name,
the currency, which way a date reads, whether a plain number was spent) is asked on one
"Check this file" step beside the file's own purchases, and nothing is kept until it is
answered. A guess is never made silently. Apple Card, Venmo, PayPal, and Cash App files
still import in one press.

**Why.** Ben, 2026-12-28, on which countries CentMemo should be in: "The features still
work without Apple wallet data (via import), so let's approve for all countries." Apple
Wallet has these accounts only in some countries, so import has to be a real way in
everywhere.

**How to apply.** `js/money/money.js` (`openFile`) and `apple/Core/Money/BankFile.swift`
are the same reader, held together by `tests/fixtures/bank-files.json`, which both test
suites read; a new format goes there first. A bank account's source id comes from the name
the person gave it, so the same file imported twice adds nothing.

<<<<<<< HEAD
## 079. A test run never touches a Mac's keychain (2026-12-31)

**Rule.** The Core tests keep `Keychain`'s items in memory (`CORE_TESTS`,
`apple/Tests/KeychainTests.swift`), and the CI test step runs under
`tools/with_deadline.py`.

**Why.** mac-runner gives each job its own `HOME`, which holds no login keychain.
`SecItemAdd` then raised a dialog on the owner's screen and never returned
(sampled: `defaultKeychainUI`, `AuthorizationCopyRights`), and each cancelled
job left its `xcodebuild` and `xctest` running.

**How to apply.** New secret storage goes through `Keychain.store`. A test never
calls `SecItem`. No job creates, unlocks, or changes a keychain.
=======
## 080. A store tile's mark says what kind of purchase it was (2027-01-01)

**Rule.** The mark under a tile's initials is colored by the purchase's category, as one of
six kinds: food, travel, home, health, fun, and shopping. The tile carries the kind's or the
category's symbol too, so the color never says it alone. Only the category's own words count:
Apple Card's (for Wallet events, read from the merchant code by `plain_category`) or the
bank's column in a CSV. Venmo, PayPal, and Cash App files carry no category, and neither do
words CentMemo doesn't know; those tiles get a plain pencil mark. A category is never read
from the store's name. The six colors are brighter than every theme color, so a tile's mark
is not mistaken for a theme.

**Why.** Ben, 2027-01-01: "I like the colors in those squares, but they should mean
something. Let's have different colors from the themes and have them related to the category
of purchase (food, utilities, etc.)." The old colors came from the store's name.

**How to apply.** `categoryFamily` in `js/money/money.js` and `Money.categoryFamily` are one
rule, held by `tests/fixtures/category-family.json`, which both test suites read. Shared
cards and link pages keep their one-ink tile: they publish no category, and publishing one
would be a separate decision about what a share reveals.
>>>>>>> origin/fix/category-tile-colors
