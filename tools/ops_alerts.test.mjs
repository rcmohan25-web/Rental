// node --test tools/ops_alerts.test.mjs
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { dailyReport, isUp, restore, syncIssue } from './ops_alerts.mjs';

const answer = (over = {}) => ({ level: 'ok', checks: [], alerts: [], ...over });

test('nothing to do gives no issue', () => {
  const report = dailyReport({ dev: answer(), demo: answer() });
  assert.equal(report.issue, null);
  assert.equal(report.failed, false);
});

test('a waiting report or payment opens an issue although nothing failed', () => {
  const report = dailyReport({
    demo: answer({ level: 'warn', alerts: [{ key: 'open_reports', level: 'warn', detail: '1 open report(s).' }] }),
  });
  assert.match(report.issue, /demo/);
  assert.match(report.issue, /1 open report\(s\)\./);
  assert.equal(report.failed, false);
});

test('a release check that only warns stays in the summary', () => {
  const report = dailyReport({
    demo: answer({ level: 'warn', checks: [{ key: 'jobs', level: 'warn', detail: 'pg_cron is not available' }] }),
  });
  assert.equal(report.issue, null);
  assert.match(report.summary, /pg_cron/);
});

test('a failed check, or no usable answer, is an issue and fails the run', () => {
  for (const bad of [
    answer({ level: 'fail', checks: [{ key: 'rls', level: 'fail', detail: 'Disabled on: x' }] }),
    { error: 'no answer (HTTP 503)' },
    {},
  ]) {
    const report = dailyReport({ demo: bad });
    assert.equal(report.failed, true, JSON.stringify(bad));
    assert.match(report.issue, /demo/);
  }
});

test('a project without secrets is named and is not an alarm', () => {
  const report = dailyReport({ demo: null });
  assert.match(report.summary, /demo.*not checked/);
  assert.equal(report.issue, null);
});

/** GitHub as far as syncIssue uses it. */
function fakeGitHub(open = []) {
  const calls = [];
  const github = async (method, path, body) => {
    calls.push([method, path, body]);
    return method === 'GET' ? open : {};
  };
  return { github, writes: () => calls.filter(([method]) => method !== 'GET') };
}
const issue = (body, over = {}) => ({ number: 7, title: 'T', body, user: { type: 'Bot' }, ...over });

test('a new problem opens one issue, assigned to the owner', async () => {
  const { github, writes } = fakeGitHub();
  await syncIssue(github, { title: 'T', body: 'down', owner: 'sam' });
  assert.deepEqual(writes(), [['POST', 'issues', { title: 'T', body: 'down', assignees: ['sam'] }]]);
});

test('the same problem again writes nothing', async () => {
  const { github, writes } = fakeGitHub([issue('down')]);
  await syncIssue(github, { title: 'T', body: 'down', owner: 'sam' });
  assert.deepEqual(writes(), []);
});

test('a changed problem updates the issue and says so in a comment', async () => {
  const { github, writes } = fakeGitHub([issue('one report')]);
  await syncIssue(github, { title: 'T', body: 'two reports', owner: 'sam' });
  assert.deepEqual(writes(), [
    ['PATCH', 'issues/7', { body: 'two reports' }],
    ['POST', 'issues/7/comments', { body: 'two reports' }],
  ]);
});

test('a solved problem closes its issue', async () => {
  const { github, writes } = fakeGitHub([issue('down')]);
  await syncIssue(github, { title: 'T', body: null, owner: 'sam' });
  assert.deepEqual(writes(), [
    ['POST', 'issues/7/comments', { body: 'Solved: the check found nothing any more.' }],
    ['PATCH', 'issues/7', { state: 'closed' }],
  ]);
});

test('an issue somebody else wrote with the same title is left alone', async () => {
  const { github, writes } = fakeGitHub([issue('mine', { user: { type: 'User' } })]);
  await syncIssue(github, { title: 'T', body: null, owner: 'sam' });
  assert.deepEqual(writes(), []);
});

test('one lost request is not an outage, three are', async () => {
  const site = (codes) => async () => {
    const code = codes.shift();
    if (code === 0) throw new TypeError('fetch failed');
    return { ok: code === 200, status: code };
  };
  assert.equal(await isUp({ url: 'https://x' }, { fetch: site([0, 503, 200]), wait: 0 }), null);
  assert.equal(await isUp({ url: 'https://x' }, { fetch: site([0, 503, 503]), wait: 0 }), 'HTTP 503');
  assert.equal(await isUp({ url: 'https://x' }, { fetch: site([0, 0, 0]), wait: 0 }), 'no answer');
});

test('a restore test that failed or never ran opens an issue, a good one closes it', () => {
  assert.equal(restore({ RESTORE_OUTCOME: 'success' }).issue, null);
  for (const outcome of ['failure', 'skipped', 'cancelled', undefined]) {
    assert.match(restore({ RESTORE_OUTCOME: outcome, RUN_URL: 'https://x.test/1' }).issue, /x\.test\/1/);
  }
});
