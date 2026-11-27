---
name: quality-gates
description: How to make a project's rules mechanical and keep quality from drifting — one gate command (lint with size and import rules, format check, typecheck, tests with coverage) run by a pre-commit hook and by CI on every push, plus rules for error handling and logging, user-facing text and translation, performance budgets, dependency hygiene and mutation testing. Use when setting up a new project, adding a tool to the gate, turning a repeated review finding into a rule, and before a release.
---

# Quality gates

A rule that only an agent or a reviewer remembers will be broken. Every rule a tool can check goes into **one gate command** that the pre-commit hook and CI both run, so it holds no matter which person or AI wrote the code. Reviews then spend their time on what tools cannot see. The project's `AGENTS.md` names the actual commands (Project profile).

**Read only what you need.** Sections are independent: open the one for the task at hand by its heading (gate, errors, text, budgets, dependencies, mutation testing), the new-project checklist at the end when setting one up, and `references/` only for a concrete recipe.

## 1. The gate

One command (e.g. `npm run check`, `make check`, `just check`) runs, cheapest first:

1. **Lint** — correctness rules plus the project's **size limits** (function length, parameters, nesting, complexity, file length; tests exempt from length) and **import rules** (one rule per layer boundary from `AGENTS.md` → Structure).
2. **Format check** — the formatter in check mode; a separate `format` command fixes.
3. **Typecheck** — strict.
4. **Tests with coverage thresholds** — 100 % for pure logic.

**Quiet output.** AI agents read every line the gate prints, on every run. On success the gate prints one summary per step; details go to files (coverage: summary on the console, the per-file table to a file such as `coverage/coverage.txt`); failures stay fully visible.

A fast variant without coverage runs in the **pre-commit hook**. **CI** runs the full gate, the build, the budget check and a dependency audit on every push and pull request.

Rules of use: never bypass the hook (`--no-verify`) or weaken a rule to get green — fix the code or ask the owner to change the rule. A justified exception is one line, at the spot, naming the rule and the reason (`// oxlint-disable-next-line max-params -- mirrors the Web Audio API`), never a file-wide disable. **A finding that review reports twice becomes a lint rule.**

Recipes per stack: `references/recipes.md`.

## 2. Errors and logging

- Expected failures are values in core logic (result types); exceptions are for programmer errors and the edges of the system.
- Never swallow an error: no empty `catch`, no catch that logs and carries on as if it worked. Handle it, report it to the user, or let it reach the top-level handler.
- One top-level handler per entry point (UI error boundary, request middleware, CLI main) turns unexpected errors into a friendly message and a log entry.
- Logging through one small module, never raw print/console calls in application code (lint enforces it). Levels: errors always; info and debug off in production unless asked. Never log secrets or personal data.
- Stored data that cannot be read is kept aside, never silently deleted, and the user is told.
- Messages shown to users are short, in their language, and say what to do next.

## 3. Text and translation

- Every user-facing text lives in locale files from the first screen on (`locales/<lang>.json` or the stack's standard) — no string literals in UI or logic. English first; more languages need no code changes.
- Numbers, money, dates and plurals use the platform's formatting (`Intl` on the web, the framework's i18n elsewhere).
- A test checks that every key used exists in every locale file and no key is unused.

## 4. Performance budgets

- **Size:** a budget file with limits for what users download (initial JS, total JS, CSS for the web; binary or package size elsewhere) and a script that fails CI when a build is over. Heavy libraries load where they are needed, not on the first screen.
- **Runtime:** a stated target for what matters to users (frames per second during animation, time to first interaction, response time per request), measured by the verifier under realistic constraints (CPU throttling, a mid-range phone profile, production build).
- Raising a budget is the owner's decision, recorded in the decisions folder.

## 5. Dependencies

- The lockfile is committed; CI installs exactly from it (`npm ci`, `uv sync --frozen`, …).
- Ask before adding a dependency; prefer the platform and existing ones; check maintenance, size, licence and install scripts first.
- Automated update pull requests (Dependabot or Renovate), grouped, monthly. A dependency audit in CI fails on high-severity findings in shipped code.

## 6. Test quality: mutation testing

Coverage says code ran, not that a test would notice a bug. Mutation testing changes the code in small ways and checks that a test fails each time.

- Run it on pure logic at the end of every milestone and after larger rule changes — not in the per-commit gate (too slow).
- A score below the break threshold (default 80 %) fails; every surviving mutant is killed with a better test or explained as equivalent.

## Checklist for a new project

- [ ] Gate command with lint (size + import rules), format check, typecheck, tests + coverage thresholds
- [ ] Pre-commit hook running the fast gate, activated on install
- [ ] CI: gate, build, budget, audit on every push and pull request
- [ ] Automated dependency updates
- [ ] Budget file and check script; runtime target written in `AGENTS.md`
- [ ] Locale files and the key-coverage test before the first screen
- [ ] Logging module, top-level error handler
- [ ] Mutation testing configured for pure logic
- [ ] Project profile in `AGENTS.md` lists every command
