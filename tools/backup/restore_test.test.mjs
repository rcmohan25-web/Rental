// node --test tools/backup/restore_test.test.mjs
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';

import { listFiles } from './restore_photos.mjs';
import { countOf, EXTRAS, publicMessage, rowsInDump } from './restore_test.mjs';

test('counts the rows of each table, also of an empty one', () => {
  const dump = [
    'SET session_replication_role = replica;', '',
    'COPY "public"."items" ("id", "title") FROM stdin;', '1\tTent', '2\tCOPY "public"."x" ("id") FROM stdin;', '\\.', '',
    'COPY "auth"."flow_state" ("id") FROM stdin;', '\\.', '',
    'SELECT pg_catalog.setval(\'"public"."a_seq"\', 1, false);',
  ].join('\n');
  assert.deepEqual([...rowsInDump(dump)], [['"public"."items"', 2], ['"auth"."flow_state"', 0]]);
});

test('finds everything a complete extras.sql holds', () => {
  const extras = 'CREATE TRIGGER a\nCREATE POLICY b\nCREATE POLICY c\nSELECT cron.schedule(1);\nINSERT INTO supabase_migrations.x\n';
  assert.deepEqual(Object.values(EXTRAS).map((pattern) => countOf(extras, pattern)), [1, 2, 1, 1]);
});

test('lists the photos per bucket and leaves the notes out', () => {
  const folder = mkdtempSync(join(tmpdir(), 'photos-'));
  try {
    mkdirSync(join(folder, 'kyc/person'), { recursive: true });
    writeFileSync(join(folder, 'kyc/person/id.jpg'), 'x');
    writeFileSync(join(folder, 'taken_at.txt'), 'x');
    assert.deepEqual(listFiles(folder).map(({ bucket, name }) => [bucket, name]), [['kyc', 'person/id.jpg']]);
  } finally {
    rmSync(folder, { recursive: true });
  }
});

test('an error names the place and the table, never a value', () => {
  const error = (text) => publicMessage(`NOTICE: x\npsql:set/backup/data.sql:12: ERROR:  ${text}\nCONTEXT:  COPY users, line 1: "a@b.test"\n`);
  assert.equal(error('relation "auth.x" does not exist'), 'relation "auth.x" does not exist (data.sql:12)');
  assert.equal(error('invalid input syntax for type uuid: "a@b.test"'), 'invalid input syntax for type uuid: "..." (data.sql:12)');
  assert.equal(publicMessage('a@b.test'), 'unknown reason');
});
