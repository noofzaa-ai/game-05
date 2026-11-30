"""Cinematic melee hits + swings (Boss 2026-11-30: "slash sounds have no depth, still ping/pak").

Why the previous set sounded like "ping/pak": hits were 0.19-0.40 s, mono and bone dry, the steel layer
was hard-gated to 45-70 ms (ping) and the body layer was a short click (pak). Swings fired on the same
tick as the hit, so there was never a "shhh-THWACK".

This set:
  * whole-event generations ("one realistic recording of the slash") with low prompt_influence, which
    sound more natural than gluing tiny layers; each candidate is measured and tonal / clangy ones rejected
  * a sub/low-body reinforcement under every hit (the candidate's own low end, low-passed, plus a short
    pitched-down copy) so the impact has weight at 80-150 Hz
  * a small baked stereo room (early reflections + ~0.35 s tail, wet ~12 %): the web build plays audio as
    Web Audio samples, where Godot bus effects are not applied, so the space has to live in the file
  * hits 0.5-1.0 s, swings 0.35-0.6 s, Ogg quality 0.6
  * swings are shaped so their loudest point sits where contact happens when they are played on
    attack_started (light startup 4 ticks = 67 ms, heavy 12 ticks = 200 ms at 60 ticks/s)

    python tools/audio/elevenlabs_melee_cinematic.py gen [only_prefix...]   # needs ELEVENLABS_ROUTER_TOKEN
    python tools/audio/elevenlabs_melee_cinematic.py pick                    # measure + process -> audio/sfx
    python tools/audio/elevenlabs_melee_cinematic.py ab                      # build/audio_ab/melee2 (old/new + snippets)
Raw candidates live in build/audio_gen/melee2/ (not committed).
"""
import concurrent.futures as cf
import json
import os
import shutil
import subprocess
import sys
import urllib.error
import urllib.request

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402

BASE = "http://192.168.1.96:11011"
RAW = "build/audio_gen/melee2"
OUT = "audio/sfx"
AB = "build/audio_ab/melee2"
SR = dsp.SR
FOLEY = "realistic cinematic film foley, single isolated sound effect, no music, no melody, no voice, no bell ring"

# name: (candidates, seconds, prompt_influence, prompt)
EVENTS = {
    # ---- hits (blade family: sword & shield, greatsword, dagger) ----
    "hit_blade_light": (8, 0.7, 0.35, f"Sword slash hitting an enemy: a quick sharp blade swish that bites into leather armor and flesh, fast steel edge scrape then a thick meaty cut, short natural decay, {FOLEY}"),
    "hit_blade_heavy": (6, 0.9, 0.35, f"Heavy sword cleave hitting an armored enemy: blade slices through leather and chainmail into flesh with a deep heavy chop and a short gritty steel scrape, strong low thud, short natural decay, {FOLEY}"),
    "hit_crit": (6, 1.0, 0.35, f"Brutal critical sword strike: powerful blade slash rips through armor and flesh, sharp steel shing, huge deep meaty impact with low boom and bone crunch, cinematic, short natural decay, {FOLEY}"),
    # ---- pierce (spear / bow) ----
    "hit_pierce_light": (5, 0.6, 0.35, f"Spear tip stabbing through leather armor into flesh, sharp quick thrust, wet punchy puncture thunk, {FOLEY}"),
    "hit_pierce_heavy": (4, 0.8, 0.35, f"Powerful spear impale through armor into a body, heavy forceful stab with deep thud and tearing, {FOLEY}"),
    # ---- blunt (fists / hammer) ----
    "hit_blunt_light": (5, 0.55, 0.35, f"Hard punch hitting a body, solid punchy leather and flesh impact with low thump, {FOLEY}"),
    "hit_blunt_heavy": (4, 0.8, 0.35, f"Heavy war hammer smash into an armored body, deep bone crunching thump with big low end, {FOLEY}"),
    # ---- swings (played on attack_started, before contact) ----
    "swing_blade_light": (6, 0.5, 0.35, f"Fast sword slash cutting through the air, sharp blade whoosh swish, quick, no impact, {FOLEY}"),
    "swing_blade_heavy": (5, 0.7, 0.35, f"Powerful wide sword swing cutting the air, building heavy blade whoosh with a sharp swish, no impact, {FOLEY}"),
    "swing_greatsword_light": (5, 0.6, 0.35, f"Huge two-handed greatsword swung fast through the air, heavy thick blade whoosh, no impact, {FOLEY}"),
    "swing_greatsword_heavy": (4, 0.8, 0.35, f"Massive greatsword overhead swing, deep heavy building air whoosh of a big blade, no impact, {FOLEY}"),
    "swing_fists_light": (5, 0.5, 0.35, f"Fast martial arts punch, sharp cloth sleeve whip and air swish, no impact, {FOLEY}"),
    "swing_fists_heavy": (4, 0.6, 0.35, f"Strong spinning kick, heavy cloth and air whoosh, no impact, {FOLEY}"),
}

