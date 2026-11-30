#!/usr/bin/env bash
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*"; exit 1; }

PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$KIT" python3 "$KIT/tests/usage.py"
"$KIT/bin/agent-kit" new "$T/neutral" --name Neutral --kind library --owner Tester --kit web-ui-check >/dev/null
(
  cd "$T/neutral"
  [ ! -e .claude ] && [ ! -e .codex ] && [ ! -e CLAUDE.md ] || fail "neutral install added native files"
  [ -f scripts/ui-check-gate.mjs ] || fail "neutral install missed the standalone UI gate"
  grep -q '.agents/workflow.md' AGENTS.md || fail "startup rules do not link to workflow"
  grep -q 'fresh session' .agents/workflow.md || fail "missing plain-session fallback"
  grep -q 'Project profile' .agents/agents/implementer.md || fail "neutral implementer missing"
  echo 'local decision' >> docs/workflow.md
  echo 'stale' >> .agents/workflow.md
  "$KIT/bin/agent-kit" check . >/dev/null && fail "stale shared workflow not detected"
  "$KIT/bin/agent-kit" update . >/dev/null
  "$KIT/bin/agent-kit" check . >/dev/null || fail "neutral update left generated files stale"
  grep -q 'local decision' docs/workflow.md || fail "local workflow notes changed"
  printf '%s\n' '{"source":"other","role":"main","session":"s","response_id":"r","input":3}' > "$T/usage.jsonl"
  python3 .agents/audit.py --usage --jsonl "$T/usage.jsonl" | grep -q 'responses 1, input 3, cache reads unknown'
  python3 .agents/audit.py --strict >/dev/null
  "$KIT/bin/agent-kit" update . --host codex >/dev/null
  [ -f .codex/agents/reviewer.toml ] && [ ! -e .claude ] || fail "selected adapter was not isolated"
  grep -q ui-check-gate .codex/hooks.json || fail "adapter did not add hook for installed kit"
  "$KIT/bin/agent-kit" check . >/dev/null || fail "selected adapter stale"
)

"$KIT/bin/agent-kit" new "$T/p" --name P --kind "web game" --owner Tester --kit web-ui-check --host claude --host codex >/dev/null
cd "$T/p"
n=$(ls "$KIT/agents" | wc -l | tr -d ' ')
for d in .agents/agents .claude/agents .codex/agents; do
  [ "$(ls $d | wc -l | tr -d ' ')" = "$n" ] || fail "$d does not hold $n roles"
done
[ -f docs/checkpoint.md ] || fail "checkpoint template missing"
grep -q "token-auditor" .agents/workflow.md || fail "workflow.md missing the roles"
python3 -c 'import json; from pathlib import Path; p=Path(".agent-kit.json"); d=json.loads(p.read_text()); del d["hosts"]; p.write_text(json.dumps(d))'
"$KIT/bin/agent-kit" update . >/dev/null
python3 -c 'import json; assert json.load(open(".agent-kit.json"))["hosts"] == ["claude", "codex"]'
grep -q '^@AGENTS.md$' CLAUDE.md || fail "CLAUDE.md does not import AGENTS.md"
grep -q 'ask Tester' AGENTS.md || fail "owner not filled in"
grep -q '{{' AGENTS.md work-plan.md && fail "unfilled placeholder"
python3 -c "import tomllib,glob; [tomllib.load(open(f,'rb')) for f in glob.glob('.codex/agents/*.toml')]" || fail "invalid TOML"
grep -q 'READ-ONLY' .codex/agents/reviewer.toml || fail "read-only role not marked for Codex"
for g in secret-guard secret-scan history-guard; do [ -f ".agents/guards/$g.sh" ] || fail "guard $g missing"; done
python3 -c 'import json; h=json.load(open(".claude/settings.json"))["hooks"]; assert any(x.get("matcher","").startswith("Bash|Read") for x in h["PreToolUse"]); assert h["PostToolUse"]' || fail "guard hooks not registered for Claude Code"
grep -q 'git rev-parse --show-toplevel)/.agents/guards/secret-guard.sh' .codex/hooks.json || fail "guard hooks not registered for Codex"
if command -v jq >/dev/null; then
  printf '%s' '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"cat .env"}}' | bash .agents/guards/secret-guard.sh 2>/dev/null && fail "secret guard let cat .env through"
  printf '%s' '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git log --oneline -3"}}' | bash .agents/guards/secret-guard.sh || fail "secret guard blocked a plain git log"
  printf '%s' '{"hook_event_name":"PreToolUse","tool_name":"Bash","agent_type":"reviewer","tool_input":{"command":"git reset --hard HEAD~1"}}' | bash .agents/guards/history-guard.sh 2>/dev/null && fail "history guard let a reviewer reset"
