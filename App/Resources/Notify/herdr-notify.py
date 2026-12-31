#!/usr/bin/env python3
"""herdr-notify: push notifications for Herdr for iOS, sent from your box.

Follows `hc events` and sends an Apple push to every phone registered for the
bundle id in apns.json when an agent starts needing you (blocked) or finishes a
turn. It talks to Apple directly over HTTP/2 (curl); nothing goes through a
third-party relay. It never starts herdr-core: while the core is stopped, it waits.

Turn accounting follows zzulanas/herdr-ios@736724a, App/Resources/Notify/herdr-notify.py (Apache-2.0).

Files (all under ~/.config/herdr-ios):
  apns.json      {"key_id", "team_id", "bundle_id", "key_path"}  (the app writes it)
  AuthKey.p8     your APNs auth key (chmod 600)
  devices/*.json {"token", "env": "sandbox"|"production", "name", "bundle"}  (one per phone)
  notify-state.json  last observed turns and outstanding deliveries per phone
  notify.json    optional: {"on": ["blocked", "done"], "subagents": false}

Usage: herdr-notify.py            run (as the service install-service.sh sets up)
       herdr-notify.py --test     send a test notification to every phone
"""
import base64, glob, hashlib, json, math, os, re, subprocess, sys, tempfile, threading, time

NOTIFIER_VERSION = 2
HOME = os.path.expanduser("~")
DIR = os.path.join(HOME, ".config", "herdr-ios")
HC = next((p for p in [os.path.join(HOME, ".local/bin/hc"), "/usr/local/bin/hc", "/usr/bin/hc"] if os.path.exists(p)), "hc")
STATE = os.path.join(DIR, "notify-state.json")
WAITING = {"blocked", "error", "startup"}
DELAYS = (3, 15, 60, 240)


def log(*a):
    try:
        print(time.strftime("%H:%M:%S"), *a, flush=True)
    except (OSError, UnicodeError):
        pass


def load(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except Exception:
        return default


# ---------------------------------------------------------------- APNs

def b64url(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def der_to_raw(sig):
    """ECDSA DER signature -> raw r||s (64 bytes) as JWT ES256 wants."""
    i = 2 + (1 if sig[1] & 0x80 else 0)  # skip SEQUENCE header
    rl = sig[i + 1]; r = sig[i + 2:i + 2 + rl]; i += 2 + rl
    sl = sig[i + 1]; s = sig[i + 2:i + 2 + sl]
    return r.lstrip(b"\0").rjust(32, b"\0") + s.lstrip(b"\0").rjust(32, b"\0")


class APNs:
    def __init__(self):
        self.cfg = load(os.path.join(DIR, "apns.json"), None)
        self.jwt, self.jwt_at = None, 0

    def ready(self):
        return bool(self.cfg and all(self.cfg.get(k) for k in ("key_id", "team_id", "bundle_id")))

    def token(self):
        if self.jwt and time.time() - self.jwt_at < 50 * 60:
            return self.jwt
        key_path = os.path.expanduser(self.cfg.get("key_path") or os.path.join(DIR, "AuthKey.p8"))
        head = b64url(json.dumps({"alg": "ES256", "kid": self.cfg["key_id"]}).encode())
        body = b64url(json.dumps({"iss": self.cfg["team_id"], "iat": int(time.time())}).encode())
        msg = f"{head}.{body}".encode()
        try:
            from cryptography.hazmat.primitives import hashes, serialization
            from cryptography.hazmat.primitives.asymmetric import ec
            with open(key_path, "rb") as f:
                key = serialization.load_pem_private_key(f.read(), password=None)
            der = key.sign(msg, ec.ECDSA(hashes.SHA256()))
        except ImportError:
            der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path], input=msg,
                                 capture_output=True, check=True).stdout
        self.jwt, self.jwt_at = f"{head}.{body}.{b64url(der_to_raw(der))}", time.time()
        return self.jwt

    def devices(self):
        devices = {}
        for path in glob.glob(os.path.join(DIR, "devices", "*.json")):
            d = load(path, {})
            if not isinstance(d, dict) or not isinstance(d.get("token"), str):
                continue
            if d["token"] and d.get("bundle") == self.cfg["bundle_id"]:
                devices[hashlib.sha256(d["token"].encode()).hexdigest()] = d
        if not devices:
            log("no phones registered yet (open Herdr Pocket on the phone while connected)")
        return devices

    def send(self, d, payload):
        host = "api.push.apple.com" if d.get("env") == "production" else "api.sandbox.push.apple.com"
        cmd = ["curl", "-sS", "--http2", "-o", "-", "-w", "\n%{http_code}", "--max-time", "15",
               "-H", f"apns-topic: {self.cfg['bundle_id']}",
               "-H", "apns-push-type: alert", "-H", "apns-priority: 10", "--config", "-"]
        thread = payload["aps"].get("thread-id")
        if thread:
            cmd.extend(["-H", f"apns-collapse-id: {thread[:64]}"])
        cmd.append(f"https://{host}/3/device/{d['token']}")
        config = f'header = "authorization: bearer {self.token()}"\ndata-binary = {json.dumps(json.dumps(payload))}\n'
        r = subprocess.run(cmd, input=config.encode(), capture_output=True)
        body, _, code = r.stdout.decode(errors="replace").rpartition("\n")
        if code == "200":
            title = "".join(c for c in payload["aps"]["alert"]["title"] if c.isprintable())
            log(f"push to {d.get('name') or d['token'][:8]} sent: {payload.get('herdr', {}).get('t', 'test')} {title}")
            return False
        detail = body or r.stderr.decode(errors="replace")
        log(f"push to {d.get('name') or d['token'][:8]} failed: {code} {detail[:200]}")
        if code == "410" or "BadDeviceToken" in body:
            return False
        return bool(r.returncode or code in ("000", "429") or code.startswith("5"))