# Output recipes. Hits: (count, target loudness dB, max seconds, low boost, room wet)
HITS = {
    "hit_blade_light": (3, -7.5, 0.6, 0.95, 0.12),
    "hit_blade_heavy": (2, -6.0, 0.85, 1.0, 0.14),
    "hit_crit": (2, -5.0, 1.0, 0.9, 0.16),
    "hit_pierce_light": (2, -8.0, 0.55, 0.45, 0.11),
    "hit_pierce_heavy": (1, -6.5, 0.8, 0.7, 0.13),
    "hit_blunt_light": (2, -8.0, 0.5, 0.5, 0.11),
    "hit_blunt_heavy": (2, -6.0, 0.8, 0.75, 0.13),
}
# Swings: (count, target dB, length, peak at seconds (contact), room wet)
SWINGS = {
    "swing_blade_light": (3, -11.0, 0.38, 0.07, 0.10),
    "swing_blade_heavy": (2, -9.5, 0.55, 0.19, 0.11),
    "swing_greatsword_light": (3, -10.5, 0.42, 0.07, 0.10),
    "swing_greatsword_heavy": (2, -9.0, 0.6, 0.19, 0.11),
    "swing_fists_light": (3, -12.5, 0.32, 0.07, 0.08),
    "swing_fists_heavy": (2, -10.5, 0.45, 0.19, 0.09),
}
TONAL_LIMIT_DB = 20.0  # a held spectral line this far above its neighbourhood = note / bell -> reject


# ------------------------------------------------------------------ generation

