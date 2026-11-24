#!/usr/bin/env bash
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*"; exit 1; }

"$KIT/bin/agent-kit" new "$T/p" --name P --kind "web game" --owner Tester --kit web-ui-check >/dev/null
cd "$T/p"
n=$(ls "$KIT/agents" | wc -l | tr -d ' ')
for d in .agents/agents .claude/agents .codex/agents; do
  [ "$(ls $d | wc -l | tr -d ' ')" = "$n" ] || fail "$d does not hold $n roles"
done
grep -q '^@AGENTS.md$' CLAUDE.md || fail "CLAUDE.md does not import AGENTS.md"
grep -q 'ask Tester' AGENTS.md || fail "owner not filled in"
grep -q '{{' AGENTS.md work-plan.md && fail "unfilled placeholder"
python3 -c "import tomllib,glob; [tomllib.load(open(f,'rb')) for f in glob.glob('.codex/agents/*.toml')]" || fail "invalid TOML"
grep -q 'READ-ONLY' .codex/agents/reviewer.toml || fail "read-only role not marked for Codex"
grep -q '^tools: Read, Grep, Glob, Bash$' .claude/agents/reviewer.md || fail "reviewer tools wrong"
"$KIT/bin/agent-kit" check . >/dev/null || fail "fresh install reported stale"
echo x >> .claude/agents/reviewer.md
"$KIT/bin/agent-kit" check . >/dev/null && fail "edited role not reported stale"
"$KIT/bin/agent-kit" update . >/dev/null
"$KIT/bin/agent-kit" check . >/dev/null || fail "update did not restore"
printf -- '---\nname: planner\n---\nmine\n' > .claude/agents/planner.md
echo y >> .claude/agents/reviewer.md
"$KIT/bin/agent-kit" update . >/dev/null 2>&1 && fail "overwrote a hand-written role"
tail -1 .claude/agents/reviewer.md | grep -q '^y$' || fail "wrote files although blocked"
grep -c ui-check-gate .claude/settings.json | grep -q 1 || fail "stop hook missing or duplicated"
"$KIT/bin/agent-kit" install . --kit web-ui-check --force >/dev/null
[ "$(grep -c ui-check-gate .codex/hooks.json)" = 1 ] || fail "stop hook duplicated on reinstall"
for d in .agents/skills .claude/skills; do
  head -4 $d/clean-code/SKILL.md | grep -q '^name: clean-code$' || fail "$d/clean-code SKILL.md frontmatter broken"
  [ -f $d/clean-code/references/smells.md ] || fail "$d/clean-code references missing"
done
[ -f .agents/skills/software-design/references/patterns.md ] || fail "software-design skill missing"
grep -q 'software-design' .codex/agents/architect.toml || fail "architect does not name software-design"
grep -q 'clean-code' .codex/agents/reviewer.toml || fail "reviewer does not name clean-code"
mkdir -p .claude/skills/mine && echo own > .claude/skills/mine/SKILL.md
"$KIT/bin/agent-kit" update . >/dev/null || fail "update failed"
[ -f .claude/skills/mine/SKILL.md ] || fail "removed a skill that is not ours"
echo '{"name":"p","scripts":{"typecheck":"tsc","test":"vitest run"}}' > package.json
"$KIT/bin/agent-kit" install . --kit node-quality >/dev/null || fail "node-quality install failed"
for f in .oxlintrc.json .prettierrc.json budgets.json scripts/budget-check.mjs stryker.config.json .githooks/pre-commit .github/workflows/ci.yml .github/dependabot.yml; do
  [ -f "$f" ] || fail "node-quality did not add $f"
done
[ -x .githooks/pre-commit ] || fail "pre-commit hook not executable"
python3 -c "import json; s=json.load(open('package.json'))['scripts']; assert s['test']=='vitest run' and 'check' in s and 'lint' in s" || fail "package scripts wrong"
[ -f .agents/skills/quality-gates/references/recipes.md ] || fail "quality-gates skill missing"
grep -q node-quality .agent-kit.json || fail "kit not recorded"
grep -q '^model: sonnet$' .claude/agents/verifier.md || fail "verifier not on the light model"
grep -q '^model:' .claude/agents/reviewer.md && fail "reviewer should inherit the session model"
grep -q 'model_reasoning_effort = "medium"' .codex/agents/ui-reviewer.toml || fail "ui-reviewer not light on Codex"
echo "smoke ok"
