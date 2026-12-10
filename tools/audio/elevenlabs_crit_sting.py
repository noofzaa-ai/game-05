"""Critical-hit sting (Boss 2026-12-09: "when a hit crits, add VFX + sound, like Ragnarok Online").

Round 2 (Boss 2026-12-10): not the bright steel "shing" -- a deep, thumpy, punchy "puk!" ("pukkk pukkk"):
low and heavy, tight low-mid weight ~80-300 Hz, with a click transient so it cuts through the hit it is
layered on (data/audio/audio.json cue `crit_sting`, played on top of the normal hit, never instead of it).

Pipeline:
  * ElevenLabs sound generation via the team proxy 11router (whole-event takes, three punch prompts)
  * each candidate: onset trim, measured (low-mid share, high-end share, peak time, decay), ranked
  * shaping: low-pass ~2.2 kHz (no hiss / no ring), sub cut under 55 Hz (web speakers, no mud), a short
    synthesized punch under every take (pitch-dropping sine thump 170 -> 70 Hz + a 3 ms click) so all
    variants share one recognisable "puk", tight tail (~0.26 s), levelled with headroom, Ogg q0.5 mono

    python tools/audio/elevenlabs_crit_sting.py gen     # needs ELEVENLABS_ROUTER_TOKEN
    python tools/audio/elevenlabs_crit_sting.py pick    # measure + process -> audio/sfx/crit_sting_N.ogg
    python tools/audio/elevenlabs_crit_sting.py ab      # build/audio_ab/crit/crit_sting_ab.wav (+ measurements)
Raw candidates live in build/audio_gen/crit2/ (not committed).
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
RAW = "build/audio_gen/crit2"
OUT = "audio/sfx"
AB = "build/audio_ab/crit"
SR = dsp.SR
TAIL = "single isolated sound effect, no music, no melody, no voice, no metal ring, no reverb tail"

# name: (candidates, seconds, prompt_influence, prompt)
PROMPTS = {
    "punch": (5, 0.5, 0.5, f"Deep heavy punch impact, a single tight thumpy body blow, punchy low thud with a sharp attack, martial arts film foley, {TAIL}"),
    "thump": (5, 0.5, 0.5, f"Heavy kick drum style body hit: one short deep punchy thump with a crisp click attack, tight and dry, {TAIL}"),
    "bash": (4, 0.5, 0.45, f"Powerful critical hit punch in a fighting game: a deep heavy dull pow impact, short, tight, weighty low-mid thud, {TAIL}"),
}
COUNT = 3
LENGTH = 0.28
TARGET_DB = -8.5  # loudness of the sting alone (hits sit at -6..-8); it is a layer, not the main event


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


def band_db(x, lo, hi):
    p = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return 10 * np.log10(p[(f >= lo) & (f < hi)].sum() / (p.sum() + 1e-18) + 1e-12)


def measure(x):
    e = env_db(x)
    peak = int(np.argmax(e))
    above = np.nonzero(e[peak:] > -30)[0]
    return {"body": band_db(x, 80, 300), "sub": band_db(x, 20, 60), "high": band_db(x, 3000, 20000),
            "peak_t": peak / SR, "decay": (above[-1] if len(above) else 0) / SR}


def score(m):
    # weight in 80-300 Hz, hits at once, short and tight, not hissy, not subby rumble
    return (m["body"] * 1.0 - max(0.0, m["peak_t"] - 0.025) * 80 - abs(m["decay"] - 0.18) * 10
            + min(0.0, -m["high"] - 15) * 0.15 + min(0.0, -m["sub"] - 8) * 0.3)


def punch(seed):
    """Synth "puk": a pitch-dropping sine thump (170 -> 70 Hz) with a 2nd-harmonic bite + a 3 ms click."""
    rng = dsp.rng_of(seed)
    t = dsp.time(LENGTH)
    f0, f1 = 170.0 * rng.uniform(0.94, 1.06), 70.0 * rng.uniform(0.95, 1.05)
    freq = f1 + (f0 - f1) * np.exp(-t / 0.035)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    body = (np.sin(phase) + 0.35 * np.sin(2 * phase)) * np.exp(-t / 0.075)
    body *= np.minimum(1.0, t / 0.0012)
    click = dsp.bp(dsp.white(LENGTH, rng), 1200, 4500) * np.exp(-t / 0.003)
    knock = dsp.bp(dsp.white(LENGTH, rng), 250, 900) * np.exp(-t / 0.018)
    return (0.75 * body / (np.abs(body).max() + 1e-9) + 0.35 * click / (np.abs(click).max() + 1e-9)
            + 0.3 * knock / (np.abs(knock).max() + 1e-9))


def shape(x, seed):
    x = onset_trim(x)
    n = dsp.n_of(LENGTH)
    x = np.pad(x, (0, max(0, n - len(x))))[:n]
    x = dsp.lp(x, 2200, order=4)
    x = dsp.peak_eq(x, 140, 3.0, q=0.9)
    x = x / (np.abs(x).max() + 1e-9) + 0.8 * punch(seed)
    x = dsp.hp(x, 55, order=4)
    t = dsp.time(LENGTH)
    x = x * np.where(t < 0.04, 1.0, np.exp(-(t - 0.04) / 0.06))
    x = dsp.fade(x, 0.0005, 0.025)
    return dsp.level(x, TARGET_DB, ceiling=0.7)  # headroom: it is summed with the hit


def ranked():
    out = []
    for name, (count, *_rest) in PROMPTS.items():
        for i in range(count):
            path = f"{RAW}/{name}_{i}.mp3"
            if os.path.exists(path) and os.path.getsize(path) > 1000:
                x = onset_trim(load(path))
                m = measure(x[:dsp.n_of(0.5)])
                out.append((score(m), path, x, m))
    out.sort(key=lambda r: -r[0])
    for s, path, _x, m in out:
        print(f"  {os.path.basename(path):12s} score {s:6.2f} body80-300 {m['body']:5.1f}dB sub {m['sub']:5.1f}dB "
              f"high {m['high']:5.1f}dB peak@{m['peak_t'] * 1000:3.0f}ms decay {m['decay']:.2f}s")
    return out


def pick():
    picked = []
    used = set()
    for _s, path, x, _m in ranked():
        family = os.path.basename(path).split("_")[0]
        if family in used and len(used) < len(PROMPTS):
            continue  # one take per prompt first, so the variants differ
        used.add(family)
        picked.append((path, x))
        if len(picked) == COUNT:
            break
    for i, (path, x) in enumerate(picked):
        dst = f"{OUT}/crit_sting_{i + 1}.ogg"
        dsp.write_ogg(dst, shape(x, 900 + i).astype(np.float32), quality=0.5)
        print(dst, "<-", os.path.basename(path), os.path.getsize(dst), "bytes")


def ab():
    """Per variant: sting alone | then for 3 hits: hit | hit + sting | hit + sting + hit_crit (old crit body).
    Prints how much the old hit_crit smears the sting (low-mid 80-300 Hz energy, first 120 ms vs after)."""
    os.makedirs(AB, exist_ok=True)
    gap = dsp.silence(0.45)
    parts = []
    old = load(f"{OUT}/hit_crit_1.ogg")
    for i in range(1, COUNT + 1):
        sting = load(f"{OUT}/crit_sting_{i}.ogg")
        parts += [sting, gap]
        for hit in ["hit_blade_light_1", "hit_blunt_light_1", "hit_pierce_light_1"]:
            body = load(f"{OUT}/{hit}.ogg")
            a = dsp.mix(body, sting)
            b = dsp.mix(body, sting, old)
            parts += [body, gap, a, gap, b, gap]
            if i == 1:
                for label, y in (("hit", body), ("hit+sting", a), ("hit+sting+hit_crit", b)):
                    lowmid = dsp.lp(dsp.hp(y, 80), 300)
                    head = np.sum(lowmid[:dsp.n_of(0.12)] ** 2) + 1e-12
                    tail = np.sum(lowmid[dsp.n_of(0.12):] ** 2) + 1e-12
                    print(f"  {hit:20s} {label:20s} len {len(y) / SR:.2f}s low-mid head/tail {10 * np.log10(head / tail):5.1f} dB "
                          f"head low-mid {10 * np.log10(head):6.1f} dB peak {20 * np.log10(np.abs(y).max()):5.1f} dBFS")
    y = np.concatenate(parts)
    dsp.write_wav(f"{AB}/crit_sting_ab.wav", dsp.normalize(y, -1.0))
    print(f"{AB}/crit_sting_ab.wav  (per variant: sting | then x3 hits: hit, hit+sting, hit+sting+hit_crit)")


if __name__ == "__main__":
    {"gen": gen, "pick": pick, "ab": ab}[sys.argv[1]]()
