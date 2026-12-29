# Machine setup

## Install
1. **Flutter 3.47.3**, the version CI uses (`.github/workflows/flutter-ci.yml`). A different version can build on one side
   and fail on the other. Check with `flutter --version` and `flutter doctor`.
2. **Android Studio** (SDK and emulator) or an Android phone with USB debugging, and **Chrome** for the admin panel.
3. **Git** and an editor. The repository recommends the Flutter and Dart extensions for VS Code.
4. For database work: **PostgreSQL 15 or newer** (fast tests), and **Docker** with the **Supabase CLI** (the full stack).
5. For Edge Functions: **Deno**.

## Run without a backend
```bash
git clone https://github.com/rcmohan25-web/Rental.git && cd Rental
flutter pub get                    # resolves the whole workspace from the root
cd apps/mobile && flutter run
```
Without keys the apps use in-memory data, so every screen and the whole booking flow work offline.

## Run against the development project
```bash
cp env/dev.example.json env/dev.json     # fill in the URL and publishable key of rental-dev
cd apps/mobile && flutter run --dart-define-from-file=../../env/dev.json
cd apps/admin_web && flutter run -d chrome --dart-define-from-file=../../env/dev.json
```
The values are in the Supabase dashboard under Project Settings > API keys. Never use the service-role key here, and never
commit `env/*.json`.

## Before every push
```bash
dart format .
flutter analyze
flutter test                       # in each package or app you changed
```
Database changes also need `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed`.
