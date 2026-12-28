#!/usr/bin/env bash
# A complete CentMemo server on this computer, with synthetic people only: the
# repository's migrations and functions on Supabase's own images. The suites that
# need a server run against it (tools/local_stack/test.sh), so a change is tested
# before it is deployed and no test password leaves the owner's Mac.
# Needs Docker and Node. Usage: tools/local_stack/up.sh   (down: down.sh)
set -euo pipefail
cd "$(dirname "$0")/../.."
WORK="$PWD/build/local-stack"
mkdir -p "$WORK/supabase"
cp tools/local_stack/config.toml "$WORK/supabase/config.toml"
rm -rf "$WORK/supabase/migrations" "$WORK/supabase/functions"
cp -R supabase/migrations supabase/functions "$WORK/supabase/"
cp js/money/money.js "$WORK/supabase/functions/mcp/money.js"
# The connector names its deployed address in discovery; in this copy it names this one.
sed -i.bak 's#https://qucsmmazfalbyduxlavl.supabase.co#http://127.0.0.1:54321#' "$WORK/supabase/functions/mcp/index.ts"
export SUPABASE_TELEMETRY_DISABLED=1
SB=(npx --yes supabase@2 --workdir "$WORK")
"${SB[@]}" start -x studio,imgproxy,logflare,vector,mailpit,realtime,postgres-meta,supavisor
"${SB[@]}" status -o env > "$WORK/status.env"
node tools/local_stack/people.mjs "$WORK/status.env" "$WORK/test-users.json"
echo "local stack ready: $WORK"
