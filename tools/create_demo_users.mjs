#!/usr/bin/env node
// Creates the five DEMO accounts of supabase/seed/demo_seed.sql in one go (Build 0.8), already confirmed,
// so the demo project can be prepared without clicking through the dashboard.
//
//   SUPABASE_URL=https://<demo-ref>.supabase.co \
//   SUPABASE_SERVICE_ROLE_KEY=<service role key, from the dashboard; never commit it> \
//   DEMO_PASSWORD=<one password for all five, at least 10 characters> \
//   node tools/create_demo_users.mjs
//
// Then run supabase/seed/demo_seed.sql and supabase/seed/demo_scenario.sql in the SQL editor.
// Node 18 or newer (built-in fetch). Only for the DEMO project: it refuses a URL that is not https and
// it never prints the key. Accounts that already exist are left as they are.
const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
const key = process.env.SUPABASE_SERVICE_ROLE_KEY || '';
const password = process.env.DEMO_PASSWORD || '';

const accounts = [
  ['admin@sapati.test', 'Sapati Admin'],
  ['renter1@sapati.test', 'Prasanta Shrestha'],
  ['renter2@sapati.test', 'Aayush Karki'],
  ['renter3@sapati.test', 'Sita Maharjan'],
  ['borrower@sapati.test', 'Bikash Thapa'],
];

function fail(message) {
  console.error(message);
  process.exit(1);
}

if (!url.startsWith('https://')) fail('SUPABASE_URL must be the https URL of the demo project.');
if (key.length < 20) fail('SUPABASE_SERVICE_ROLE_KEY is missing.');
if (password.length < 10) fail('DEMO_PASSWORD must have at least 10 characters.');

const headers = {
  apikey: key,
  Authorization: `Bearer ${key}`,
  'Content-Type': 'application/json',
};

let created = 0;
for (const [email, name] of accounts) {
  const response = await fetch(`${url}/auth/v1/admin/users`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      email,
      password,
      email_confirm: true,
      user_metadata: { display_name: name },
    }),
  });
  if (response.ok) {
    created += 1;
    console.log(`created  ${email}`);
    continue;
  }
  const body = await response.text();
  if (response.status === 422 || /already|exists|registered/i.test(body)) {
    console.log(`exists   ${email}`);
    continue;
  }
  fail(`failed   ${email}: HTTP ${response.status} ${body.slice(0, 200)}`);
}
console.log(`${created} account(s) created. Next: demo_seed.sql, then demo_scenario.sql in the SQL editor.`);
