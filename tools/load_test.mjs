// Load test of the backend: many people use the app at once, through the same HTTP calls and rules as the app.
//
//   supabase start && supabase db reset
//   node tools/load_test.mjs --fill                    fills the local stack: 100,000 accounts (deletes nothing)
//   node tools/load_test.mjs --people 400              400 people for 60 seconds
//   node tools/load_test.mjs --people 400 --live 400   and as many phones that wait for live updates
//
// Only for the local stack or a project made for this test. It writes booking requests and messages, so it refuses every
// other address: name such a project with --test-project https://<ref>.supabase.co and set LOAD_TEST_ANON_KEY and
// LOAD_TEST_JWT_SECRET (its legacy JWT secret). Goals and results: docs/operations/load-test.md.
import { execFileSync } from 'node:child_process';
import { createHmac, randomUUID } from 'node:crypto';
import { pathToFileURL } from 'node:url';

/** Existing projects. They hold accounts of people, so they are never used, whatever is asked. */
const NEVER = ['hrvquqybchldsdhxyoxl', 'ukubtacjfwuqlvmuugjd'];

/** The slowest acceptable answer for 95 of 100 calls, in milliseconds, without the way to the phone. */
export const GOALS = { read: 300, search: 300, write: 800, live: 2000 };

/** At most this share of the calls may fail. */
export const MAX_ERRORS = 0.001;

/** One visit: what the app asks for when somebody opens it, looks around and sometimes sends something. */
const LISTING = 'select=*&order=created_at.desc,id.desc&limit=13';
const WORDS = ['camera', 'tent', 'drill', 'guitar', 'projector'];
const pick = (list) => list[Math.floor(Math.random() * list.length)];

export function percentile(sorted, share) {
  return sorted.length ? sorted[Math.min(sorted.length - 1, Math.ceil(sorted.length * share) - 1)] : 0;
}

/** Only the local stack, or a project named for this and not one of ours. */
export function target(url, testProject) {
  const host = new URL(url).hostname;
  if (NEVER.some((ref) => host.startsWith(ref))) throw new Error('This project has real accounts. It is never load tested.');
  if (['127.0.0.1', 'localhost'].includes(host)) return url;
  if (testProject && new URL(testProject).hostname === host) return url;
  throw new Error('Only the local stack, or a project named with --test-project.');
}

export function token(userId, secret) {
  const part = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const body = `${part({ alg: 'HS256', typ: 'JWT' })}.${part({
    sub: userId, role: 'authenticated', aud: 'authenticated', iat: now, exp: now + 7200,
  })}`;
  return `${body}.${createHmac('sha256', secret).update(body).digest('base64url')}`;
}

/** What was measured, per call: how many, the times, and the failures by code. */
export class Results {
  calls = new Map();

  add(name, goal, ms, error) {
    if (!this.calls.has(name)) this.calls.set(name, { goal, times: [], errors: new Map() });
    const call = this.calls.get(name);
    call.times.push(ms);
    if (error) call.errors.set(error, (call.errors.get(error) ?? 0) + 1);
  }

  rows() {
    return [...this.calls].map(([name, { goal, times, errors }]) => {
      const sorted = [...times].sort((a, b) => a - b);
      const failed = [...errors.values()].reduce((a, b) => a + b, 0);
      const p95 = percentile(sorted, 0.95);
      return {
        name, calls: times.length, p50: percentile(sorted, 0.5), p95, p99: percentile(sorted, 0.99), failed,
        errors: [...errors].map(([code, n]) => `${code} ${n}`).join(', '), goal: GOALS[goal],
        met: p95 <= GOALS[goal] && failed / times.length <= MAX_ERRORS,
      };
    });
  }
}

/** A refusal by a rule of the product is a correct answer, for example days that somebody else just took. */
const CORRECT = /DATES_TAKEN|OWN_ITEM|ITEM_UNAVAILABLE|TOO_MANY|RATE_LIMIT/;

