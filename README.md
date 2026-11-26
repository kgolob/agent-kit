# agent-kit

A neutral starter kit of software-development roles for AI coding agents, written once and usable in any repo and with any AI tool — games, apps, CLIs, services. Optional roles (game design, UI, art) are always installed and simply not called when a project does not need them.

**Guide:** [`docs/guide.md`](docs/guide.md) — every role with when it runs and what it returns, what runs automatically (hooks, gate, CI, audit) and when, every script and what it checks, and how token use stays low.

## Roles

| Role | Core/optional | Does |
|---|---|---|
| `planner` | core | Idea → product plan; feature → work-plan slices |
| `architect` | core | Stack decision for new projects; shape of features, layers, stored data |
| `implementer` | core | Test-first, slice by slice, commit per green slice |
| `reviewer` | core | Read-only diff review, two passes, unhandled cases first |
| `verifier` | core | Writes and runs the verification report, real runs included |
| `game-designer` | optional | Mechanics, balance, economy as testable rules; simulations |
| `ui-designer` | optional | Screen specs: layouts, states, interaction, accessibility |
| `ui-reviewer` | optional | Read-only review of UI-check screenshots |
| `art-director` | optional | Style guide, asset list, licences |
| `security-privacy` | optional | Read-only review: data, secrets, money, dependencies, legal flags |
| `release` | optional | Build, changelog, docs, deploy steps, smoke test |
| `token-auditor` | optional | Read-only token audit at setup and each milestone: ranked savings that keep quality |

## Workflow

Every project gets `template/AGENTS.md` as its own `AGENTS.md`. It defines how all roles work together:

- **Plan lightly:** `work-plan.md` holds one section per feature — context, decisions (dated, who decided) and **slices**: one behaviour or a rule with its edge cases, one commit each.
- **TDD, the fast way:** tests first for each slice (several at once is fine), see them fail for the right reason, simplest code, refactor while green (clean-code skill), gate green → commit. Red → fix before anything else; if the fix keeps growing, restore the slice and split it. No one-test-per-commit ceremony, no automatic revert-on-red.
- **What needs a test first:** every rule and calculation, stored data and migrations, every behaviour of a UI component. Styling and pure layout are covered by the UI check and the ui-reviewer instead.
- **Roles in order, scaled to the change:** plan → design (game, UI, art) → shape (architecture, security) → the owner answers open questions → build → review → UI review → verify → release. Review, UI check and verification run once per feature, not per slice.
- **Code rules:** pure logic apart from UI and storage (time and randomness passed in), versioned stored data with migrations, 100 % coverage for pure logic, strict types, no dead code, comments kept to a minimum — only what the code cannot say, never narration or change history, conventional commits, ask before adding dependencies.
- **Owner gates:** anything expensive to undo or that changes the product's identity is asked, never assumed; nothing is built on an open question.
- **Project specifics** (stack, commands, typical failure cases, how to run the app for real) go in the project's `AGENTS.md` → Project profile and Role notes, never in the role files.

## How it works across AI tools

- **One source per role:** `agents/<role>.md` — tool-neutral markdown with frontmatter (`name`, `description`, `role`, `capabilities: [read, write, shell, web]`, optional `cost: light | standard`).
- **Cost:** roles marked `cost: light` (verifier, ui-reviewer — they follow a written checklist) run on a cheaper model: Claude Code `model: sonnet`, Codex `model_reasoning_effort = "medium"`; roles marked `cost: standard` (implementer — the plan and the gate carry most of the judgement) keep the session's model in Claude Code and use `model_reasoning_effort = "medium"` in Codex; all others inherit the session's model at high effort.
- **Token audit:** `.agents/audit.py` (generated from `lib/audit.py`; `agent-kit audit [--strict]`) reports role models or effort that drifted from their tier, settings that override the tiers, always-loaded rules over 20 KB, a work plan over 300 lines or with finished sections, and docs over 40 KB (limits and the expected session models in `.agent-kit.json` → `audit`). A session-start hook (Claude Code and Codex) runs only its model checks and prints nothing when they pass. The `token-auditor` role (light) runs it at setup and each milestone wrap-up, measures where tokens went from the local session logs, and proposes ranked savings.
- **Context:** every generated role is told that `AGENTS.md` is already in its context (no second read), to read only the document sections its brief names, to cap unknown-size command output, not to re-read files, and to open screenshots only when a check needs eyes. Projects get `docs/checkpoint.md` for short sessions that resume cleanly; `docs/guide.md` → Session hygiene lists the host settings for Codex and Claude Code.
- **Generated per repo** by `bin/agent-kit`:
  - `.agents/agents/<role>.md` — neutral copy; any AI can read it and act as the role.
  - `.claude/agents/<role>.md` — Claude Code subagents (capabilities → tool allowlist).
  - `.codex/agents/<role>.toml` — Codex custom agents (read-only roles told so in the instructions; Codex has no per-agent tool list).
