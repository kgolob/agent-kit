import { existsSync, readFileSync } from 'node:fs';
import { STAMP, uiFingerprint } from './ui-fingerprint.mjs';

const input = JSON.parse(readFileSync(0, 'utf8') || '{}');
const checked = existsSync(STAMP) && readFileSync(STAMP, 'utf8') === uiFingerprint();

if (!input.stop_hook_active && !checked) {
  process.stderr.write(
    'UI files changed since the last passing UI check. Before reporting a feature as done, run `npm run ui:check`, ' +
      'fix what it finds, and have the ui-reviewer agent look at the screenshots. ' +
      'If the feature is not finished yet, or you are only answering a question, say so and stop.\n',
  );
  process.exit(2);
}
