// Restores a backup into an empty Supabase on this machine and checks that the product would work with it. Needs Docker, the
// Supabase CLI and psql; no other local stack may run. Everything it made is deleted at the end.
//
//   node tools/backup/restore_test.mjs <folder>     the folder holds backup/ and, if there is one, buckets/
//
// Runs every week on the newest backups (.github/workflows/restore-test.yml), whose log is public: it prints counts and the
// names of checks, never data. Steps by hand: docs/operations/backup-and-restore.md.
import { execFileSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

import { listFiles, restorePhotos } from './restore_photos.mjs';

const here = (path) => fileURLToPath(new URL(path, import.meta.url));

/** The rows of each table in a data dump: the lines between `COPY ... FROM stdin;` and `\.`. */
export function rowsInDump(sql) {
  const rows = new Map();
  let table = null;
  for (const line of sql.split('\n')) {
    if (table) {
      if (line === '\\.') table = null;
      else rows.set(table, rows.get(table) + 1);
    } else {
      const start = line.match(/^COPY ("[^"]+"\."[^"]+"|\S+) .*FROM stdin;$/);
      if (start) {
        [, table] = start;
        rows.set(table, 0);
      }
    }
  }
  return rows;
}

/** What may be shown of a psql error: its place and its message. Names of tables and roles stay, values are hidden. */
export function publicMessage(stderr) {
  const line = stderr.split('\n').find((text) => text.includes('ERROR:'));
  if (!line) return 'unknown reason';
  const place = line.match(/(\w+\.sql:\d+):/)?.[1];
  const message = line.replace(/^.*?ERROR:\s*/, '')
    .replace(/(\b(?:column|constraint|extension|function|policy|publication|relation|role|schema|table|trigger|type) )?"[^"]*"/g,
      (all, kind) => (kind ? all : '"..."'));
  return place ? `${message} (${place})` : message;
}

export const countOf = (text, pattern) => text.match(pattern)?.length ?? 0;

