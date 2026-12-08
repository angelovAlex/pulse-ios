#!/usr/bin/env python3
"""A fake Pulse backend with a SEEDED history, for looking at the drawing.

The real backend only knows about today, so on a fresh install every row is a
single square and the four blues, the grey cross and the holes have never been
drawn. This serves those cases on purpose, including the ones that are easy to
get wrong: a day that failed EVERY check (must be grey with a cross, not pale
blue) and a day with NO checks (must be a hole, not a failure).

    python3 fake_pulse.py 8470
    xcrun simctl ... ; then point Pulse at http://127.0.0.1:8470
"""
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8470
DAYS = 35

# share of good checks per day, oldest first. None = not watched that day.
# The last value is TODAY, so the white ring lands on it.
ROWS = [
    # 35 days: clean, one dead day, a patch of holes, a wobble
    ("Bishop",   "ok",   "200 in 0.02s",
     [1, 1, 1, 0, 1, 1, .75, 1, 1, None, None, 1, 1, 1, .5, 1, 1, 1, 1, 0, 0, 1,
      1, 1, .75, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]),
    ("Ollama",   "ok",   "127.0.0.1:11434 in 0.00s",
     [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, None, None, 1, 1, 1, 1,
      1, 1, 1, 1, 1, 1, 1, 1, 1, 1, .75, 1, 1]),
    ("Disk",     "warn", "14 GB free",
     [1, 1, 1, 1, 1, .75, .75, 1, 1, 1, 1, 1, .5, .5, .5, .75, 1, 1, 1, 1, 1,
      1, 1, 1, 1, .75, .75, 1, 1, 1, 1, .75, .75, .75, 1]),
    ("GitHub",   "down", "TimeoutError",
     [1, 1, .75, 1, 1, 1, 1, 1, 0, 0, .5, 1, 1, 1, 1, 1, 1, 1, .75, 1, 1, 1,
      1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0]),
    ("node",     "ok",   "127.0.0.1:3111 in 0.00s",
     [None, None, .5, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
      1, 1, 1, .75, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]),
    ("Internet", "ok",   "1.1.1.1:443 in 0.02s",
     [1] * 35),
]


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        days = [f"2026-{(11 + (i // 30)) % 12:02d}-{(i % 28) + 1:02d}" for i in range(DAYS)]
        ents = [{"id": n.lower(), "name": n, "level": lv, "detail": dt,
                 "series": s} for n, lv, dt, s in ROWS]
        counts = {k: [e["level"] for e in ents].count(k)
                  for k in ("ok", "warn", "down", "skip")}
        body = json.dumps({"app": "Pulse", "updated": time.time(),
                           "status": "down", "counts": counts,
                           "days": days, "entities": ents}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()