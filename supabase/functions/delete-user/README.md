# delete-user (Edge Function, Deno / TypeScript)

The signed-in user deletes their own account (Profile > Delete account in the app). Build 0.7.

1. Calls `request_account_deletion()` with the **user's own JWT**. The database refuses with
   `ACTIVE_BOOKINGS_EXIST`, `OPEN_CASE_EXISTS`, `PAYOUT_PENDING`, `CANNOT_TARGET_ADMIN` or `INVALID_STATE`.
   Otherwise it anonymises the profile ("Deleted user"), erases phone, area and payout details, deletes the
   ID submissions, soft-deletes the listings, ends pending requests and returns the user's KYC file paths.
2. With the **service-role key** (Edge Function secret only, never in an app): removes those files from the
   private `kyc` bucket and deletes the auth user. The profile row stays (bookings, ledger and audit rows
   point at it); the `profiles -> auth.users` cascade was dropped in `20261210010200`.

Response: `200 {"ok": true, "warnings": []}`, or `409 {"error": "<CODE>"}` with the database code.
A warning (`KYC_FILES_NOT_REMOVED`, `AUTH_USER_NOT_DELETED`) means the account is already anonymised but one
clean-up step failed; the function logs the user id so an admin can finish it in the dashboard.

## Deploy (Mohan, once per project)
```bash
supabase functions deploy delete-user --project-ref <ref>
```
`SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` are provided to Edge Functions by Supabase.
Keep the default JWT verification on (the function needs the caller's token).

## Test locally
`supabase functions serve delete-user`, then from the app (dev env) use Profile > Delete account with a
test user that has no booking in progress.