/** What extras.sql must hold, because `supabase db dump` leaves it out. */
export const EXTRAS = {
  'triggers on accounts': /^CREATE TRIGGER /gm,
  'access rules of the photos': /^CREATE POLICY /gm,
  'scheduled jobs': /^SELECT cron\.schedule\(/gm,
  'applied migrations': /^INSERT INTO supabase_migrations\./gm,
};

/** Starts Supabase without our tables, as a new project is. */
function emptyProject() {
  const work = mkdtempSync(join(tmpdir(), 'rental-restore-'));
  mkdirSync(join(work, 'supabase'));
  cpSync(here('../../supabase/templates'), join(work, 'supabase/templates'), { recursive: true });
  const config = readFileSync(here('../../supabase/config.toml'), 'utf8')
    .replace(/^project_id = .*$/m, 'project_id = "rental-restore-test"')
    .replace(/(\[db\.seed\][^[]*?\nenabled = )true/, '$1false')
    // The functions are not part of this test.
    .replace(/^\[functions\.[^\]]+\]\n(?:(?!\[).*\n?)*/gm, '');
  writeFileSync(join(work, 'supabase/config.toml'), config);
  const cli = (...args) => execFileSync('supabase', ['--workdir', work, ...args], {
    encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 1 << 28,
  });
  const remove = () => {
    try {
      cli('stop', '--no-backup');
    } finally {
      rmSync(work, { recursive: true, force: true });
    }
  };
  try {
    cli('start', '-x', 'studio,imgproxy,logflare,vector,edge-runtime,supavisor,realtime,postgres-meta');
    return { status: JSON.parse(cli('status', '-o', 'json')), remove };
  } catch (error) {
    remove();
    throw new Error(`The empty project did not start: ${String(error.stderr ?? error.message).slice(-600)}`);
  }
}

export async function main(folder) {
  const file = (name) => join(folder, 'backup', `${name}.sql`);
  for (const name of ['roles', 'schema', 'data', 'extras']) {
    if (!existsSync(file(name))) throw new Error(`${name}.sql is missing in the backup.`);
  }
  const [schema, data, extras] = ['schema', 'data', 'extras'].map((name) => readFileSync(file(name), 'utf8'));
  for (const [what, pattern] of Object.entries(EXTRAS)) {
    if (!countOf(extras, pattern)) throw new Error(`The backup is not complete: extras.sql has no ${what}.`);
  }
  if (/^CREATE ROLE /m.test(readFileSync(file('roles'), 'utf8'))) throw new Error('roles.sql has roles of our own now. Restore them too.');
  const failed = [];
  const check = (name, found, expected) => {
    const good = found === expected;
    if (!good) failed.push(name);
    console.log(`${good ? 'ok    ' : 'FAILED'} ${name}: ${found}${good ? '' : `, expected ${expected}`}`);
  };

  const started = Date.now();
  const { status, remove } = emptyProject();
  try {
    const psql = (...args) => execFileSync('psql', ['-X', '-q', '-A', '-t', '-v', 'ON_ERROR_STOP=1', '-d', status.DB_URL, ...args], {
      encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 1 << 28,
    });
    const value = (sql) => psql('-c', sql).trim();
    const number = (sql) => Number(value(sql));

    try {
      // Not roles.sql: it only holds settings of Supabase's own roles, which every project has and nobody may change.
      psql('-o', '/dev/null', '--single-transaction', '-f', file('schema'),
        '-c', 'SET session_replication_role = replica', '-f', file('data'),
        '-c', 'SET session_replication_role = origin', '-f', file('extras'), '-f', here('after_restore.sql'));
    } catch (error) {
      throw new Error(`The restore stopped: ${publicMessage(String(error.stderr))}`);
    }

    // ------------------------------------------------------------ the data
    const tables = [...rowsInDump(data)];
    const wrong = tables.filter(([table, rows]) => number(`SELECT count(*) FROM ${table}`) !== rows).map(([table]) => table);
    check('Tables with every row of the backup', tables.length - wrong.length, tables.length);
    if (wrong.length) console.log(`       not complete: ${wrong.join(', ')}`);
    const rows = (table) => rowsInDump(data).get(table) ?? 0;
    console.log(`       ${tables.reduce((sum, [, n]) => sum + n, 0)} rows: ${['profiles', 'items', 'bookings', 'ledger_entries']
      .map((t) => `${t} ${rows(`"public"."${t}"`)}`).join(', ')}`);

    // ------------------------------------------------------------ the rules around the data
    check('Access rules of our tables', number("SELECT count(*) FROM pg_policies WHERE schemaname = 'public'"), countOf(schema, /^CREATE POLICY /gm));
    check('Access rules of the photos', number("SELECT count(*) FROM pg_policies WHERE schemaname IN ('auth', 'storage')"), countOf(extras, EXTRAS['access rules of the photos']));
    check('Scheduled jobs', number("SELECT count(*) FROM cron.job WHERE jobname LIKE 'rental-%'"), countOf(extras, EXTRAS['scheduled jobs']));
    check('Applied migrations', number('SELECT count(*) FROM supabase_migrations.schema_migrations'), countOf(extras, EXTRAS['applied migrations']));
    const codes = 'FROM public.booking_handover_codes WHERE used_at IS NULL';
    check('Open handover codes that work', number(`SELECT count(*) ${codes} AND code_hash = rental_private.handover_code_hash(booking_id, nonce,
      rental_private.derive_handover_code(booking_id, nonce))`), number(`SELECT count(*) ${codes}`));

    // ------------------------------------------------------------ accounts
    const url = status.API_URL;
    const service = { apikey: status.SERVICE_ROLE_KEY, authorization: `Bearer ${status.SERVICE_ROLE_KEY}`, 'content-type': 'application/json' };
    const post = async (path, headers, body) => (await fetch(`${url}${path}`, { method: 'POST', headers, body: JSON.stringify(body) })).json();
    const old = value("SELECT u.id || ' ' || u.email FROM auth.users u JOIN public.profiles p ON p.id = u.id WHERE p.status = 'active' AND u.email IS NOT NULL ORDER BY u.created_at LIMIT 1").split(' ');
    const link = await post('/auth/v1/admin/generate_link', service, { type: 'magiclink', email: old[1] });
    const session = await post('/auth/v1/verify', { ...service, authorization: '' }, { type: 'magiclink', token_hash: link.hashed_token });
    const own = await fetch(`${url}/rest/v1/profiles?select=id&id=eq.${old[0]}`, {
      headers: { apikey: status.ANON_KEY, authorization: `Bearer ${session.access_token}` },
    }).then((r) => r.json());
    check('An old account signs in and reads its profile', Array.isArray(own) ? own.length : 0, 1);
    const fresh = await post('/auth/v1/admin/users', service, { email: 'restore-test@test.invalid', email_confirm: true, user_metadata: { display_name: 'Restore Test' } });
    check('A new account gets a profile', fresh.id ? number(`SELECT count(*) FROM public.profiles WHERE id = '${fresh.id}'`) : 0, 1);

    // ------------------------------------------------------------ photos
    if (existsSync(join(folder, 'buckets'))) {
      const files = listFiles(join(folder, 'buckets'));
      const missing = join(folder, 'buckets/missing.txt');
      const known = existsSync(missing) ? countOf(readFileSync(missing, 'utf8'), /\n/g) : 0;
      const names = new Set(files.map((f) => `${f.bucket}/${f.name}`));
      const listed = value("SELECT bucket_id || '/' || name FROM storage.objects WHERE bucket_id IN ('kyc', 'handover', 'payment-proof')").split('\n').filter(Boolean);
      check('Private photos that came back unchanged', await restorePhotos(url, status.SERVICE_ROLE_KEY, files), files.length);
      const lost = listed.filter((name) => !names.has(name)).length;
      check('Photos the database lists but no backup has', Math.max(0, lost - known), 0);
      if (known) console.log(`       ${known} more were already missing when the backup was taken`);
    } else {
      console.log('       No photos in this backup: not tested');
    }
  } finally {
    remove();
  }
  console.log(`${failed.length ? `${failed.length} checks FAILED` : 'The restore works'}, ${Math.round((Date.now() - started) / 1000)} s`);
  if (failed.length) process.exitCode = 1;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  if (!process.argv[2]) {
    console.error('Usage: node tools/backup/restore_test.mjs <folder with backup/ and buckets/>');
    process.exit(1);
  }
  main(process.argv[2]).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
