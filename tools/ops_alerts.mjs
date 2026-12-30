// Tells a person when Rental needs one: a GitHub issue, assigned to the repository owner, so GitHub e-mails them. The issue
// changes with the problem and closes by itself. Used by ops-check.yml, uptime.yml and restore-test.yml.
//
//   node tools/ops_alerts.mjs daily     asks the ops-check function of each project what waits for an admin or failed
//   node tools/ops_alerts.mjs uptime    asks whether the app's backend and the admin panel answer
//   node tools/ops_alerts.mjs restore   says whether the weekly restore test worked (RESTORE_OUTCOME, RUN_URL)
//
// The issues and the logs may be public: no personal data and no answer body goes into them, only check names and counts.
import { appendFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const line = ({ key, detail }) => `- **${key}**: ${detail}`;

/** What to show and what to raise. [answers] maps a project to its ops-check answer, or null when it has no secrets. */
export function dailyReport(answers) {
  const summary = [];
  const issue = [];
  let failed = false;
  for (const [project, answer] of Object.entries(answers)) {
    if (!answer) {
      summary.push(`### ${project}: not checked, its secrets are not set`);
      continue;
    }
    const usable = Array.isArray(answer.checks) && Array.isArray(answer.alerts);
    const checks = usable ? answer.checks : [{ key: 'ops-check', level: 'fail', detail: answer.error ?? 'no answer' }];
    const alerts = usable ? answer.alerts : [];
    const broken = checks.filter((c) => c.level === 'fail');
    const hints = checks.filter((c) => c.level === 'warn');
    const urgent = [...broken, ...alerts];
    if (broken.length || alerts.some((a) => a.level === 'fail')) failed = true;
    if (urgent.length) issue.push(`### ${project}`, ...urgent.map(line));
    summary.push(`### ${project}: ${urgent.length ? 'needs a person' : 'ok'}`, ...[...urgent, ...hints].map(line));
  }
  return { summary: summary.join('\n'), issue: issue.length ? issue.join('\n') : null, failed };
}

/** Null when [url] answers, else what went wrong three times in a row. */
export async function isUp({ url, options }, { fetch = globalThis.fetch, wait = 20_000 } = {}) {
  let problem;
  for (let attempt = 0; attempt < 3; attempt++) {
    if (attempt) await new Promise((resolve) => setTimeout(resolve, wait));
    try {
      const response = await fetch(url, { ...options, signal: AbortSignal.timeout(20_000) });
      if (response.ok) return null;
      problem = `HTTP ${response.status}`;
    } catch {
      problem = 'no answer';
    }
  }
  return problem;
}

/** Makes the one open issue called [title] say [body]; null closes it. */
export async function syncIssue(github, { title, body, owner }) {
  const open = await github('GET', 'issues?state=open&per_page=100');
  const issue = open.find((i) => i.title === title && i.user.type === 'Bot' && !i.pull_request);
  if (!issue) {
    if (body) await github('POST', 'issues', { title, body, assignees: [owner] });
  } else if (!body) {
    await github('POST', `issues/${issue.number}/comments`, { body: 'Solved: the check found nothing any more.' });
    await github('PATCH', `issues/${issue.number}`, { state: 'closed' });
  } else if (issue.body !== body) {
    await github('PATCH', `issues/${issue.number}`, { body });
    await github('POST', `issues/${issue.number}/comments`, { body });
  }
}

async function gitHub(method, path, body) {
  const { GH_TOKEN, GITHUB_REPOSITORY, GITHUB_API_URL = 'https://api.github.com' } = process.env;
  const response = await fetch(`${GITHUB_API_URL}/repos/${GITHUB_REPOSITORY}/${path}`, {
    method,
    headers: { Authorization: `Bearer ${GH_TOKEN}`, Accept: 'application/vnd.github+json' },
    body: body && JSON.stringify(body),
  });
  if (!response.ok) throw new Error(`GitHub answered ${response.status} to ${method} ${path}`);
  return response.json();
}

async function askProject(url, key, cronSecret) {
  if (!url || !key || !cronSecret) return null;
  try {
    const response = await fetch(`${url}/functions/v1/ops-check`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${key}`, apikey: key, 'x-cron-secret': cronSecret, 'Content-Type': 'application/json' },
      body: '{}',
      signal: AbortSignal.timeout(60_000),
    });
    return response.ok ? await response.json() : { error: `HTTP ${response.status}` };
  } catch {
    return { error: 'no answer' };
  }
}

async function daily(env) {
  const report = dailyReport({
    dev: await askProject(env.DEV_URL, env.DEV_KEY, env.CRON_SECRET),
    demo: await askProject(env.DEMO_URL, env.DEMO_KEY, env.CRON_SECRET),
    prod: await askProject(env.PROD_URL, env.PROD_KEY, env.PROD_CRON_SECRET),
  });
  return { ...report, title: 'Rental needs attention' };
}

async function uptime(env) {
  const targets = [];
  if (env.BACKEND_URL && env.BACKEND_KEY) {
    targets.push(['App backend', {
      url: `${env.BACKEND_URL}/rest/v1/rpc/get_app_status`,
      options: { method: 'POST', headers: { apikey: env.BACKEND_KEY, 'Content-Type': 'application/json' }, body: '{}' },
    }]);
  }
  if (env.ADMIN_URL) targets.push(['Admin panel', { url: env.ADMIN_URL }]);
  if (!targets.length) return { summary: 'Nothing to check: the secrets are not set.', issue: null, failed: false };
  const results = await Promise.all(targets.map(async ([name, target]) => [name, await isUp(target)]));
  const down = results.filter(([, problem]) => problem);
  return {
    title: 'Rental is down',
    summary: results.map(([name, problem]) => `- ${name}: ${problem ?? 'ok'}`).join('\n'),
    issue: down.length ? down.map(([name, problem]) => `- **${name}** does not answer properly (${problem}).`).join('\n') : null,
    failed: false, // The issue is the alarm. A failed run would send another e-mail every time.
  };
}

export function restore({ RESTORE_OUTCOME: outcome, RUN_URL: run }) {
  const good = outcome === 'success';
  return {
    title: 'The backup cannot be restored',
    summary: good ? 'The newest backup can be restored.' : 'The restore test did not succeed.',
    issue: good ? null : `The weekly restore test did not succeed: no backup of the last days is known to work. [Log](${run}), ` +
      'steps in docs/operations/backup-and-restore.md.',
    failed: false, // The step before it failed already.
  };
}

async function main() {
  const check = { daily, uptime, restore }[process.argv[2]];
  if (!check) throw new Error('Usage: node tools/ops_alerts.mjs daily|uptime|restore');
  const { title, summary, issue, failed } = await check(process.env);
  console.log(summary);
  if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${summary}\n`);
  if (title && process.env.GH_TOKEN) {
    await syncIssue(gitHub, { title, body: issue, owner: process.env.GITHUB_REPOSITORY_OWNER });
  }
  if (failed) process.exitCode = 1;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