# ---------------------------------------------------------------- herdr

def label(rec):
    """("Tab name", "space") from herdr's `where` label, else the title."""
    where = (rec.get("labels") or {}).get("where") or ""
    if " / " in where:
        space, tab = where.split(" / ", 1)
        if not tab.isdigit():
            return tab, space
        return (rec.get("title") or tab), space
    return (rec.get("title") or rec.get("address") or "Agent"), None


def dialog(address):
    """The question and options an agent's screen shows while it waits."""
    if not core_up():
        return None
    try:
        screen = subprocess.run([HC, "read", address, "--lines", "0"], capture_output=True, timeout=8).stdout.decode(errors="replace")
    except Exception:
        return None
    lines = [l.strip().strip("│┃|").strip() for l in screen.splitlines()]
    opts, first = [], -1
    for i in range(len(lines) - 1, -1, -1):
        m = re.match(r"^(?:[❯›>]\s*)?(\d)[.)]\s+(.+)$", lines[i])
        if m:
            opts.insert(0, m.group(2)); first = i
        elif opts and lines[i]:
            break
    if not opts:
        return None
    q = []
    i = first - 1
    while i >= 0 and len(q) < 12:
        l = lines[i]
        if not l or set(l) <= set("─━═-╭╮╰╯"):
            if q:
                break
        else:
            q.insert(0, l)
        i -= 1
    return " ".join(q), opts


def word(rec):
    if rec.get("status") is not None:
        return rec["status"].get("state")
    for key, value in (rec.get("records") or {}).items():
        if key.startswith("startup/") and value.get("state") == "blocked":
            return "startup"


def restore(core):
    saved = load(STATE, None)
    if not isinstance(saved, dict) or saved.get("core") != core:
        return None
    try:
        agents = saved["agents"]
        for agent in agents.values():
            if agent["word"] is not None and not isinstance(agent["word"], str):
                return None
            if not isinstance(agent["turn"], int):
                return None
            for attempt, due in agent["pending"].values():
                if type(attempt) is not int or not 0 <= attempt <= len(DELAYS):
                    return None
                if not math.isfinite(due) or due > time.time() + threading.TIMEOUT_MAX:
                    return None
        return agents
    except (KeyError, TypeError, ValueError, AttributeError, OverflowError):
        return None


