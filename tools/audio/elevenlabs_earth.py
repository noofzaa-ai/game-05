"""Cinematic ground cracks, earth eruptions, meteor impacts, magic novas and debris (Boss 2026-11-30:
"the ground-cracking and ground-explosion sounds are really bad").

What was wrong (measured, see build/audio_ab/earth/measurements.txt):
  * boss_slam: its loudest point sat ~0.5 s into the file (a slow build, then a thin crack) and it had almost no
    weight under 200 Hz (-20 dB low share, -34 dB 40-120 Hz); it only played when the skyfall/cataclysm HIT someone
  * ultimate_boom: one "magical ink explosion" for all 20 race ultimates, heals and auras included; synthetic swell
  * class ground skills (Breaker Slam, Crater Leap, Starfall, Repulse Nova ...) had no ground sound at all: only the
    blade skill-impact click on each victim; hex / curse / star circles all played the hammer smash
  * none of the violent VFX debris (rock chunks) had a sound

This set (same lessons as elevenlabs_melee_cinematic.py): whole-event generations at prompt_influence 0.35, several
takes each, measured and picked (sub share 40-120 Hz, length, decay, no narrow tonal line > 20 dB), a sub/low-body
reinforcement, a small baked outdoor/stone room (web build: bus effects do not run), Ogg q0.6.

Families (kept distinct):
  ground_crack  rock fracture + crumble settling (0.8-1.4 s)       brute slam, knight bash, Breaker Slam layer
  earth_slam    medium earth eruption (1.2-1.6 s)                  Breaker Slam, Crater Leap (class skills)
  earth_boom    huge earth eruption, sub weight (1.6-2.0 s)        race ultimates (ult preset), warlock cataclysm
  meteor_fall   incoming falling rush, peaks at its end (0.8 s)   Starfall telegraph, warlock skyfall, hw starfall
  meteor_impact crunching burning-rock impact + debris (1.4-1.8 s) Starfall impact, skyfall, hw star marks
  magic_nova    air-pressure shockwave ring, no rock (1.2-1.5 s)   Repulse Nova, Arcane Orb, hexes, curses, aura ults
  debris        rubble scatter / pebbles settling (0.6-0.9 s)      violent VFX chunks with no own ground sound

    python tools/audio/elevenlabs_earth.py gen [only_prefix...]   # needs ELEVENLABS_ROUTER_TOKEN
    python tools/audio/elevenlabs_earth.py pick [names...]         # measure + process -> audio/sfx
    python tools/audio/elevenlabs_earth.py ab                      # build/audio_ab/earth (old/new + snippets)
Raw candidates live in build/audio_gen/earth/ (not committed).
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
import elevenlabs_melee_cinematic as M  # noqa: E402  (measuring + shaping helpers)

BASE = "http://192.168.1.96:11011"
RAW = "build/audio_gen/earth"
OUT = "audio/sfx"
AB = "build/audio_ab/earth"
SR = dsp.SR
FOLEY = ("realistic cinematic film sound effect, outdoors, single isolated sound, no music, no melody, no voice, "
         "no bell, no metal clang, no glass")

# name: (candidates, seconds, prompt_influence, prompt)
EVENTS = {
    "ground_crack": (7, 1.4, 0.35, f"Heavy blow cracks the stone ground open: a deep low rock fracture snap and grinding split of bedrock, then gravel, dirt and small rocks crumbling and rattling as they settle, {FOLEY}"),
    "earth_slam": (7, 1.8, 0.35, f"A huge weapon slams down into the earth: heavy deep ground impact with a strong sub bass thump, packed dirt and rocks burst up, dirt spray and pebbles raining back down, short natural decay, not a gunshot, {FOLEY}"),
    "earth_boom": (7, 2.4, 0.35, f"Massive ground explosion: enormous deep earth-shaking boom with heavy sub bass rumble, the ground bursts open and throws a wave of dirt and rock debris into the air, rocks and pebbles falling back and rattling, cinematic, not fireworks, not a gunshot, {FOLEY}"),
    "meteor_fall": (5, 1.2, 0.35, f"A huge burning boulder falling fast from the sky: a rushing roaring whoosh of air and fire getting louder and closer, ends right before it hits, no impact, no whistle tone, {FOLEY}"),
    "meteor_impact": (7, 2.0, 0.35, f"A flaming meteor rock smashes into the ground: hard crunching rock impact with a deep heavy boom and sub bass, burning dirt and stones blasted outward, crackling embers and pebbles falling around, not fireworks, {FOLEY}"),
    "magic_nova": (7, 1.6, 0.35, f"A magical force shockwave bursts outward in a ring: a deep soft air-pressure thump and a powerful rushing whoosh of wind expanding away, dust swept along the ground, no rocks, no chime, no sparkle, no tone, {FOLEY}"),
    "debris": (7, 1.0, 0.35, f"Rocks, gravel and dirt clods scattering and falling onto hard ground after a blast, rubble rattling, pebbles bouncing and settling, no boom, no explosion, {FOLEY}"),
}

# Output recipes: count, target loudness dB, length s, hold s, release tau s, low boost, room wet, room rt, kind
OUTS = {
    "ground_crack": (3, -8.0, 1.3, 0.55, 0.4, 0.8, 0.13, 0.7, "impact"),
    "earth_slam": (2, -6.5, 1.55, 0.6, 0.45, 1.0, 0.15, 0.9, "impact"),
    "earth_boom": (2, -5.5, 1.95, 0.8, 0.5, 1.0, 0.16, 1.1, "impact"),
    "meteor_fall": (1, -11.0, 0.84, 0.0, 0.0, 0.0, 0.08, 0.4, "fall"),  # peak at ~0.8 s = Starfall delay
    "meteor_impact": (2, -6.0, 1.75, 0.7, 0.48, 1.0, 0.15, 1.0, "impact"),
    "magic_nova": (2, -8.0, 1.45, 0.55, 0.42, 0.6, 0.15, 0.9, "impact"),
    "debris": (3, -14.0, 0.85, 0.35, 0.24, 0.0, 0.10, 0.5, "debris"),
}
# a natural rubble take (one not shipped as a debris cue) laid under the impact's tail: (start s, gain dB vs the impact)
RUBBLE = {"ground_crack": (0.10, -9.0), "earth_slam": (0.14, -10.0), "earth_boom": (0.2, -9.0), "meteor_impact": (0.16, -10.0)}
# what each family should measure like: (min decay s, max decay s, want sub share 40-120 Hz >= dB)
WANT = {
    "ground_crack": (0.45, 1.2, -14.0),
    "earth_slam": (0.6, 1.4, -10.0),
    "earth_boom": (0.8, 1.9, -9.0),
    "meteor_fall": (0.3, 1.2, -30.0),
    "meteor_impact": (0.7, 1.7, -10.0),
    "magic_nova": (0.5, 1.4, -16.0),
    "debris": (0.3, 0.85, -40.0),
}
TONAL_LIMIT_DB = 20.0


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

def measure(x):
    m = M.measure(x)
    m["sub"] = M.band_share_db(x, 40, 120)
    m["mid"] = M.band_share_db(x, 500, 5000)  # the crunch / grit that still reads on phone and laptop speakers
    return m


def fmt(m):
    return M.fmt(m) + f" sub40-120 {m['sub']:5.1f}dB mid.5-5k {m['mid']:5.1f}dB loud {m['loud']:5.1f}dB"


def candidates(name):
    out = []
    for i in range(EVENTS[name][0]):
        path = f"{RAW}/{name}_{i}.mp3"
        if os.path.exists(path) and os.path.getsize(path) > 1000:
            x = M.load(path, 2)
            if OUTS[name][8] != "fall":
                x = M.onset_trim(x, rel=0.05)
            out.append((path, x, measure(x)))
    return out


def score(name, m):
    lo, hi, sub = WANT[name]
    kind = OUTS[name][8]
    s = -m["tonal"] * 0.3 + m["full"] * 4
    s -= max(0.0, lo - m["decay"]) * 6 + max(0.0, m["decay"] - hi) * 3
    if kind == "impact":
        s += min(m["sub"], -4.0) * 0.4 - max(0.0, sub - m["sub"]) * 0.5
        s -= max(0.0, -16.0 - m["mid"]) * 0.4  # all rumble, no crunch = mush on small speakers
        s -= max(0.0, m["peak_t"] - 0.2) * 12  # the hit has to land at the start (played on the impact tick)
        s -= max(0.0, m["t2t"] - 4.0) * 0.4    # a click with nothing after it = the old "synthetic thud"
    elif kind == "fall":  # loudest near the end: a rising fall
        s += min(m["peak_t"] / max(m["len"], 1e-6), 1.0) * 6
    else:  # debris: no boom, spread out (not one hit)
        s -= max(0.0, m["sub"] + 14.0) * 0.4 + max(0.0, m["t2t"]) * 0.3
    return s


def ranked(name):
    scored = []
    for path, x, m in candidates(name):
        if m["tonal"] > TONAL_LIMIT_DB:
            print(f"  reject {os.path.basename(path)} tonal {m['tonal']:.1f} dB")
            continue
        scored.append((score(name, m), path, x, m))
    scored.sort(key=lambda t: -t[0])
    for s, path, _x, m in scored:
        print(f"  {os.path.basename(path):22s} score {s:6.2f} {fmt(m)}")
    return scored


# ------------------------------------------------------------------ shaping

def sub_body(x, amount, tau):
    """Sub weight (40-120 Hz) under the impact: the take's own low end (band-passed, saturated a touch) plus a
    pitched-down copy of its first 150 ms low-passed at 110 Hz - a felt 'whumpf', never a tone (no oscillator)."""
    if amount <= 0:
        return M.stereo(x)
    m = M.mono(x)
    low = dsp.bp(m, 38, 140, order=2)
    peak = np.abs(low).max() + 1e-9
    low = np.tanh(low / peak * 1.8) * peak
    head = m[:dsp.n_of(0.15)]
    down = np.interp(np.arange(0, len(head), 0.62), np.arange(len(head)), head)  # ~ -8 semitones
    thump = dsp.lp(down, 110, order=4) * np.exp(-np.arange(len(down)) / SR / tau)
    ref = np.sqrt(np.mean(m[:dsp.n_of(0.08)] ** 2)) + 1e-9
    low = low / (np.sqrt(np.mean(low[:dsp.n_of(0.08)] ** 2)) + 1e-9) * ref * amount * 0.5
    thump = thump / (np.sqrt(np.mean(thump[:dsp.n_of(0.08)] ** 2)) + 1e-9) * ref * amount * 0.8
    add = dsp.pad_to(low, len(m)) + dsp.pad_to(thump, len(m))[: len(m)]
    return M.stereo(x) + np.stack([add, add], axis=1)


def finish(x, target, length, hp=32):
    x = M.stereo(x)[: dsp.n_of(length)]
    x = M.per_channel(dsp.hp, x, hp)
    x = dsp.fade(x, 0.0008, min(0.12, length * 0.15))
    x = M.level_stereo(x, target)
    return dsp.trim_tail(x, -62.0, 0.04)


_RUBBLE_TAKES = []


def rubble_take(k):
    """Debris takes not shipped as the debris cue (ranked low but clean), used as the impacts' rubble tail."""
    if not _RUBBLE_TAKES:
        shipped = {p for _s, p, _x, _m in ranked("debris")[: OUTS["debris"][0]]}
        for _p, (path, x, m) in enumerate(candidates("debris")):
            if path not in shipped and m["tonal"] <= TONAL_LIMIT_DB:
                _RUBBLE_TAKES.append(M.stereo(x))
    return _RUBBLE_TAKES[k % len(_RUBBLE_TAKES)] if _RUBBLE_TAKES else None


