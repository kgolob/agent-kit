# AGENTS.md — agent-kit

This repo holds generic development roles and the tool that installs them. Rules:

- Roles in `agents/` must stay project-neutral and tool-neutral: no repo names, stacks or commands — refer to the target repo's `AGENTS.md` (Project profile, Role notes) instead; say "edit files", "run commands", not tool names.
- `template/` is what a new repo starts with; keep `template/AGENTS.md` and the role files consistent (role names, profile keys).
- `bin/agent-kit` is Python 3 stdlib only. Run `tests/smoke.sh` after any change; it must pass before a commit.
- Conventional commits; bump `VERSION` when roles or generated output change.