- **Project rules in `AGENTS.md`** — read natively by Codex, Cursor, Copilot, Gemini CLI (configurable) and others; `CLAUDE.md` is just `@AGENTS.md`. Roles read the **Project profile** (gate command, plan files, UI check, roles in use) and their own **Role notes** section, so the generated role files never hold project specifics and can be overwritten by `update`.
- **Hooks** (kits) are written for Claude (`.claude/settings.json`) and Codex (`.codex/hooks.json`) — same events, same JSON on stdin, exit 2 to block.

Adding another tool: add a renderer in `render()` in `bin/agent-kit` for its agent format; if it has no sub-agents, nothing is needed — `AGENTS.md` tells it to read `.agents/agents/<role>.md`.

## Use

```
bin/agent-kit link-skills                       # once: the agent-kit skill for Claude Code and Codex
bin/agent-kit new ~/code/my-game --name "My Game" --kind "web game" --kit web-ui-check
bin/agent-kit install ~/code/existing-repo     # add to an existing repo
bin/agent-kit update ~/code/some-repo          # pull role improvements into a repo
bin/agent-kit check ~/code/some-repo           # exit 1 when role files are stale
bin/agent-kit audit ~/code/some-repo           # token audit (--strict: exit 1 on findings)
bin/agent-kit list
```

With the skill linked, just say: *"start a new repo from my agents template for a new game idea: …"* — the skill asks name, idea, kind and folder, creates the repo, runs planner, designers and architect, asks the open questions in one round, scaffolds the stack test-first and commits locally (never pushes without asking).

## Project skills

Installed into every repo (`.claude/skills/` for Claude Code, `.agents/skills/` for Codex and other Agent-Skills tools):

- `clean-code` — after Robert C. Martin's *Clean Code* (2008), in our own words and adjusted where its Java-era advice does not carry over: names, functions, comments, formatting, objects vs. data, errors, boundaries, tests, classes, emergent design, and a smell catalogue (`references/smells.md`). The implementer applies it in each slice's refactor step; the reviewer reports costly smells as separate *cleanups*.

- `software-design` — structure and size: repository and folder layout by feature with layers inside and inward dependencies, no dumping grounds, soft size limits for functions, files, classes and folders, no god classes/modules/components, SOLID in practice, and when to use which design pattern (and the anti-patterns). References: example layouts per project kind (`references/structure.md`) and a pattern guide (`references/patterns.md`). The architect uses it for layouts and design reviews, the implementer before adding code, the reviewer for structure findings.

- `quality-gates` — making rules mechanical: one gate command (lint with size and import rules, format check, typecheck, tests with coverage) run by a pre-commit hook and CI; rules for errors and logging, user-facing text and translation, performance budgets, dependency hygiene and mutation testing; recipes for TypeScript, Python and other stacks.

## Kits

Optional tool bundles copied into a repo with `--kit <name>`:

- `node-quality` — the quality gates for Node/TypeScript: oxlint (type-aware; size, import and error rules), Prettier, `.githooks/pre-commit`, GitHub Actions CI, Dependabot, `budgets.json` with a budget check, Stryker mutation testing, and the package scripts for them.
- `web-ui-check` — `scripts/ui-check.mjs` (playwright-core + installed Chrome: screenshots at phone/tablet/desktop sizes, light/dark; fails on sideways scroll, small targets, overflow, main action off-screen, blurry canvas, console errors), fingerprint stamp and a stop hook reminding when UI files changed since the last passing check.

## Changing roles

Edit `agents/<role>.md` here, run `tests/smoke.sh`, commit, then `bin/agent-kit update <repo>` in each repo. Project-only additions belong in that repo's `AGENTS.md → Role notes`, never in the kit.
