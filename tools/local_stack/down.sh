#!/usr/bin/env bash
# Stops the local stack and drops its data (synthetic only).
set -euo pipefail
cd "$(dirname "$0")/../.."
SUPABASE_TELEMETRY_DISABLED=1 npx --yes supabase@2 --workdir "$PWD/build/local-stack" stop --no-backup
