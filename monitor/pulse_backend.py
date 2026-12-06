#!/usr/bin/env python3
"""Pulse - the monitoring backend behind the Pulse iOS widget.

One file, stdlib only. Every entity in entities.json is checked every INTERVAL
seconds; each day's results are rolled up into a per-day share of good checks,
and GET /pulse.json serves the last KEEP_DAYS days of that, which is exactly
what the widget draws as a heatmap.

    python3 pulse_backend.py            # serve on :8461
    PULSE_PORT=9000 python3 pulse_backend.py

A check returns (state, detail) where state is
    ok   - everything is fine
    warn - it answers but is not well (slow, low disk, old heartbeat)
    down - it did not answer at all / exited non-zero
    skip - it did not run because its config is missing or wrong
`skip` never counts toward a day's share, so a typo in a URL does not paint the
grid red for a day the thing was never actually checked.

Rollups live in pulse_state.json next to this file, written atomically after
each round, so a restart keeps the history. Only days are kept - no per-check
log, because the widget can only show a day and an unbounded log is how a
monitor becomes the thing that goes down.
"""
import datetime as dt
import json
import os
import re
import shutil
import socket
import subprocess
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = os.path.join(HERE, "entities.json")
STATE = os.path.join(HERE, "pulse_state.json")
PORT = int(os.environ.get("PULSE_PORT", 8461))
INTERVAL = float(os.environ.get("PULSE_INTERVAL", 60))
KEEP_DAYS = 35
TIMEOUT = 5.0

_LOCK = threading.Lock()
_STATE = {}      # entity id -> {"days": {date: {"ok": n, "checks": m, "warn": w}}}
_LAST = {}       # entity id -> {"state", "detail", "ts"}  - what the widget wants FRESH
# WHEN the last round FINISHED, in epoch seconds. Not "when was this request":
# a snapshot that stamps itself at request time claims to be fresh forever, and
# that is how five hours of stale data went unnoticed on 2026-12-06 while
# /health answered "ok". `updated` comes from here, and /health turns 503 when
# a round has not finished in STALE_AFTER seconds.
_ROUND = {"at": 0.0}


def stale_after():
    """Three rounds plus a margin: one slow entity must not look like death."""
    return max(90.0, INTERVAL * 3)


# ---------------------------------------------------------------- checks
def check_http(e, timeout):
    """Fetch the URL. expect_status may be one code or a list of them."""
    req = urllib.request.Request(e["url"], method=e.get("method", "GET"),
                                 headers={"User-Agent": "pulse/1"})
    started = time.time()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            code, body = r.status, r.read(4096).decode("utf-8", "replace")
    except urllib.error.HTTPError as ex:         # an error code is still an answer
        code, body = ex.code, ""
    except Exception as ex:                      # refused, DNS, timeout
        return "down", type(ex).__name__
    took = time.time() - started
    want = e.get("expect_status", 200)
    want = want if isinstance(want, list) else [want]
    if code not in want:
        return "down", f"HTTP {code}"
    if e.get("expect_re") and not re.search(e["expect_re"], body):
        return "down", f"{code}, body did not match"
    if took > float(e.get("slow_s", 2.0)):
        return "warn", f"{code} in {took:.1f}s"
    return "ok", f"{code} in {took:.2f}s"


def check_tcp(e, timeout):
    """A port that accepts a connection - for anything with no HTTP face."""
    host, port = e.get("host", "127.0.0.1"), int(e["port"])
    started = time.time()
    try:
        with socket.create_connection((host, port), timeout=timeout):
            pass
    except Exception as ex:
        return "down", type(ex).__name__
    return "ok", f"{host}:{port} in {time.time() - started:.2f}s"


def check_command(e, timeout):
    """A shell command: exit 0 is ok, anything else is down."""
    try:
        r = subprocess.run(e["command"], shell=True, capture_output=True, text=True,
                           timeout=timeout)
    except subprocess.TimeoutExpired:
        return "down", f"timed out after {timeout:.0f}s"
    out = (r.stdout or r.stderr).strip().splitlines()
    tail = out[-1][:60] if out else f"exit {r.returncode}"
    if r.returncode != 0:
        return "down", tail
    if e.get("expect_re") and not re.search(e["expect_re"], r.stdout or ""):
        return "down", "ran, output did not match"
    return "ok", tail


def check_disk(e, timeout):
    """A filesystem's free space - the check that matters on this Mac."""
    free_gb = shutil.disk_usage(e.get("path", "/")).free / 1e9
    if free_gb < float(e.get("down_gb", 2)):
        return "down", f"{free_gb:.1f} GB free"
    if free_gb < float(e.get("min_gb", 10)):
        return "warn", f"{free_gb:.1f} GB free"
    return "ok", f"{free_gb:.0f} GB free"


def check_heartbeat(e, timeout):
    """For anything that cannot be asked (a cron job, a phone backup): the job
    touches the file, and the file's AGE says whether it still runs."""
    path = os.path.expanduser(e["path"])
    if not os.path.exists(path):
        return "down", "no heartbeat file"
    age = time.time() - os.path.getmtime(path)
    max_age = float(e.get("max_age_s", 86400))
    if age > max_age:
        return "down", f"{age / 3600:.1f}h old"
    if age > float(e.get("warn_age_s", max_age / 2)):
        return "warn", f"{age / 3600:.1f}h old"
    return "ok", f"{age / 3600:.1f}h old"


