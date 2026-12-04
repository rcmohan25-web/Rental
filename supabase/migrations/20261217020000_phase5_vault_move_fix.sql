-- Build 0.8 fix: move the handover code secret into Supabase Vault.
-- 20261217010000_phase5_release.sql looked for vault.create_secret(text,text,text), but Supabase Vault's function also
-- takes new_key_id uuid, so that check found nothing and the move was skipped with "Vault is not available". This
-- migration finds the function by name and calls it with three arguments (the key id keeps its default).
-- Safe to run again: it does nothing when Vault is missing, and it only removes the plain copy after Vault returns
-- the identical secret. rental_private.handover_secret() already prefers Vault, so issued codes stay valid.
DO $vault$
DECLARE v_plain BYTEA; v_back BYTEA;
BEGIN
    IF to_regclass('vault.decrypted_secrets') IS NULL OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'vault' AND p.proname = 'create_secret') THEN
        RAISE NOTICE 'Supabase Vault is not available here: the handover code secret stays in rental_private.';
        RETURN;
    END IF;
    SELECT secret INTO v_plain FROM rental_private.handover_code_secret;
    EXECUTE 'SELECT decode(decrypted_secret, ''hex'') FROM vault.decrypted_secrets WHERE name = $1 LIMIT 1'
        INTO v_back USING 'rental_handover_code_secret';
    IF v_back IS NULL AND v_plain IS NOT NULL THEN
        EXECUTE 'SELECT vault.create_secret($1, $2, $3)' USING encode(v_plain, 'hex'),
            'rental_handover_code_secret', 'HMAC key of the Rental handover codes (moved from rental_private in Build 0.8)';
        EXECUTE 'SELECT decode(decrypted_secret, ''hex'') FROM vault.decrypted_secrets WHERE name = $1 LIMIT 1'
            INTO v_back USING 'rental_handover_code_secret';
    END IF;
    IF v_plain IS NOT NULL AND v_back = v_plain THEN
        DELETE FROM rental_private.handover_code_secret;
        RAISE NOTICE 'Handover code secret moved to Vault.';
    ELSIF v_plain IS NOT NULL THEN
        RAISE NOTICE 'Vault holds a different handover secret; the plain copy is kept and still used as fallback only.';
    END IF;
END;
$vault$;
