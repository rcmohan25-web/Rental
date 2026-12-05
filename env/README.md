# env/

Copy `dev.example.json` to `dev.json` (and `demo.example.json` to `demo.json`) and fill in the values.
`env/*.json` is git-ignored, only the `*.example.json` files are committed.

Run an app with:

```bash
flutter run --dart-define-from-file=../../env/dev.json
```

Only the **anon** key is ever used in the apps. The service-role key lives in Edge Function secrets
and Mohan's password manager (never in this repo).

## Push (Build 1.2, optional)
`FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID` and `FIREBASE_PROJECT_ID` come from the
`google-services.json` file of the Android app `com.sapati.rental` in the Firebase console
(`api_key[0].current_key`, `client[0].client_info.mobilesdk_app_id`, `project_info.project_number`,
`project_info.project_id`). Leave them empty and push stays off; the in-app bell still works.
Never commit `google-services.json` or the service-account key. Steps: `docs/setup/push-and-email.md`.

