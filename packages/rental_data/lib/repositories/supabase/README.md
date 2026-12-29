# supabase/

Supabase implementations of the repository interfaces.
Each calls the RPCs in `docs/api-contract.md`; `supabase_helpers.dart` turns `RAISE EXCEPTION '<CODE>'` into
`AppException(code)`. Private files are uploaded to `<user>/<booking>/` paths and read through signed URLs.
