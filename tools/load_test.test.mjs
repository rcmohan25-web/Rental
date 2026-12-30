// node --test tools/load_test.test.mjs
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { GOALS, percentile, Results, target } from './load_test.mjs';

test('never runs against a project with real accounts, even when it is named', () => {
  for (const ref of ['hrvquqybchldsdhxyoxl', 'ukubtacjfwuqlvmuugjd']) {
    const url = `https://${ref}.supabase.co`;
    assert.throws(() => target(url, url), /never load tested/);
  }
});

test('runs against the local stack, and elsewhere only against the project that was named', () => {
  assert.equal(target('http://127.0.0.1:54321'), 'http://127.0.0.1:54321');
  assert.throws(() => target('https://other.supabase.co'), /--test-project/);
  assert.throws(() => target('https://other.supabase.co', 'https://test.supabase.co'), /--test-project/);
  assert.equal(target('https://test.supabase.co', 'https://test.supabase.co'), 'https://test.supabase.co');
});

test('percentile takes the slowest of the fastest share', () => {
  const times = Array.from({ length: 100 }, (_, n) => n + 1);
  assert.equal(percentile(times, 0.95), 95);
  assert.equal(percentile([], 0.95), 0);
});

test('a goal is met by the time and by the failures', () => {
  const results = new Results();
  for (let n = 0; n < 100; n++) {
    results.add('fast', 'read', 10);
    results.add('slow', 'read', GOALS.read + 1);
    results.add('broken', 'read', 10, n ? null : '500');
  }
  assert.deepEqual(results.rows().map((r) => [r.name, r.met]), [['fast', true], ['slow', false], ['broken', false]]);
});
