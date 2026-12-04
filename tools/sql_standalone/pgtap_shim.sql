-- pgTAP-compatible shim: only the functions the Rental suites use, with the same TAP output
-- (plan, no_plan, ok, is, isnt, matches, lives_ok, throws_ok, has_fk, finish). Installed as an
-- extension called "pgtap" ONLY on a scratch PostgreSQL server that has no real pgTAP, so the suites'
-- `CREATE EXTENSION IF NOT EXISTS pgtap` line works unchanged. On the Supabase Docker stack the real
-- pgTAP is used instead (run_local_regression.py).
CREATE TABLE __tap_results (n serial PRIMARY KEY, passed boolean NOT NULL, description text);
CREATE TABLE __tap_plan (planned integer);
GRANT SELECT ON __tap_results, __tap_plan TO PUBLIC;

CREATE FUNCTION __tap_reset(p_plan integer) RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  DELETE FROM @extschema@.__tap_results;
  PERFORM setval(pg_get_serial_sequence('@extschema@.__tap_results', 'n'), 1, false);
  DELETE FROM @extschema@.__tap_plan;
  INSERT INTO @extschema@.__tap_plan VALUES (p_plan);
END $$;

CREATE FUNCTION __tap_record(p_ok boolean, p_desc text, p_diag text DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE v_n integer; v_line text;
BEGIN
  INSERT INTO @extschema@.__tap_results(passed, description) VALUES (coalesce(p_ok, false), p_desc)
  RETURNING n INTO v_n;
  v_line := CASE WHEN coalesce(p_ok, false) THEN 'ok ' ELSE 'not ok ' END || v_n
            || CASE WHEN coalesce(p_desc, '') <> '' THEN ' - ' || p_desc ELSE '' END;
  IF NOT coalesce(p_ok, false) THEN
    v_line := v_line || E'\n# Failed test ' || v_n
              || CASE WHEN coalesce(p_desc, '') <> '' THEN ': "' || p_desc || '"' ELSE '' END
              || coalesce(E'\n' || p_diag, '');
  END IF;
  RETURN v_line;
END $$;

CREATE FUNCTION plan(integer) RETURNS text LANGUAGE plpgsql AS $$
BEGIN PERFORM @extschema@.__tap_reset($1); RETURN '1..' || $1; END $$;

CREATE FUNCTION no_plan() RETURNS SETOF boolean LANGUAGE plpgsql AS $$
BEGIN PERFORM @extschema@.__tap_reset(NULL); RETURN; END $$;

CREATE FUNCTION finish() RETURNS SETOF text LANGUAGE plpgsql AS $$
DECLARE v_planned integer; v_run integer; v_failed integer;
BEGIN
  SELECT planned INTO v_planned FROM @extschema@.__tap_plan LIMIT 1;
  SELECT count(*), count(*) FILTER (WHERE NOT passed) INTO v_run, v_failed FROM @extschema@.__tap_results;
  IF v_planned IS NULL THEN RETURN NEXT '1..' || v_run;
  ELSIF v_planned <> v_run THEN RETURN NEXT '# Looks like you planned ' || v_planned || ' tests but ran ' || v_run;
  END IF;
  IF v_failed > 0 THEN RETURN NEXT '# Looks like you failed ' || v_failed || ' test' ||
     CASE WHEN v_failed > 1 THEN 's' ELSE '' END || ' of ' || v_run; END IF;
  RETURN;
END $$;

CREATE FUNCTION ok(boolean, text DEFAULT NULL) RETURNS text LANGUAGE sql AS $$
  SELECT @extschema@.__tap_record($1, $2) $$;

CREATE FUNCTION pass(text DEFAULT NULL) RETURNS text LANGUAGE sql AS $$ SELECT @extschema@.__tap_record(true, $1) $$;
CREATE FUNCTION fail(text DEFAULT NULL) RETURNS text LANGUAGE sql AS $$ SELECT @extschema@.__tap_record(false, $1) $$;
CREATE FUNCTION diag(text) RETURNS text LANGUAGE sql AS $$ SELECT '# ' || replace($1, E'\n', E'\n# ') $$;

CREATE FUNCTION "is"(anyelement, anyelement, text DEFAULT NULL) RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  RETURN @extschema@.__tap_record($1 IS NOT DISTINCT FROM $2, $3,
    '#         have: ' || coalesce($1::text, 'NULL') || E'\n#         want: ' || coalesce($2::text, 'NULL'));
END $$;

CREATE FUNCTION isnt(anyelement, anyelement, text DEFAULT NULL) RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  RETURN @extschema@.__tap_record($1 IS DISTINCT FROM $2, $3,
    '#         have: ' || coalesce($1::text, 'NULL') || E'\n#         want: anything else');
END $$;

CREATE FUNCTION matches(anyelement, text, text DEFAULT NULL) RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  RETURN @extschema@.__tap_record($1::text ~ $2, $3,
    '#                   ' || coalesce($1::text, 'NULL') || E'\n#    doesn''t match: ''' || $2 || '''');
END $$;

CREATE FUNCTION lives_ok(text, text DEFAULT NULL) RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE $1;
  EXCEPTION WHEN OTHERS THEN
    RETURN @extschema@.__tap_record(false, $2, '#         died: ' || SQLSTATE || ': ' || SQLERRM);
  END;
  RETURN @extschema@.__tap_record(true, $2);
END $$;

-- throws_ok(sql, errcode, errmsg, description): errcode or errmsg may be NULL (not checked).
CREATE FUNCTION __throws(p_sql text, p_code text, p_msg text, p_desc text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE v_desc text := coalesce(p_desc, 'threw ' || coalesce(p_code, '') || coalesce(': ' || p_msg, ''));
BEGIN
  BEGIN
    EXECUTE p_sql;
  EXCEPTION WHEN OTHERS THEN
    IF (p_code IS NULL OR SQLSTATE = p_code) AND (p_msg IS NULL OR SQLERRM = p_msg) THEN
      RETURN @extschema@.__tap_record(true, v_desc);
    END IF;
    RETURN @extschema@.__tap_record(false, v_desc,
      '#       caught: ' || SQLSTATE || ': ' || SQLERRM || E'\n#       wanted: ' ||
      coalesce(p_code, '*') || ': ' || coalesce(p_msg, '*'));
  END;
  RETURN @extschema@.__tap_record(false, v_desc, '#       caught: no exception' || E'\n#       wanted: ' ||
    coalesce(p_code, '*') || ': ' || coalesce(p_msg, '*'));
END $$;

CREATE FUNCTION throws_ok(text, text, text, text) RETURNS text LANGUAGE sql AS $$
  SELECT @extschema@.__throws($1, $2, $3, $4) $$;
CREATE FUNCTION throws_ok(text, text, text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN $2 ~ '^[0-9A-Z]{5}$' THEN @extschema@.__throws($1, $2, $3, NULL)
              ELSE @extschema@.__throws($1, NULL, $2, $3) END $$;
CREATE FUNCTION throws_ok(text, text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN $2 ~ '^[0-9A-Z]{5}$' THEN @extschema@.__throws($1, $2, NULL, NULL)
              ELSE @extschema@.__throws($1, NULL, $2, NULL) END $$;
CREATE FUNCTION throws_ok(text) RETURNS text LANGUAGE sql AS $$
  SELECT @extschema@.__throws($1, NULL, NULL, NULL) $$;

-- has_fk(table, description) and has_fk(schema, table, description).
CREATE FUNCTION has_fk(name, name, text) RETURNS text LANGUAGE sql AS $$
  SELECT @extschema@.__tap_record(EXISTS (
    SELECT 1 FROM pg_constraint c JOIN pg_class t ON t.oid = c.conrelid JOIN pg_namespace s ON s.oid = t.relnamespace
    WHERE c.contype = 'f' AND s.nspname = $1 AND t.relname = $2), $3) $$;
CREATE FUNCTION has_fk(name, text) RETURNS text LANGUAGE sql AS $$
  SELECT @extschema@.__tap_record(EXISTS (
    SELECT 1 FROM pg_constraint c JOIN pg_class t ON t.oid = c.conrelid
    WHERE c.contype = 'f' AND t.relname = $1 AND pg_table_is_visible(t.oid)), $2) $$;

-- The migrations revoke default EXECUTE from PUBLIC; the suites call these as anon/authenticated.
DO $grant$ DECLARE f regprocedure;
BEGIN
  FOR f IN SELECT p.oid::regprocedure FROM pg_proc p WHERE p.pronamespace = '@extschema@'::regnamespace
           AND p.proname IN ('plan','no_plan','finish','ok','pass','fail','diag','is','isnt','matches',
                             'lives_ok','__throws','throws_ok','has_fk','__tap_record','__tap_reset') LOOP
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO PUBLIC', f);
  END LOOP;
END $grant$;
