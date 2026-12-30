// node --test tools/backup/extras.test.mjs
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { connection, toHide, wellWritten } from './db_address.mjs';
import { isSafe } from './extras.mjs';

const address = fileURLToPath(new URL('db_address.mjs', import.meta.url));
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

test('writes the address so that every tool can read it', () => {
  for (const password of ['simple1', 'a@b.c$d-', '100%x', 'a:b/c?d#e', 'x[y]z']) {
    const parts = connection(`postgresql://postgres.ref:${password}@pooler.test:5432/postgres`);
    assert.equal(decodeURIComponent(new URL(wellWritten(parts)).password), password);
  }
});

test('refuses the square brackets of the template', () => {
  assert.throws(() => connection('postgresql://u:[Secret1]@h:1/d'), (e) => /square brackets/.test(e.message) && !e.message.includes('Secret'));
});

test('the log hides the password, whole and in parts, also when the address is unusable', () => {
  const hidden = toHide('postgresql://u:longpart1@longpart2$x-Rental@h:1/d');
  assert.ok(['longpart1@longpart2$x-Rental', 'longpart1', 'longpart2$x-Rental', 'longpart2'].every((t) => hidden.includes(t)));
  assert.ok(!hidden.includes('Rental'), 'a short word would show itself by being hidden everywhere');
  assert.ok(toHide('postgresql://u:[Secret1]@h:1/d').includes('Secret1'));
  assert.deepEqual(toHide('just Secret1'), ['just Secret1', 'just%20Secret1']);
});

test('the first step of the backup prints nothing but masks and a plain message', () => {
  const file = join(mkdtempSync(join(tmpdir(), 'env-')), 'env');
  for (const [url, status] of [['postgresql://u:Secr@t99#x@h:1/d', 0], ['postgresql://u:[Secret1]@h:1/d', 1], ['', 1]]) {
    const run = spawnSync(process.execPath, [address], { env: { ...process.env, DB_URL: url, GITHUB_ENV: file }, encoding: 'utf8' });
    assert.equal(run.status, status, url);
    assert.doesNotMatch(run.stdout.replace(/^::add-mask::.*$/gm, '') + run.stderr, /Secr|t99/);
  }
  assert.equal(readFileSync(file, 'utf8'), 'DB_URL=postgresql://u:Secr%40t99%23x@h:1/d\n');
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
