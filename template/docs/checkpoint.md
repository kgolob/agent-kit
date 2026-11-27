# Resume checkpoint

Update before handing off to a fresh session when the next action or available evidence changed. A new session reads this first and checks it against `git log` and `git status` before acting.

- **Where:** worktree and branch
- **Last relevant commit:** `<sha>` — what it did
- **Checks:** which passed, which failed (with the command to rerun)
- **Running:** agents or long commands still going (none, ideally — finish or stop them before switching sessions)
- **Next action:** one sentence
