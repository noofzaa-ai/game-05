#!/usr/bin/env python3
"""App ping probe driver (local only; never touches k3s/Cloudflare): REAL Room service + REAL netfox session with
fixture admission (tests/net_ping_probe.gd), snapshots streaming, ping split into legs.

Server modes:
  native  Godot on this machine, loopback.
  docker  the room-worker image's Linux Godot 4.7.2 with this checkout staged in (server/rooms/smoke.py prepare), so
          the kernel TCP stack, Nagle and delayed-ACK are Linux like production; --netem-ms adds a one-way delay on
          the container's egress AND ingress via a tc/netem sidecar (needs an image with `tc`, see --tc-image).
Prints one JSON line per run and writes rows to --out.
"""
import argparse, json, os, random, runpy, shutil, socket, subprocess, sys, tempfile, time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get('GODOT_BIN', 'godot')


def free_port():
    s = socket.socket(); s.bind(('127.0.0.1', 0)); p = s.getsockname()[1]; s.close(); return p


def wait_for(read, marker, proc_alive, seconds=90):
    deadline = time.monotonic() + seconds
    while marker not in read():
        if not proc_alive() or time.monotonic() > deadline:
            raise RuntimeError('server not ready:\n' + read()[-3000:])
        time.sleep(.2)


def stage_project():
    stage = Path(tempfile.mkdtemp(prefix='zorx-ping-probe-'))
    runpy.run_path(str(ROOT / 'server/rooms/smoke.py'))['prepare'](stage)
    (stage / 'tests').mkdir(exist_ok=True)
    shutil.copy2(ROOT / 'tests/net_ping_probe.gd', stage / 'tests/net_ping_probe.gd')
    return stage


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--server', choices=['native', 'docker'], default='native')
    ap.add_argument('--image', default='192.168.1.99:30500/zorx-room-worker:f0246f5f6454-20261211T013515Z')
    ap.add_argument('--tc-image', default='alpine:3.20', help='sidecar with tc, or alpine (installs iproute2)')
    ap.add_argument('--netem-ms', type=float, default=0.0, help='one-way delay added on the server container (docker)')
    ap.add_argument('--netem-rate', default='', help='server->client bandwidth cap, e.g. 1mbit (docker)')
    ap.add_argument('--nagle', action='store_true', help='turn TCP_NODELAY OFF on the server game socket (A/B)')
    ap.add_argument('--server-fps', type=int, default=60, help='server Engine.max_fps (room worker today: 60)')
    ap.add_argument('--seconds', type=int, default=40)
    ap.add_argument('--label', default='')
    ap.add_argument('--out', default='')
    a = ap.parse_args()
    out = Path(a.out) if a.out else Path(tempfile.gettempdir()) / ('ping-probe-%d.json' % random.randrange(1 << 30))
    logs = Path(tempfile.mkdtemp(prefix='zorx-ping-logs-'))
    procs, containers = [], []
    try:
        extra = (['--nagle'] if a.nagle else []) + ['--fps', str(a.server_fps)]
        if a.server == 'native':
            port = free_port()
            slog = (logs / 'server.log').open('w')
            srv = subprocess.Popen([GODOT, '--headless', '--path', str(ROOT), '--script', 'res://tests/net_ping_probe.gd', '--',
                                    '--server', '--port', str(port), '--seconds', str(a.seconds)] + extra, stdout=slog, stderr=subprocess.STDOUT)
            procs.append(srv)
            wait_for(lambda: (logs / 'server.log').read_text(errors='replace'), 'PROBE listening 0', lambda: srv.poll() is None)
        else:
            stage = stage_project(); port = free_port(); name = 'zorx-ping-probe-%d' % port
            subprocess.run(['docker', 'run', '-d', '--rm', '--name', name, '--platform', 'linux/amd64', '-p', '127.0.0.1:%d:8061' % port,
                            '--tmpfs', '/tmp:uid=10001,gid=10001', '--mount', 'type=bind,src=%s,dst=/probe,readonly' % stage,
                            '--entrypoint', '/usr/local/bin/godot', a.image, '--headless', '--path', '/probe', '--script',
                            'res://tests/net_ping_probe.gd', '--', '--server', '--port', '8061', '--bind', '0.0.0.0',
                            '--seconds', str(a.seconds)] + extra, check=True, capture_output=True)
            containers.append(name)
            logs_of = lambda: subprocess.run(['docker', 'logs', name], capture_output=True, text=True, errors='replace').stdout
            alive = lambda: subprocess.run(['docker', 'inspect', '-f', '{{.State.Running}}', name], capture_output=True, text=True).stdout.strip() == 'true'
            wait_for(logs_of, 'PROBE listening 0', alive)
            if a.netem_ms > 0:
                if not a.tc_image: raise SystemExit('--netem-ms needs --tc-image (an image with iproute2 tc)')
                delay = '%gms' % a.netem_ms
                # egress on eth0 + ingress via ifb would need a module; delay egress by 2x one-way instead (same RTT,
                # all of it on the server->client direction where snapshots and pongs travel).
                cmd = '(command -v tc >/dev/null || apk add -q iproute2 >/dev/null) && tc qdisc add dev eth0 root netem delay %gms%s' % (2 * a.netem_ms, (' rate ' + a.netem_rate) if a.netem_rate else '')
                r = subprocess.run(['docker', 'run', '--rm', '--net', 'container:' + name, '--cap-add', 'NET_ADMIN', '--entrypoint', 'sh', a.tc_image, '-c', cmd],
                                   capture_output=True, text=True)
                if r.returncode != 0: raise SystemExit('netem failed: ' + r.stderr[-500:])
        cpu = []
        if containers:
            import threading
            def sample():
                while procs and procs[-1].poll() is None if len(procs) else True:
                    r = subprocess.run(['docker', 'stats', '--no-stream', '--format', '{{.CPUPerc}}', containers[0]], capture_output=True, text=True)
                    try: cpu.append(float(r.stdout.strip().rstrip('%')))
                    except ValueError: pass
                    if len(cpu) > 400: return
            threading.Thread(target=sample, daemon=True).start()
        env = dict(os.environ, ZORX_TEST_ROOM_URL='ws://127.0.0.1:%d' % port)
        clog = logs / 'client.log'
        with clog.open('w') as h:
            cli = subprocess.Popen([GODOT, '--headless', '--path', str(ROOT), '--script', 'res://tests/net_ping_probe.gd', '--',
                                    '--seconds', str(a.seconds), '--out', str(out)], env=env, stdout=h, stderr=subprocess.STDOUT)
            procs.append(cli)
            cli.wait(timeout=a.seconds + 120)
        text = clog.read_text(errors='replace')
        line = next((l for l in text.splitlines() if l.startswith('PROBE RESULT ')), '')
        result = json.loads(line[len('PROBE RESULT '):]) if line else {'error': text[-2000:]}
        busy = sorted(cpu[len(cpu)//3:]) if cpu else []
        result['server_cpu_pct'] = {'p50': busy[len(busy)//2], 'max': busy[-1], 'n': len(busy)} if busy else None
        result.update({'label': a.label, 'server': a.server, 'netem_one_way_ms': a.netem_ms, 'netem_rate': a.netem_rate, 'no_delay': not a.nagle, 'server_fps': a.server_fps,
                       'client_exit': cli.returncode, 'script_errors': text.count('SCRIPT ERROR'), 'rows_file': str(out)})
        print(json.dumps(result), flush=True)
        return 0 if line and cli.returncode == 0 else 1
    finally:
        for p in procs:
            if p.poll() is None: p.kill(); p.wait()
        for c in containers:
            subprocess.run(['docker', 'rm', '-f', c], capture_output=True)


if __name__ == '__main__':
    sys.exit(main())
