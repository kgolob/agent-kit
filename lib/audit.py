#!/usr/bin/env python3
"""Token audit: finds setup that makes AI agents spend more tokens than they need to.

    python3 .agents/audit.py            report findings (exit 0)
    python3 .agents/audit.py --strict   exit 1 when there are findings (CI)
    python3 .agents/audit.py --usage [DAYS]  token use of this repo's sessions (Codex and
                                        Claude Code logs on this machine), default 1 day
    python3 .agents/audit.py --hook     session-start hook: reads the hook's JSON on stdin, checks
                                        only the models, prints only when one is wrong

Limits and the allowed session models are set in .agent-kit.json → "audit" (see DEFAULTS).
Stdlib only.
"""
from __future__ import annotations

import json
import pathlib
import re
import os
import subprocess
import sys
import time

DEFAULTS = {
    "always_loaded_kb": 20,
    "plan_lines": 300,
    "doc_kb": 40,
    "plan_file": "work-plan.md",
    "archive_dir": "docs/plan",
    "session_models": [],
}
TIERS = {"light": ("sonnet", "medium"), "standard": (None, "medium"), "high": (None, "high")}


def config(repo: pathlib.Path) -> dict:
    p = repo / ".agent-kit.json"
    data = json.loads(p.read_text()) if p.exists() else {}
    return {**DEFAULTS, **data.get("audit", {})}


def frontmatter(text: str) -> dict[str, str]:
    if not text.startswith("---\n"):
        return {}
    head = text[4 : text.find("\n---\n", 4)]
    return {k.strip(): v.strip() for k, v in (l.split(":", 1) for l in head.splitlines() if ":" in l)}


def kb(path: pathlib.Path) -> float:
    return path.stat().st_size / 1024


def always_loaded(repo: pathlib.Path, limit: float) -> list[str]:
    files = [repo / n for n in ("AGENTS.md", "CLAUDE.md") if (repo / n).exists()]
    for f in list(files):
        files += [repo / m for m in re.findall(r"^@(\S+)$", f.read_text(), re.M) if (repo / m).exists() and repo / m not in files]
    total = sum(kb(f) for f in files)
    if total <= limit:
        return []
    return [
        f"always-loaded rules are {total:.0f} KB (~{total * 256:.0f} tokens) in every session and every agent run "
        f"(limit {limit} KB) → move reference detail (long lists, tool internals, examples) into docs/ files the rules point to"
    ]


def finished_sections(text: str) -> list[str]:
    lines = text.splitlines()
    heads = [(i, len(m.group(1)), m.group(2).strip()) for i, l in enumerate(lines) if (m := re.match(r"(#{2,4}) (.+)", l))]
    out, covered_until = [], -1
    for n, (start, level, title) in enumerate(heads):
        end = next((s for s, lv, _ in heads[n + 1 :] if lv <= level), len(lines))
        body = [l.lstrip() for l in lines[start:end]]
        if start > covered_until and any(l.startswith("- [x]") for l in body) and not any(l.startswith("- [ ]") for l in body):
            out.append(title)
            covered_until = end
    return out


def plan(repo: pathlib.Path, cfg: dict) -> list[str]:
    p = repo / cfg["plan_file"]
    if not p.exists():
        return []
    text = p.read_text()
    out = []
    lines = text.count("\n")
    if lines > cfg["plan_lines"]:
        out.append(f"{cfg['plan_file']} has {lines} lines (limit {cfg['plan_lines']}) → archive finished milestones into {cfg['archive_dir']}/")
    finished = finished_sections(text)
    if finished:
        out.append(f"{cfg['plan_file']}: fully ticked sections still in the plan: {', '.join(finished[:5])} → archive them into {cfg['archive_dir']}/")
    return out


def tracked_docs(repo: pathlib.Path) -> list[pathlib.Path]:
    r = subprocess.run(["git", "-C", str(repo), "ls-files", "*.md"], capture_output=True, text=True)
    skip = (".agents/", ".claude/", ".codex/")
    return [repo / f for f in r.stdout.split() if not f.startswith(skip)]


