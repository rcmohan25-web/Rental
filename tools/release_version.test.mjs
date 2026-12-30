import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { check, inShort, releaseText } from './release_version.mjs';

const good = {
  'apps/mobile/pubspec.yaml': 'name: a\nversion: 2.3.4+9\n',
  'apps/admin_web/pubspec.yaml': 'name: b\nversion: 2.3.4+9\n',
  'apps/mobile/lib/config/app_env.dart': "String.fromEnvironment('APP_VERSION', defaultValue: '2.3.4+9');",
  'apps/admin_web/lib/config/app_env.dart': "String.fromEnvironment('APP_VERSION',\n defaultValue: '2.3.4+9');",
  'CHANGELOG.md': '# Changelog\n\n## 2.3.40 (x)\n### In short\nwrong\n\n## 2.3.4 (1 Jan)\n\n### In short\n- One.\n\n### Added\n- Two.\n',
};
const read = (changes = {}) => (file) => ({ ...good, ...changes })[file];

test('this repository is ready for a release', () => {
  const { problems } = check((file) => readFileSync(new URL(`../${file}`, import.meta.url), 'utf8'));
  assert.deepEqual(problems, []);
});

test('takes only the short part of the right version', () => {
  assert.equal(check(read(), 'v2.3.4').notes, '- One.');
  assert.deepEqual(check(read(), 'v2.3.4').problems, []);
  assert.equal(inShort(good['CHANGELOG.md'], '9.9.9'), null);
});

test('finds every version that was forgotten', () => {
  for (const file of Object.keys(good).slice(1, 4)) {
    const { problems } = check(read({ [file]: good[file].replace('2.3.4+9', '2.3.3+8') }));
    assert.equal(problems.length, 1, file);
    assert.match(problems[0], /2\.3\.3\+8/);
  }
});

test('refuses a wrong tag, a version without a build number and missing notes', () => {
  assert.match(check(read(), 'v2.3.5').problems[0], /tag v2\.3\.5/);
  assert.match(check(read({ 'apps/mobile/pubspec.yaml': 'version: 2.3.4\n' })).problems[0], /1\.1\.0\+2/);
  assert.match(check(read({ 'CHANGELOG.md': '## 2.3.4\n### Added\n- x\n' })).problems[0], /In short/);
});

test('the release text names the files of this version', () => {
  const text = releaseText('2.3.4+9', '- One.');
  assert.match(text, /^- One\./);
  assert.match(text, /rental-2\.3\.4-arm64-v8a\.apk/);
  assert.match(text, /test mode/);
});
