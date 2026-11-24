# Recipes per stack

## TypeScript / JavaScript (Node, web)

The agent-kit `node-quality` kit installs most of this (`agent-kit install <repo> --kit node-quality`).

- **Lint:** oxlint with `--type-aware` (oxlint-tsgolint) — fast, and works with TypeScript 7, which typescript-eslint and other tools built on the TypeScript JS API do not support yet. ESLint + typescript-eslint is fine on TypeScript ≤ 6.
  - Size: `max-lines` (300), `max-lines-per-function` (40), `max-params` (3), `max-depth` (3), `complexity` (10); off for tests.
  - Import rules: one `overrides` entry per layer with `no-restricted-imports` patterns, e.g. pure logic may not import `react`, `**/ui/**`, `**/storage/**`. `import/no-cycle` against circular imports.
  - Errors: `no-console`, `no-empty`, `typescript/no-floating-promises`, `typescript/no-misused-promises`.
  - **oxlint traps** (verified with oxlint 1.95): overrides for the same files *replace* each other instead of merging, so each override must list every ban for its files; a `!` exception in one pattern group of `no-restricted-imports` re-allows matches in *all* groups of that rule; `*` also matches `..`; `**/x/*` covers one level only. Hand-written boundary overrides drift — describe the boundaries once as data, generate the overrides from it, and keep a **boundary test** in the gate: a table of must-fail and must-pass imports written to throwaway files and linted, so no config change can silently reopen a leak.
- **Format:** Prettier (`prettier --check .` in the gate). Ignore generated role and skill files.
- **Typecheck:** `tsc --noEmit` with `strict`, `noUncheckedIndexedAccess`.
- **Tests:** Vitest with `coverage.thresholds` per folder (100 % for pure logic).
- **Hook:** `.githooks/pre-commit` running `npm run check:fast`; `"prepare": "git config core.hooksPath .githooks || true"` activates it on `npm install`.
- **CI:** GitHub Actions — `npm ci`, `npm run check`, `npm run build`, `npm run budget`, `npm audit --audit-level=high --omit=dev`.
- **Budgets:** `budgets.json` + `scripts/budget-check.mjs` (gzip sizes of `dist/assets`, initial = referenced by `index.html`).
- **Mutation:** Stryker with the Vitest runner; `mutate` limited to pure logic. With TypeScript 7 set `tsconfigFile` to a non-existent file — Stryker's tsconfig rewrite needs the TypeScript JS API (only matters if the tsconfig uses `extends` or project references).
- **i18n:** a typed `t(key, params)` over JSON locale files; `Intl.NumberFormat`, `Intl.DateTimeFormat`, `Intl.PluralRules`.
- **Dependencies:** Dependabot (`.github/dependabot.yml`), monthly, dev dependencies grouped.

## Python

- **Lint + format:** ruff (`ruff check`, `ruff format --check`); size rules `PLR0913` (arguments), `PLR0915` (statements), `C901` (complexity), `PLR1702` (nesting); `T20` against `print`; `BLE001`, `S110` against swallowed exceptions.
- **Import rules:** import-linter contracts (`layers`, `forbidden`) in `pyproject.toml`.
- **Typecheck:** mypy `--strict` or pyright strict.
- **Tests:** pytest + pytest-cov with `--cov-fail-under`, per package where needed.
- **Hook:** pre-commit framework or `.githooks/pre-commit` calling the fast gate.
- **CI:** GitHub Actions with `uv sync --frozen`, the gate, `pip-audit`.
- **Mutation:** mutmut or cosmic-ray on the domain package.
- **i18n:** gettext / Babel for user-facing text.

## Other stacks

Find the stack's equivalents for each line of the checklist in `SKILL.md`: a linter that can express size and import rules (or an architecture-test library such as ArchUnit for the JVM), a formatter with a check mode, a strict typechecker, coverage thresholds, a hook, CI, an audit, a mutation tool (PIT for the JVM, Stryker.NET, cargo-mutants for Rust, go-mutesting for Go).
