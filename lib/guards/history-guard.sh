#!/usr/bin/env bash
# PreToolUse(Bash) — keep verification from moving HEAD or rewriting git state.
#
# The incident: a verification report suggested `git rebase --exec 'pytest' origin/main`
# for "every commit is green", and the runner executed it unattended. Under --exec git
# exports GIT_DIR; a test that ran `git init` / `git config user.name Tester` in a temp
# repo inherited it and wrote into the real one — the main checkout came out
# `core.bare = true`, with a Tester identity and a stray commit on a scratch branch.
#
# Two rules:
#   - `git rebase --exec` / `-x` is refused for everyone: it runs arbitrary commands
#     with GIT_DIR exported, and no pipeline stage needs it.
#   - The read-only roles may only read git. They check code, they never
#     change what is checked out; anything else is a defect in the report.
#
# Also usable standalone: history-guard.sh --check '<command>' [agent_type]
set -uo pipefail
# Hooks do not inherit a login shell's PATH. Appending (never prepending) adds the
# usual Homebrew locations as a fallback without shadowing system tools.
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"

READ_ONLY_AGENTS="reviewer verifier ui-reviewer security-privacy architect token-auditor"

# A git invocation, allowing global options (-C <dir>, -c k=v, --no-pager, …) before the
# subcommand. Anchored at a command boundary so `echo git reset` is not a match.
GIT='(^|[;&|(`]|\$\() *((env|mise +x +--|timeout +[0-9]+[smh]?|command) +([^;&| ]+ +)*)?git( +(-[Cc] +[^ ]+|--?[A-Za-z-]+(=[^ ]*)?))* +'

# Heredoc bodies are data — a commit message or PR body that quotes `git rebase --exec`
# is not running it.
strip_heredocs() {
  awk '
    body { if ($0 ~ "^[ \t]*" delim "[ \t]*$") body = 0; next }
    match($0, /<<-?[ \t]*["'"'"']?[A-Za-z_][A-Za-z0-9_]*/) {
      delim = substr($0, RSTART, RLENGTH); gsub(/^<<-?[ \t]*["'"'"']?/, "", delim)
      print substr($0, 1, RSTART - 1); body = 1; next
    }
    { print }
  '
}

verdict() {
  local cmd="$1" agent="${2:-}" flat
  flat=$(printf '%s\n' "$cmd" | strip_heredocs | tr '\n' ';')

  if printf '%s' "$flat" | grep -qE "${GIT}rebase\b[^;&|]*( --exec\b| -x\b| --exec=)"; then
    echo "git rebase --exec runs commands with GIT_DIR exported; a test that uses git in a temp repo then writes into this one"
    return 1
  fi

  case " $READ_ONLY_AGENTS " in *" $agent "*) ;; *) return 0 ;; esac

  local writes='rebase|reset|checkout|switch|restore|commit|merge|cherry-pick|revert|stash|bisect|am|apply|push|pull|fetch|tag|clean|rm|mv|gc|prune|update-ref|symbolic-ref|filter-branch|replace|notes'
  if printf '%s' "$flat" | grep -qE "${GIT}(${writes})\b"; then
    echo "$agent only reads git — this command changes the checkout, a ref or history"
    return 1
  fi
  if printf '%s' "$flat" | grep -qE "${GIT}branch\b[^;&|]* (-[dDfmMcC]|--delete|--force|--move|--copy)\b"; then
    echo "$agent only reads git — this deletes, moves or forces a branch"
    return 1
  fi
  if printf '%s' "$flat" | grep -qE "${GIT}worktree +(add|remove|prune|move|repair|lock|unlock)\b"; then
    echo "$agent only reads git — this changes a worktree"
    return 1
  fi
  if printf '%s' "$flat" | grep -qE "${GIT}config\b" \
     && ! printf '%s' "$flat" | grep -qE "${GIT}config +(--get|--get-all|--get-regexp|--list|-l)\b"; then
    echo "$agent only reads git — use git config --get / --list"
    return 1
  fi
  return 0
}

if [ "${1:-}" = "--check" ]; then
  if reason=$(verdict "${2:-}" "${3:-}"); then echo ALLOW; exit 0; fi
  echo "BLOCK: $reason"; exit 2
fi

INPUT=$(cat)
command -v jq >/dev/null 2>&1 || {
  echo "agent-kit history-guard: jq is not on PATH, so this guard cannot run. Install it (brew install jq)." >&2
  exit 2
}
CMD=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty')
AGENT=$(printf '%s' "$INPUT" | jq -r '.agent_type // empty')
[ -n "$CMD" ] || exit 0

reason=$(verdict "$CMD" "$AGENT") && exit 0
cat >&2 <<MSG
BLOCKED: $reason.

Verification checks code; it never changes what is checked out. If a report step
needs another commit, that step is a defect: record it as "not run — moves HEAD"
and continue. To look at another commit without checking it out:
  git show <sha>:<path>
  git archive <sha> | tar -x -C "\$(mktemp -d)"
and run anything there under: env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE
MSG
exit 2