def post(body, out):
    req = urllib.request.Request(BASE + "/v1/sound-generation", json.dumps(body).encode(),
                                 {"xi-api-key": os.environ["ELEVENLABS_ROUTER_TOKEN"], "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=300) as r:
            data = r.read()
        with open(out, "wb") as f:
            f.write(data)
        return out, r.status
    except urllib.error.HTTPError as e:
        return out, f"{e.code} {e.read()[:200]!r}"
    except Exception as e:  # noqa: BLE001
        return out, repr(e)[:200]


def gen(prefixes):
    os.makedirs(RAW, exist_ok=True)
    jobs = []
    for name, (count, seconds, influence, prompt) in EVENTS.items():
        if prefixes and not any(name.startswith(p) for p in prefixes):
            continue
        for i in range(count):
            out = f"{RAW}/{name}_{i}.mp3"
            if not os.path.exists(out):
                jobs.append(({"text": prompt, "duration_seconds": seconds, "prompt_influence": influence}, out))
    with cf.ThreadPoolExecutor(4) as ex:
        for out, status in ex.map(lambda j: post(*j), jobs):
            print(out, status, flush=True)


# ------------------------------------------------------------------ measuring

def load(path, channels=1):
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", str(channels), "-ar", str(SR), "-f", "f32le", "-"],
                       capture_output=True, check=True)
    x = np.frombuffer(r.stdout, np.float32).astype(np.float64)
    return x.reshape(-1, channels) if channels > 1 else x


def mono(x):
    return x if x.ndim == 1 else x.mean(axis=1)


def onset_trim(x, lead=0.003, rel=0.08):
    a = np.abs(mono(x))
    i = int(np.argmax(a > a.max() * rel))
    return x[max(0, i - dsp.n_of(lead)):]


def envelope_db(x, window=0.01):
    x = mono(x)
    w = dsp.n_of(window)
    e = np.sqrt(np.convolve(x ** 2, np.ones(w) / w, "same")) + 1e-9
    return 20 * np.log10(e / e.max())


def decay_seconds(x, drop_db=-30.0):
    e = envelope_db(x)
    peak = int(np.argmax(e))
    above = np.nonzero(e[peak:] > drop_db)[0]
    return (above[-1] if len(above) else 0) / SR


def tonal_peak_db(x, start=0.03):
    """Strongest narrow spectral line vs its 1/3-octave neighbourhood, over the body/tail.
    Noise ~6-12 dB; a held pitch (note, chime, bell ring) 20+ dB."""
    x = mono(x)
    seg = x[dsp.n_of(start):]
    if len(seg) < 4096:
        seg = x
    n = 4096
    frames = [seg[i:i + n] * np.hanning(n) for i in range(0, max(1, len(seg) - n), n // 2)] or [np.pad(seg, (0, max(0, n - len(seg))))[:n] * np.hanning(n)]
    p = np.mean([np.abs(np.fft.rfft(f)) ** 2 for f in frames], axis=0) + 1e-18
    freqs = np.fft.rfftfreq(n, 1 / SR)
    best = 0.0
    for k in range(np.searchsorted(freqs, 120), np.searchsorted(freqs, 9000)):
        f = freqs[k]
        lo, hi = np.searchsorted(freqs, f / 1.122), np.searchsorted(freqs, f * 1.122)
        best = max(best, 10 * np.log10(p[k] / np.median(p[lo:hi + 1])))
    return best


def band_share_db(x, lo, hi):
    x = mono(x)
    p = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return 10 * np.log10(p[(f >= lo) & (f < hi)].sum() / (p.sum() + 1e-18) + 1e-12)


def transient_to_tail_db(x):
    """Energy of the first 40 ms vs everything after 120 ms. Big = click with nothing after (ping/pak)."""
    x = mono(x)
    head = np.sum(x[:dsp.n_of(0.04)] ** 2) + 1e-12
    tail = np.sum(x[dsp.n_of(0.12):] ** 2) + 1e-12
    return 10 * np.log10(head / tail)


def flatness(x):
    """Spectral fullness: geometric / arithmetic mean of the power spectrum 60 Hz-12 kHz (0..1, higher = fuller)."""
    x = mono(x)
    p = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2 + 1e-18
    f = np.fft.rfftfreq(len(x), 1 / SR)
    band = p[(f > 60) & (f < 12000)]
    # 1/6-octave smoothing first so it measures coverage, not noise grain
    edges = 60 * 2 ** (np.arange(0, 7.65, 1 / 6))
    bins = [p[(f >= a) & (f < b)].mean() for a, b in zip(edges[:-1], edges[1:]) if ((f >= a) & (f < b)).any()]
    bins = np.array(bins) if bins else band
    return float(np.exp(np.mean(np.log(bins))) / np.mean(bins))


def measure(x):
    return {"len": len(mono(x)) / SR, "decay": decay_seconds(x), "tonal": tonal_peak_db(x),
            "low": band_share_db(x, 20, 200), "t2t": transient_to_tail_db(x), "full": flatness(x),
            "peak_t": int(np.argmax(envelope_db(x))) / SR, "loud": dsp.loudness_db(mono(x))}


def fmt(m):
    return (f"len {m['len']:.2f}s decay {m['decay']:.2f}s tonal {m['tonal']:4.1f}dB low<200 {m['low']:5.1f}dB "
            f"head/tail {m['t2t']:5.1f}dB full {m['full']:.2f} peak@{m['peak_t'] * 1000:3.0f}ms")


def candidates(name):
    out = []
    for i in range(EVENTS[name][0]):
        path = f"{RAW}/{name}_{i}.mp3"
        if os.path.exists(path) and os.path.getsize(path) > 1000:
            x = onset_trim(load(path, 2), rel=0.05)
            out.append((path, x, measure(x)))
    return out


def ranked(name, kind):
    scored = []
    for path, x, m in candidates(name):
        if m["tonal"] > TONAL_LIMIT_DB:
            print(f"  reject {os.path.basename(path)} tonal {m['tonal']:.1f} dB")
            continue
        if kind == "hit":  # weight, a body after the transient, full spectrum, not too long, not tonal
            s = m["low"] * 0.25 - abs(m["t2t"] - 6.0) * 0.25 + m["full"] * 6 - max(0.0, m["decay"] - 0.7) * 4 - m["tonal"] * 0.2
            s -= max(0.0, m["peak_t"] - 0.25) * 10  # impact must land early enough to align
        else:  # swing: a clear sweep, not an impact click, not tonal
            s = -abs(m["decay"] - 0.3) * 5 - max(0.0, -m["t2t"] - 10) * 0.1 + m["full"] * 3 - m["tonal"] * 0.25
        scored.append((s, path, x, m))
    scored.sort(key=lambda t: -t[0])
    for s, path, _x, m in scored:
        print(f"  {os.path.basename(path):26s} score {s:6.2f} {fmt(m)}")
    return scored


# ------------------------------------------------------------------ shaping

def stereo(x):
    return x if x.ndim == 2 else np.stack([x, x], axis=1)


def per_channel(fn, x, *a, **k):
    x = stereo(x)
    return np.stack([fn(x[:, c], *a, **k) for c in range(2)], axis=1)


_ROOM = {}


def room_ir(tail=0.35):
    """Small stone/wood room: early reflections 5-45 ms, darkish RT60 ~0.35 s, decorrelated L/R."""
    if tail not in _ROOM:
        _ROOM[tail] = dsp.make_ir(0.8, tail, dsp.rng_of(2611), stereo=True, bright=0.35, predelay=0.006, early=True)
    return _ROOM[tail]


def add_room(x, wet, rt=0.35):
    x = stereo(x)
    ir = room_ir(rt)
    w = np.stack([dsp.hp(np.convolve(x[:, c], ir[:, c])[: len(x) + dsp.n_of(0.6)], 150) for c in range(2)], axis=1)
    # wet scaled against the dry RMS so "wet" means the same for every file
    w *= (np.sqrt(np.mean(x ** 2)) / (np.sqrt(np.mean(w ** 2)) + 1e-12)) * wet * 2.5
    out = dsp.pad_to(x, len(w)) + w
    return out


def low_body(x, amount, heavy):
    """Weight under the impact: the hit's own < 160 Hz (saturated a touch) plus a short, slightly
    pitched-down copy of its first 120 ms low-passed - a felt 'thump', never a tone."""
    m = mono(x)
    low = dsp.lp(m, 160, order=4)
    low = np.tanh(low / (np.abs(low).max() + 1e-9) * 1.6) * np.abs(low).max()
    head = m[:dsp.n_of(0.14)]
    down = np.interp(np.arange(0, len(head), 0.78), np.arange(len(head)), head)  # ~ -4 semitones
    thump = dsp.lp(down, 140, order=4) * np.exp(-np.arange(len(down)) / SR / (0.09 if heavy else 0.06))
    ref = np.sqrt(np.mean(m[:dsp.n_of(0.06)] ** 2)) + 1e-9
    low = low / (np.sqrt(np.mean(low[:dsp.n_of(0.06)] ** 2)) + 1e-9) * ref * amount * 0.6
    thump = thump / (np.sqrt(np.mean(thump[:dsp.n_of(0.06)] ** 2)) + 1e-9) * ref * amount * 0.7
    add = dsp.pad_to(low, len(m)) + dsp.pad_to(thump, len(m))[: len(m)]
    return stereo(x) + np.stack([add, add], axis=1)


def shape_tail(x, length, hold, tau):
    """Keep the first `hold` s, then a smooth exponential release so it never ends abruptly or rings on."""
    x = stereo(x)[: dsp.n_of(length)]
    t = np.arange(len(x)) / SR
    env = np.where(t < hold, 1.0, np.exp(-(t - hold) / tau))
    return x * env[:, None]


def level_stereo(x, target_db, ceiling=0.89):
    gain = 10 ** ((target_db - dsp.loudness_db(mono(x))) / 20)
    return dsp.soft_limit(x * gain, ceiling)


def finish(x, target, length):
    x = stereo(x)[: dsp.n_of(length)]
    x = per_channel(dsp.hp, x, 38)
    x = dsp.fade(x, 0.0008, min(0.08, length * 0.2))
    x = level_stereo(x, target)
    return dsp.trim_tail(x, -56.0, 0.03)


def place_peak(x, peak_at):
    """Shift a swing so its loudest point sits at `peak_at` s (contact time when played on attack_started)."""
    e = envelope_db(x, 0.02)
    p = int(np.argmax(e[: dsp.n_of(0.45)]))
    shift = dsp.n_of(peak_at) - p
    x = stereo(x)
    if shift > 0:
        x = np.concatenate([np.zeros((shift, 2)), x])
    else:
        x = x[-shift:]
    # fade-in the lead so it starts from silence, not mid-air
    return dsp.fade(x, min(peak_at * 0.6, 0.06) if shift <= 0 else 0.005, 0.0)


def write(name, x, quality=0.6):
    dst = f"{OUT}/{name}.ogg"
    dsp.write_ogg(dst, x.astype(np.float32), quality=quality)
    print(f"-> {dst} {fmt(measure(load(dst, 2)))} {os.path.getsize(dst)} B")


def align_impact(x, pre=0.018):
    """Hits play at contact: start the file just before its loudest transient (the whoosh lead of a
    whole-event take is the swing's job), with a quick fade-in over the pre-roll."""
    e = envelope_db(x, 0.005)
    p = int(np.argmax(e[: dsp.n_of(0.3)]))
    x = stereo(x)[max(0, p - dsp.n_of(pre)):]
    return dsp.fade(x, pre * 0.7, 0.0)


def make_hit(name, x):
    count, target, length, boost, wet = HITS[name]
    heavy = "heavy" in name or "crit" in name
    x = align_impact(x)
    crit = "crit" in name
    x = shape_tail(x, length, 0.3 if crit else (0.24 if heavy else 0.16), 0.3 if crit else (0.24 if heavy else 0.19))
    x = low_body(x, boost, heavy)
    x = add_room(x, wet, 0.6 if crit else (0.5 if heavy else 0.42))
    return finish(x, target, length + 0.25)


def make_swing(name, x):
    count, target, length, peak_at, wet = SWINGS[name]
    x = place_peak(x, peak_at)
    x = shape_tail(x, length * 0.8, peak_at + 0.06, 0.07 if peak_at < 0.1 else 0.1)
    x = per_channel(dsp.lp, x, 15000)
    x = add_room(x, wet, 0.3)
    return finish(x, target, length + 0.1)


def best_outputs(name, kind, count, make):
    """Process candidates best-first; an output that turned tonal after processing is skipped."""
    out = []
    for _s, path, x, _m in ranked(name, kind):
        y = make(name, x)
        t = tonal_peak_db(y)
        if t > TONAL_LIMIT_DB:
            print(f"  skip {os.path.basename(path)}: tonal {t:.1f} dB after processing")
            continue
        out.append(y)
        if len(out) == count:
            break
    while len(out) < count:  # not enough clean takes: reuse the best
        out.append(out[len(out) % max(1, len(out))])
    return out


def pick(only=()):
    for name in HITS:
        if only and name not in only:
            continue
        print(name)
        count = HITS[name][0]
        for i, y in enumerate(best_outputs(name, "hit", count, make_hit)):
            write(name if count == 1 else f"{name}_{i + 1}", y)
    for name in SWINGS:
        if only and name not in only:
            continue
        print(name)
        for i, y in enumerate(best_outputs(name, "swing", SWINGS[name][0], make_swing)):
            write(f"{name}_{i + 1}", y)


# ------------------------------------------------------------------ A/B

OLD_REV = "6362e99c"


def shipped_names():
    names = []
    for name, rec in HITS.items():
        names += [name] if rec[0] == 1 else [f"{name}_{i + 1}" for i in range(rec[0])]
    for name, rec in SWINGS.items():
        names += [f"{name}_{i + 1}" for i in range(rec[0])]
    return names


def git_ogg(rev, name, dst):
    r = subprocess.run(["git", "show", f"{rev}:{OUT}/{name}.ogg"], capture_output=True)
    if r.returncode == 0:
        open(dst, "wb").write(r.stdout)
        return True
    return False


def snippet(side_dir, old):
    """Three short fights at game timing (60 ticks/s): a light 3-hit combo + heavy, twice, then crits.
    Old: swing played on attack_active (same tick as the hit). New: swing on attack_started."""
    def get(n):
        p = f"{side_dir}/{n}.ogg"
        return stereo(load(p, 2)) if os.path.exists(p) else None
    rng = np.random.default_rng(7)
    seq = []  # (press time, kind, crit)
    t = 0.3
    for rep in range(2):
        for k in ("light", "light", "light", "heavy"):
            seq.append((t, k, False))
            t += 0.42 if k == "light" else 0.9
        t += 0.4
    for k in ("light", "heavy", "light", "heavy", "heavy"):
        seq.append((t, k, True))
        t += 0.55 if k == "light" else 0.95
    out = np.zeros((dsp.n_of(t + 1.5), 2))

    def put(x, at, gain_db=0.0, pitch=1.0):
        if x is None:
            return
        if pitch != 1.0:
            idx = np.arange(0, len(x) - 1, pitch)
            x = np.stack([np.interp(idx, np.arange(len(x)), x[:, c]) for c in range(2)], axis=1)
        i = dsp.n_of(at)
        n = min(len(x), len(out) - i)
        out[i:i + n] += x[:n] * 10 ** (gain_db / 20)

    counters = {}

    def variant(base, count):
        counters[base] = counters.get(base, -1) + 1
        return base if count == 1 else f"{base}_{counters[base] % count + 1}"

    for press, kind, crit in seq:
        startup = (4 if kind == "light" else 12) / 60.0
        contact = press + startup
        swing = variant(f"swing_blade_{kind}", 3 if kind == "light" else 2)
        put(get(swing), contact if old else press)
        hit = variant(f"hit_blade_{kind}", 3 if kind == "light" else 2)
        pitch = rng.uniform(0.92, 1.06)
        if crit:
            put(get(variant("hit_crit", 2)), contact)
        put(get(hit), contact, pitch=pitch)
    peak = np.abs(out).max()
    return out / peak * 0.89 if peak > 0.89 else out


def ab():
    for side in ("old", "new"):
        shutil.rmtree(f"{AB}/{side}", ignore_errors=True)
        os.makedirs(f"{AB}/{side}", exist_ok=True)
    for name in shipped_names():
        git_ogg(OLD_REV, name, f"{AB}/old/{name}.ogg")
        if os.path.exists(f"{OUT}/{name}.ogg"):
            shutil.copy(f"{OUT}/{name}.ogg", f"{AB}/new/{name}.ogg")
    dsp.write_wav(f"{AB}/snippet_old.wav", snippet(f"{AB}/old", True).astype(np.float32))
    dsp.write_wav(f"{AB}/snippet_new.wav", snippet(f"{AB}/new", False).astype(np.float32))
    rows = []
    for name in shipped_names():
        o, n = f"{AB}/old/{name}.ogg", f"{AB}/new/{name}.ogg"
        mo = measure(load(o, 2)) if os.path.exists(o) else None
        mn = measure(load(n, 2)) if os.path.exists(n) else None
        rows.append((name, mo, mn))
    with open(f"{AB}/measurements.txt", "w") as f:
        for name, mo, mn in rows:
            f.write(f"{name}\n  old: {fmt(mo) if mo else '-'}\n  new: {fmt(mn) if mn else '-'}\n")
    print(open(f"{AB}/measurements.txt").read())


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "pick"
    if mode == "gen":
        gen(sys.argv[2:])
    elif mode == "pick":
        pick(tuple(sys.argv[2:]))
    elif mode == "ab":
        ab()