class Watcher:
    def __init__(self, apns, cfg, core):
        self.apns, self.cfg, self.core = apns, cfg, core
        self.agents = restore(core)
        self.recs = {}
        self.condition = threading.Condition()
        self.connected = True
        self.seq = -1

    def save(self):
        self.condition.notify_all()
        try:
            f = tempfile.NamedTemporaryFile(mode="w", dir=DIR, delete=False)
            try:
                with f:
                    json.dump({"core": self.core, "agents": self.agents}, f)
                os.replace(f.name, STATE)
            except Exception:
                os.unlink(f.name)
                raise
        except OSError as e:
            log("saving notification state failed:", e)

    def update(self, rec, first=False):
        addr = rec["address"]
        if rec.get("state") != "live" or (rec.get("parent") and not self.cfg.get("subagents")):
            self.agents.pop(addr, None)
            return
        old = self.agents.get(addr, {})
        before, now = old.get("word"), word(rec)
        turn = rec.get("turn") or 0
        again = turn > old.get("turn", turn)
        on = self.cfg.get("on", ["blocked", "done"])
        kind = "blocked" if now in WAITING else "done"
        if now in WAITING:
            notify = before not in WAITING or again
        else:
            notify = now not in (None, "working") and (before in ("working", "blocked") or again)
        pending = {}
        if not first and kind in on:
            if notify:
                pending = {phone: [0, 0] for phone in self.apns.devices()}
            elif now != "working" and (before in WAITING) == (now in WAITING):
                pending = old.get("pending", {})
        self.agents[addr] = {"word": now, "turn": turn, "pending": pending}

    def apply(self, line):
        ev = line.get("params", line)
        if "terminals" in ev and "type" not in ev:
            self.seq = ev.get("seq", -1)
            self.recs = {t["address"]: t for t in ev["terminals"] if t.get("address")}
            first = self.agents is None
            self.agents = {a: v for a, v in (self.agents or {}).items() if a in self.recs}
            for rec in self.recs.values():
                self.update(rec, first)
            self.save()
            return
        if self.agents is None or "type" not in ev:
            return
        if "seq" in ev:
            if ev["seq"] <= self.seq:
                return
            self.seq = ev["seq"]
        addr, typ, data = ev.get("terminal"), ev["type"], ev.get("data") or {}
        if typ in ("created", "restarted"):
            addr = data["address"]
            self.recs[addr] = data
        rec = self.recs.get(addr)
        if not rec:
            return
        if typ in ("removed", "finished", "lost"):
            if typ != "lost":
                self.recs.pop(addr)
            self.agents.pop(addr, None)
        elif typ == "title":
            rec["title"] = data.get("title", rec.get("title"))
            return
        elif typ == "labels":
            rec["labels"] = data.get("labels") or (data.get("record") or {}).get("labels") or rec.get("labels")
            return
        else:
            if typ == "status":
                before = word(rec)
                rec.update(status=data.get("status"), records=data.get("records"))
                if before == word(rec):
                    return
                if before == "working":
                    rec["turn"] = (rec.get("turn") or 0) + 1
            elif typ == "turn":
                if data["turn"] <= (rec.get("turn") or 0):
                    return
                rec["turn"] = data["turn"]
            elif typ not in ("created", "restarted"):
                return
            self.update(rec)
        self.save()

    def next_job(self):
        with self.condition:
            while self.connected:
                job = min(((due, addr, phone, attempt)
                           for addr, agent in (self.agents or {}).items() if addr in self.recs
                           for phone, (attempt, due) in agent["pending"].items()), default=None)
                if not job:
                    self.condition.wait()
                    continue
                due, addr, phone, attempt = job
                delay = due - time.time()
                if delay > 0:
                    self.condition.wait(delay)
                    continue
                return addr, phone, attempt, self.agents[addr]["pending"], self.recs[addr].copy()

    def deliver(self):
        while job := self.next_job():
            addr, phone, attempt, pending, rec = job
            try:
                device = self.apns.devices().get(phone)
                payload = self.payload(rec)
                with self.condition:
                    if self.agents.get(addr, {}).get("pending") is not pending:
                        continue
                retry = device and self.apns.send(device, payload)
            except Exception as e:
                log("push failed:", e)
                retry = True
            with self.condition:
                if retry and attempt < len(DELAYS):
                    pending[phone] = [attempt + 1, time.time() + DELAYS[attempt]]
                else:
                    del pending[phone]
                self.save()

    def payload(self, rec):
        title, space = label(rec)
        addr = rec["address"]
        blocked = word(rec) in WAITING
        if blocked:
            d = dialog(addr)
            body = (d[0] or "Waiting for your answer") if d else "Waiting for your answer"
            if d and d[1]:
                if len(body) > 160:
                    end = body.find("?", 0, 160)
                    body = body[:end + 1] if end >= 0 else body[:159] + "…"
                body += "\n" + "  ·  ".join(f"{i + 1}. {o}" for i, o in enumerate(d[1][:3]))
        else:
            body = rec.get("title") or "Ready for you"
        alert = {"title": title + (" needs you" if blocked else " finished"), "body": body}
        if space:
            alert["subtitle"] = space
        return {"aps": {"alert": alert, "sound": "default", "thread-id": f"{self.core}:{addr}",
                        "interruption-level": "time-sensitive" if blocked else "active",
                        "relevance-score": 1.0 if blocked else 0.5},
                "herdr": {"t": addr, "core": self.core}}


