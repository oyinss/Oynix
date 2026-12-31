"""History and planner fields in ai-usage, with no network and no real state."""
import importlib.machinery
import importlib.util
import io
import json
import os
from pathlib import Path
import stat
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest import mock

sys.dont_write_bytecode = True
SCRIPT = os.environ.get("AI_USAGE") or Path(__file__).resolve().parents[1] / "local/bin/ai-usage"
loader = importlib.machinery.SourceFileLoader("ai_usage", str(SCRIPT))
ai_usage = importlib.util.module_from_spec(importlib.util.spec_from_loader("ai_usage", loader))
loader.exec_module(ai_usage)

NOW = 1_800_000_000
WEEK = 7 * 86400


def fake(used=10.0, resets_at=NOW + 86400, error=""):
    def fetch_claude():
        windows = [] if error else [{"id": "weekly", "label": "Weekly", "used_percent": used,
                                     "resets_in": 1, "resets_at": resets_at}]
        return {"id": "claude", "label": "Claude", "plan": "Pro", "windows": windows,
                "extras": [], "notes": [], "error": error, "source": "~/.claude/.credentials.json"}
    return fetch_claude


class HistoryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.dir = Path(temp.name) / "ai-usage"
        self.file = self.dir / "history.json"
        patch = mock.patch.object(ai_usage, "STATE_DIR", self.dir)
        patch.start()
        self.addCleanup(patch.stop)

    def run_main(self, *fetchers, now=NOW, args=()):
        out = io.StringIO()
        with mock.patch.object(ai_usage, "FETCHERS", fetchers), redirect_stdout(out), redirect_stderr(io.StringIO()), \
                mock.patch.object(ai_usage.time, "time", lambda: now), mock.patch.object(sys, "argv", ["ai-usage", *args]):
            self.assertEqual(ai_usage.main(), 0)
        return json.loads(out.getvalue())["providers"]

    def test_readings_survive_a_restart_and_unchanged_ones_are_merged(self):
        self.run_main(fake(10.0))
        self.run_main(fake(10.0), now=NOW + 300)
        [claude] = self.run_main(fake(12.0), now=NOW + 600)
        self.assertEqual(claude["history"], [[NOW, NOW + 300, 10.0, NOW + 86400],
                                             [NOW + 600, NOW + 600, 12.0, NOW + 86400]])
        [cached] = self.run_main(args=["--cached"], now=NOW + 900)
        self.assertEqual((cached["fetched_at"], cached["windows"][0]["used_percent"]), (NOW + 600, 12.0))
        self.assertEqual(len(cached["history"]), 2)

    def test_failure_keeps_the_last_good_reading_and_records_nothing(self):
        self.run_main(fake(10.0))
        [claude] = self.run_main(fake(error="Claude usage HTTP 500"), now=NOW + 300)
        self.assertEqual(claude["windows"], [])
        self.assertEqual(claude["last_good"]["fetched_at"], NOW)
        self.assertEqual(len(claude["history"]), 1)

    def test_reset_starts_a_new_row_even_at_the_same_percentage(self):
        self.run_main(fake(5.0, NOW + 100))
        [claude] = self.run_main(fake(5.0, NOW + 100 + WEEK), now=NOW + 200)
        self.assertEqual(len(claude["history"]), 2)

    def test_unused_sliding_window_does_not_grow_the_file(self):
        for step in range(5):
            [claude] = self.run_main(fake(0.0, NOW + step * 7200 + WEEK), now=NOW + step * 7200)
        self.assertEqual(len(claude["history"]), 1)

    def test_old_and_out_of_order_readings(self):
        self.run_main(fake(10.0))
        rows = [[NOW, NOW, 10.0, NOW + 86400]]
        ai_usage.record_reading(rows, NOW - 50, 4.0, NOW + 86400)
        ai_usage.record_reading(rows, NOW + 90000, 4.0, NOW + 86400)
        self.assertEqual(len(rows), 1)
        later = NOW + 40 * 86400
        [claude] = self.run_main(fake(1.0, later + WEEK), now=later)
        self.assertEqual(len(claude["history"]), 1)

    def test_file_is_private_and_holds_no_paths_or_errors(self):
        self.run_main(fake(10.0))
        self.run_main(fake(error="bad"))
        self.assertEqual(stat.S_IMODE(self.file.stat().st_mode), 0o600)
        text = self.file.read_text()
        for word in ("credentials", "source", "bad", "error"):
            self.assertNotIn(word, text)

    def test_damaged_file_is_set_aside_and_unwritable_folder_is_harmless(self):
        self.dir.mkdir()
        self.file.write_text("{broken")
        [claude] = self.run_main(fake(10.0))
        self.assertEqual(claude["primary"], 10.0)
        self.assertEqual(self.file.with_suffix(".damaged").read_text(), "{broken")
        with mock.patch.object(ai_usage, "save_history", side_effect=PermissionError):
            self.assertEqual(self.run_main(fake(11.0))[0]["primary"], 11.0)

    def test_secrets_in_provider_errors_are_hidden(self):
        secret = "sk-abcDEF1234567890abcDEF1234567890"
        [claude] = self.run_main(fake(error=f"Incorrect API key provided: {secret}. Try again"))
        self.assertEqual(claude["error"], "Incorrect API key provided: [hidden]. Try again")

    def test_expired_codex_log_window_is_dropped(self):
        obj = {"primary": {"used_percent": 5, "window_minutes": 10080, "resets_at": NOW - 10}}
        self.assertEqual(ai_usage.windows_from_rate_limits_object(obj, NOW - 60, NOW, "codex"), [])
        obj["primary"]["resets_at"] = NOW + 10
        self.assertEqual(len(ai_usage.windows_from_rate_limits_object(obj, NOW - 60, NOW, "codex")), 1)

    def test_only_account_wide_windows_count_as_weekly(self):
        kinds = [ai_usage.window_kind(w) for w in (
            {"id": "weekly", "label": "Weekly"}, {"id": "x", "label": "Spark · Weekly"},
            {"id": "rolling", "label": "Rolling"}, {"id": "primary", "label": "Monthly"})]
        self.assertEqual(kinds, ["weekly", "other", "session", "monthly"])


if __name__ == "__main__":
    unittest.main()
