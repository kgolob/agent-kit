#!/usr/bin/env bash
# PostToolUse(*) — notice when a tool's output carried a secret anyway.
#
# secret-guard.sh refuses the ways an agent asks for a secret; this catches the ones it
# could not foresee — a test that logs a header, a config dump, a stack trace with a
# token in a URL. The output is already in context by now, so the job is to make sure
# the user hears about it at once instead of discovering it in a transcript: it names the
# kind of secret (never the value), records it in .ship/SECRET-EXPOSED, and tells the
# agent to stop repeating it and to report it.
#
# Also usable standalone: printf '%s' "$text" | secret-scan.sh --check
set -uo pipefail
# Hooks do not inherit a login shell's PATH. Appending (never prepending) adds the
# usual Homebrew locations as a fallback without shadowing system tools.
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"

# Shapes specific enough that a match is a real secret, not a hash or an id.
PATTERNS='
anthropic|sk-ant-[A-Za-z0-9_-]{20,}
openai|sk-(proj-)?[A-Za-z0-9]{32,}
github|(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,}
gitlab|glpat-[A-Za-z0-9_-]{20,}
aws|(AKIA|ASIA)[0-9A-Z]{16}
google|AIza[0-9A-Za-z_-]{35}|ya29\.[0-9A-Za-z_-]{20,}
slack|xox[abposr]-[0-9A-Za-z-]{10,}
atlassian|ATATT[0-9A-Za-z_=-]{20,}
private key|-----BEGIN ([A-Z]+ )?PRIVATE KEY-----
service account|"private_key"[[:space:]]*:[[:space:]]*"-----BEGIN
assignment|(KEY|TOKEN|SECRET|PASSWORD|PASSWD)[A-Z0-9_]*[[:space:]]*[=:][[:space:]]*["'"'"']?[A-Za-z0-9/+_.-]{24,}
'

scan() {
  local text="$1" line kind re hits=""
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    kind="${line%%|*}"; re="${line#*|}"
    if printf '%s' "$text" | grep -qE -- "$re"; then
      hits="${hits:+$hits, }$kind"
    fi
  done <<EOF
$PATTERNS
EOF
  printf '%s' "$hits"
}

if [ "${1:-}" = "--check" ]; then
  hits=$(scan "$(cat)")
  [ -n "$hits" ] && { echo "FOUND: $hits"; exit 2; }
  echo CLEAN; exit 0
fi

INPUT=$(cat)
command -v jq >/dev/null 2>&1 || {
  echo "agent-kit secret-scan: jq is not on PATH, so this guard cannot run. Install it (brew install jq)." >&2
  exit 2
}
# PostToolUse carries the result in .tool_output ({type,text}); .tool_response was
# this script's original guess and is never present, so it scanned nothing for weeks.
# Both are read so the guard survives either shape.
OUT=$(printf '%s' "$INPUT" | jq -r '
  (.tool_output // .tool_response // empty)
  | if type == "string" then . else tojson end' 2>/dev/null)
[ -n "$OUT" ] || exit 0
hits=$(scan "$OUT")
[ -n "$hits" ] || exit 0

TOOL=$(printf '%s' "$INPUT" | jq -r '.tool_name // "a tool"')
AGENT=$(printf '%s' "$INPUT" | jq -r '.agent_type // "main session"')
ROOT=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
mkdir -p "$ROOT/.ship" 2>/dev/null && \
  printf '%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$AGENT" "$TOOL" "$hits" >> "$ROOT/.ship/SECRET-EXPOSED"

cat >&2 <<MSG
SECRET IN OUTPUT: the last $TOOL result contained what looks like a secret ($hits).

Do not repeat, quote, summarise or store it anywhere — not in a file, a commit, a
report or a message to another agent. Stop what you were doing and report to the user, in
your next message, that a $hits secret was exposed by $TOOL ($AGENT) and should be
rotated. Recorded in .ship/SECRET-EXPOSED (kind only, never the value).
MSG
exit 2
