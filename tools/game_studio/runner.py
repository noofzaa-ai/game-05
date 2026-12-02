"""zorx Game Studio sim runner: a tiny local server so the studio page can run the Build Lab on a shared plan.

    python tools/game_studio/runner.py            # listens on 127.0.0.1:8794 (stdlib only)

Endpoints
  GET  /health  -> {ok, plan_cli, godot, busy}
  POST /sim     {code: "zb1....", zone?: "orc", kind?: "boss"|"wave", seeds?: 1-20}
                -> {ok, result: <build_lab.gd results.json>, ms, command}

It runs exactly one command, never a shell:
  <godot> --headless --path <repo> --script res://tools/balance/build_lab.gd -- --plan=<code> [--zone= --kind=] --seeds=N --out=<tmp>
Godot = $GODOT_BIN, else the WinGet console exe, else `godot` on PATH. Every argument is validated strictly (charset,
length, allow-lists). One job at a time (409 when busy), a timeout kills the job. CORS only for the studio origin
(http://127.0.0.1:8793 and http://localhost:8793). Binds to 127.0.0.1 only.
"""
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HOST, PORT = "127.0.0.1", 8794
ALLOWED_ORIGINS = {"http://127.0.0.1:8793", "http://localhost:8793"}
CODE_RE = re.compile(r"^zb1\.[A-Za-z0-9_-]{4,12000}$")
NAME_RE = re.compile(r"^[a-z][a-z0-9_]{0,31}$")
KINDS = {"boss", "wave"}
MAX_BODY = 32 * 1024
TIMEOUT_S = int(os.environ.get("RUNNER_TIMEOUT_S", "600"))
LAB = ROOT / "tools" / "balance" / "build_lab.gd"
OUT_BASE = ROOT / "build" / "build_lab" / "runner"
JOB = threading.Lock()


def find_godot():
    env = os.environ.get("GODOT_BIN")
    if env and Path(env).is_file():
        return env
    home = Path(os.environ.get("LOCALAPPDATA", ""))
    hits = sorted(glob.glob(str(home / "Microsoft" / "WinGet" / "Packages" / "GodotEngine.GodotEngine*" / "Godot_v*_console.exe")))
    if hits:
        return hits[-1]
    mac = "/Applications/Godot.app/Contents/MacOS/Godot"
    if Path(mac).is_file():
        return mac
    return shutil.which("godot") or shutil.which("godot4")


GODOT = find_godot()


def zones():
    try:
        sc = json.loads((ROOT / "data" / "build" / "sim_scenarios.json").read_text(encoding="utf-8"))["scenarios"]
        return {v["zone"] for v in sc.values()}
    except (OSError, ValueError, KeyError):
        return set()


def plan_cli():
    """True when build_lab.gd understands --plan= (the combat-designer's CLI)."""
    try:
        return "plan" in LAB.read_text(encoding="utf-8") and re.search(r"""["']plan["']""", LAB.read_text(encoding="utf-8")) is not None
    except OSError:
        return False


def build_args(body):
    """Validated argument list, or raises ValueError with a message for the page."""
    if not isinstance(body, dict):
        raise ValueError("body must be a JSON object")
    extra = set(body) - {"code", "zone", "kind", "seeds"}
    if extra:
        raise ValueError("unknown fields: %s" % sorted(extra))
    code = body.get("code")
    if not isinstance(code, str) or not CODE_RE.match(code):
        raise ValueError("code must be zb1.<base64url> (A-Z a-z 0-9 - _ only, <= 12000 chars)")
    args = ["--plan=" + code]
    zone, kind = body.get("zone"), body.get("kind")
    if zone is not None:
        if not isinstance(zone, str) or not NAME_RE.match(zone) or zone not in zones():
            raise ValueError("unknown zone")
        args.append("--zone=" + zone)
    if kind is not None:
        if kind not in KINDS:
            raise ValueError("kind must be boss or wave")
        args.append("--kind=" + kind)
    seeds = body.get("seeds", 5)
    if not isinstance(seeds, int) or isinstance(seeds, bool) or not 1 <= seeds <= 20:
        raise ValueError("seeds must be an integer 1-20")
    args.append("--seeds=%d" % seeds)
    return args