def big_docs(repo: pathlib.Path, cfg: dict) -> list[str]:
    archive = repo / cfg["archive_dir"]
    docs = [d for d in tracked_docs(repo) if d.exists() and archive not in d.parents]
    big = sorted((d for d in docs if kb(d) > cfg["doc_kb"]), key=kb, reverse=True)
    if not big:
        return []
    names = ", ".join(f"{d.relative_to(repo)} ({kb(d):.0f} KB)" for d in big[:6])
    return [f"large docs: {names} → give them numbered headings and name the exact sections in briefs, or split them by topic"]


def role_models(repo: pathlib.Path) -> list[str]:
    out = []
    for neutral in sorted((repo / ".agents/agents").glob("*.md")):
        role = neutral.stem
        model, effort = TIERS.get(frontmatter(neutral.read_text()).get("cost", "high"), TIERS["high"])
        claude, codex = repo / f".claude/agents/{role}.md", repo / f".codex/agents/{role}.toml"
        if claude.exists() and frontmatter(claude.read_text()).get("model") != model:
            out.append(f"{role}: Claude model is {frontmatter(claude.read_text()).get('model', 'inherited')}, its tier wants {model or 'inherited'} → run `agent-kit update`")
        if codex.exists():
            m = re.search(r'^model_reasoning_effort = "(\w+)"', codex.read_text(), re.M)
            if (m.group(1) if m else None) != effort:
                out.append(f"{role}: Codex effort is {m.group(1) if m else 'unset'}, its tier wants {effort} → run `agent-kit update`")
    return out


def host_settings(repo: pathlib.Path) -> list[str]:
    out = []
    codex = repo / ".codex/config.toml"
    if codex.exists():
        m = re.search(r'^model_reasoning_effort = "(\w+)"', codex.read_text(), re.M)
        if m and m.group(1) in ("xhigh", "max"):
            out.append(f".codex/config.toml sets effort {m.group(1)} for every session → use high, and raise it per task")
    claude = repo / ".claude/settings.json"
    if claude.exists():
        env = json.loads(claude.read_text()).get("env", {})
        if env.get("CLAUDE_CODE_SUBAGENT_MODEL"):
            out.append(".claude/settings.json sets CLAUDE_CODE_SUBAGENT_MODEL, which overrides the role tiers → remove it")
    return out


def session_model(hook_input: dict, cfg: dict) -> list[str]:
    model = hook_input.get("model")
    if isinstance(model, dict):
        model = model.get("id") or model.get("display_name")
    allowed = cfg["session_models"]
    if not model or not allowed or any(a.lower() in str(model).lower() for a in allowed):
        return []
    return [f"this session runs on {model}; the project expects {' or '.join(allowed)} → switch the model before starting work"]


def worktrees(repo: pathlib.Path) -> list[str]:
    r = subprocess.run(["git", "-C", str(repo), "worktree", "list", "--porcelain"], capture_output=True, text=True)
    return [l.split(" ", 1)[1] for l in r.stdout.splitlines() if l.startswith("worktree ")] or [str(repo)]


def recent(folder: pathlib.Path, days: float) -> list[pathlib.Path]:
    cutoff = time.time() - days * 86400
    return [f for f in folder.rglob("*.jsonl") if f.stat().st_mtime >= cutoff] if folder.exists() else []


def codex_session(path: pathlib.Path, roots: list[str]) -> dict | None:
    meta, usage, calls, waits = {}, None, 0, 0
    for line in path.open(errors="ignore"):
        try:
            d = json.loads(line)
        except ValueError:
            continue
        p = d.get("payload") if isinstance(d.get("payload"), dict) else {}
        if d.get("type") == "session_meta":
            meta = p
        elif p.get("type") == "token_count" and p.get("info"):
            usage = p["info"]["total_token_usage"]
        elif d.get("type") == "response_item" and p.get("type") in ("function_call", "custom_tool_call", "local_shell_call"):
            calls += 1
            waits += (p.get("name") or "").startswith("wait")
    if not usage or not any(str(meta.get("cwd", "")).startswith(r) for r in roots):
        return None
    role = meta.get("agent_role") or ("sub-agent" if "subagent" in json.dumps(meta.get("source")) else "main")
    return {"host": "codex", "role": role, "total": usage["total_tokens"], "cached": usage["cached_input_tokens"],
            "out": usage["output_tokens"], "calls": calls, "waits": waits}


