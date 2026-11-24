import { spawn } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { chromium } from 'playwright-core';
import { ROOT, STAMP, uiFingerprint } from './ui-fingerprint.mjs';

const PORT = Number(process.env.UI_CHECK_PORT ?? 5189);
const URL = `http://localhost:${PORT}`;
const REPORT = join(ROOT, 'ui-check-report');
const CHROME = process.env.CHROME_PATH ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const ONLY = process.env.UI_CHECK_SETUPS?.split(',');

const SETUPS = [
  { name: '360-light', width: 360, height: 740, colorScheme: 'light', touch: true, dpr: 2 },
  { name: '390-dark', width: 390, height: 844, colorScheme: 'dark', touch: true, dpr: 2 },
  { name: '768-light', width: 768, height: 1024, colorScheme: 'light', touch: true },
  { name: '1366-dark', width: 1366, height: 768, colorScheme: 'dark' },
].filter((s) => !ONLY || ONLY.some((part) => s.name.includes(part)));

// Every screen and state the game can show. A new screen or state is added here in the same change.
// `go` brings a freshly loaded page into that state (e.g. through a dev-only test hook such as `window.__app.dispatch`); `main` names the element that must be fully visible
// without scrolling (the board, the shop's buy button, ...).
const SCREENS = [{ name: 'home', go: async () => {}, main: 'h1' }];

function checkLayout(main) {
  const problems = [];
  const doc = document.documentElement;
  if (doc.scrollWidth > doc.clientWidth + 1) problems.push(`sideways scrolling (${doc.scrollWidth} > ${doc.clientWidth})`);
  for (const el of document.querySelectorAll('button, a, [role="button"], input, select')) {
    const r = el.getBoundingClientRect();
    if (r.width && (r.width < 44 || r.height < 44)) {
      problems.push(`tap target under 44 px: ${el.outerHTML.slice(0, 80)} (${Math.round(r.width)}×${Math.round(r.height)})`);
    }
  }
  for (const el of document.querySelectorAll('body *')) {
    if (el.scrollWidth > el.clientWidth + 1 && getComputedStyle(el).overflowX === 'visible' && el.clientWidth) {
      problems.push(`content wider than its box: ${el.tagName.toLowerCase()}.${el.className}`);
    }
  }
  for (const canvas of document.querySelectorAll('canvas')) {
    const r = canvas.getBoundingClientRect();
    const want = [Math.round(r.width * devicePixelRatio), Math.round(r.height * devicePixelRatio)];
    if (Math.abs(canvas.width - want[0]) > 2 || Math.abs(canvas.height - want[1]) > 2) {
      problems.push(`blurry canvas: backing ${canvas.width}×${canvas.height}, needs ${want[0]}×${want[1]} at ratio ${devicePixelRatio}`);
    }
  }
  const target = main && document.querySelector(main);
  if (main && !target) problems.push(`main element ${main} missing`);
  if (target) {
    const r = target.getBoundingClientRect();
    if (r.bottom > innerHeight + 1 || r.right > innerWidth + 1) problems.push(`main element ${main} not fully visible without scrolling`);
  }
  return problems;
}

async function waitForServer() {
  for (let i = 0; i < 100; i++) {
    try {
      if ((await fetch(URL)).ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error(`dev server did not start on ${URL}`);
}

const server = spawn('npx', ['vite', '--port', String(PORT), '--strictPort'], { cwd: ROOT, stdio: 'ignore' });
const lines = ['# UI check', ''];
let failures = 0;
try {
  await waitForServer();
  rmSync(REPORT, { recursive: true, force: true });
  const browser = await chromium.launch({ executablePath: CHROME });
  for (const setup of SETUPS) {
    const context = await browser.newContext({
      viewport: { width: setup.width, height: setup.height },
      colorScheme: setup.colorScheme,
      hasTouch: Boolean(setup.touch),
      isMobile: Boolean(setup.touch),
      deviceScaleFactor: setup.dpr ?? 1,
    });
    mkdirSync(join(REPORT, setup.name), { recursive: true });
    for (const screen of SCREENS) {
      const page = await context.newPage();
      const errors = [];
      page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
      page.on('pageerror', (e) => errors.push(e.message));
      await page.goto(URL);
      await screen.go(page);
      await page.waitForTimeout(200);
      const problems = [...(await page.evaluate(checkLayout, screen.main)), ...errors.map((e) => `console error: ${e}`)];
      await page.screenshot({ path: join(REPORT, setup.name, `${screen.name}.png`), fullPage: true });
      failures += problems.length;
      lines.push(`## ${setup.name} / ${screen.name}`, ...(problems.length ? problems.map((p) => `- ${p}`) : ['ok']), '');
      await page.close();
    }
    await context.close();
  }
  await browser.close();
} finally {
  server.kill();
}

mkdirSync(REPORT, { recursive: true });
writeFileSync(join(REPORT, 'report.md'), lines.join('\n'));
if (failures) {
  console.log(lines.join('\n'));
  console.log(`UI check FAILED: ${failures} problem(s). Screenshots in ui-check-report/.`);
  process.exit(1);
}
if (!ONLY) writeFileSync(STAMP, uiFingerprint());
console.log(`UI check passed: ${SCREENS.length} screen(s) in ${SETUPS.length} setup(s). Screenshots in ui-check-report/.`);
