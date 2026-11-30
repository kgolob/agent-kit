#!/usr/bin/env bash
# Shared by the hook scripts: read a hook payload the same way whichever agent sent it.
#
# Claude Code and Codex use the same hook contract (JSON on stdin, exit 2 + stderr to
# refuse) and mostly the same payload. Two differences matter to the guards:
#
#   - File edits. Claude Code sends Write/Edit/MultiEdit/NotebookEdit with
#     tool_input.file_path (or notebook_path, or edits[].file_path). Codex sends a single
#     tool_name "apply_patch" whose tool_input.command is the whole patch text, and the
#     paths are only inside it ("*** Update File: src/x.py"). A guard that reads only
#     file_path sees no path in a Codex edit and lets it through — silently.
#   - Codex has no Read/Grep/Glob tools; it reads through the shell, so the Bash checks
#     are the whole defence there.
#
# Source it, then call the functions with the raw JSON:
#   . "$(dirname "$0")/lib/hook-input.sh"
#   hook_edit_paths "$INPUT"   # one path per line, every file this call would write
#   hook_host "$INPUT"         # claude | codex
#   hook_command "$INPUT"      # the shell command (Bash), or empty

# Paths named in an apply_patch body, read from stdin. Add/Update/Delete name the file;
# "Move to" names the destination of a rename, which is a write as well.
hook_patch_paths() {
  sed -nE 's/^\*\*\* (Add|Update|Delete) File: (.*)$/\2/p; s/^\*\*\* Move to: (.*)$/\1/p' \
    | sed -E 's/[[:space:]]+$//'
}

hook_command() {
  printf '%s' "$1" | jq -r '.tool_input.command // empty
    | if type == "array" then join(" ") else tostring end' 2>/dev/null
}

hook_edit_paths() {
  local input="$1" tool cmd
  printf '%s' "$input" | jq -r '
    [ .tool_input.file_path?, .tool_input.notebook_path?,
      (.tool_input.edits[]?.file_path?) ] | .[] | select(. != null and . != "")' 2>/dev/null
  tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
  case "$tool" in
    apply_patch)
      hook_command "$input" | hook_patch_paths ;;
    Bash)
      # Codex can also run apply_patch through the shell with the patch inline.
      cmd=$(hook_command "$input")
      case "$cmd" in *'*** Begin Patch'*) printf '%s\n' "$cmd" | hook_patch_paths ;; esac ;;
  esac
}

# Codex payloads carry turn_id; Claude Code's do not. TQ_HOST overrides for tests.
hook_host() {
  if [ -n "${TQ_HOST:-}" ]; then printf '%s' "$TQ_HOST"; return; fi
  if printf '%s' "$1" | jq -e 'has("turn_id")' >/dev/null 2>&1; then echo codex; else echo claude; fi
}