def add_rubble(name, x, k):
    if name not in RUBBLE:
        return x
    r = rubble_take(k)
    if r is None:
        return x
    start, gain = RUBBLE[name]
    x = M.stereo(x)
    ref = 10 ** (dsp.loudness_db(M.mono(x)) / 20)
    r = M.per_channel(dsp.hp, r, 180) / (10 ** (dsp.loudness_db(M.mono(r)) / 20) + 1e-9) * ref * 10 ** (gain / 20)
    r = r[:, ::-1] if k % 2 else r  # mirror L/R for variety
    i = dsp.n_of(start)
    out = dsp.pad_to(x, max(len(x), i + len(r)))
    out[i:i + len(r)] += r
    return out


def make(name, x, k=0):
    count, target, length, hold, tau, boost, wet, rt, kind = OUTS[name]
    # sub reinforcement only as far as the take lacks it (a take that is already all rumble gets none)
    if boost > 0:
        boost = float(np.clip((WANT[name][2] + 6.0 - M.band_share_db(x, 40, 120)) / 6.0, 0.0, 1.0)) * boost
    if kind == "fall":
        # rising fall: cut so the loudest point is the last ~40 ms, fade in from silence, no tail (the impact cue follows)
        e = M.envelope_db(x, 0.02)
        p = int(np.argmax(e))
        x = M.stereo(x)[: p + dsp.n_of(0.04)]
        x = x[-dsp.n_of(length):] if len(x) > dsp.n_of(length) else np.concatenate([np.zeros((dsp.n_of(length) - len(x), 2)), x])
        ramp = np.linspace(0, 1, len(x)) ** 1.6
        x = x * ramp[:, None]
        x = dsp.fade(x, 0.05, 0.02)
        x = M.add_room(x, wet, rt)[: len(x) + dsp.n_of(0.12)]
        x = M.per_channel(dsp.hp, x, 50)
        x = dsp.fade(x, 0.0, 0.1)
        return M.level_stereo(x, target)
    x = M.align_impact(x, pre=0.012) if kind == "impact" else M.stereo(x)
    x = M.shape_tail(x, length, hold, tau)
    x = sub_body(x, boost, 0.16 + boost * 0.05)
    x = add_rubble(name, x, k)
    x = M.add_room(x, wet, rt)
    return finish(x, target, length + 0.2, hp=60 if kind == "debris" else 32)


