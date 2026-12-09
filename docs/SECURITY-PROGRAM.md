# CentMemo's information security program

Required by the FinanceKit APIs Addendum, 3.7 and 3.8. Owner: Ben Wilkoff, Learning is
Change, Inc. Written 2026-12-09; **Ben has not yet approved it.** Review it before each App
Store release and at least once a year.

## Two kinds of data (Ben, 2026-12-09)

- **Financial data**: accounts and purchases from Apple Wallet (Apple's "Account Data") or
  from an imported file.
- **Stories**: memos, photos, drawings, files, themes, places: what the person adds. Our
  position is that these are not Account Data. Apple has not confirmed it, and the Addendum
  reaches data "relating to, or derived from" FinanceKit, so stories written on Wallet
  purchases get the same protection, and no AI assistant reads them.

## What financial data may be used for

Showing a person their own purchases so they can write about them and see where their money
went, in the apps and at centmemo.com. Nothing else: no advertising, marketing, credit
decisions, sale, AI training, or analysis across people. A new use needs a decision in
DECISIONS.md and a changed privacy page first.

## Why it may be on a server and the web

- Apple's Developer Agreement: a Corresponding Product is "Your website, web application, or
  other version of Your software application."
- Addendum 3.4 allows that use with the person's explicit consent beforehand. The notice
  before Connect Apple Wallet names our server and centmemo.com.
- Addendum 3.2 and Developer Agreement 2.9 allow a service provider to run our servers, under
  "a binding written agreement". Supabase's terms and Data Processing Addendum are that
  agreement; whether they are enough for 2.9 is a question for a lawyer.
- The entitlement request told Apple that transactions sync to our backend for the website.

## How it is protected

| Protection | Held by |
|---|---|
| Encrypted in transit; at rest with AES-256 | HTTPS everywhere; Supabase (supabase.com/security) |
| Each person reads only their own rows | Row-level security; `tools/test_rls.mjs` on the live project |
| Sign in with Apple is the only way in. Three named accounts with made-up data (two tests, one directory reviewer) use a password | Policies `apple_sign_in_only` and `private.may_enter`; the auth server's own refusal waits for two hooks to be turned on (Decision 073); `supabase/tests/apple_sign_in_only.sql` |
| Agents never write, and never read Wallet data | `tools/test_connector.mjs` |
| Pages with a session run only our code and Apple's | `tests/web_security.test.mjs`, `tools/test_web_states.mjs` |
| On the device: sealed cache, session in the Keychain | `ReadStore`, `Keychain` |
| No keys in the repository | `tools/test_no_secrets.py` |

Not end-to-end encrypted: the server reads purchases to show them on the web. Anyone with
administrator access to the Supabase project could read them, so that access is the thing to
guard.

## Administrator access

- Only Ben, and agents working for Ben, through Ben's signed-in Supabase account.
- Two-factor sign-in on the Supabase, GitHub, Cloudflare, Apple and domain accounts.
  *Ben to confirm; not checkable from here.*
- Agents and maintainers read counts and structure, never people's purchases or memos,
  unless that person asks for help.

## If something goes wrong (Addendum 3.8)

An incident is any actual or reasonably suspected theft, loss, or unauthorized access, use or
disclosure of Account Data.

1. **Stop it.** Turn off the affected path (the connector, a key, sign-ins). Keep the logs.
2. **Write down** what happened, when, whose data, and how it was found.
3. **Tell Apple promptly**: Wallet Entitlements (case 23676235) and Developer Support.
4. **Say nothing public** before Apple has approved it in writing, except what the law
   requires. Get legal advice on notifying people; deadlines differ by state.
5. **Fix it, with a test that failed first**, and tell Apple why it will not recur.
6. Supabase tells us of a confirmed breach by email to the account's address, where feasible
   within 48 hours. That inbox must be read.
