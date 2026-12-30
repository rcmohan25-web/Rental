// Runs extras.sql on the database of the DB_URL variable and writes the result to a file:
//
//   DB_URL=postgresql://... node tools/backup/extras.mjs backup/extras.sql
//
// Given an address whose password has special characters, psql takes a part of the password for the host name and prints it.
// The log of the backup is public, so the parts are passed separately here and an error never shows the password.
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

import { connection } from './db_address.mjs';

/** Whether [text] holds no part of the password. */
export const isSafe = (text, password) => password.split(/[@:/?#\s]+/).every((part) => part.length < 3 || !text.includes(part));

function main() {
  const { DB_URL, ...env } = process.env;
  const variables = connection(DB_URL ?? '');
  const { status, stderr, error } = spawnSync('psql', ['-X', '-q', '-At', '-v', 'ON_ERROR_STOP=1',
    '-f', fileURLToPath(new URL('extras.sql', import.meta.url)), '-o', process.argv[2]],
  { env: { ...env, ...variables }, encoding: 'utf8' });
  if (error) throw new Error(`psql did not start (${error.code}).`);
  if (status) throw new Error(isSafe(stderr, variables.PGPASSWORD) ? stderr.trim() : 'psql failed. Its message is hidden, because it holds a part of the password.');
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  try {
    if (!process.argv[2]) throw new Error('Usage: DB_URL=... node tools/backup/extras.mjs <file>');
    main();
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
