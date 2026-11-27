---
name: agent-kit
description: Start a new repo from the agent-kit template, add the template's development roles to an existing repo, or update them. Use when the user says "start a new repo from my agents template", "new project from my template for <idea>", "set up my agents in this repo", "add the agent kit here", or "update the agents from the template". Works in Claude Code, Codex and any tool that reads SKILL.md.
---

# agent-kit

**Find the kit first:** `$AGENT_KIT` if set; otherwise this skill is a link into the kit, so the kit root is two folders above this file's real path: `AGENT_KIT="$(cd "$(dirname "$(realpath <path of this SKILL.md>)")/../.." && pwd)"`. The CLI is `"$AGENT_KIT/bin/agent-kit"` (Python 3, stdlib only). Roles are written once and generated for every AI tool; project specifics live in the target repo's `AGENTS.md`.

## Start a new project ("new repo from my agents template for <idea>")

1. **Ask once, all together** (skip what the user already said): project name; the idea in a few sentences; kind (web game, web app, mobile app, CLI, service, library, …); folder (default: `<slug>` next to the user's other projects — the parent folder of the agent-kit checkout is a good guess); owner name (default `git config user.name`).
2. **Create it:**
   `"$AGENT_KIT"/bin/agent-kit new <folder> --name "<name>" --kind "<kind>" --owner "<owner>"` — add `--kit web-ui-check` when it has a web UI. Use `--host claude` and/or `--host codex` only when native roles and hooks are wanted.
3. **Plan:** run the `planner` role with the idea → `PLAN.md`, the Project profile's kind and roles in use, the first feature section. For a game also the `game-designer` (core loop as testable rules); for a UI the `ui-designer` (main screen); for custom art the `art-director` (style guide). Run independent roles in parallel.
4. **Shape:** run the `architect` for the stack → `docs/decisions/0001-stack.md`. Prefer what the owner already runs successfully in other repos unless the project needs otherwise.
5. **Questions:** collect every role's owner questions and ask them in one round. Record the answers (AGENTS.md, decisions, plan).
6. **Scaffold** the chosen stack test-first (one smoke test, the gate green), fill Gate, Build, Commands, Where things live and the UI check line in `AGENTS.md`.
7. **Commit** on `main` of the new repo (`chore: start <name> from agent-kit`). Never create a remote or push without asking.

Report in a few lines: where the repo is, the plan's first milestone, the stack, the decisions made and what's next.

## Add the kit to an existing repo

1. `"$AGENT_KIT"/bin/agent-kit install <repo>` (`--kit web-ui-check` for web UIs). It refuses to overwrite hand-written role files.
2. If it refuses: move what is project-specific from those files into `AGENTS.md → Role notes → <role>`, delete them, run again.
3. If the repo has a `CLAUDE.md` with content: move it into `AGENTS.md` (Project profile, How we work, Code rules, UI rules, Product rules, Commands, Where things live) and leave `CLAUDE.md` as just `@AGENTS.md`, so every AI reads the same rules.
4. Fill the Project profile; set Roles in use.

## Update roles from the kit

`"$AGENT_KIT"/bin/agent-kit update <repo>` refreshes generated roles, skills, audit and shared workflow. It preserves project-owned instructions and workflow notes. Add `--host` to enable a native adapter. `agent-kit check <repo>` exits 1 when generated files are stale. Show the diff and commit as `chore(agents): update from agent-kit <version>`.

## Changing a role

Generic improvements go into `"$AGENT_KIT"/agents/<role>.md`, then `update` each repo. Project-only additions go into that repo's `AGENTS.md → Role notes`. Never edit generated role files.