def claude_session(path: pathlib.Path) -> dict:
    total = cached = out = calls = 0
    for line in path.open(errors="ignore"):
        try:
            d = json.loads(line)
        except ValueError:
            continue
        u = (d.get("message") or {}).get("usage") if d.get("type") == "assistant" else None
        if u:
            calls += 1
            inp = u.get("input_tokens", 0) + u.get("cache_read_input_tokens", 0) + u.get("cache_creation_input_tokens", 0)
            total += inp + u.get("output_tokens", 0)
            cached += u.get("cache_read_input_tokens", 0)
            out += u.get("output_tokens", 0)
    role = "sub-agent" if "subagents" in path.parts or path.name.startswith("agent-") else "main"
    return {"host": "claude", "role": role, "total": total, "cached": cached, "out": out, "calls": calls, "waits": 0}


def usage(repo: pathlib.Path, days: float) -> None:
    roots = worktrees(repo)
    rows = [r for f in recent(pathlib.Path.home() / ".codex/sessions", days) if (r := codex_session(f, roots))]
    for root in roots:
        folder = pathlib.Path.home() / ".claude/projects" / re.sub(r"[^A-Za-z0-9]", "-", root)
        rows += [r for f in recent(folder, days) if (r := claude_session(f))["total"]]
    if not rows:
        print(f"no sessions for this repo in the last {days:g} day(s)")
        return
    m = lambda n: f"{n / 1e6:.1f}M"
    total = sum(r["total"] for r in rows)
    print(f"last {days:g} day(s): {len(rows)} sessions, {m(total)} tokens ({sum(r['cached'] for r in rows) * 100 // max(total, 1)} % cached input, {m(sum(r['out'] for r in rows))} output)")
    groups: dict = {}
    for r in rows:
        g = groups.setdefault((r["host"], r["role"]), [0, 0, 0, 0])
        g[0] += 1; g[1] += r["total"]; g[2] += r["calls"]; g[3] += r["waits"]
    for (host, role), (n, tot, calls, waits) in sorted(groups.items(), key=lambda x: -x[1][1]):
        ctx = f", ~{tot // max(calls, 1) // 1000}k per call" if calls else ""
        print(f"  {m(tot):>7}  {host:6} {role:16} {n:3} sessions, {calls} calls{ctx}" + (f", {waits} waits" if waits else ""))
    hints = []
    if any(r["waits"] > 20 for r in rows):
        hints.append("a session waited more than 20 times: wait once with a long timeout instead of polling")
    if any(r["calls"] and r["total"] / r["calls"] > 100_000 for r in rows):
        hints.append("calls average over 100k tokens of context: shorter sessions and runs, compact earlier, cap tool output")
    for h in hints:
        print("  → " + h)


def audit(repo: pathlib.Path, hook_input: dict, hook: bool) -> list[str]:
    cfg = config(repo)
    models = session_model(hook_input, cfg) + role_models(repo) + host_settings(repo)
    if hook:
        return models
    return (
        models
        + always_loaded(repo, cfg["always_loaded_kb"])
        + plan(repo, cfg)
        + big_docs(repo, cfg)
    )


def main() -> None:
    args = sys.argv[1:]
    repo = pathlib.Path(subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or ".")
    if "--usage" in args:
        rest = args[args.index("--usage") + 1 :]
        usage(repo, float(rest[0]) if rest and rest[0].replace(".", "").isdigit() else 1)
        return
    hook_input = {}
    if "--hook" in args:
        raw = sys.stdin.read()
        hook_input = json.loads(raw) if raw.strip() else {}
    findings = audit(repo, hook_input, "--hook" in args)
    if findings:
        print("Token audit (agent-kit) — fix before spending tokens where it says so:")
        for f in findings:
            print("- " + f)
    elif "--hook" not in args:
        print("token audit: ok")
    sys.exit(1 if findings and "--strict" in args else 0)


if __name__ == "__main__":
    main()
