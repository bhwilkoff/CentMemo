# CentMemo: Agent Project Context

Read `docs/AGENT-RULES.md` before you change anything: it is the method every app shares, and it is edited only in the template. Claude Code and Gemini CLI load it with this file; other agents must open it. This file holds only what is true of CentMemo.

## Why we build

Every feature in this app is built in service of human learning and
growth, not to replace thinking, but to deepen it. At each decision
point, ask: does this design invite the user to engage more fully,
think more critically, or connect more meaningfully? If a feature
makes a person more passive, reconsider it. If it opens a door to
curiosity or collaboration, prioritize it. The goal is never a slick
product. It is a tool that makes someone more human.

Built from the template for **human-shaped software**: it takes the
mechanical work off people's hands and leaves them the learning. Three
people learn here: the one who uses the app, the owner as builder
(deciding, judging and using stay theirs), and the owner as student of the
method.

## What this app does

**CentMemo** (centmemo.com): every cent tells a story. People write the
memo for each Apple Card purchase (and other FinanceKit accounts) and see
what they value and "invest" in. A read-only connector lets Claude Duet
help them understand and act on their money; the story stays in CentMemo.
For Ben and for others. Ben's full words (2026-11-21, twice):
`docs/WHAT-CENTMEMO-IS.md`. Plan: `docs/research/apple-card-financekit-connector.md`.

## Platforms

It starts as a web app and can grow to iOS/iPadOS, macOS, Apple TV (tvOS),
and Android; `PARITY.md` says which exist and which were ruled out.
Optional: Windows, smart-TV web, Android TV and Fire TV, and Roku. Read the page before touching that platform: `web.md`, `apple.md`,
`android.md`, `windows.md`, and `tv.md` in `docs/platforms/`, then
`docs/TV-PLATFORMS.md`, `docs/TVOS-PLAYBOOK.md`, or
`docs/windows/WINDOWS-PLAYBOOK.md`.

## This app's facts

- **Design doc, binding:** `docs/DESIGN.md`.
- **Tests:** `docs/TESTING.md`; `tools/test_all.sh` runs everything that
  needs no device.
- **Data rules:** `docs/SECURITY-PROGRAM.md`. FinanceKit:
  `docs/store/FINANCEKIT-COMPLIANCE.md`.
- **Skills for money and the connector:** `finance-app-foundations`,
  `money-story-design`, and `claude-connector-mcp`.
- **Look:** `design-tokens.json`, then `node tools/design_tokens.mjs`
  writes every platform's tokens and `node tools/test_design_tokens.mjs`
  checks them. Look at every platform, light and dark.
- **Version:** `AppVersion.xcconfig` (`tools/test_version_contract.py`).
- **Shipping:** `docs/CLOUD-SUBMISSION.md` builds in the cloud;
  `docs/APPLE-SUBMISSION-CLI.md` submits.

## Current state

`SCRATCHPAD.md`: active milestone and open questions. `DECISIONS.md`:
architecture decisions. `PARITY.md`: what exists on which platform.
This file stays under 8,000 bytes and repeats nothing from `docs/AGENT-RULES.md` (`tools/test_agent_rules.py`).