def best_outputs(name):
    count = OUTS[name][0]
    out = []
    for _s, path, x, _m in ranked(name):
        y = make(name, x, len(out))
        t = M.tonal_peak_db(y)
        if t > TONAL_LIMIT_DB:
            print(f"  skip {os.path.basename(path)}: tonal {t:.1f} dB after processing")
            continue
        out.append((os.path.basename(path), y))
        if len(out) == count:
            break
    return out


def shipped_names():
    names = []
    for name, rec in OUTS.items():
        names += [name] if rec[0] == 1 else [f"{name}_{i + 1}" for i in range(rec[0])]
    return names + ["meteor_fall_short"]


def pick(only=()):
    for name in OUTS:
        if only and name not in only:
            continue
        print(name)
        outs = best_outputs(name)
        count = OUTS[name][0]
        for i, (src, y) in enumerate(outs):
            dst = f"{OUT}/{name if count == 1 else f'{name}_{i + 1}'}.ogg"
            dsp.write_ogg(dst, y.astype(np.float32), quality=0.6)
            print(f"-> {dst} from {src}: {fmt(measure(M.load(dst, 2)))} {os.path.getsize(dst)} B")
        if name == "meteor_fall" and outs:
            # the Warlock's skyfall lands 20 ticks (0.33 s) after attack_started: the last 0.36 s of the same fall
            y = outs[0][1]
            e = M.envelope_db(y, 0.02)
            p = int(np.argmax(e))
            short = dsp.fade(y[max(0, p - dsp.n_of(0.33)):], 0.06, 0.0)
            dsp.write_ogg(f"{OUT}/meteor_fall_short.ogg", short.astype(np.float32), quality=0.6)
            print(f"-> {OUT}/meteor_fall_short.ogg {fmt(measure(M.load(f'{OUT}/meteor_fall_short.ogg', 2)))}")
        if len(outs) < count:
            print(f"  !! only {len(outs)} clean takes for {name}")


