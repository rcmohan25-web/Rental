// node --test tools/backup/extras.test.mjs
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { connection, isSafe } from './extras.mjs';

const script = fileURLToPath(new URL('extras.mjs', import.meta.url));

test('takes an address apart, whatever the password holds', () => {
  for (const [written, password] of [
    ['simple1', 'simple1'], ['a@b.c$d-', 'a@b.c$d-'], ['a%40b', 'a@b'], ['100%x', '100%x'], ['a:b/c?d#e', 'a:b/c?d#e'],
  ]) {
    assert.deepEqual(connection(`postgresql://postgres.ref:${written}@pooler.test:6543/postgres?sslmode=require`), {
      PGUSER: 'postgres.ref', PGPASSWORD: password, PGHOST: 'pooler.test', PGPORT: '6543', PGDATABASE: 'postgres',
    });
  }
});

test('notices a password in a message, also a part of it', () => {
  assert.equal(isSafe('could not translate host name "part2$x"', 'part1@part2$x'), false);
  assert.equal(isSafe('connection refused', 'part1@part2$x'), true);
});

test('a failure never prints the address or the password', () => {
  for (const url of ['postgresql://u:Secret1@Secret2@127.0.0.1:1/x', 'not an address Secret1', '']) {
    const { status, stdout, stderr } = spawnSync(process.execPath, [script, '/dev/null'], { env: { ...process.env, DB_URL: url }, encoding: 'utf8' });
    assert.equal(status, 1);
    assert.doesNotMatch(stdout + stderr, /Secret/);
  }
});
