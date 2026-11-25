import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { STAMP, uiFingerprint } from './ui-fingerprint.mjs';

const WARNED = join(dirname(STAMP), 'warned');
const input = JSON.parse(readFileSync(0, 'utf8') || '{}');
const fingerprint = uiFingerprint();
const read = (file) => (existsSync(file) ? readFileSync(file, 'utf8') : '');
const checked = read(STAMP) === fingerprint;
const fromHook = typeof input.hook_event_name === 'string';
const alreadyWarned = fromHook && read(WARNED) === fingerprint;

if (!input.stop_hook_active && !checked && !alreadyWarned) {
  if (fromHook) {
    mkdirSync(dirname(WARNED), { recursive: true });
    writeFileSync(WARNED, fingerprint);
  }
  process.stderr.write(
    'UI files changed since the last passing UI check. Before reporting a feature as done, run `npm run ui:check`, ' +
      'fix what it finds, and have the ui-reviewer agent look at the screenshots. ' +
      'If the feature is not finished yet, or you are only answering a question, say so and stop.\n',
  );
  process.exit(2);
}