def core_up():
    return subprocess.run(["pgrep", "-af", r"^/.*/(herdr-core|hc) (--hc-launchd |serve$)"],
                          capture_output=True).returncode == 0


def run():
    cfg = load(os.path.join(DIR, "notify.json"), {})
    waiting = False
    while True:
        apns = APNs()
        if not apns.ready():
            log("waiting for ~/.config/herdr-ios/apns.json (set up from the app's Settings)")
            time.sleep(30); continue
        if not core_up():
            if not waiting:
                log("herdr-core is not running; waiting for it (the notifier does not start it)")
            waiting = True
            time.sleep(10); continue
        waiting = False
        try:
            status = subprocess.run([HC, "server", "status", "--json"], capture_output=True,
                                    timeout=5, check=True)
            core = json.loads(status.stdout)["core"]["id"]
            if not isinstance(core, str) or not core:
                raise ValueError("missing core id")
        except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError) as e:
            log("cannot identify core:", e)
            time.sleep(5)
            continue
        w = Watcher(apns, cfg, core)
        if not core_up():
            continue
        log("following hc events")
        try:
            p = subprocess.Popen([HC, "events", "--json"], stdout=subprocess.PIPE, text=True, bufsize=1)
        except OSError as e:
            log("cannot follow hc events:", e)
            time.sleep(5)
            continue
        sender = threading.Thread(target=w.deliver)
        sender.start()
        try:
            for line in p.stdout:
                try:
                    with w.condition:
                        w.apply(json.loads(line))
                except Exception as e:
                    log("event error:", e)
        finally:
            with w.condition:
                w.connected = False
                w.condition.notify()
            sender.join()
            p.stdout.close()
        p.wait()
        log(f"hc events ended ({p.returncode}); restarting in 5s")
        time.sleep(5)


if __name__ == "__main__":
    if "--test" in sys.argv:
        a = APNs()
        if not a.ready():
            sys.exit("not set up: ~/.config/herdr-ios/apns.json missing")
        for device in a.devices().values():
            a.send(device, {"aps": {"alert": {"title": "Herdr Pocket", "body": "Notifications from this box work."}, "sound": "default"}})
        print("sent")
    else:
        run()
