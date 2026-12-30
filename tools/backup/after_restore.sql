-- Last step of a restore. The secret behind the handover codes lives in Supabase Vault and is not in the backup, and without
-- one no payment can be verified. This makes a new secret and gives every booking that waits for its handover a new code;
-- the Renter sees it in the app. Run again: nothing happens when Vault already holds the secret.
DO $$
DECLARE v_secret BYTEA := extensions.gen_random_bytes(32); v_nonce TEXT; v_booking UUID; v_count INTEGER := 0;
BEGIN
    IF EXISTS (SELECT 1 FROM vault.decrypted_secrets WHERE name = 'rental_handover_code_secret') THEN
        RAISE NOTICE 'Vault already holds the handover secret. Nothing was changed.';
        RETURN;
    END IF;
    PERFORM vault.create_secret(encode(v_secret, 'hex'), 'rental_handover_code_secret',
        'HMAC key of the Rental handover codes (new after a restore)');
    DELETE FROM rental_private.handover_code_secret;
    FOR v_booking IN SELECT booking_id FROM public.booking_handover_codes WHERE used_at IS NULL LOOP
        v_nonce := encode(extensions.gen_random_bytes(16), 'hex');
        UPDATE public.booking_handover_codes SET nonce = v_nonce, attempts = 0, locked_at = NULL,
            code_hash = rental_private.handover_code_hash(v_booking, v_nonce, rental_private.derive_handover_code(v_booking, v_nonce))
            WHERE booking_id = v_booking;
        v_count := v_count + 1;
    END LOOP;
    RAISE NOTICE 'New handover secret in Vault, % open codes renewed.', v_count;
END;
$$;
