#!/usr/bin/env bash
# Release preflight (Build 0.8). Run from the repository root before tagging a release:
#   bash tools/release_check.sh            # everything
#   SKIP_SQL=1 bash tools/release_check.sh # without the PostgreSQL step
# Stops at the first failure. Each step prints what it checks.
set -euo pipefail
cd "$(dirname "$0")/.."

step() { printf '\n== %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

step "Versions agree"
mobile=$(grep -E '^version:' apps/mobile/pubspec.yaml | awk '{print $2}')
admin=$(grep -E '^version:' apps/admin_web/pubspec.yaml | awk '{print $2}')
default=$(grep -oE "defaultValue: '[^']+'" apps/mobile/lib/config/app_env.dart | head -1 | cut -d"'" -f2)
echo "mobile $mobile, admin $admin, AppEnv default $default"
[ "$mobile" = "$admin" ] || fail "apps/mobile and apps/admin_web versions differ"
[ "$mobile" = "$default" ] || fail "AppEnv.appVersion default differs from pubspec.yaml"
if [ -f supabase/seed/seed.sql ]; then
  min=$(grep -oE "min_app_version', '\"[0-9.]+\"'" supabase/seed/seed.sql | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || true)
  echo "seed min_app_version ${min:-unset}"
fi

step "No secrets or keystores tracked by git"
if git ls-files | grep -E '(^|/)(key\.properties|.*\.jks|.*\.keystore|\.env|env/(dev|demo|prod)\.json)$'; then
  fail "a secret file is tracked by git"
fi
if git grep -nE 'service_role|sb_secret_[A-Za-z0-9]{10,}' -- ':!*.md' ':!.github/**' ':!supabase/**' ':!tools/**' \
   ':!packages/rental_data/lib/repositories/supabase/**' | grep -vE 'SUPABASE_SERVICE_ROLE_KEY|service_role\)|service-role|// ' ; then
  fail "something that looks like a service key is in app code"
fi
echo "ok"

step "Format, analyze"
flutter pub get >/dev/null
dart format --output=none --set-exit-if-changed apps packages
flutter analyze

step "Dart tests"
for d in packages/rental_core packages/rental_data apps/mobile apps/admin_web; do
  (cd "$d" && flutter test)
done

if [ "${SKIP_SQL:-0}" != "1" ]; then
  step "SQL: migrations and suites on PostgreSQL (tools/sql_standalone)"
  python3 -B tools/sql_standalone/run_standalone.py --seed
fi

step "Honesty texts present"
grep -q "Manual payment (prototype)" packages/rental_core/lib/constants/honesty_texts.dart || fail "manual payment label missing"
grep -q "not legal advice" packages/rental_core/lib/constants/honesty_texts.dart || fail "terms template label missing"

printf '\nAll release checks passed for %s.\n' "$mobile"
