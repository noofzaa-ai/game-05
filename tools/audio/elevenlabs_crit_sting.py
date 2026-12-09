"""Critical-hit sting (Boss 2026-12-09: "when a hit crits, add VFX + sound, like Ragnarok Online").

The crit sting is a short bright accent LAYERED ON TOP of the normal hit (data/audio/audio.json cue
`crit_sting`), so it must not carry its own body/low end: the hit sounds already give the weight. It is
a ~0.3 s "shing + crack": a sharp metallic transient with a short bright ring, high-passed so it sits
above the hit body and stays readable when several hits land at once.

Pipeline:
  * ElevenLabs sound generation via the team proxy 11router (whole-event takes, several prompts)
  * each candidate: onset trim, measured (brightness, length, peak), the best N kept
  * shaping: high-pass 350 Hz + presence lift, short synthesized steel "shing" (inharmonic partials,
    40-220 ms) blended under the take so every variant has the same recognisable crit colour,
    tail shaped to ~0.32 s, levelled, Ogg q0.5 mono

    python tools/audio/elevenlabs_crit_sting.py gen     # needs ELEVENLABS_ROUTER_TOKEN
    python tools/audio/elevenlabs_crit_sting.py pick    # measure + process -> audio/sfx/crit_sting_N.ogg
    python tools/audio/elevenlabs_crit_sting.py ab      # build/audio_ab/crit: sting alone + layered over hits
Raw candidates live in build/audio_gen/crit/ (not committed).
"""
import concurrent.futures as cf
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402

BASE = "http://192.168.1.96:11011"
RAW = "build/audio_gen/crit"
OUT = "audio/sfx"
AB = "build/audio_ab/crit"
SR = dsp.SR
TAIL = "single isolated sound effect, game UI-free, no music, no melody, no voice"

# name: (candidates, seconds, prompt_influence, prompt)
PROMPTS = {
    "shing": (5, 0.6, 0.5, f"Critical hit sting in an anime action game: a very sharp bright metallic sword shing with a punchy crack impact, quick and snappy, short bright ring, {TAIL}"),
    "slash": (5, 0.6, 0.5, f"Fast katana critical strike accent: instant sharp steel slice whoosh-crack and a bright glinting metal ring, punchy, very short, {TAIL}"),
    "crack": (4, 0.5, 0.45, f"Short punchy whip-crack impact layered with a bright high steel blade scrape shing, critical hit accent, arcade fighting game, {TAIL}"),
}
COUNT = 3
LENGTH = 0.34
TARGET_DB = -9.0  # loudness of the sting alone (hits sit at -6..-8); it is a layer, not the main event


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


def gen():
    os.makedirs(RAW, exist_ok=True)
    jobs = []
    for name, (count, seconds, influence, prompt) in PROMPTS.items():
        for i in range(count):
            out = f"{RAW}/{name}_{i}.mp3"
            if not os.path.exists(out):
                jobs.append(({"text": prompt, "duration_seconds": seconds, "prompt_influence": influence}, out))
    with cf.ThreadPoolExecutor(4) as ex:
        for out, status in ex.map(lambda j: post(*j), jobs):
            print(out, status, flush=True)


def load(path):
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                       capture_output=True, check=True)
    return np.frombuffer(r.stdout, np.float32).astype(np.float64)


def onset_trim(x, lead=0.002, rel=0.1):
    a = np.abs(x)
    i = int(np.argmax(a > a.max() * rel))
    return x[max(0, i - dsp.n_of(lead)):]


def env_db(x, window=0.008):
    w = dsp.n_of(window)
    e = np.sqrt(np.convolve(x ** 2, np.ones(w) / w, "same")) + 1e-9
    return 20 * np.log10(e / e.max())


def measure(x):
    p = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    bright = 10 * np.log10(p[f >= 2500].sum() / (p.sum() + 1e-18) + 1e-12)
    low = 10 * np.log10(p[f < 250].sum() / (p.sum() + 1e-18) + 1e-12)
    e = env_db(x)
    peak = int(np.argmax(e))
    above = np.nonzero(e[peak:] > -30)[0]
    decay = (above[-1] if len(above) else 0) / SR
    return {"bright": bright, "low": low, "peak_t": peak / SR, "decay": decay}


