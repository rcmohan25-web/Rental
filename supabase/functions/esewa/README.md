# Edge Function `esewa` (Build 1.3, test mode)

eSewa ePay v2 for the Borrower's payment, **test mode only: no real money**. Owner: Srijan (built by Mohan).

| Action | Body | What happens |
| --- | --- | --- |
| `start` | `booking_id`, `terms_id`, `terms_accepted`, `app_version`, `idempotency_key?` | `start_gateway_payment` as the user (terms tick, snapshot amount, retry key), then the signed ePay form fields |
| `verify` | `intent_id`, `data?` | caller must own the intent; a `data` callback must carry a valid signature for the same transaction (else `400 GATEWAY_MISMATCH`); then eSewa's **status API** decides through `service_complete_gateway_payment` |

The app opens the eSewa page in a web view, stops at `success_url` or `failure_url` (never loaded) and calls `verify`.
"Check payment status" in the app calls `verify` without `data` when the redirect was missed.

## Secrets (all optional in test mode)

| Secret | Default (test) |
| --- | --- |
| `ESEWA_MODE` | `test` (`live` refuses to start unless every value below is set) |
| `ESEWA_PRODUCT_CODE` | `EPAYTEST` (eSewa's public test merchant) |
| `ESEWA_SECRET_KEY` | eSewa's published test secret |
| `ESEWA_SUCCESS_URL`, `ESEWA_FAILURE_URL` | `https://rental.sapati.com/esewa/success`, `/failure` (only matched by the app, never loaded) |

## Deploy and test

```bash
supabase functions deploy esewa --project-ref <ref>
deno test supabase/functions/_shared/esewa_test.ts      # signature, callback and status helpers, offline
```

eSewa test login (from eSewa's developer page): eSewa ID `9806800001` to `9806800005`, password `Nepal@123`,
MPIN `1122`, token `123456`. Check them on https://developer.esewa.com.np before a demo.
