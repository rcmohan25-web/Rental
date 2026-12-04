# supabase/

Supabase implementations of the repository interfaces. **Owner: Srijan** (Phase 3 to 5 files written by Mohan).
Each calls the RPCs in `docs/api-contract.md`; `supabase_helpers.dart` turns `RAISE EXCEPTION '<CODE>'` into
`AppException(code)`. Private files are uploaded to `<user>/<booking>/` paths and read through signed URLs.