def score(m):
    # bright, the hit lands at once, short, little low end (the normal hit carries the body)
    return m["bright"] * 0.6 - max(0.0, m["peak_t"] - 0.03) * 60 - abs(m["decay"] - 0.25) * 6 + min(0.0, -m["low"] - 10) * 0.2


def shing(seed):
    """Synth steel glint: inharmonic partials 2.4-9 kHz with fast, staggered decays + a noise crack."""
    rng = dsp.rng_of(seed)
    base = 2400 * rng.uniform(0.94, 1.06)
    ratios = [1.0, 1.47, 2.09, 2.76, 3.71]
    t = dsp.time(LENGTH)
    x = np.zeros_like(t)
    for k, r in enumerate(ratios):
        decay = 0.11 / (1 + 0.35 * k)
        x += np.sin(2 * np.pi * base * r * t + rng.uniform(0, 6.28)) * np.exp(-t / decay) / (1 + 0.5 * k)
    crack = dsp.hp(dsp.white(LENGTH, rng), 3000) * np.exp(-t / 0.012)
    x = 0.55 * x / (np.abs(x).max() + 1e-9) + 0.45 * crack / (np.abs(crack).max() + 1e-9)
    attack = np.minimum(1.0, t / 0.0015)
    return x * attack


def shape(x, seed):
    x = onset_trim(x)
    n = dsp.n_of(LENGTH)
    x = np.pad(x, (0, max(0, n - len(x))))[:n]
    x = dsp.hp(x, 350, order=4)
    x = dsp.peak_eq(x, 4200, 3.0, q=0.8)
    x = x / (np.abs(x).max() + 1e-9) + 0.5 * shing(seed)
    t = dsp.time(LENGTH)
    tail = np.where(t < 0.06, 1.0, np.exp(-(t - 0.06) / 0.075))
    x = x * tail
    x = dsp.fade(x, 0.0008, 0.03)
    return dsp.level(x, TARGET_DB, ceiling=0.7)  # headroom: it is summed with the hit


def ranked():
    out = []
    for name, (count, *_rest) in PROMPTS.items():
        for i in range(count):
            path = f"{RAW}/{name}_{i}.mp3"
            if os.path.exists(path) and os.path.getsize(path) > 1000:
                x = onset_trim(load(path))
                m = measure(x[:dsp.n_of(0.6)])
                out.append((score(m), path, x, m))
    out.sort(key=lambda r: -r[0])
    for s, path, _x, m in out:
        print(f"  {os.path.basename(path):12s} score {s:6.2f} bright {m['bright']:5.1f}dB low {m['low']:5.1f}dB "
              f"peak@{m['peak_t'] * 1000:3.0f}ms decay {m['decay']:.2f}s")
    return out


def pick():
    picked = []
    used = set()
    for s, path, x, m in ranked():
        family = os.path.basename(path).split("_")[0]
        if family in used and len(used) < len(PROMPTS):
            continue  # one take per prompt first, so the variants differ
        used.add(family)
        picked.append((path, x))
        if len(picked) == COUNT:
            break
    for i, (path, x) in enumerate(picked):
        y = shape(x, 900 + i)
        dst = f"{OUT}/crit_sting_{i + 1}.ogg"
        dsp.write_ogg(dst, y.astype(np.float32), quality=0.5)
        print(dst, "<-", os.path.basename(path), os.path.getsize(dst), "bytes")


def ab():
    """Sting alone, then layered over the shipped blade / blunt hits (as the game plays them)."""
    os.makedirs(AB, exist_ok=True)
    gap = dsp.silence(0.5)
    parts = []
    for i in range(1, COUNT + 1):
        sting = load(f"{OUT}/crit_sting_{i}.ogg")
        parts += [sting, gap]
        for hit in ["hit_blade_light_1", "hit_blunt_light_1", "hit_crit_1"]:
            body = load(f"{OUT}/{hit}.ogg")
            parts += [dsp.mix(body, sting), gap]
    y = np.concatenate(parts)
    dsp.write_wav(f"{AB}/crit_sting_ab.wav", dsp.normalize(y, -1.0))
    print(f"{AB}/crit_sting_ab.wav")


if __name__ == "__main__":
    {"gen": gen, "pick": pick, "ab": ab}[sys.argv[1]]()
