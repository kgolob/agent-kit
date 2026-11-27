"""Normalize usage exported by coding hosts into per-session measurements."""
from __future__ import annotations

import json
import pathlib
import re
import statistics
import subprocess
import time
from collections import defaultdict
from dataclasses import dataclass

METRICS = ("input", "cache_read", "cache_write", "output", "tool_calls", "waits", "short_waits")
WAIT_TOOLS = {"wait", "wait_agent", "wait_for_agent", "sleep"}
# A wait that returns before the work does costs a whole response at full context. A wait
# on an agent returns the moment the agent finishes, so a long timeout costs nothing extra.
LONG_WAIT_MS = 600_000


def is_short_wait(name, arguments):
    if name == "sleep":
        return True
    try:
        timeout = json.loads(arguments or "{}").get("timeout_ms")
    except (ValueError, AttributeError):
        timeout = None
    return not isinstance(timeout, (int, float)) or timeout < LONG_WAIT_MS


@dataclass
class Session:
    source: str
    role: str
    metrics: dict[str, int | None]
    response_input: list[int | None]


def json_rows(path, *, strict=False):
    with path.open(encoding="utf-8", errors="ignore" if not strict else "strict") as stream:
        for line_number, line in enumerate(stream, 1):
            if not line.strip():
                continue
            try:
                row = json.loads(line)
                if isinstance(row, dict):
                    yield line_number, row
                    continue
            except ValueError:
                pass
            if strict:
                raise ValueError(f"{path}, line {line_number}: expected a JSON object")


def complete_sum(values):
    values = list(values)
    return sum(values) if values and all(value is not None for value in values) else None


def from_responses(source, role, responses):
    return Session(
        source, role,
        {key: complete_sum(row.get(key) for row in responses) for key in METRICS},
        [row.get("input") for row in responses],
    )


def codex_session(path, roots):
    meta, total = {}, None
    response_input = []
    tool_calls = waits = short_waits = 0
    for _, row in json_rows(path):
        payload = row.get("payload")
        if not isinstance(payload, dict):
            continue
        if row.get("type") == "session_meta":
            meta = meta or payload
        elif payload.get("type") == "token_count" and payload.get("info"):
            info = payload["info"]
            latest = info.get("total_token_usage")
            if latest and latest != total:
                total = latest
                response_input.append((info.get("last_token_usage") or {}).get("input_tokens"))
        elif row.get("type") == "response_item" and payload.get("type") in (
            "function_call", "custom_tool_call", "local_shell_call",
        ):
            tool_calls += 1
            name = (payload.get("name") or "").split("__")[-1]
            if name in WAIT_TOOLS:
                waits += 1
                short_waits += is_short_wait(name, payload.get("arguments"))
    cwd = meta.get("cwd")
    if not total or not cwd or not any(pathlib.Path(cwd).is_relative_to(root) for root in roots):
        return None
    role = meta.get("agent_role") or ("sub-agent" if "subagent" in json.dumps(meta.get("source")) else "main")
    return Session("codex", role, {
        "input": total.get("input_tokens"),
        "cache_read": total.get("cached_input_tokens"),
        "cache_write": total.get("cache_creation_input_tokens"),
        "output": total.get("output_tokens"),
        "tool_calls": tool_calls,
        "waits": waits,
        "short_waits": short_waits,
    }, response_input)


def claude_session(path):
    responses = {}
    for line_number, row in json_rows(path):
        if row.get("type") != "assistant":
            continue
        message = row.get("message") or {}
        usage = message.get("usage")
        if not usage or not any(key in usage for key in ("input_tokens", "output_tokens")):
            continue
        cache_read = usage.get("cache_read_input_tokens") or 0
        cache_write = usage.get("cache_creation_input_tokens") or 0
        responses[message.get("id") or row.get("uuid") or line_number] = {
            "input": (usage.get("input_tokens") or 0) + cache_read + cache_write,
            "cache_read": cache_read,
            "cache_write": cache_write,
            "output": usage.get("output_tokens"),
        }
    if not responses:
        return None
    role = "sub-agent" if "subagents" in path.parts or path.name.startswith("agent-") else "main"
    return from_responses("claude", role, list(responses.values()))


def external_sessions(path):
    sessions = defaultdict(dict)
    for line_number, row in json_rows(path, strict=True):
        for key in ("source", "role", "session", "response_id"):
            if not isinstance(row.get(key), str) or not row[key].strip():
                raise ValueError(f"{path}, line {line_number}: {key} must be a non-empty string")
        for key in METRICS:
            value = row.get(key)
            if value is not None and (type(value) is not int or value < 0):
                raise ValueError(f"{path}, line {line_number}: {key} must be a non-negative integer or null")
        group = row["source"], row["session"], row["role"]
        sessions[group][row["response_id"]] = row
    return [
        from_responses(source, role, list(responses.values()))
        for (source, _, role), responses in sessions.items()
    ]


def recent(folder, days):
    cutoff = time.time() - days * 86400
    return [path for path in folder.rglob("*.jsonl") if path.stat().st_mtime >= cutoff]


def local_sessions(repo, days):
    result = subprocess.run(["git", "-C", str(repo), "worktree", "list", "--porcelain", "-z"],
                            capture_output=True, text=True)
    roots = [field[9:] for field in result.stdout.split("\0") if field.startswith("worktree ")] or [str(repo)]
    home = pathlib.Path.home()
    rows = [row for path in recent(home / ".codex/sessions", days) if (row := codex_session(path, roots))]
    for root in set(roots):
        folder = home / ".claude/projects" / re.sub(r"[^A-Za-z0-9]", "-", root)
        rows.extend(row for path in recent(folder, days) if (row := claude_session(path)))
    return rows


def summarize(rows):
    inputs = [value for row in rows for value in row.response_input]
    return {
        **{key: complete_sum(row.metrics.get(key) for row in rows) for key in METRICS},
        "responses": len(inputs),
        "median_input": statistics.median(inputs) if inputs and None not in inputs else None,
    }


def report(rows):
    if not rows:
        print("No usage records found.")
        return
    groups = defaultdict(list)
    for row in rows:
        groups[row.source, row.role].append(row)
    labels = {
        "responses": "responses", "input": "input", "cache_read": "cache reads",
        "cache_write": "cache writes", "output": "output", "median_input": "median input per response",
        "tool_calls": "tool calls", "waits": "direct wait calls",
        "short_waits": "waits under 10 minutes",
    }
    short = 0
    for (source, role), sessions in sorted(groups.items()):
        summary = summarize(sessions)
        values = [f"{label} {format_measurement(summary[key])}" for key, label in labels.items()]
        print(f"{source} {role} ({len(sessions)} sessions): " + ", ".join(values))
        short += summary["short_waits"] or 0
    if short:
        print(f"hint: {short:,} waits returned before the work did, each a full response — "
              "wait on an agent once with timeout_ms 1800000 and wait again on timeout; never sleep")


def format_measurement(value):
    if value is None:
        return "unknown"
    if isinstance(value, float) and not value.is_integer():
        return f"{value:,.1f}"
    return f"{int(value):,}"
