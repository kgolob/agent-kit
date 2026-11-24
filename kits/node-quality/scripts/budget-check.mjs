import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';

const ROOT = new URL('..', import.meta.url).pathname;
const DIST = join(ROOT, 'dist');
const budgets = JSON.parse(readFileSync(join(ROOT, 'budgets.json'), 'utf8'));

if (!existsSync(DIST)) {
  console.error('No dist/ — run `npm run build` first.');
  process.exit(1);
}

const gzipKb = (file) => gzipSync(readFileSync(join(DIST, file))).length / 1024;
const assets = readdirSync(join(DIST, 'assets')).map((name) => `assets/${name}`);
const html = readFileSync(join(DIST, 'index.html'), 'utf8');
const initial = assets.filter((file) => file.endsWith('.js') && html.includes(file));
const sum = (files) => files.reduce((total, file) => total + gzipKb(file), 0);

const measured = {
  initialJsGzipKb: sum(initial),
  totalJsGzipKb: sum(assets.filter((file) => file.endsWith('.js'))),
  totalCssGzipKb: sum(assets.filter((file) => file.endsWith('.css'))),
};

const over = Object.entries(budgets).filter(([key, limit]) => measured[key] > limit);
for (const [key, value] of Object.entries(measured)) {
  console.log(`${key.padEnd(16)} ${value.toFixed(1).padStart(7)} KB of ${budgets[key]} KB`);
}
if (over.length) {
  console.error(`Over budget: ${over.map(([key]) => key).join(', ')}`);
  process.exit(1);
}
