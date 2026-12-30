// Runs extras.sql on the database of the DB_URL variable and writes the result to a file:
//
//   DB_URL=postgresql://... node tools/backup/extras.mjs backup/extras.sql
//
// Given an address whose password has special characters, psql takes a part of the password for the host name and prints it.
// The log of the backup is public, so the parts are passed separately here and an error never shows the password.
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

/** The variables psql reads, from an address. The password may hold any character, encoded or not. */
export function connection(address) {
  const parts = address.trim().match(/^postgres(?:ql)?:\/\/([^:/@]+):(.*)@([^@:/?#]+)(?::(\d+))?\/([^/?#]+)/s);
  // The address itself is never part of a message.
  if (!parts) throw new Error('DB_URL is not a full address: postgresql://user:password@host:port/database');
  const [, user, password, host, port = '5432', database] = parts;
  let plain = password;
  try {
    plain = decodeURIComponent(password);
  } catch {
    // A "%" that encodes nothing: the password was pasted as it is.
  }
  return { PGUSER: decodeURIComponent(user), PGPASSWORD: plain, PGHOST: host, PGPORT: port, PGDATABASE: database };
}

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
