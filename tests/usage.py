import json
import pathlib
import tempfile
import unittest

from lib.usage_report import claude_session, codex_session, external_sessions, summarize


class UsageTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = pathlib.Path(directory.name) / "session.jsonl"

    def write(self, *rows):
        self.path.write_text("".join(json.dumps(row) + "\n" for row in rows))

    def test_claude_counts_each_message_once(self):
        def response(identifier, output):
            return {"type": "assistant", "message": {"id": identifier, "usage": {
                "input_tokens": 2, "cache_read_input_tokens": 80,
                "cache_creation_input_tokens": 18, "output_tokens": output}}}
        self.write(response("a", 1), response("a", 3), response("a", 3), response("b", 7))
        row = claude_session(self.path)
        self.assertEqual(summarize([row]), {
            "input": 200, "cache_read": 160, "cache_write": 36, "output": 10,
            "responses": 2, "median_input": 100, "tool_calls": None, "waits": None,
            "short_waits": None,
        })

    def test_codex_distinguishes_responses_from_parallel_tools_and_unknown_cache_writes(self):
        def count(input_tokens, total):
            return {"type": "event_msg", "payload": {"type": "token_count", "info": {
                "total_token_usage": total, "last_token_usage": {"input_tokens": input_tokens}}}}
        def call(name, **arguments):
            return {"type": "response_item", "payload": {
                "type": "function_call", "name": name, "arguments": json.dumps(arguments)}}
        def total(input_tokens, cached, output):
            return {"input_tokens": input_tokens, "cached_input_tokens": cached, "output_tokens": output}
        first = count(100, total(100, 80, 4))
        self.write({"type": "session_meta", "payload": {"cwd": "/repo/work", "agent_role": "reviewer"}},
                   call("read"), call("wait_agent", timeout_ms=60000), first, first, call("write"),
                   call("wait_agent", timeout_ms=1800000), call("sleep", duration_ms=45000),
                   count(180, total(280, 220, 10)))
        self.assertIsNone(codex_session(self.path, ["/repo/wo"]))
        row = codex_session(self.path, ["/repo"])
        self.assertEqual(row.role, "reviewer")
        self.assertEqual(summarize([row]), {
            "input": 280, "cache_read": 220, "cache_write": None, "output": 10,
            "responses": 2, "median_input": 140, "tool_calls": 5, "waits": 3,
            "short_waits": 2,
        })

    def test_codex_fork_keeps_its_own_role_when_the_parent_meta_is_embedded(self):
        usage = {"type": "event_msg", "payload": {"type": "token_count", "info": {
            "total_token_usage": {"input_tokens": 50, "cached_input_tokens": 40, "output_tokens": 2},
            "last_token_usage": {"input_tokens": 50}}}}
        self.write({"type": "session_meta", "payload": {"cwd": "/repo", "agent_role": "verifier"}},
                   {"type": "session_meta", "payload": {"cwd": "/repo", "source": "cli"}},
                   usage)
        self.assertEqual(codex_session(self.path, ["/repo"]).role, "verifier")

    def test_external_input_carries_explicit_zero_and_unknown_separately(self):
        common = {"source": "other", "session": "s", "role": "implementer"}
        self.write({**common, "response_id": "r1", "input": 99, "output": 3},
                   {**common, "response_id": "r1", "input": 100, "output": 4, "cache_read": 0},
                   {**common, "response_id": "r2", "input": 300, "tool_calls": 0})
        self.assertEqual(summarize(external_sessions(self.path)), {
            "input": 400, "cache_read": None, "cache_write": None, "output": None,
            "responses": 2, "median_input": 200, "tool_calls": None, "waits": None,
            "short_waits": None,
        })

    def test_invalid_external_input_identifies_the_line(self):
        self.write({"source": "other", "session": "s", "role": "main", "response_id": "r", "input": -1})
        with self.assertRaisesRegex(ValueError, "line 1.*input"):
            external_sessions(self.path)


if __name__ == "__main__":
    unittest.main()
