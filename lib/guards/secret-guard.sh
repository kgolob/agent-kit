#!/usr/bin/env bash
# PreToolUse(Bash|Read|Grep|Glob|Edit|Write|MultiEdit|NotebookEdit|apply_patch) — no agent reads,
# prints or writes a secret, whichever agent it is and whatever the secret.
#
# The incident: during ENG-623's review the built-in /code-review subagent printed
# ANTHROPIC_API_KEY from mise.local.toml into its session output, and the key had to
# be rotated. Output that reaches a model's context is sent to the API and kept in a
# transcript on disk; there is no taking it back. So the guard is on the way in.
#
# Plugin hooks fire for every tool call in the session, subagents included, so this
# covers the pipeline's own agents, built-in skills like /code-review and anything else.
#
# Three things are refused:
#   - touching a secret-bearing file by name (mise.local.toml, .env*, keys, credential
#     JSON, cloud CLI credential stores). Existence checks — ls, test, ln, git
#     check-ignore / ls-files — stay allowed: worktree setup links these files.
#   - dumping the environment (env, printenv, set, export -p, mise env, os.environ in an
#     inline interpreter) or expanding a secret-shaped variable ($..._KEY, _TOKEN, …).
#   - asking a credential tool for its secret (gh auth token, gcloud … print-access-token,
#     aws configure get / export-credentials, security … -w, git credential fill, …).
#
# A tool that needs a secret gets it from the environment it runs in — `mise x -- …`
# loads mise.local.toml for the child process without the key passing through output.
#
# secret-scan.sh is the PostToolUse half: it cannot unsee output, but it says so.
#
# Also usable standalone: secret-guard.sh --check '<command>'
#                         secret-guard.sh --check-path '<path>'
set -uo pipefail
# Hooks do not inherit a login shell's PATH. Appending (never prepending) adds the
# usual Homebrew locations as a fallback without shadowing system tools.
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"

SECRET_FILE='(mise\.local\.toml|mise\.[A-Za-z0-9_-]+\.local\.toml|\.env(\.[A-Za-z0-9_.-]+)?|\.envrc|\.netrc|\.pgpass|\.pypirc|\.npmrc|\.git-credentials|id_(rsa|dsa|ecdsa|ed25519)|[A-Za-z0-9_.-]*\.(pem|key|p12|pfx|keystore|jks)|[A-Za-z0-9_.-]*(credentials|secrets?|service[-_]account)[A-Za-z0-9_.-]*\.(json|ya?ml|toml|ini|txt)|application_default_credentials\.json|access_tokens\.db|credentials\.db)'
# Names that look like a secret file but are templates or code, never secrets.
NOT_SECRET='(\.env\.(example|sample|template|dist)|\.envrc\.example|[A-Za-z0-9_.-]*\.(py|ts|tsx|js|mjs|md|sh)$)'
SECRET_DIRS='(\.aws/|\.config/gcloud/|\.config/gh/|\.docker/config\.json|\.kube/config|\.ssh/|\.gnupg/)'
# Whole underscore-separated words, so $API_KEY and $GITHUB_TOKEN match and $KEYWORDS does not.
SECRET_VAR='([A-Za-z0-9]+_)*(KEY|KEYS|APIKEY|TOKEN|TOKENS|SECRET|SECRETS|PASSWORD|PASSWD|CREDENTIAL|CREDENTIALS|COOKIE)(_[A-Za-z0-9]+)*'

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

path_is_secret() {
  local p="$1" base
  base="${p##*/}"
  printf '%s' "$p" | grep -qE "$SECRET_DIRS" && return 0
  printf '%s' "$base" | grep -qE "^${NOT_SECRET}$" && return 1
  printf '%s' "$base" | grep -qE "^${SECRET_FILE}$"
}

