import { createHash } from 'node:crypto';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

export const ROOT = new URL('..', import.meta.url).pathname;
export const STAMP = join(ROOT, 'ui-check-report', 'passed');
// The files whose change makes the last UI check stale. Adjust to the project's layout.
export const WATCHED = ['index.html', 'src/styles.css', 'src/ui', 'public', 'scripts/ui-check.mjs'];

function files(path) {
  if (!existsSync(path)) return [];
  if (statSync(path).isFile()) return [path];
  return readdirSync(path).sort().flatMap((name) => files(join(path, name)));
}

export function uiFingerprint() {
  const hash = createHash('sha256');
  for (const file of WATCHED.flatMap((p) => files(join(ROOT, p))).filter((f) => !/\.test\.tsx?$/.test(f))) {
    hash.update(relative(ROOT, file));
    hash.update(readFileSync(file));
  }
  return hash.digest('hex');
}
