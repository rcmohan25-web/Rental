// Puts the files of a private bucket backup back into a project, under the same names. Restore the database first.
//
//   SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=... node tools/backup/restore_photos.mjs buckets
//
// `supabase storage cp` cannot do this: the restored database already lists the files, so Storage answers "already exists".
import { readdirSync, readFileSync } from 'node:fs';
import { join, relative, sep } from 'node:path';
import { pathToFileURL } from 'node:url';

const TYPES = { jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', webp: 'image/webp', pdf: 'application/pdf' };

/** Every file as {bucket, name, path}; notes in the main folder, such as taken_at.txt, belong to no bucket. */
export function listFiles(folder) {
  return readdirSync(folder, { recursive: true, withFileTypes: true })
    .filter((entry) => entry.isFile())
    .map((entry) => join(entry.parentPath, entry.name))
    .map((path) => ({ path, parts: relative(folder, path).split(sep) }))
    .filter(({ parts }) => parts.length > 1)
    .map(({ path, parts: [bucket, ...name] }) => ({ bucket, name: name.join('/'), path }));
}

const address = (url, { bucket, name }) => `${url}/storage/v1/object/${bucket}/${name.split('/').map(encodeURIComponent).join('/')}`;

/** Uploads every file and reads it back. Returns how many arrived unchanged. */
export async function restorePhotos(url, key, files) {
  const headers = { apikey: key, authorization: `Bearer ${key}` };
  let same = 0;
  for (const file of files) {
    const body = readFileSync(file.path);
    const type = TYPES[file.name.split('.').pop().toLowerCase()] ?? 'application/octet-stream';
    const sent = await fetch(address(url, file), {
      method: 'POST', headers: { ...headers, 'content-type': type, 'x-upsert': 'true' }, body,
    });
    // The name of a file holds the id of a person, so it is not printed.
    if (!sent.ok) throw new Error(`${file.bucket}: Storage answered ${sent.status} to an upload.`);
    const back = await fetch(address(url, file), { headers });
    if (back.ok && Buffer.from(await back.arrayBuffer()).equals(body)) same++;
  }
  return same;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const { SUPABASE_URL: url, SUPABASE_SERVICE_ROLE_KEY: key } = process.env;
  const folder = process.argv[2];
  if (!url || !key || !folder) {
    console.error('Usage: SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... node tools/backup/restore_photos.mjs <folder>');
    process.exit(1);
  }
  const files = listFiles(folder);
  const same = await restorePhotos(url.replace(/\/$/, ''), key, files);
  console.log(`${same} of ${files.length} files restored.`);
  if (same !== files.length) process.exitCode = 1;
}