def run_sim(args):
    OUT_BASE.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix="job_", dir=OUT_BASE))
    rel = tmp.relative_to(ROOT).as_posix()  # build_lab.gd writes res://<out>
    cmd = [GODOT, "--headless", "--path", str(ROOT), "--script", "res://tools/balance/build_lab.gd", "--"] + args + ["--out=" + rel]
    t0 = time.time()
    try:
        p = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True, encoding="utf-8", errors="replace",
                           timeout=TIMEOUT_S, shell=False)
    except subprocess.TimeoutExpired:
        shutil.rmtree(tmp, ignore_errors=True)
        return 504, {"error": "sim timed out after %d s" % TIMEOUT_S}
    ms = int((time.time() - t0) * 1000)
    res = tmp / "results.json"
    shown = "godot --headless --path . --script res://tools/balance/build_lab.gd -- " + " ".join(args + ["--out=" + rel])
    if p.returncode != 0 or not res.exists():
        tail = "\n".join((p.stderr or p.stdout or "").strip().splitlines()[-25:])
        shutil.rmtree(tmp, ignore_errors=True)
        return 500, {"error": "build_lab.gd exited %d without results" % p.returncode, "stderr_tail": tail, "command": shown}
    try:
        result = json.loads(res.read_text(encoding="utf-8"))
    except ValueError as e:
        return 500, {"error": "results.json is not JSON: %s" % e}
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return 200, {"ok": True, "result": result, "ms": ms, "command": shown}


class Handler(BaseHTTPRequestHandler):
    server_version = "zorx-runner/1"

    def cors(self):
        origin = self.headers.get("Origin", "")
        if origin in ALLOWED_ORIGINS:
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Vary", "Origin")
            self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type")
            self.send_header("Access-Control-Max-Age", "600")
            # Chrome private network access (page on 127.0.0.1 -> 127.0.0.1 is same space, harmless otherwise)
            self.send_header("Access-Control-Allow-Private-Network", "true")

    def reply(self, status, obj):
        data = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.cors()
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def origin_ok(self):
        o = self.headers.get("Origin")
        return o is None or o in ALLOWED_ORIGINS

    def do_OPTIONS(self):
        if not self.origin_ok():
            self.send_response(403); self.end_headers(); return
        self.send_response(204)
        self.cors()
        self.end_headers()

    def do_GET(self):
        if self.path.split("?")[0] != "/health":
            return self.reply(404, {"error": "not found"})
        if not self.origin_ok():
            return self.reply(403, {"error": "origin not allowed"})
        self.reply(200, {"ok": True, "plan_cli": plan_cli(), "godot": bool(GODOT), "busy": JOB.locked(), "timeout_s": TIMEOUT_S})

    def do_POST(self):
        if self.path.split("?")[0] != "/sim":
            return self.reply(404, {"error": "not found"})
        if not self.origin_ok():
            return self.reply(403, {"error": "origin not allowed"})
        if "application/json" not in (self.headers.get("Content-Type") or ""):
            return self.reply(415, {"error": "Content-Type must be application/json"})
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = -1
        if n <= 0 or n > MAX_BODY:
            return self.reply(413, {"error": "body missing or too large"})
        try:
            body = json.loads(self.rfile.read(n).decode("utf-8"))
            args = build_args(body)
        except (ValueError, UnicodeDecodeError) as e:
            return self.reply(400, {"error": str(e)})
        if not GODOT:
            return self.reply(500, {"error": "Godot not found: set GODOT_BIN"})
        if not plan_cli():
            return self.reply(501, {"error": "tools/balance/build_lab.gd does not accept --plan= yet"})
        if not JOB.acquire(blocking=False):
            return self.reply(409, {"error": "a sim is already running; try again when it finishes"})
        try:
            status, obj = run_sim(args)
        finally:
            JOB.release()
        self.reply(status, obj)

    def log_message(self, fmt, *a):
        sys.stderr.write("[runner] %s %s\n" % (self.address_string(), fmt % a))


def main():
    print("zorx sim runner on http://%s:%d  (godot: %s, --plan CLI: %s, timeout %d s)" % (HOST, PORT, GODOT, plan_cli(), TIMEOUT_S))
    print("studio: http://127.0.0.1:8793/#tree  (Ctrl+C to stop)")
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()


if __name__ == "__main__":
    sys.exit(main())