function client(url, key, secret, results) {
  return async (userId, name, goal, path, body) => {
    const started = performance.now();
    let error;
    let answer;
    try {
      const response = await fetch(`${url}/rest/v1/${path}`, {
        method: body ? 'POST' : 'GET',
        headers: { apikey: key, authorization: `Bearer ${token(userId, secret)}`, 'content-type': 'application/json' },
        body: body && JSON.stringify(body),
        signal: AbortSignal.timeout(30000),
      });
      const text = await response.text();
      answer = text ? JSON.parse(text) : null;
      if (!response.ok && !CORRECT.test(text)) error = `${response.status} ${answer?.message ?? ''}`.trim().slice(0, 60);
    } catch (e) {
      error = e.name === 'TimeoutError' ? 'no answer in 30 s' : e.cause?.code ?? e.name;
    }
    results.add(name, goal, performance.now() - started, error);
    return error ? null : answer;
  };
}

const wait = (ms) => new Promise((done) => setTimeout(done, ms));

/** Two to eight seconds between two taps. */
const think = () => wait(2000 + Math.random() * 6000);

async function person(call, userId, until) {
  const rpc = (name, body = {}, goal = 'read') => call(userId, name, goal, `rpc/${name}`, body);
  const running = () => Date.now() < until;
  await wait(Math.random() * 5000);
  while (running()) {
    await Promise.all([
      rpc('get_marketplace_config'),
      rpc('count_unread_notifications'),
      rpc('count_unread_messages'),
      call(userId, 'Explore', 'read', `public_items?${LISTING}`),
    ]);
    await think();
    if (!running()) return;
    const found = await call(userId, 'Search', 'search', `public_items?${LISTING}&title=ilike.*${pick(WORDS)}*`);
    await think();
    if (!running()) return;
    const item = pick(found?.length ? found : [null]);
    if (item) {
      await Promise.all([
        call(userId, 'Listing', 'read', `public_items?select=*&id=eq.${item.id}`),
        rpc('get_blocked_dates', { p_item_id: item.id }),
        rpc('get_item_reviews', { p_item_id: item.id }),
      ]);
      await think();
      if (!running()) return;
      if (Math.random() < 0.1) {
        const day = (n) => new Date(Date.now() + n * 86400000).toISOString().slice(0, 10);
        const start = 5 + Math.floor(Math.random() * 60);
        await rpc('create_booking_request', {
          p_item_id: item.id, p_start_date: day(start), p_end_date: day(start + 1), p_idempotency_key: randomUUID(),
        }, 'write');
      }
    }
    await call(userId, 'My bookings', 'read', `bookings?select=*&borrower_id=eq.${userId}&order=created_at.desc&limit=51`);
    await think();
    if (!running()) return;
    await rpc(pick(['list_my_notifications', 'list_renter_inbox', 'list_my_conversations']), { p_limit: 51 });
    await think();
  }
}

/** Phones that wait for their own notifications, as the bell does. One row for each tells how long the way takes. */
async function livePhones(url, key, secret, users, results, sql) {
  const phones = await Promise.all(users.map((userId, n) => new Promise((done) => {
    setTimeout(() => {
      const socket = new WebSocket(`${url.replace('http', 'ws')}/realtime/v1/websocket?apikey=${key}&vsn=1.0.0`);
      const phone = { userId, socket, ready: false, arrived: null };
      const send = (topic, event, payload) => socket.send(JSON.stringify({ topic, event, payload, ref: '1' }));
      const giveUp = setTimeout(() => done(phone), 45000);
      socket.onopen = () => {
        phone.beat = setInterval(() => send('phoenix', 'heartbeat', {}), 25000);
        send(`realtime:load:${userId}`, 'phx_join', {
          access_token: token(userId, secret),
          config: {
            postgres_changes: [{ event: '*', schema: 'public', table: 'notifications', filter: `user_id=eq.${userId}` }],
          },
        });
      };
      socket.onmessage = ({ data }) => {
        const message = JSON.parse(data);
        if (message.event === 'system' && message.payload.status === 'ok') {
          phone.ready = true;
          clearTimeout(giveUp);
          done(phone);
        }
        if (message.event === 'postgres_changes') phone.arrived ??= performance.now();
      };
      socket.onerror = () => {};
    }, n * 10);
  })));
  return {
    /** Writes one notification for each phone, ten at a time, and waits for them. */
    async measure() {
      const sent = new Map();
      for (let i = 0; i < phones.length; i += 10) {
        const part = phones.slice(i, i + 10);
        await sql(part.map((p) => p.userId));
        for (const phone of part) sent.set(phone, performance.now());
        await wait(100);
      }
      await wait(15000);
      for (const phone of phones) {
        const ms = phone.arrived === null ? 15000 : Math.max(0, phone.arrived - sent.get(phone));
        results.add('Live notification', 'live', ms, !phone.ready ? 'not connected' : phone.arrived === null ? 'never arrived' : null);
        clearInterval(phone.beat);
        phone.socket.close();
      }
    },
  };
}