command_verdict() {
  local flat seg word
  # Quoted strings in commit messages and echo text are data, not paths; heredoc bodies too.
  flat=$(printf '%s\n' "$1" | strip_heredocs | tr '\n' ';')

  # --- environment dumps ------------------------------------------------------
  if printf '%s' "$flat" | grep -qE '(^|[;&|(`]|\$\(|--) *(env|printenv|export +-p|declare +-[a-zA-Z]*x|typeset +-x|compgen +-[ve]|set) *($|[;&|)`>])'; then
    echo "it prints the whole environment, which holds the API keys"; return 1
  fi
  if printf '%s' "$flat" | grep -qE '(^|[;&|(`]|\$\(|--) *(printenv) +[A-Za-z_]'; then
    echo "printenv shows a variable's value"; return 1
  fi
  if printf '%s' "$flat" | grep -qE '\bmise +(env|set)\b( |;|$)|\bmise +x +--  *(env|printenv|set)\b'; then
    echo "mise env prints every variable mise loads, keys included"; return 1
  fi
  if printf '%s' "$flat" | grep -qE '/proc/[^ ]*/environ|\bps +[^;|&]*e[^;|&]*ww|\bps +[^;|&]*-E\b'; then
    echo "it reads another process's environment"; return 1
  fi
  if printf '%s' "$flat" | grep -qE "\\\$\{?${SECRET_VAR}([^A-Za-z0-9_]|\$)" \
     && ! printf '%s' "$flat" | grep -qE "\[ +-[nz] +\"?\\\$\{?${SECRET_VAR}\}?\"? +\]|\\\$\{${SECRET_VAR}:\+[^}]*\}"; then
    echo "it expands a secret-shaped variable; test presence with [ -n \"\$VAR\" ] or \${VAR:+set}"; return 1
  fi
  if printf '%s' "$flat" | grep -qE '\b(python3?|uv +run +python3?|node|deno|bun|ruby|perl|php)\b[^;|&]* +(-c|-e|-p|--eval|--print|-r)\b' \
     && printf '%s' "$flat" | grep -qE 'environ|getenv|process\.env|Deno\.env|ENV\[|\$ENV|dotenv|load_dotenv'; then
    echo "an inline script reads the environment"; return 1
  fi

  # --- credential tools ---------------------------------------------------------
  if printf '%s' "$flat" | grep -qE '\bgh +auth +(token|status +[^;|&]*(-t|--show-token))|\bgcloud +([^;|&]* )?auth +([^;|&]* )?print-(access|identity)-token|\bgcloud +config +config-helper|\baws +(configure +(get|export-credentials)|sts +get-session-token|ecr +get-login-password)|\bsecurity +find-[a-z-]*password\b[^;|&]* -[a-zA-Z]*[wg]|\bgit +([^;|&]* )?credential(-[a-z]+)? +(fill|get)|\bkubectl +config +view +[^;|&]*--raw|\b(op|bw|pass|vault|doppler|infisical) +(read|get|show|item +get|secrets|kv +get|run|export)\b|\bnpm +(token|config +get +[^;|&]*_auth)|\bdocker-credential-'; then
    echo "it asks a credential tool to print a secret"; return 1
  fi

  # --- secret files by name -----------------------------------------------------
  # Split into simple commands; a segment may name a secret file only to check it exists.
  local IFS_OLD="$IFS"
  IFS=$'\n'
  for seg in $(printf '%s' "$flat" | sed -E 's/(\|\||&&|[;|&]|\$\(|`)/\n/g'); do
    IFS="$IFS_OLD"
    # Punctuation becomes a separator, so open('mise.local.toml') still yields the name.
    for word in $(printf '%s' "$seg" | tr "\"'(){},=:<>[]" '             '); do
      case "$word" in -*|'') continue ;; esac
      if path_is_secret "$word"; then
        if printf '%s' "$seg" | grep -qE '^ *(ls|test|\[|ln|git +(check-ignore|ls-files)|realpath|readlink)\b' \
           && ! printf '%s' "$seg" | grep -qE '>'; then
          continue
        fi
        echo "it touches $word, which holds secrets"; return 1
      fi
    done
    IFS=$'\n'
  done
  IFS="$IFS_OLD"
  return 0
}

if [ "${1:-}" = "--check" ]; then
  if reason=$(command_verdict "${2:-}"); then echo ALLOW; exit 0; fi
  echo "BLOCK: $reason"; exit 2
fi
if [ "${1:-}" = "--check-path" ]; then
  if path_is_secret "${2:-}"; then echo "BLOCK: secret file"; exit 2; fi
  echo ALLOW; exit 0
fi

INPUT=$(cat)
command -v jq >/dev/null 2>&1 || {
  echo "agent-kit secret-guard: jq is not on PATH, so this guard cannot run. Install it (brew install jq)." >&2
  exit 2
}
TOOL=$(printf '%s' "$INPUT" | jq -r '.tool_name // empty')
. "$(dirname "$0")/lib/hook-input.sh"

refuse() {
  cat >&2 <<MSG
BLOCKED: $1.

Secrets never pass through a tool's output — not API keys, tokens, passwords, private
keys or credential files, for any agent, for any reason. Whatever reaches the output is
sent to the model and kept in the transcript, and the only fix is rotating the secret.

  need a key at runtime     → run the tool under \`mise x -- <cmd>\`; it reads the key itself
  need to know it is set    → [ -n "\$ANTHROPIC_API_KEY" ] && echo set
  need a file to exist      → ls / test -e / git check-ignore <file>
  need its non-secret keys  → ask the user

Do not work around this. If a step truly needs the value, stop and say so.
MSG
  exit 2
}

case "$TOOL" in
  Bash)
    CMD=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty')
    [ -n "$CMD" ] || exit 0
    reason=$(command_verdict "$CMD") || refuse "$reason"
    # A patch passed inline to the shell (Codex) names its files inside a heredoc,
    # which command_verdict deliberately ignores — check those paths separately.
    while IFS= read -r P; do
      [ -n "$P" ] && path_is_secret "$P" && refuse "$P holds secrets"
    done < <(hook_edit_paths "$INPUT")
    ;;
  apply_patch)
    # Codex file edits: the paths are inside the patch text.
    while IFS= read -r P; do
      [ -n "$P" ] && path_is_secret "$P" && refuse "$P holds secrets"
    done < <(hook_edit_paths "$INPUT")
    ;;
  Read|Edit|Write|MultiEdit|NotebookEdit)
    P=$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // .tool_input.notebook_path // empty')
    [ -n "$P" ] && path_is_secret "$P" && refuse "$P holds secrets"
    ;;
  Grep|Glob)
    for P in $(printf '%s' "$INPUT" | jq -r '.tool_input.path // empty, .tool_input.glob // empty, (if .tool_name == "Glob" then .tool_input.pattern else empty end)'); do
      { path_is_secret "$P" || path_is_secret "${P//\*/}"; } && refuse "$P reaches files that hold secrets"
    done
    if [ "$TOOL" = Grep ] && printf '%s' "$INPUT" | jq -e '(.tool_input["-uu"] // false) or (.tool_input.no_ignore // false)' >/dev/null 2>&1; then
      refuse "searching ignored files reaches mise.local.toml and .env"
    fi
    ;;
esac
exit 0
