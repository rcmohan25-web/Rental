// Makes the database address of a secret safe to use in a workflow with a public log. It must be the first step that touches
// the address: tools print it, password included, when they cannot read it.
//
//   DB_URL=... node tools/backup/db_address.mjs       tells GitHub to hide the password and every part of it in the log, checks
//                                                     the address, and passes it on, well written, as DB_URL to the next steps
import { appendFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const HELP = 'SUPABASE_DB_URL';

/** The variables psql reads, from an address. The password may hold any character, encoded or not. */
export function connection(address) {
  const parts = address.trim().match(/^postgres(?:ql)?:\/\/([^:/@]+):(.*)@([^@:/?#]+)(?::(\d+))?\/([^/?#]+)/s);
  // The address itself is never part of a message.
  if (!parts) throw new Error(`${HELP} is not a full address: postgresql://user:password@host:port/database`);
  const [, user, password, host, port = '5432', database] = parts;
  if (/^\[|\]$/.test(password)) throw new Error(`${HELP}: the password is still in the square brackets of the template. Remove them.`);
  let plain = password;
  try {
    plain = decodeURIComponent(password);
  } catch {
    // A "%" that encodes nothing: the password was pasted as it is.
  }
  return { PGUSER: decodeURIComponent(user), PGPASSWORD: plain, PGHOST: host, PGPORT: port, PGDATABASE: database };
}

/** The same address with every special character encoded, which all tools can read. */
export function wellWritten({ PGUSER, PGPASSWORD, PGHOST, PGPORT, PGDATABASE }) {
  return `postgresql://${encodeURIComponent(PGUSER)}:${encodeURIComponent(PGPASSWORD)}@${PGHOST}:${PGPORT}/${PGDATABASE}`;
}

/** Everything the log must hide: what stands where a password may be, encoded and not, and its long parts. */
export function toHide(address) {
  // From the first ":" after the user to the last "@"; without them, the whole text.
  const raw = address.trim().match(/^[a-z]+:\/\/[^:]*:(.*)@/s)?.[1] ?? address.trim();
  let plain = raw;
  try {
    plain = decodeURIComponent(raw);
  } catch {
    // Not encoded.
  }
  const whole = [address.trim(), raw, plain, encodeURIComponent(plain), raw.replace(/^\[|\]$/g, '')].filter(Boolean);
  // Only long parts: hiding a short word, such as the name of the project, everywhere would show that it is in the password.
  const parts = [...raw.split(/[^A-Za-z0-9]+/), ...plain.split(/[@:/?#[\]\s]+/)].filter((part) => part.length >= 8);
  return [...new Set([...whole, ...parts])].filter((text) => !text.includes('\n'));
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const address = process.env.DB_URL ?? '';
  try {
    // GitHub reads these lines and does not show what they hide.
    for (const text of toHide(address)) console.log(`::add-mask::${text.replaceAll('%', '%25').replaceAll('\r', '%0D')}`);
    const good = wellWritten(connection(address));
    console.log(`::add-mask::${good.replaceAll('%', '%25')}`);
    appendFileSync(process.env.GITHUB_ENV, `DB_URL=${good}\n`);
    console.log('The database address is usable.');
  } catch (error) {
    console.log(`::error::${error.message}`);
    process.exitCode = 1;
  }
}