function options(args) {
  const read = (name, otherwise) => (args.includes(name) ? args[args.indexOf(name) + 1] : otherwise);
  return {
    fill: args.includes('--fill'),
    people: Number(read('--people', 400)),
    seconds: Number(read('--seconds', 60)),
    live: Number(read('--live', 0)),
    testProject: read('--test-project'),
  };
}

async function main() {
  const wanted = options(process.argv.slice(2));
  let url = wanted.testProject;
  let key = process.env.LOAD_TEST_ANON_KEY;
  let secret = process.env.LOAD_TEST_JWT_SECRET;
  let database = process.env.LOAD_TEST_DB_URL;
  if (!url) {
    const status = JSON.parse(execFileSync('supabase', ['status', '-o', 'json'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }));
    url = status.API_URL;
    key = status.ANON_KEY;
    secret = status.JWT_SECRET;
    // The local superuser: the fill switches triggers off, which the ordinary owner may not.
    database = status.DB_URL.replace('postgres:postgres@', 'supabase_admin:postgres@');
  }
  target(url, wanted.testProject);
  if (!key || !secret || !database) throw new Error('Set LOAD_TEST_ANON_KEY, LOAD_TEST_JWT_SECRET and LOAD_TEST_DB_URL.');
  const psql = (...args) => execFileSync('psql', ['-X', '-q', '-A', '-t', '-v', 'ON_ERROR_STOP=1', '-d', database, ...args], { encoding: 'utf8' });

  if (wanted.fill) {
    if (Number(psql('-c', "SELECT count(*) FROM public.profiles WHERE display_name LIKE 'Load %'")) > 0) throw new Error('Already filled.');
    psql('-o', '/dev/null', '-v', 'scale=1', '-f', new URL('sql_standalone/speed_seed.sql', import.meta.url).pathname);
    console.log('Filled.');
    return;
  }

  const accounts = Number(psql('-c', 'SELECT count(*) FROM public.profiles'));
  const users = psql('-c', `SELECT id FROM public.profiles WHERE display_name LIKE 'Load %' AND kyc_status = 'verified'
    ORDER BY random() LIMIT ${Math.max(wanted.people, wanted.live)}`).trim().split('\n');
  if (users.length < Math.max(wanted.people, wanted.live)) throw new Error('Too few accounts. Run --fill first.');
  console.log(`${accounts} accounts, ${wanted.people} people at once for ${wanted.seconds} s, ${wanted.live} waiting phones`);

  const results = new Results();
  const phones = wanted.live
    ? await livePhones(url, key, secret, users.slice(0, wanted.live), results, async (ids) => psql('-c',
      `INSERT INTO public.notifications (user_id, event) SELECT unnest('{${ids.join(',')}}'::uuid[]), 'welcome'`))
    : null;
  const call = client(url, key, secret, results);
  const until = Date.now() + wanted.seconds * 1000;
  const started = performance.now();
  const crowd = Promise.all(users.slice(0, wanted.people).map((id) => person(call, id, until)));
  if (phones) {
    await wait(10000);
    await phones.measure();
  }
  await crowd;
  const seconds = (performance.now() - started) / 1000;

  const rows = results.rows();
  const total = rows.reduce((sum, r) => sum + r.calls, 0);
  console.log(`${total} calls, ${(total / seconds).toFixed(0)} a second\n`);
  console.log('| Call | Calls | Half | 95 of 100 | 99 of 100 | Goal | Failed | |\n| --- | --- | --- | --- | --- | --- | --- | --- |');
  for (const r of rows) {
    console.log(`| ${r.name} | ${r.calls} | ${r.p50.toFixed(0)} ms | ${r.p95.toFixed(0)} ms | ${r.p99.toFixed(0)} ms | ${r.goal} ms | ${
      r.failed}${r.errors ? ` (${r.errors})` : ''} | ${r.met ? 'met' : '**not met**'} |`);
  }
  if (rows.some((r) => !r.met)) process.exitCode = 1;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  main().catch((e) => {
    console.error(e.message);
    process.exitCode = 2;
  });
}
