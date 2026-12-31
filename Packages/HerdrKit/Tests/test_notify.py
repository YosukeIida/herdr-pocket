import contextlib
import io
import json
import os
import runpy
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

tests = Path(__file__).resolve().parent
script = tests.parents[2] / "App/Resources/Notify/herdr-notify.py"
prompt = {"startup/trust": {"app": "codex", "kind": "permission", "state": "blocked"}}


def terminal(state, turn=0, **fields):
    return {"address": "t7", "state": "live", "turn": turn,
            "status": {"state": state} if state else None, **fields}


class NotifyTests(unittest.TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.addCleanup(patch.stopall)
        patch.dict(os.environ, HOME=home.name).start()
        self.directory = Path(home.name) / ".config/herdr-ios"
        (self.directory / "devices").mkdir(parents=True)
        self.state = self.directory / "notify-state.json"
        (self.directory / "apns.json").write_text(json.dumps(dict(bundle_id="app", key_id="key", team_id="team")))
        self.register("one")
        self.register("other", "another.bundle")
        self.now = 1000
        self.up = True
        self.calls = []
        self.responses = {}
        self.hc = []
        self.module = runpy.run_path(str(script))
        patch("time.time", side_effect=lambda: self.now).start()
        patch("subprocess.run", side_effect=self.command).start()
        self.events = patch("subprocess.Popen").start()
        self.worker = None
        self.addCleanup(self.stop)

    def register(self, token, bundle="app"):
        (self.directory / "devices" / (token + ".json")).write_text(json.dumps(dict(token=token, bundle=bundle)))

    def command(self, cmd, **kwargs):
        if cmd[0] == "pgrep":
            return subprocess.CompletedProcess(cmd, int(not self.up))
        if cmd[0] == "openssl":
            return subprocess.CompletedProcess(cmd, 0, b"\x30\x06\x02\x01a\x02\x01b")
        if cmd[0] == "curl":
            phone = cmd[-1].split("/")[-1]
            header, data = kwargs["input"].decode().splitlines()
            payload = json.loads(json.loads(data.split(" = ", 1)[1]))
            self.calls.append((phone, payload, cmd, header, self.now))
            reply = self.responses.get(phone, [])
            code = reply.pop(0) if reply else "200"
            return subprocess.CompletedProcess(cmd, 7 if code == "000" else 0, ("\n" + code).encode(), b"")
        self.hc.append(cmd[1:])
        if cmd[1:] == ["server", "status", "--json"]:
            return subprocess.CompletedProcess(cmd, 0, b'{"core":{"id":"mac"}}')
        if cmd[1:] == ["read", "t7", "--lines", "0"]:
            return subprocess.CompletedProcess(cmd, 0, (tests / "HerdrKitTests/Fixtures/startup.txt").read_bytes())
        raise AssertionError(cmd)

    def stop(self):
        if self.worker:
            with self.w.condition:
                self.w.connected = False
                self.w.condition.notify_all()
            self.worker.join(2)
            self.assertFalse(self.worker.is_alive())
            self.worker = None

    def connect(self, *records, core="mac", **cfg):
        self.stop()
        apns = self.module["APNs"]()
        apns.token = lambda: "fake.jwt.signature"
        self.w = self.module["Watcher"](apns, cfg, core)
        self.worker = threading.Thread(target=self.w.deliver, daemon=True)
        self.worker.start()
        self.feed({"seq": 0, "terminals": records})

    def feed(self, line, wait=True):
        with self.w.condition:
            self.w.apply(line)
            if wait:
                self.assertTrue(self.w.condition.wait_for(
                    lambda: all(due > self.now for a in self.w.agents.values()
                                for _, due in a["pending"].values()), timeout=2))

    def event(self, kind, **data):
        self.feed({"method": "event", "params": {"type": kind, "terminal": "t7", "data": data}})

    def status(self, state=None, records=None):
        self.event("status", status={"state": state} if state else None, records=records)

    def test_snapshot_restart_missed_and_turn(self):
        self.connect(terminal("working", 1))
        self.connect(terminal("blocked", 2))
        self.connect(terminal("blocked", 2))
        self.assertEqual(len(self.calls), 1)
        self.event("turn", turn=3, state="blocked")
        self.event("turn", turn=3, state="blocked")
        self.status("blocked")
        self.assertEqual(len(self.calls), 2)
        for turn in (4, 4):
            self.feed({"method": "missed", "params": {"seq": 8, "terminals": [terminal("blocked", turn)]}})
        self.feed({"seq": 7, "type": "status", "terminal": "t7", "data": {"status": {"state": "working"}}})
        self.status("blocked")
        self.assertEqual(len(self.calls), 3)
        self.connect(terminal("idle", 5))
        self.assertEqual(self.calls[-1][1]["aps"]["alert"]["title"], "t7 finished")

    def test_status_then_turn_or_reconnect(self):
        self.connect(terminal("working"))
        self.status("blocked")
        self.event("turn", turn=1, state="blocked")
        self.status("working")
        self.status("blocked")
        self.connect(terminal("blocked", 2))
        self.assertEqual(len(self.calls), 2)

    def test_first_run_corrupt_atomic_replace_and_core(self):
        for value in (None, "{", '{"core":"mac","agents":{"t7":null}}'):
            if value:
                self.state.write_text(value)
            self.connect(terminal("blocked"))
            self.assertFalse(self.calls)
        with self.state.open() as previous:
            self.status("working")
            self.assertEqual(json.load(previous)["agents"]["t7"]["word"], "blocked")
        self.connect(terminal("blocked"), core="other")
        self.assertFalse(self.calls)
        for core in ("mac", "other"):
            self.connect(terminal("working"), core=core)
            self.status("blocked")
            phone, payload, cmd, header, _ = self.calls[-1]
            self.assertEqual(phone, "one")
            self.assertEqual(payload["herdr"], {"t": "t7", "core": core})
            self.assertEqual(payload["aps"]["thread-id"], core + ":t7")
            self.assertIn("apns-collapse-id: " + core + ":t7", cmd)
            self.assertNotIn("fake.jwt.signature", " ".join(cmd))
            self.assertIn("authorization: bearer fake.jwt.signature", header)
            self.assertIn("--config", cmd)
        self.assertEqual(len(self.calls), 2)

    def test_queued_completion_survives_idle(self):
        self.connect(terminal("working"))
        with self.w.condition:
            self.feed({"type": "status", "terminal": "t7", "data": {"status": {"state": "done"}}}, wait=False)
            self.status("idle")
        self.assertEqual([c[1]["aps"]["alert"]["title"] for c in self.calls], ["t7 finished"])

    def test_completion_retry_survives_idle_until_next_work_or_question(self):
        for state in ("idle", "working", "blocked"):
            with self.subTest(state=state):
                self.calls.clear()
                self.responses["one"] = ["503"]
                self.connect(terminal("working"), on=["done"])
                self.status("done")
                self.status("idle")
                self.status(state)
                self.now += 3
                self.connect(terminal(state, 1), on=["done"])
                self.assertEqual(len(self.calls), 2 if state == "idle" else 1)

    def test_completion_after_startup_during_disconnect(self):
        self.connect(terminal(None, records=prompt))
        self.connect(terminal("idle"))
        self.assertFalse(self.calls)
        self.connect(terminal(None, records=prompt), core="new")
        self.connect(terminal("done", 1), core="new")
        self.assertEqual([c[1]["aps"]["alert"]["title"] for c in self.calls], ["t7 finished"])

    def test_failed_replace_leaves_only_previous_state(self):
        self.connect(terminal("idle"))
        previous = self.state.read_bytes()
        files = set(self.directory.iterdir())
        with patch("os.replace", side_effect=PermissionError):
            self.status("working")
            self.status("idle")
        self.assertEqual(self.state.read_bytes(), previous)
        self.assertEqual(set(self.directory.iterdir()), files)

    def test_retry_only_failed_phone_across_restart(self):
        for token in ("two", "gone", "bad"):
            self.register(token)
        self.responses = {"two": ["000", "429", "503", "502", "500"],
                          "gone": ["410"], "bad": ['{"reason":"BadDeviceToken"}\n400']}
        self.connect(terminal("working"))
        self.status("blocked")
        for delta in (2, 1, 15, 60, 240, 500):
            self.now += delta
            self.connect(terminal("blocked", 1))
        self.assertEqual([t for phone, *_, t in self.calls if phone == "two"], [1000, 1003, 1018, 1078, 1318])
        self.assertCountEqual([c[0] for c in self.calls if c[0] != "two"], ["one", "gone", "bad"])

    def test_log_names_each_delivery_result(self):
        self.responses["one"] = ["500"]
        device, payload = {"token": "one", "name": "Phone"}, {"aps": {"alert": {"title": "Work \x1b\nfinished é"}}, "herdr": {"t": "t7"}}
        apns = self.module["APNs"]()
        apns.token = Mock(return_value="jwt")
        with contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertTrue(apns.send(device, payload))
            self.assertFalse(apns.send(device, payload))
        failed, sent = output.getvalue().splitlines()
        self.assertIn("push to Phone failed: 500", failed)
        self.assertTrue(sent.endswith("push to Phone sent: t7 Work finished é"))

    def test_unwritable_log_does_not_resend(self):
        payload = {"aps": {"alert": {"title": "Work finished"}}}
        apns = self.module["APNs"]()
        apns.token = Mock(return_value="jwt")
        with contextlib.redirect_stdout(io.TextIOWrapper(io.BytesIO(), "utf-8")):
            self.assertFalse(apns.send({"token": "one", "name": "Phone \ud83d"}, payload))
        with patch("builtins.print", side_effect=OSError):
            self.assertFalse(apns.send({"token": "one"}, payload))

    def test_answer_or_removal_before_retry(self):
        for action in ("idle", "removed", "finished"):
            self.calls.clear()
            self.responses["one"] = ["429"]
            self.connect(terminal("working"), on=["blocked"])
            self.status("blocked")
            if action == "idle":
                self.status("idle")
            else:
                self.event(action)
            self.now += 4
            self.feed({"method": "missed", "params": {"seq": 1, "terminals": [terminal("idle", 1)]}})
            self.assertEqual(len(self.calls), 1)

    def test_answer_cancels_retry_while_curl_runs(self):
        self.connect(terminal("working"), on=["blocked"])
        self.responses["one"] = ["503"]
        started, finish, timed_out = threading.Event(), threading.Event(), threading.Event()
        send = self.w.apns.send

        def slow(*args):
            started.set()
            if not finish.wait(2):
                timed_out.set()
            return send(*args)

        self.w.apns.send = slow
        self.feed({"type": "status", "terminal": "t7", "data": {"status": {"state": "blocked"}}}, wait=False)
        self.assertTrue(started.wait(1))
        self.status("idle")
        self.assertFalse(timed_out.is_set())
        finish.set()
        self.stop()
        self.now += 5
        self.connect(terminal("idle", 1))
        self.assertEqual(len(self.calls), 1)

    def test_startup(self):
        self.connect()
        self.feed({"type": "created", "data": terminal(None)})
        self.status(records=prompt)
        alert = self.calls[0][1]["aps"]["alert"]
        self.assertEqual(alert["title"], "t7 needs you")
        self.assertEqual(alert["body"], "Trust this folder?\n1. Trust and continue  ·  2. Back to Agent Command Center")
        self.event("size", cols=80)
        self.status(records=prompt)
        self.status()
        self.status("idle")
        self.connect(terminal(None, records=prompt), core="new")
        self.status(records=prompt)
        self.status("idle")
        self.status(records={"b1q9b3z3w": {"app": "claude-code", "state": "blocked"}})
        self.status("idle", prompt)
        self.assertEqual(len(self.calls), 1)
        self.status(records=prompt)
        self.status()
        self.status(records=prompt)
        self.assertEqual(len(self.calls), 3)

    def test_subagents_and_on(self):
        child = terminal("working", parent="t1")
        self.connect(child)
        self.status("blocked")
        self.connect(child, subagents=True, on=["done"])
        self.status("blocked")
        self.status("idle")
        self.assertEqual([c[1]["aps"]["alert"]["title"] for c in self.calls], ["t7 finished"])

    def test_events_reconnect_and_retry_without_more_events(self):
        pushed = threading.Event()
        self.responses["one"] = ["503"]
        (self.directory / "notify.json").write_text('{"on":["blocked"]}')

        def stream():
            yield json.dumps({"seq": 1, "terminals": [terminal("blocked", 1)]})
            self.assertTrue(pushed.wait(2))

        def command(cmd, **kwargs):
            result = self.command(cmd, **kwargs)
            if len(self.calls) == 2:
                pushed.set()
            return result

        def first():
            yield json.dumps({"seq": 0, "terminals": [terminal("working")]})

        streams = iter([first(), stream()])
        self.events.side_effect = lambda *a, **kw: Mock(stdout=next(streams), returncode=0)
        run = self.module["run"]
        with patch.dict(run.__globals__, DELAYS=(0,)), patch("subprocess.run", side_effect=command), \
                patch.object(self.module["APNs"], "token", return_value="fake"), \
                patch("time.sleep", side_effect=[None, StopIteration]), self.assertRaises(StopIteration):
            run()
        self.assertEqual(self.events.call_count, 2)
        self.assertEqual(self.events.call_args.args[0][1:], ["events", "--json"])
        self.assertEqual([c[1]["herdr"] for c in self.calls], [{"t": "t7", "core": "mac"}] * 2)

    def test_stopped_core(self):
        self.up = False
        with patch("time.sleep", side_effect=StopIteration), self.assertRaises(StopIteration):
            self.module["run"]()
        self.module["dialog"]("t7")
        self.assertFalse(self.hc)
        self.events.assert_not_called()

    def test_core_stops_before_events(self):
        with patch("subprocess.run", side_effect=[subprocess.CompletedProcess([], 0),
                   subprocess.CompletedProcess([], 0, b'{"core":{"id":"mac"}}'),
                   subprocess.CompletedProcess([], 1), StopIteration]), self.assertRaises(StopIteration):
            self.module["run"]()
        self.events.assert_not_called()

    def test_test_option_and_launchd(self):
        with patch.dict(sys.modules, {"cryptography": None}), patch.object(sys, "argv", [str(script), "--test"]):
            runpy.run_path(str(script), run_name="__main__")
        self.assertEqual([c[0] for c in self.calls], ["one"])
        self.assertEqual(self.calls[0][1]["aps"]["alert"]["title"], "Herdr Pocket")
        self.assertFalse(self.hc)
        installer = script.with_name("install-service.sh").read_text()
        self.assertIn("dev.herdr.notify", installer)
        self.assertIn('script="$d/herdr-notify.py"', installer)
        self.assertIn("launchctl bootstrap", installer)


if __name__ == "__main__":
    unittest.main()
