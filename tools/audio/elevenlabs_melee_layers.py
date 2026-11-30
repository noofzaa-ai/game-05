"""Layered melee hits + per-weapon air swings (Boss 2026-11-30: "no steel, no whoosh, sounds like notes").

Each hit is mixed offline from separately generated layers so the steel never rings and the body
never goes missing:
  blade  = short steel contact ("shing" on armour, envelope-clamped: no bell tail) + flesh/leather body
  pierce = stab/puncture body + a very short metal tick (the steel layer cut to ~60 ms, high-passed)
  blunt  = heavy body thump + crunch, no metal
Swings are single generated layers per weapon family (air whoosh; bow = string release, arrows fly
with their own whoosh). Every candidate is measured (transient, decay, tonal peak) and tonal ones
are rejected: nothing may sound like a musical note.

    python tools/audio/elevenlabs_melee_layers.py gen  [only_prefix...]   # needs ELEVENLABS_ROUTER_TOKEN
    python tools/audio/elevenlabs_melee_layers.py pick                    # measure + mix -> audio/sfx/*.ogg
    python tools/audio/elevenlabs_melee_layers.py ab                      # build/audio_ab/melee/{old,new}
Raw candidates live in build/audio_gen/melee/ (not committed).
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
RAW = "build/audio_gen/melee"
OUT = "audio/sfx"
SR = dsp.SR
DRY = "isolated single sound effect, dry, close mic, no music, no melody, no tone, no voice, no reverb tail"

# layer name: (candidates, generation seconds, prompt)
LAYERS = {
    "steel_light": (6, 0.5, f"Sword blade edge striking chainmail armor, short sharp metallic shing scrape, quick bright steel contact that stops immediately, no ringing, no bell, {DRY}"),
    "steel_heavy": (5, 0.6, f"Heavy sword blade slamming and scraping across steel armor plate, harsh metal grind and clash, gritty, dies out fast, no ringing, no bell, {DRY}"),
    "cut_body_light": (6, 0.5, f"Sword slash cutting into flesh and leather, punchy meaty slice impact with a short wet tear, {DRY}"),
    "cut_body_heavy": (5, 0.7, f"Brutal heavy sword cleave into body and leather armor, deep meaty chop with bone crack and thick thud, {DRY}"),
    "stab": (5, 0.5, f"Spear tip stabbing into flesh through leather, sharp quick puncture thrust, wet thunk, {DRY}"),
    "blunt_light": (5, 0.5, f"Fist punch hitting a body, solid punchy leather and flesh smack, {DRY}"),
    "blunt_heavy": (5, 0.6, f"Heavy war hammer crushing blow into armored body, deep bone crunch and huge thump, {DRY}"),
    "swing_blade_light": (5, 0.5, f"Fast one-handed sword slash cutting the air, sharp swish whoosh, {DRY}, no impact"),
    "swing_blade_heavy": (4, 0.6, f"Strong wide sword slash, powerful air whoosh with a slight blade swish, {DRY}, no impact"),
    "swing_greatsword_light": (5, 0.6, f"Huge two-handed greatsword swung through the air, heavy low whoosh, {DRY}, no impact"),
    "swing_greatsword_heavy": (4, 0.7, f"Massive greatsword overhead swing, deep heavy air whoom, {DRY}, no impact"),
    "swing_dagger_light": (5, 0.5, f"Very fast small dagger flick, thin short air swish, {DRY}, no impact"),
    "swing_dagger_heavy": (4, 0.5, f"Quick double dagger slash, two sharp thin air swishes, {DRY}, no impact"),
    "swing_spear_light": (5, 0.5, f"Spear thrust, quick forward air swish of a long pole, {DRY}, no impact"),
    "swing_spear_heavy": (4, 0.6, f"Spear spinning sweep, long wooden pole whooshing through the air, {DRY}, no impact"),
    "swing_hammer_light": (5, 0.6, f"Heavy war hammer swing, low thick air whoosh, {DRY}, no impact"),
    "swing_hammer_heavy": (4, 0.7, f"Giant hammer swung overhead, very deep slow heavy air whoom, {DRY}, no impact"),
    "swing_fists_light": (5, 0.5, f"Quick martial arts punch, short cloth sleeve air whip, {DRY}, no impact"),
    "swing_fists_heavy": (4, 0.5, f"Strong kick, fast cloth and air whoosh, {DRY}, no impact"),
    "swing_bow_light": (5, 0.5, f"Bow shot release, short dull bowstring thwack and arrow launching swish, {DRY}"),
    "swing_bow_heavy": (4, 0.6, f"Powerful longbow full draw creak then release thwack, {DRY}"),
    "arrow_whoosh": (4, 0.5, f"Arrow flying past fast, short airy whizz, {DRY}"),
    "swing_magic_light": (5, 0.5, f"Magic staff swipe, airy wind whoosh with soft sparkling crackle, {DRY}, no impact"),
    "swing_magic_heavy": (4, 0.6, f"Magic staff heavy swing, swirling wind gust with crackling energy, {DRY}, no impact"),
}

# Output files: name -> recipe. Hits: (count, steel layer, steel gain, body layer, body gain, weight gain,
# target loudness dB, max seconds). Gains are relative to the body's first 50 ms; "weight" is a blunt_heavy
# candidate low-passed at 220 Hz under the cut so a blade hit has thump as well as steel.
HITS = {
    "hit_blade_light": (3, "steel_light", 0.85, "cut_body_light", 1.0, 0.7, -8.0, 0.42),
    "hit_blade_heavy": (2, "steel_heavy", 0.8, "cut_body_heavy", 1.0, 0.9, -6.0, 0.62),
    "hit_pierce_light": (2, "steel_light", 0.35, "stab", 1.0, 0.5, -8.5, 0.38),
    "hit_pierce_heavy": (1, "steel_heavy", 0.35, "cut_body_heavy", 1.0, 0.8, -6.5, 0.55),
    "hit_blunt_light": (2, None, 0.0, "blunt_light", 1.0, 0.0, -8.0, 0.4),
    "hit_blunt_heavy": (2, None, 0.0, "blunt_heavy", 1.0, 0.0, -6.0, 0.6),
}
# Swings: count, target loudness dB, max seconds.
SWINGS = {
    "swing_blade_light": (3, -12.0, 0.36), "swing_blade_heavy": (2, -10.0, 0.45),
    "swing_greatsword_light": (3, -11.5, 0.45), "swing_greatsword_heavy": (2, -9.5, 0.55),
    "swing_dagger_light": (3, -12.5, 0.28), "swing_dagger_heavy": (2, -11.0, 0.38),
    "swing_spear_light": (3, -12.0, 0.34), "swing_spear_heavy": (2, -10.0, 0.45),
    "swing_hammer_light": (3, -11.0, 0.45), "swing_hammer_heavy": (2, -9.0, 0.6),
    "swing_fists_light": (3, -13.0, 0.26), "swing_fists_heavy": (2, -11.0, 0.36),
    "swing_bow_light": (3, -12.0, 0.36), "swing_bow_heavy": (2, -10.5, 0.5),
    "arrow_whoosh": (2, -14.0, 0.4),
    "swing_magic_light": (3, -12.5, 0.4), "swing_magic_heavy": (2, -10.5, 0.5),
}
OLD = ["hit_light_1", "hit_heavy_1", "hit_slice", "hit_pierce", "hit_crush", "swing_blade_light_1", "swing_blade_light_2",
       "swing_blade_heavy", "swing_dagger_light_1", "swing_dagger_heavy", "swing_spear_light_1", "swing_spear_heavy",
       "swing_hammer_light_1", "swing_hammer_heavy", "swing_fists_light_1", "swing_fists_heavy"]
TONAL_LIMIT_DB = {"swing_bow": 26.0}  # a bowstring is allowed a little pitch; everything else must be noise-like
TONAL_DEFAULT_DB = 20.0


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
    for name, (count, seconds, prompt) in LAYERS.items():
        if prefixes and not any(name.startswith(p) for p in prefixes):
            continue
        for i in range(count):
            out = f"{RAW}/{name}_{i}.mp3"
            if not os.path.exists(out):
                jobs.append(({"text": prompt, "duration_seconds": seconds, "prompt_influence": 0.7}, out))
    with cf.ThreadPoolExecutor(4) as ex:
        for out, status in ex.map(lambda j: post(*j), jobs):
            print(out, status, flush=True)


# ------------------------------------------------------------------ measuring

def load(path):
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                       capture_output=True, check=True)
    return np.frombuffer(r.stdout, np.float32).astype(np.float64)


def onset_trim(x, lead=0.002):
    a = np.abs(x)
    i = int(np.argmax(a > a.max() * 0.08))
    return x[max(0, i - dsp.n_of(lead)):]


def envelope_db(x, window=0.01):
    w = dsp.n_of(window)
    e = np.sqrt(np.convolve(x ** 2, np.ones(w) / w, "same")) + 1e-9
    return 20 * np.log10(e / e.max())


def decay_seconds(x, drop_db=-30.0):
    """Time from the loudest point until the level stays below drop_db."""
    e = envelope_db(x)
    peak = int(np.argmax(e))
    above = np.nonzero(e[peak:] > drop_db)[0]
    return (above[-1] if len(above) else 0) / SR


def tonal_peak_db(x, start=0.03):
    """How far the strongest narrow spectral line sticks out of its 1/3-octave neighbourhood
    (averaged over the body/tail). Noise ~6-12 dB; a held pitch (note, chime, ring) 20+ dB."""
    seg = x[dsp.n_of(start):]
    if len(seg) < 4096:
        seg = x
    n = 4096
    frames = [seg[i:i + n] * np.hanning(n) for i in range(0, max(1, len(seg) - n), n // 2)] or [np.pad(seg, (0, n - len(seg))) * np.hanning(n)]
    p = np.mean([np.abs(np.fft.rfft(f)) ** 2 for f in frames], axis=0) + 1e-18
    freqs = np.fft.rfftfreq(n, 1 / SR)
    best = 0.0
    for k in range(np.searchsorted(freqs, 120), np.searchsorted(freqs, 9000)):
        f = freqs[k]
        lo, hi = np.searchsorted(freqs, f / 1.122), np.searchsorted(freqs, f * 1.122)
        ratio = 10 * np.log10(p[k] / np.median(p[lo:hi + 1]))
        best = max(best, ratio)
    return best


def centroid(x):
    s = np.abs(np.fft.rfft(x[:dsp.n_of(0.15)] if len(x) > dsp.n_of(0.15) else x))
    f = np.fft.rfftfreq(len(x[:dsp.n_of(0.15)]) if len(x) > dsp.n_of(0.15) else len(x), 1 / SR)
    return float((s * f).sum() / (s.sum() + 1e-12))


def crest_db(x, window=0.03):
    head = x[:dsp.n_of(window)]
    return 20 * np.log10(np.abs(head).max() / (np.sqrt(np.mean(x ** 2)) + 1e-12))


def measure(x):
    return {"len": len(x) / SR, "decay": decay_seconds(x), "tonal": tonal_peak_db(x), "centroid": centroid(x),
            "crest": crest_db(x), "loud": dsp.loudness_db(x)}


def candidates(layer):
    out = []
    for i in range(LAYERS[layer][0]):
        path = f"{RAW}/{layer}_{i}.mp3"
        if os.path.exists(path) and os.path.getsize(path) > 1000:
            x = onset_trim(load(path))
            out.append((path, x, measure(x)))
    return out


def tonal_limit(name):
    for prefix, limit in TONAL_LIMIT_DB.items():
        if name.startswith(prefix):
            return limit
    return TONAL_DEFAULT_DB


def ranked(layer, kind):
    """Best candidates first. kind: steel | body | swing."""
    scored = []
    for path, x, m in candidates(layer):
        if m["tonal"] > tonal_limit(layer):
            print(f"  reject {os.path.basename(path)} tonal {m['tonal']:.1f} dB")
            continue
        if kind == "steel":  # bright, sharp, short
            s = m["crest"] * 0.3 + min(m["centroid"], 5000) / 1000 - max(0.0, m["decay"] - 0.2) * 8 - m["tonal"] * 0.15
        elif kind == "body":  # sharp onset, solid early energy, not too long
            s = m["crest"] * 0.35 - max(0.0, m["decay"] - 0.35) * 5 - m["tonal"] * 0.1
        else:  # swing: audible sweep, no hard impact click, not tonal
            s = -abs(m["decay"] - 0.3) * 6 - max(0.0, m["crest"] - 14) * 0.5 - m["tonal"] * 0.2
        scored.append((s, path, x, m))
    scored.sort(key=lambda t: -t[0])
    for s, path, _x, m in scored:
        print(f"  {os.path.basename(path):28s} score {s:6.2f} decay {m['decay']:.2f}s tonal {m['tonal']:5.1f} dB centroid {m['centroid']:5.0f} crest {m['crest']:4.1f}")
    return scored


# ------------------------------------------------------------------ shaping and mixing

def clamp_env(x, hold, tau, length):
    """Hold, then exponential decay: whatever rings after the contact is pushed down fast."""
    x = dsp.pad_to(x, dsp.n_of(length))[:dsp.n_of(length)].copy()
    t = np.arange(len(x)) / SR
    env = np.where(t < hold, 1.0, np.exp(-(t - hold) / tau))
    return x * env


def finish(x, target_db, length):
    x = x[:dsp.n_of(length)].copy()
    x = dsp.hp(x, 45)
    x = dsp.fade(x, 0.0005, min(0.06, length * 0.25))
    x = dsp.level(x, target_db, ceiling=0.89)
    return dsp.trim_tail(x, -48.0, 0.02)


def early_rms(x):
    return np.sqrt(np.mean(x[:dsp.n_of(0.05)] ** 2)) + 1e-9


def hit_mix(steel, steel_gain, body, body_gain, weight, weight_gain, length, heavy, pierce):
    out = clamp_env(dsp.lp(body, 9000), 0.05 if heavy else 0.03, 0.14 if heavy else 0.09, length) * body_gain
    if weight is not None and weight_gain > 0:
        w = clamp_env(dsp.lp(weight, 220, order=4), 0.03, 0.08 if heavy else 0.05, min(length, 0.3))
        out = dsp.mix(out, w / early_rms(w) * early_rms(out) * weight_gain)
    if steel is not None and steel_gain > 0:
        if pierce:  # a tick, not a scrape
            s = clamp_env(dsp.hp(steel, 2500), 0.008, 0.02, 0.09)
        else:
            s = clamp_env(dsp.hp(steel, 900), 0.025 if heavy else 0.015, 0.07 if heavy else 0.045, min(length, 0.3))
        s = s / (np.sqrt(np.mean(s[:dsp.n_of(0.05)] ** 2)) + 1e-9)
        b_ref = np.sqrt(np.mean(out[:dsp.n_of(0.05)] ** 2)) + 1e-9
        out = dsp.mix(out, s * b_ref * steel_gain)  # steel sits at steel_gain x the body's early level
    return out


def write(name, x):
    dst = f"{OUT}/{name}.ogg"
    dsp.write_ogg(dst, x.astype(np.float32), quality=0.4)
    m = measure(x)
    print(f"-> {dst} {len(x) / SR:.2f}s loud {m['loud']:.1f} dB tonal {m['tonal']:.1f} dB {os.path.getsize(dst)} B")


def pick():
    layers = {}
    for layer in LAYERS:
        kind = "steel" if layer.startswith("steel") else ("swing" if layer.startswith(("swing", "arrow")) else "body")
        print(layer)
        layers[layer] = ranked(layer, kind)
    for name, (count, steel_l, sg, body_l, bg, wg, target, length) in HITS.items():
        heavy = name.endswith("heavy")
        bodies = layers[body_l]
        steels = layers[steel_l] if steel_l else []
        for i in range(count):
            body = bodies[i % len(bodies)][2]
            steel = steels[(i + (1 if "pierce" in name else 0)) % len(steels)][2] if steels else None
            weight = layers["blunt_heavy"][i % len(layers["blunt_heavy"])][2] if wg > 0 else None
            x = finish(hit_mix(steel, sg, body, bg, weight, wg, length, heavy, "pierce" in name), target, length)
            write(name if count == 1 else f"{name}_{i + 1}", x)
    for name, (count, target, length) in SWINGS.items():
        best = layers[name]
        for i in range(count):
            x = dsp.lp(best[i % len(best)][2], 14000)
            x = finish(x, target, length)
            write(name if count == 1 else f"{name}_{i + 1}", x)


def ab():
    root = "build/audio_ab/melee"
    for side in ("old", "new"):
        shutil.rmtree(f"{root}/{side}", ignore_errors=True)
        os.makedirs(f"{root}/{side}", exist_ok=True)
    for name in OLD:
        src = subprocess.run(["git", "show", f"HEAD:{OUT}/{name}.ogg"], capture_output=True)
        if src.returncode == 0:
            open(f"{root}/old/{name}.ogg", "wb").write(src.stdout)
    for name in os.listdir(OUT):
        if name.endswith(".ogg") and name.startswith(tuple(HITS) + tuple(SWINGS)):
            shutil.copy(f"{OUT}/{name}", f"{root}/new/{name}")


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "pick"
    if mode == "gen":
        gen(sys.argv[2:])
    elif mode == "pick":
        pick()
    elif mode == "ab":
        ab()
