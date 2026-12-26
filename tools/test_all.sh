#!/bin/sh
# Every check that needs no device, in one run (docs/TESTING.md). Exit 1 on
# any failure. Device tiers (tools/ios_uitest.py, tools/ios_run.py) run
# separately because they hold a device lease.
set -u
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
fail=0
skipped=0
# On a failure, every failing line first (a long suite's culprit can sit far
# above its last 15 lines), then the tail for context.
run() { name="$1"; shift; if out=$("$@" 2>&1); then echo "PASS $name"; else echo "FAIL $name"; echo "$out" | grep -E "^\s*FAIL|Error|error:" | head -10; echo "  ..."; echo "$out" | tail -8; fail=1; fi; }

run "money core, connector guard, and the other offline tests (node)" node --test tests/*.test.mjs
run "design tokens: drift + contrast" node tools/test_design_tokens.mjs
run "grounds: contrast + web/Apple parity" node tools/test_grounds.mjs
run "US English" python3 tools/test_us_english.py
run "version: MAJOR.MINOR.PATCH, both numbers bumped" python3 tools/test_version_contract.py
run "agent files" python3 tools/test_agent_files.py
run "app identity" python3 tools/test_app_identity.py
run "the 375px frame page frames only this site" node tools/test_phone_frame.mjs
if [ -r "$HOME/.centmemo/test-users.json" ]; then
  run "row-level security (deployed)" node tools/test_rls.mjs
  run "story links: strangers, hidden things, turning off (deployed)" node tools/test_shares.mjs
  run "signing out ends this device only" node tools/test_signout_scope.mjs
  run "Claude connector end to end (OAuth + six tools)" node tools/test_connector.mjs
  run "Directory reviewer path, live (consent page + reviewer credentials)" node tools/test_reviewer_live.mjs
  run "web: four states at 375px (headless Chrome)" node tools/test_web_states.mjs
else
  skipped=6
  echo "SKIP the 6 deployed suites: ~/.centmemo/test-users.json missing"
fi
run "Xcode project generates" xcodegen generate -q
run "Swift Core tests (macOS)" python3 tools/devlease.py build -- xcodebuild test -project CentMemo.xcodeproj -scheme CentMemoTests \
  -destination platform=macOS CODE_SIGNING_ALLOWED=NO -quiet
run "iOS app builds" python3 tools/devlease.py build -- xcodebuild build -project CentMemo.xcodeproj -scheme CentMemoUITests \
  -destination 'generic/platform=iOS' -derivedDataPath build/dd-check CODE_SIGNING_ALLOWED=NO -quiet
run "the iPhone app can start on iOS 18" python3 tools/test_ios_libraries.py build/dd-check
run "Mac app builds" python3 tools/devlease.py build -- xcodebuild build -project CentMemo.xcodeproj -scheme CentMemo \
  -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO -quiet
if [ $fail -ne 0 ]; then echo "SOME CHECKS FAILED"
elif [ $skipped -ne 0 ]; then echo "PASS with $skipped skipped"
else echo "ALL PASS"; fi
exit $fail