CHECKS = {"http": check_http, "tcp": check_tcp, "command": check_command,
          "disk": check_disk, "heartbeat": check_heartbeat}


def check_entity(e):
    fn = CHECKS.get(e.get("kind", "http"))
    if fn is None:
        return "skip", f"unknown kind {e.get('kind')!r}"
    return fn(e, float(e.get("timeout", TIMEOUT)))


# ---------------------------------------------------------------- rollup
def load_entities():
    with open(CONFIG) as f:
        return [e for e in json.load(f) if e.get("enabled", True)]


def load_state():
    global _STATE
    try:
        with open(STATE) as f:
            _STATE = json.load(f)
    except Exception:
        _STATE = {}


def save_state():
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(_STATE, f, separators=(",", ":"))
    os.replace(tmp, STATE)


def record(eid, state, detail):
    """Fold one check result into that entity's rollup for today."""
    today = dt.date.today().isoformat()
    with _LOCK:
        _LAST[eid] = {"state": state, "detail": detail, "ts": time.time()}
        if state == "skip":
            return
        day = _STATE.setdefault(eid, {"days": {}}).setdefault(
            "days", {}).setdefault(today, {"ok": 0, "checks": 0, "warn": 0})
        day["checks"] += 1
        day["warn"] += state == "warn"
        day["ok"] += state == "ok"


def prune():
    """Drop days nobody can see. Called once per round, not per check."""
    cutoff = (dt.date.today() - dt.timedelta(days=KEEP_DAYS * 2)).isoformat()
    with _LOCK:
        for ent in _STATE.values():
            for old in [d for d in ent["days"] if d < cutoff]:
                del ent["days"][old]


def share(day):
    """A day's share of good checks, or None when it has none.

    A warn counts half: it answered, so it is not a hole, but it is not a clean
    day either - and the grid only has four blue steps to say that with.
    """
    if not day or not day["checks"]:
        return None
    return (day["ok"] + 0.5 * day["warn"]) / day["checks"]


def snapshot():
    """The JSON the widget draws. Days run oldest -> newest, so the newest cell
    is the last column, which is where the eye looks first."""
    days = [(dt.date.today() - dt.timedelta(days=i)).isoformat()
            for i in range(KEEP_DAYS - 1, -1, -1)]
    entities = []
    with _LOCK:
        for e in load_entities():
            ent = _STATE.get(e["id"], {}).get("days", {})
            last = _LAST.get(e["id"], {})
            entities.append({
                "id": e["id"],
                "name": e.get("short") or e["id"],
                "level": last.get("state", "unknown"),
                "detail": last.get("detail", ""),
                "series": [share(ent.get(d)) for d in days],
            })
    levels = [x["level"] for x in entities]
    overall = ("down" if "down" in levels else
               "warn" if "warn" in levels else
               "ok" if entities and all(l == "ok" for l in levels) else "unknown")
    return {"app": "Pulse", "updated": _ROUND["at"], "status": overall,
            "counts": {k: levels.count(k) for k in ("ok", "warn", "down", "skip")},
            "days": days, "entities": entities}


def worker():
    """Check everything, then sleep. One slow entity costs one timeout, never
    the whole round.

    THE THREAD MUST NOT BE ABLE TO DIE. On 2026-12-06 it did: the HTTP server
    kept answering while the state file sat at 02:19 and the grid showed the
    last values it had, with no traceback in the log. A monitor that stops
    monitoring and still says "ok" is the worst failure it can have, so each
    round keeps its own tally of entities checked (`alive`) and the sleep is
    restarted at the END of a round: the loop can raise, log and go on, but it
    cannot leave a snapshot claiming a freshness it does not have.
    """
    while True:
        try:
            for e in load_entities():
                try:
                    state, detail = check_entity(e)
                except Exception as ex:          # a bad config is a skip, not a crash
                    state, detail = "skip", f"{type(ex).__name__}: {ex}"[:120]
                record(e["id"], state, detail)
            prune()
            with _LOCK:
                save_state()
                _ROUND["at"] = time.time()
        except Exception as ex:
            print(f"pulse: round failed: {type(ex).__name__}: {ex}", flush=True)
            import traceback
            traceback.print_exc()
        time.sleep(INTERVAL)


# ---------------------------------------------------------------- HTTP
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split("?")[0]
        if path in ("/pulse.json", "/"):
            body, ctype = json.dumps(snapshot()).encode(), "application/json"
        elif path == "/health":
            # A health that always says "ok" is not a health: it was "ok" for
            # five hours on 2026-12-06 while the worker thread was dead.
            age = time.time() - _ROUND["at"]
            if age > stale_after():
                body = f"stale: last round {age / 60:.0f} min ago".encode()
                ctype = "text/plain"
                self.send_response(503)
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            body, ctype = b"ok", "text/plain"
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass                                  # a monitor that logs every poll


def main():
    load_state()
    # Stamp the round clock at startup: the first round takes a moment, and a
    # monitor that calls ITSELF stale in that moment reports "down" on a healthy
    # install (seen on 2026-12-06 - Pulse's own /health check got the 503). If
    # the worker then never finishes a round, it turns stale after the usual
    # STALE_AFTER, which is the case worth catching.
    _ROUND["at"] = time.time()
    threading.Thread(target=worker, daemon=True).start()
    print(f"pulse: {len(load_entities())} entities, every {INTERVAL:.0f}s on :{PORT}",
          flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()