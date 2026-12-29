#!/usr/bin/env bash
# Runs the app's own data layer against the local Supabase stack: real sign-ins, e-mails, rules and storage.
# Start the stack first (`supabase start`). Only the local stack is ever used; no cloud project is touched.
#   bash tools/run_live_tests.sh                       # everything in packages/rental_data/live_test
#   bash tools/run_live_tests.sh live_test/auth_live_test.dart
set -euo pipefail
cd "$(dirname "$0")/.."

keys=$(supabase status -o env 2>/dev/null | grep -E '^(ANON_KEY|SERVICE_ROLE_KEY)=' | tr -d '"') \
  || { echo "The local stack is not running. Start it with: supabase start" >&2; exit 1; }
# shellcheck disable=SC2046
export $(echo "$keys" | xargs)

cd packages/rental_data
flutter test --reporter expanded "${@:-live_test}"
