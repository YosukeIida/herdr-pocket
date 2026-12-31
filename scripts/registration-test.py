import os
import signal
from pathlib import Path
import subprocess
import tempfile
import time

source = (Path(__file__).resolve().parents[1] / "App/Sources/Notify/Push.swift").read_text()
script = source.split('let script = #"""', 1)[1].split('"""#', 1)[0]
with tempfile.TemporaryDirectory() as home:
    devices = Path(home) / ".config/herdr-ios/devices"
    env = dict(os.environ, HOME=home)
    command = ["dash", "-c", script, "sh", "phone"]
    original = rb'{"name":"a\nb","token":"abc"}'
    subprocess.run(command, env=env, input=original, check=True)
    for sig in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
        with subprocess.Popen(command, env=env, stdin=subprocess.PIPE) as process:
            for _ in range(100):
                if list(devices.glob(".registration.*")):
                    break
                time.sleep(0.01)
            else:
                raise AssertionError("registration never started")
            process.send_signal(sig)
            assert process.wait(timeout=2) == 128 + sig, sig
        assert not list(devices.glob(".registration.*"))
        assert (devices / "phone.json").read_bytes() == original