# ------------------------------------------------------------------ A/B

OLD_REV = "2ef0ace8"
OLD_FILES = ["boss_slam", "ultimate_boom", "skill_impact_hammer", "ultimate_hammer", "skill_impact_blade", "boss_windup",
             "guard_break", "skill_cast_spear", "boss_heavy_hit", "orc_axe_hit_1", "hit_heavy_1", "swing_monster"]


def get_old(name, dst):
    r = subprocess.run(["git", "show", f"{OLD_REV}:{OUT}/{name}.ogg"], capture_output=True)
    if r.returncode == 0:
        with open(dst, "wb") as f:
            f.write(r.stdout)
        return True
    return False


# The scenes of the snippet: (time s, old cues, new cues). Cues are file stems (pitch, gain dB).
# Game timing: 60 ticks/s; the scenes follow the moves' startups (skyfall 20, cataclysm 32 ticks, starfall delay 48).
SCENES = [
    # Breaker Slam (class skill, release = landing): old = blade skill impact on 2 victims
    (0.3, [("skill_impact_blade", 1.0, 0)], [("earth_slam_1", 1.0, 0), ("ground_crack_1", 1.0, -4), ("skill_impact_blade", 1.0, -3)]),
    # Crater Leap
    (2.0, [("skill_impact_blade", 1.0, 0)], [("earth_slam_2", 0.95, 0), ("skill_impact_blade", 1.0, -3)]),
    # Starfall: telegraph then impact 0.8 s later
    (3.6, [], [("meteor_fall", 1.0, 0)]),
    (4.4, [("skill_impact_blade", 1.0, 0)], [("meteor_impact_1", 1.0, 0), ("skill_impact_blade", 1.0, -3)]),
    # Repulse Nova
    (6.1, [("skill_impact_blade", 1.0, 0)], [("magic_nova_1", 1.0, 0)]),
    # Brute slam
    (7.6, [("swing_monster", 1.0, 0), ("hit_heavy_1", 1.0, 0)], [("swing_monster", 1.0, 0), ("ground_crack_2", 0.95, 0), ("hit_heavy_1", 1.0, -2)]),
    # Warlock skyfall: windup + fall (startup 20 ticks) then impact
    (9.0, [("boss_windup", 1.0, 0)], [("boss_windup", 1.0, 0), ("meteor_fall_short", 0.9, 1)]),
    (9.333, [("boss_slam", 1.0, 0), ("orc_axe_hit_1", 0.84, 1)], [("meteor_impact_2", 0.88, 1), ("orc_axe_hit_1", 0.84, 1)]),
    # Warlock cataclysm (startup 32 ticks)
    (11.4, [("boss_windup", 1.0, 0)], [("boss_windup", 1.0, 0)]),
    (11.933, [("boss_slam", 1.0, 0), ("orc_axe_hit_2", 0.84, 1)], [("earth_boom_1", 0.92, 1), ("orc_axe_hit_2", 0.84, 1)]),
    # Hex circle detonation
    (14.2, [("skill_impact_hammer", 1.0, 0)], [("magic_nova_2", 1.12, -4)]),
    # A race ultimate (ult preset) + a second one quickly after, plus some debris from class shots
    (15.6, [("ultimate_boom", 1.0, 0)], [("earth_boom_2", 1.0, 0)]),
    (17.4, [], [("debris_1", 1.0, 0)]),
    (17.7, [], [("debris_2", 1.0, 0)]),
    (18.3, [("ultimate_boom", 1.0, 0)], [("magic_nova_1", 0.86, 2)]),
]


