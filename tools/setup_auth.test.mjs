// node --test tools/setup_auth.test.mjs
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { changes, wantedSettings } from './setup_auth.mjs';

const wanted = wantedSettings();

test('every e-mail that needs an answer carries the code and no link', () => {
  for (const name of ['confirmation', 'recovery', 'email_change']) {
    const html = wanted[`mailer_templates_${name}_content`];
    assert.match(html, /\{\{ \.Token \}\}/, name);
    assert.doesNotMatch(html, /ConfirmationURL|href=/, name);
    assert.ok(wanted[`mailer_subjects_${name}`], name);
  }
});

test('confirmation is on and passwords have at least 8 characters', () => {
  assert.equal(wanted.mailer_autoconfirm, false);
  assert.ok(wanted.password_min_length >= 8);
});

test('authenticator apps are on, for the second step of admins', () => {
  assert.equal(wanted.mfa_totp_enroll_enabled, true);
  assert.equal(wanted.mfa_totp_verify_enabled, true);
});

const current = (over = {}) => ({
  ...Object.fromEntries(Object.keys(wanted).map((k) => [k, null])),
  smtp_host: 'smtp.gmail.com',
  ...over,
});

test('only settings that differ are sent', () => {
  assert.deepEqual(changes({ ...wanted, smtp_host: 'x' }, wanted), {});
  assert.deepEqual(
    changes({ ...wanted, smtp_host: 'x', password_min_length: 6 }, wanted),
    { password_min_length: 8 },
  );
});

test('a project without its own mail server is refused', () => {
  assert.throws(() => changes(current({ smtp_host: null }), wanted), /SMTP/);
});

test('a setting the project does not know is refused', () => {
  const old = current();
  delete old.mailer_autoconfirm;
  assert.throws(() => changes(old, wanted), /mailer_autoconfirm/);
});
