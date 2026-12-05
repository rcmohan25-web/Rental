#!/usr/bin/env bash
# Build 1.2: set the push and e-mail secrets and deploy deliver-notifications on rental-dev, rental-demo or both.
# Usage:  bash tools/setup_push_email.sh dev | demo | both
# Secrets are typed in when asked (the password is hidden). Nothing is written to disk or to git.
# Steps 4.2 (Vault) and 5 (Auth SMTP) of docs/setup/push-and-email.md are printed at the end to finish by hand.
set -euo pipefail

DEV_REF="hrvquqybchldsdhxyoxl"    # rental-dev
DEMO_REF="ukubtacjfwuqlvmuugjd"   # rental-demo

case "${1:-}" in
  dev)  REFS=("$DEV_REF") ;;
  demo) REFS=("$DEMO_REF") ;;
  both) REFS=("$DEV_REF" "$DEMO_REF") ;;
  *) echo "Usage: bash tools/setup_push_email.sh dev | demo | both"; exit 1 ;;
esac

command -v supabase >/dev/null || { echo "Supabase CLI not found (brew install supabase/tap/supabase)."; exit 1; }
cd "$(dirname "$0")/.."   # repo root, so the CLI finds supabase/

echo "== Gmail sender"
read -rp "Gmail address that sends the e-mails: " GMAIL_USER
read -rsp "Gmail app password (16 characters, hidden): " GMAIL_APP_PASSWORD; echo
GMAIL_APP_PASSWORD="${GMAIL_APP_PASSWORD// /}"
[[ "$GMAIL_USER" == *@* ]] || { echo "That is not an e-mail address."; exit 1; }
[[ ${#GMAIL_APP_PASSWORD} -eq 16 ]] || { echo "An app password has 16 characters (spaces ignored)."; exit 1; }

echo "== Firebase service-account key"
read -rp "Path to the downloaded key file (for example ~/Downloads/rental-xxxx-firebase-adminsdk-xxxx.json): " KEY_PATH
# Accept a path typed or dragged from Finder: drop surrounding quotes, turn "\ " into " ", expand ~.
KEY_PATH="${KEY_PATH%"${KEY_PATH##*[![:space:]]}"}"
KEY_PATH="${KEY_PATH#[\"\']}"; KEY_PATH="${KEY_PATH%[\"\']}"
KEY_PATH="${KEY_PATH//\\ / }"
KEY_PATH="${KEY_PATH/#\~/$HOME}"
[[ -f "$KEY_PATH" ]] || { echo "File not found: $KEY_PATH"; echo "Tip: drag the file from Finder into this window."; exit 1; }
python3 - "$KEY_PATH" <<'PY' || exit 1
import json, sys
k = json.load(open(sys.argv[1]))
missing = [f for f in ("client_email", "private_key", "project_id") if not k.get(f)]
if missing or k.get("type") != "service_account":
    sys.exit(f"Not a Firebase service-account key (missing: {', '.join(missing) or 'type'}).")
print(f"ok: project {k['project_id']}, {k['client_email']}")
PY

echo "== Cron secret (shared by purge-identity-photos and deliver-notifications)"
read -rsp "Paste the existing CRON_SECRET, or press Enter to create a new one: " CRON_SECRET; echo
NEW_CRON=0
if [[ -z "$CRON_SECRET" ]]; then
  CRON_SECRET="$(openssl rand -hex 24)"
  NEW_CRON=1
  echo "A new cron secret was created."
fi
[[ ${#CRON_SECRET} -ge 16 ]] || { echo "The cron secret needs at least 16 characters."; exit 1; }

for REF in "${REFS[@]}"; do
  echo
  echo "== Project $REF"
  supabase secrets set --project-ref "$REF" \
    FCM_SERVICE_ACCOUNT="$(cat "$KEY_PATH")" \
    GMAIL_USER="$GMAIL_USER" \
    GMAIL_APP_PASSWORD="$GMAIL_APP_PASSWORD" \
    MAIL_FROM_NAME="Rental by Sapati" \
    CRON_SECRET="$CRON_SECRET"
  supabase functions deploy deliver-notifications --project-ref "$REF" --no-verify-jwt
  supabase secrets list --project-ref "$REF"
done

if [[ $NEW_CRON -eq 1 ]]; then
  echo
  echo "== The cron secret is new: GitHub must use it too (retention.yml calls purge-identity-photos)."
  if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
    read -rp "Update the GitHub secret RETENTION_CRON_SECRET now? [y/N] " yn
    if [[ "$yn" =~ ^[Yy]$ ]]; then
      gh secret set RETENTION_CRON_SECRET --body "$CRON_SECRET"
      echo "GitHub secret updated."
    fi
  else
    echo "Set it by hand: GitHub > Settings > Secrets and variables > Actions > RETENTION_CRON_SECRET."
  fi
fi

echo
echo "================ Finish by hand ================"
for REF in "${REFS[@]}"; do
  cat <<SQL

-- Supabase dashboard > project $REF > SQL Editor (step 4.2). Run after 'supabase db push --remote'.
-- If a secret already exists, delete it first in Integrations > Vault, or use vault.update_secret.
SELECT vault.create_secret('https://$REF.supabase.co/functions/v1', 'rental_functions_url');
SELECT vault.create_secret('$CRON_SECRET', 'rental_cron_secret');
SELECT jobname, schedule FROM cron.job WHERE jobname = 'rental-deliver-notifications';
SQL
done
cat <<TXT

Step 5, Authentication > Emails > SMTP Settings > Enable custom SMTP (each project):
  Sender e-mail: $GMAIL_USER    Sender name: Rental by Sapati
  Host: smtp.gmail.com          Port: 465
  Username: $GMAIL_USER         Password: the same app password
TXT
echo "The Vault SQL above shows the cron secret: clear the terminal afterwards (Cmd+K)."