fi
grep -q '^tools: Read, Grep, Glob, Bash$' .claude/agents/reviewer.md || fail "reviewer tools wrong"
"$KIT/bin/agent-kit" check . >/dev/null || fail "fresh install reported stale"
"$KIT/bin/agent-kit" update . --codex-light-model gpt-6-luna >/dev/null
grep -q '^model = "gpt-6-luna"$' .codex/agents/verifier.toml || fail "light role did not get the Codex model"
grep -q '^model = ' .codex/agents/reviewer.toml && fail "a full-strength role got the light model"
"$KIT/bin/agent-kit" check . >/dev/null || fail "light model reported stale"
"$KIT/bin/agent-kit" update . --codex-light-model '' >/dev/null
grep -q '^model = ' .codex/agents/verifier.toml && fail "light model not removed"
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
[ -x .agents/audit.py ] || fail "audit not installed"
grep -c 'audit.py.. --hook' .claude/settings.json | grep -q 1 || fail "SessionStart hook missing or duplicated"
grep -q 'audit.py.. --hook' .codex/hooks.json || fail "Codex SessionStart hook missing"
python3 .agents/audit.py | grep -q 'token audit: ok' || fail "fresh repo not clean in the audit"
sed -i.bak 's/^model: sonnet$/model: opus/' .claude/agents/verifier.md
python3 .agents/audit.py --strict >/dev/null && fail "model drift not reported"
echo '{"model":"claude-opus"}' | python3 .agents/audit.py --hook | grep -q 'verifier: Claude model' || fail "hook mode misses drift"
"$KIT/bin/agent-kit" update . >/dev/null
python3 -c 'import json; from pathlib import Path; p=Path(".agent-kit.json"); d=json.loads(p.read_text()); d["audit"]={"session_models":["sonnet"]}; p.write_text(json.dumps(d))'
echo '{"model":"claude-opus-x"}' | python3 .agents/audit.py --hook | grep -q 'expects sonnet' || fail "wrong session model not reported"
echo '{"model":"claude-sonnet-x"}' | python3 .agents/audit.py --hook | grep -q . && fail "hook spoke without a finding"
printf '### Old\n\n- [x] a\n\n### Now\n\n- [ ] b\n' > work-plan.md
python3 .agents/audit.py | grep -q 'fully ticked sections still in the plan: Old' || fail "finished plan section not found"
printf '## M1\n\n- [x] a\n\n### M1.1\n\n- [ ] b\n' > work-plan.md
python3 .agents/audit.py | grep -q 'fully ticked' && fail "parent with open subsections reported as finished"
grep -q '^model: sonnet$' .claude/agents/token-auditor.md || fail "token-auditor not light"
grep -q 'model_reasoning_effort = "medium"' .codex/agents/implementer.toml || fail "implementer not standard on Codex"
grep -q '^model:' .claude/agents/implementer.md && fail "implementer should inherit the Claude session model"
python3 .agents/audit.py --usage 1 >/dev/null || fail "usage report failed"
echo "smoke ok"
