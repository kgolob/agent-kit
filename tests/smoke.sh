#!/usr/bin/env bash
# End-to-end check of bin/agent-kit in a throwaway directory.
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
grep -q 'clean-code' .codex/agents/reviewer.toml || fail "reviewer does not name clean-code"
mkdir -p .claude/skills/mine && echo own > .claude/skills/mine/SKILL.md
"$KIT/bin/agent-kit" update . >/dev/null || fail "update failed"
[ -f .claude/skills/mine/SKILL.md ] || fail "removed a skill that is not ours"
echo "smoke ok"
