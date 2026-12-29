# Project Scratchpad: CentMemo

> Active working notes, loaded into every session, so keep it small.
> Keep only the two most recent session-log entries; roll older ones
> word for word into `docs/SESSION-LOG.md` (create it on the first roll).
>
> See `PARITY.md` for the cross-platform feature matrix (the single
> source of truth; don't duplicate rows here).
>
> The Current State block below is injected at every session start.
> If it drifts behind the code, fix it FIRST, then work. A stale
> scratchpad is worse than none.

## Current state

- **CentMemo**, 2026-11-21. Bundle `com.learningischange.centmemo`, team
  `L2G756LY8N`, repo `bhwilkoff/CentMemo` (public), Supabase
  `qucsmmazfalbyduxlavl`. Ben's words: `docs/WHAT-CENTMEMO-IS.md`. Decisions 054-061.
- **Live**: centmemo.com over HTTPS (web app, `/connect/`, `/privacy/`,
  `/terms/`, `/brand/`). Apple sign-in on the web verified by Ben.
- **Connector**: verified end to end as Claude drives it (`tools/test_connector.mjs`);
  read-only enforced in SQL; Wallet rows only for a person who turned that on
  (Decision 077, 2026-12-28; App Review is asked about Addendum 3.2).
- **iOS**: every major update ships to TestFlight (Ben, 2026-11-24). current
  builds carry the Wallet background delivery extension (first delivery seen 2026-11-24),
  the share studio, story links, and the Mac app.
- **Testing** (`docs/TESTING.md`): `tools/test_all.sh` off-device (RLS,
  connector, web states at 375px, Swift Core, builds); iPhone 12 tap and
  glass tiers; iPad Pro glass tier only.
- **Look**: paper, ink, sanguine pencil; the person's color as marks only
  (`docs/DESIGN.md`, Decision 060).
- **App Store 1.0**: build 50 (1.0.49) submitted 2026-12-29 12:21 UTC with Wallet reading
  offered; Waiting for Review; free, every country but mainland China; Ben releases it by hand.
  App Review is asked about Addendum 3.2 (case 103023652799). To turn Wallet reading off for
  everyone: the one line at the top of `20261228010000_claude_wallet_choice.sql`. Screenshots:
  `branding/store-screenshots/` (6.9, 5.8, iPad 13). Open gaps: `docs/store/FINANCEKIT-COMPLIANCE.md`.
- **Blocked on Ben**:
  - The Claude Duet test, once live and once in a scheduled task (Ben added the connector 2026-11-22; no later note says either ask was made).
  - iPad UI Automation (Settings > Developer): Verified: 2026-12-17, the last attempt on 2026-11-26 still needed the iPad's passcode ("Not seen: a real Apple Pencil (iPad needs its passcode for XCTest)") and nothing later says it was done.
- **Apple token revocation on delete (Decision 075)**, 2026-12-23: merged and
  `delete-account` deployed. 1.0.46 (47) is not on TestFlight (newest is 1.0.45
  (46)): the cloud build has no GitHub secrets. No real Apple account has been
  deleted to check it. Notes: `docs/store/TESTFLIGHT-1.0.46.md`.
- **Closed, checked 2026-12-17**: iPhone Apple sign-in. Ben's Duo holds his real data, and its Apple session renewed on 2026-12-09 (log entry "Sign in with Apple is the only way in").
- **Loop**: stopped by Ben 2026-11-24. Start at "Resume here" in
  `AUTONOMOUS_PROGRESS.md` (unverified device checks, Ben's open choices,
  the FinanceKit walletdelivery grant, Screen Time hours).

## Milestones

- **M0 (done 2026-11-21)**: the owner's words in AGENTS.md; centmemo.com live
  over HTTPS; real data (an Apple Card CSV) through the web; the owner signed
  in (Apple, web).
- **M1 (done)**: backend, read-only Claude connector, web app, finance skills
  (plan: `~/.claude/plans/mighty-percolating-simon-*.md`).
- **M2 (in progress)**: iPhone app on TestFlight; FinanceKit once Apple grants
  it; photos by reference; shared stories. Tick-level work and the backlog:
  `AUTONOMOUS_PROGRESS.md`.

## Out of scope (intentionally)

| Idea | Why declined | Revisit when |
|---|---|---|
| Handwriting or informal typefaces | Ben: "read like elementary school kids are writing financial memos" (memory no-handwriting-fonts) | Never |
| The person's color as a page background | Ben: "reads as too much color ... harder to read" (Decision 060) | Never |
| Claude writing memos or values | The memo is the person's act of examining (Decision 056); FinanceKit Addendum 3.2 | A new decision |
| Email sign-in or codes | Apple sign-in covers web and iPhone with two-factor; email codes need SMTP (Decision 058) | Non-Apple users appear |
| Shortcuts-only Apple Card capture | Sees only Apple Pay taps; FinanceKit is the full path | Never |
| tvOS and Android apps | FinanceKit is iPhone-only; not lean-back (Decision 055) | A CSV-only audience asks |

## Session log

### 2026-12-28 and 29: getting 1.0 ready for App Review

- **Found:** 1.0 never submitted; Claude couldn't read Wallet purchases, and three connector
  answers were untrue. Ben: "The whole point of the email is saying that they cannot give advice
  about the feature unless I submit it with the feature turned on."
- **Done:** the Claude and Wallet choice (077), any bank's CSV (078), the listing in Ben's voice,
  174 countries (not mainland China). The tap tests now run on GitHub's Macs against a private
  server (`docs/TESTING.md`). They found and we fixed: the share sheet said Link over a picture;
  a color or the Claude switch pressed while Settings loads was undone; the CSV check closed itself.
- **Found in the tests:** the iPad freeze is Apple's. The text-size half of the accessibility
  audit lays out iPadOS's floating tab bar without end (samples on iOS 26.5; none of our code is in
  the loop), so the iPad runs the audit without that half; the iPhone keeps it, and the
  largest-text pictures cover the iPad. Deleting an account is now pressed in a test, with a
  throwaway person on the stand-in server.
- **Left:** only a real device can show Wallet data, Sign in with Apple, a real account's deletion
  ending its Apple link, Photos and Files pickers, and the iPhone Duo. A purchase in both Wallet
  and an Apple Card file still shows twice; the app says so.

The tick-by-tick log is `AUTONOMOUS_PROGRESS.md`; earlier sessions are in the
git history and DECISIONS.md.
