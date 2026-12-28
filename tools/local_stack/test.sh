#!/usr/bin/env bash
# Every suite that needs a server, against the stand-in tools/local_stack/up.sh started.
set -uo pipefail
cd "$(dirname "$0")/../.."
W="$PWD/build/local-stack"
get() { sed -n "s/^$1=\"\{0,1\}\([^\"]*\)\"\{0,1\}$/\1/p" "$W/status.env"; }
CENTMEMO_SERVER=$(get API_URL); CENTMEMO_KEY=$(get PUBLISHABLE_KEY); CENTMEMO_USERS="$W/test-users.json"
export CENTMEMO_SERVER CENTMEMO_KEY CENTMEMO_USERS
fail=0
run() { if node "tools/$1.mjs" > "$W/$1.log" 2>&1; then echo "PASS $1 ($(grep -c '^  ok' "$W/$1.log") checks)"; else echo "FAIL $1"; grep -vE '^  ok' "$W/$1.log" | tail -30; fail=1; fi; }
# One at a time: several change the owner's demo data and put it back.
for t in test_rls test_shares test_signout_scope test_connector test_web_states; do run "$t"; done
exit $fail
