// Gives a hosted Supabase project the sign-in settings of supabase/config.toml: e-mail confirmation, codes instead of
// links in the e-mails, an 8-character minimum password and authenticator apps for admins.
//
//   SUPABASE_ACCESS_TOKEN=sbp_... node tools/setup_auth.mjs dev|demo|prod            shows what would change
//   SUPABASE_ACCESS_TOKEN=sbp_... node tools/setup_auth.mjs dev|demo|prod --apply    changes it
//
// prod needs its project ref too: SUPABASE_PROD_REF=...
// Create the token at https://supabase.com/dashboard/account/tokens and delete it there afterwards. It is not saved.
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const REFS = {
  dev: 'hrvquqybchldsdhxyoxl', // rental-dev
  demo: 'ukubtacjfwuqlvmuugjd', // rental-demo
  prod: process.env.SUPABASE_PROD_REF, // rental-prod, see docs/operations/production-setup.md
};

const supabaseFolder = new URL('../supabase/', import.meta.url);

/** The settings every project must have. Subjects and texts come from supabase/, so there is one copy of them. */
export function wantedSettings() {
  const toml = readFileSync(new URL('config.toml', supabaseFolder), 'utf8');
  const email = (section) => {
    const block = toml.split(`[auth.email.${section}]\n`)[1]?.split('\n[')[0];
    const value = (key) => block?.match(new RegExp(`^${key} = "(.*)"$`, 'm'))?.[1];
    const subject = value('subject');
    const path = value('content_path')?.replace('./supabase/', '');
    if (!subject || !path) throw new Error(`[auth.email.${section}] is incomplete in supabase/config.toml`);
    return { subject, content: readFileSync(new URL(path, supabaseFolder), 'utf8') };
  };

  const settings = {
    mailer_autoconfirm: false, // false = the address must be confirmed
    mailer_secure_email_change_enabled: true, // a change needs both addresses
    mailer_otp_exp: 3600,
    mailer_otp_length: 6,
    password_min_length: 8,
    mfa_totp_enroll_enabled: true, // authenticator apps, for the second step of admins
    mfa_totp_verify_enabled: true,
  };
  for (const name of ['confirmation', 'recovery', 'email_change']) {
    const { subject, content } = email(`template.${name}`);
    settings[`mailer_subjects_${name}`] = subject;
    settings[`mailer_templates_${name}_content`] = content;
  }
  for (const name of ['password_changed', 'email_changed']) {
    const { subject, content } = email(`notification.${name}`);
    settings[`mailer_notifications_${name}_enabled`] = true;
    settings[`mailer_subjects_${name}_notification`] = subject;
    settings[`mailer_templates_${name}_notification_content`] = content;
  }
  return settings;
}

/** What has to change on a project whose settings are [current]. Throws when changing them would lock people out. */
export function changes(current, wanted) {
  if (!current.smtp_host) {
    throw new Error(
      'This project has no custom SMTP. Supabase\'s own mail server only writes to your team, so new users would ' +
        'never get their code. Do step 5 of docs/operations/push-and-email.md first.',
    );
  }
  const unknown = Object.keys(wanted).filter((key) => !(key in current));
  if (unknown.length) throw new Error(`Supabase does not know these settings any more: ${unknown.join(', ')}`);
  return Object.fromEntries(Object.entries(wanted).filter(([key, value]) => current[key] !== value));
}

async function main() {
  const [name, flag] = process.argv.slice(2);
  const ref = REFS[name];
  const token = process.env.SUPABASE_ACCESS_TOKEN;
  if (name === 'prod' && !ref) throw new Error('Set SUPABASE_PROD_REF to the project ref of rental-prod.');
  if (!ref || (flag && flag !== '--apply')) throw new Error('Usage: node tools/setup_auth.mjs dev|demo|prod [--apply]');
  if (!token) throw new Error('Set SUPABASE_ACCESS_TOKEN (https://supabase.com/dashboard/account/tokens).');

  const call = async (method, body) => {
    const response = await fetch(`https://api.supabase.com/v1/projects/${ref}/config/auth`, {
      method,
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: body && JSON.stringify(body),
    });
    if (!response.ok) throw new Error(`Supabase answered ${response.status}: ${await response.text()}`);
    return response.json();
  };

  const wanted = wantedSettings();
  const current = await call('GET');
  const todo = changes(current, wanted);
  const keys = Object.keys(todo);
  if (!keys.length) return console.log(`rental-${name}: nothing to change.`);

  const short = (value) => String(value).replace(/\s+/g, ' ').slice(0, 60);
  for (const key of keys) console.log(`${key}\n    now:  ${short(current[key])}\n    new:  ${short(todo[key])}`);
  if (flag !== '--apply') return console.log(`\nNothing was changed. Add --apply to change rental-${name}.`);

  await call('PATCH', todo);
  const left = Object.keys(changes(await call('GET'), wanted));
  if (left.length) throw new Error(`Supabase did not keep: ${left.join(', ')}`);
  console.log(`\nrental-${name} now has these settings.`);
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