def snippet(side_dir, old):
    out = np.zeros((dsp.n_of(21.0), 2))
    for at, old_cues, new_cues in SCENES:
        for stem, pitch, gain in (old_cues if old else new_cues):
            start = 0.0
            if "@" in stem:
                stem, start = stem.split("@")[0], float(stem.split("@")[1])
            p = f"{side_dir}/{stem}.ogg"
            if not os.path.exists(p):
                continue
            x = M.stereo(M.load(p, 2))[dsp.n_of(start):]
            if pitch != 1.0:
                idx = np.arange(0, len(x) - 1, pitch)
                x = np.stack([np.interp(idx, np.arange(len(x)), x[:, c]) for c in range(2)], axis=1)
            i = dsp.n_of(at)
            n = min(len(x), len(out) - i)
            out[i:i + n] += x[:n] * 10 ** (gain / 20)
    peak = np.abs(out).max()
    return out / peak * 0.89 if peak > 0.89 else out


def ab():
    for side in ("old", "new"):
        shutil.rmtree(f"{AB}/{side}", ignore_errors=True)
        os.makedirs(f"{AB}/{side}", exist_ok=True)
    for name in OLD_FILES:
        get_old(name, f"{AB}/old/{name}.ogg")
    for name in shipped_names() + ["skill_impact_blade", "swing_monster", "hit_heavy_1", "boss_windup", "orc_axe_hit_1", "orc_axe_hit_2"]:
        if os.path.exists(f"{OUT}/{name}.ogg"):
            shutil.copy(f"{OUT}/{name}.ogg", f"{AB}/new/{name}.ogg")
    dsp.write_wav(f"{AB}/snippet_old.wav", snippet(f"{AB}/old", True).astype(np.float32))
    dsp.write_wav(f"{AB}/snippet_new.wav", snippet(f"{AB}/new", False).astype(np.float32))
    with open(f"{AB}/measurements.txt", "w") as f:
        f.write("OLD (shipped before, earth/explosion family)\n")
        for name in ["boss_slam", "ultimate_boom", "skill_impact_hammer", "ultimate_hammer", "skill_impact_blade", "guard_break"]:
            p = f"{AB}/old/{name}.ogg"
            if os.path.exists(p):
                f.write(f"  {name:20s} {os.path.getsize(p):6d} B  {fmt(measure(M.load(p, 2)))}\n")
        f.write("NEW\n")
        for name in shipped_names():
            p = f"{AB}/new/{name}.ogg"
            if os.path.exists(p):
                f.write(f"  {name:20s} {os.path.getsize(p):6d} B  {fmt(measure(M.load(p, 2)))}\n")
    print(open(f"{AB}/measurements.txt").read())


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "pick"
    if mode == "gen":
        gen(sys.argv[2:])
    elif mode == "pick":
        pick(tuple(sys.argv[2:]))
    elif mode == "ab":
        ab()
