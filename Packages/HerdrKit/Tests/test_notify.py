import runpy
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

tests = Path(__file__).resolve().parent
Watcher = runpy.run_path(str(tests.parents[2] / "App/Resources/Notify/herdr-notify.py"))["Watcher"]


class StartupTests(unittest.TestCase):
    @patch("subprocess.run")
    def test_startup(self, read):
        read.return_value.stdout = (tests / "HerdrKitTests/Fixtures/startup.txt").read_bytes()
        apns = Mock()
        watcher = Watcher(apns, {})
        terminal = {"address": "t7", "state": "live", "status": None}
        prompt = {"startup/trust": {"app": "codex", "kind": "permission", "state": "blocked"}}

        def status(records, value=None):
            watcher.apply({"type": "status", "terminal": "t7",
                           "data": {"records": records, "status": value, "reported": True}})

        watcher.apply({"type": "created", "data": terminal.copy()})
        status(prompt)
        apns.send.assert_called_once()
        alert = apns.send.call_args.args[0]["aps"]["alert"]
        self.assertEqual(alert["title"], "t7 needs you")
        self.assertEqual(alert["body"], "Trust this folder?\n1. Trust and continue  ·  2. Back to Agent Command Center")
        watcher.apply({"type": "size", "terminal": "t7", "data": {"cols": 80}})
        status(prompt)
        status({})
        status({}, {"app": "codex", "state": "idle"})
        apns.send.assert_called_once()

        watcher = Watcher(apns, {})
        watcher.snapshot([{**terminal, "records": prompt}])
        status(prompt)
        status({}, {"app": "codex", "state": "idle"})
        status({"b1q9b3z3w": {"app": "claude-code", "state": "blocked"}})
        status(prompt, {"app": "codex", "state": "idle"})
        apns.send.assert_called_once()

        status(prompt)
        status({})
        status(prompt)
        self.assertEqual(apns.send.call_count, 3)


if __name__ == "__main__":
    unittest.main()
