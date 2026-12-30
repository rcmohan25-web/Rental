// The version of a release in one place: checks that the apps and CHANGELOG.md agree, and writes the release text.
//
//   node tools/release_version.mjs                         checks, prints the version
//   node tools/release_version.mjs --tag v1.1.0            also checks the tag
//   node tools/release_version.mjs --notes notes.md        also writes the text for the GitHub release
import { readFileSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const FILES = {
  mobile: 'apps/mobile/pubspec.yaml',
  admin: 'apps/admin_web/pubspec.yaml',
  mobileDefault: 'apps/mobile/lib/config/app_env.dart',
  adminDefault: 'apps/admin_web/lib/config/app_env.dart',
  changelog: 'CHANGELOG.md',
};

/** The section "### In short" of [version] (without the build number) in the changelog, or null. */
export function inShort(changelog, version) {
  const section = changelog.split(/^## /m).find((s) => s.startsWith(`${version} `) || s.startsWith(`${version}\n`));
  const part = section?.split(/^### /m).find((s) => s.startsWith('In short\n'));
  return part?.slice('In short\n'.length).trim() || null;
}

/** Everything that stops a release. [read] gives the text of a file of the repository. */
export function check(read, tag) {
  const pubspec = (file) => read(file).match(/^version: (\S+)$/m)?.[1];
  const fallback = (file) => read(file).match(/'APP_VERSION',\s*defaultValue: '([^']+)'/)?.[1];
  const version = pubspec(FILES.mobile);
  const problems = [];
  if (!/^\d+\.\d+\.\d+\+\d+$/.test(version ?? '')) {
    return { version, problems: [`${FILES.mobile} needs a version like 1.1.0+2, found ${version}`] };
  }
  for (const [file, found] of [
    [FILES.admin, pubspec(FILES.admin)],
    [FILES.mobileDefault, fallback(FILES.mobileDefault)],
    [FILES.adminDefault, fallback(FILES.adminDefault)],
  ]) {
    if (found !== version) problems.push(`${file} says ${found}, ${FILES.mobile} says ${version}`);
  }
  const short = version.split('+')[0];
  const notes = inShort(read(FILES.changelog), short);
  if (!notes) problems.push(`${FILES.changelog} has no section "## ${short}" with a part "### In short"`);
  if (tag && tag !== `v${short}`) problems.push(`the tag ${tag} differs from the version ${short}`);
  return { version, notes, problems };
}

/** The text of the GitHub release. */
export function releaseText(version, notes) {
  const short = version.split('+')[0];
  return `${notes}

### Which file
- Nearly every phone of the last ten years: \`rental-${short}-arm64-v8a.apk\`.
- If that one does not install: \`rental-${short}.apk\`, for every phone.
- To update, take the same kind of file as last time. Android refuses to go from the first kind to the second.

Compare the file with \`SHA256SUMS.txt\`. The \`.aab\` is for Google Play only.

### What to know
QR payments and IDs are checked by a person. eSewa runs in **test mode**: no real money. There is no escrow or insurance, and no
lawyer has approved the terms yet. Everything that changed: \`CHANGELOG.md\`.
`;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const option = (name) => {
    const at = process.argv.indexOf(name);
    return at < 0 ? undefined : process.argv[at + 1];
  };
  const root = new URL('../', import.meta.url);
  const { version, notes, problems } = check((file) => readFileSync(new URL(file, root), 'utf8'), option('--tag'));
  for (const problem of problems) console.error(`::error::${problem}`);
  if (problems.length > 0) process.exit(1);
  const file = option('--notes');
  if (file) writeFileSync(file, releaseText(version, notes));
  console.log(version);
}
