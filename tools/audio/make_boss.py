"""Synthesizes the orc-zone boss fight sounds, the cross-class combo sting and the boss music loop.

    python tools/audio/make_boss.py

All made from scratch with numpy/scipy (tools/audio/dsp.py + building blocks from make_sfx.py);
no recordings, nothing to credit beyond "synthesized". Layering: every heavy impact is
TRANSIENT (crack) + BODY (pitched thump / metal) + TAIL (rumble / room).
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dsp import *  # noqa: E402,F403
import make_sfx as S  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SFX = os.path.join(ROOT, "audio", "sfx")
MUSIC = os.path.join(ROOT, "audio", "music")


def orc_axe_hit(rng):
    """Orc blade/axe on flesh+armour: metal clang + heavy thump + short whoosh in front."""
    dur = 0.7
    swish = S.whoosh(rng, 0.12, 500, 2600, 1800, 0.6, 0.8, 1.4) * 0.35
    clang = S.metal(rng, rng.uniform(820, 980), dur, 0.18, (1.0, 2.41, 3.9, 5.6), (1.0, 0.6, 0.35, 0.2)) * 0.28
    body = S.thump(rng.uniform(110, 130), 42, 0.05, 0.16, dur) * 1.1
    smack = drive(S.smack(rng, 350, 1800, 0.05, dur) * 1.5, 2.5) * 0.45
    tail = S.rumble(rng, dur, 200, 0.28) * 0.5
    x = mix(swish, S.click(rng, 0.004, 2600, 2200) * 0.9, clang, body, smack, tail, offsets=[0.0] + [0.1] * 5)
    return trim_tail(reverb(drive(x, 2.0), S.ROOM, 0.15))


def boss_slam(rng):
    """Skyfall / Cataclysm landing: a ground-shaking crash with rubble."""
    dur = 2.0
    x = mix(S.click(rng, 0.008, 1600, 900) * 1.2,
            S.thump(85, 34, 0.12, 0.5, dur) * 1.4,
            S.thump(160, 60, 0.04, 0.12, dur) * 0.6,
            S.grains(rng, 0.9, 70, 600, 4200, 0.008, 1.0, 2.5) * 0.45,
            S.rumble(rng, dur, 140, 0.7) * 1.0,
            S.metal(rng, 410, 1.2, 0.3, (1.0, 2.7, 4.4), (1.0, 0.5, 0.3)) * 0.12)
    return trim_tail(reverb(drive(x, 2.2), S.HALL, 0.2))


def boss_windup(rng):
    """Warlock skill tell: a low growl under a dark rising hiss (distinct from the bright enemy glint)."""
    dur = 0.9
    growl = S.creature(rng, dur, [70, 82, 96, 104], S.VOWEL_OH, 0.9, 0.4) * ar(dur, 0.1, 0.25, 1.5) * 0.6
    hiss = S.whoosh(rng, dur, 300, 2200, 2200, 0.6, 0.95, 1.1, "pink") * 0.5
    sub = sine(glide(45, 70, dur), dur) * (np.linspace(0, 1, n_of(dur)) ** 2) * 0.5
    return fade(mix(growl, hiss, sub), 0.02, 0.03)


def boss_shield(rng):
    """Bulwark: shield bash, a big hollow metal bonk + a wooden thud."""
    dur = 1.0
    x = mix(S.click(rng, 0.005, 2200, 1500),
            S.metal(rng, 310, dur, 0.4, (1.0, 1.72, 2.9, 4.1), (1.0, 0.7, 0.4, 0.25)) * 0.35,
            S.thump(140, 55, 0.05, 0.2, dur) * 1.0,
            S.smack(rng, 200, 1200, 0.06, dur) * 0.6)
    return trim_tail(reverb(drive(x, 1.8), S.HALL, 0.15))


def warlock_roar(rng):
    """The boss announces itself: deeper, longer and rougher than the common monster roar."""
    dur = 2.0
    t = time(dur)
    v = S.creature(rng, dur, [48, 60, 72, 70, 62, 50], S.VOWEL_AW, 1.0, 0.7) * ar(dur, 0.12, 0.9, 1.5)
    v *= 1 + 0.35 * np.sin(2 * np.pi * 11 * t)
    boom = S.thump(70, 38, 0.2, 0.6, dur) * 0.6
    return trim_tail(reverb(drive(mix(v, boom), 2.6), S.HALL, 0.2))


def combo_sting(rng):
    """Cross-class combo payoff: impact + rising two-note chime + sparkle, ~0.9 s, bright and readable."""
    dur = 1.0
    hit = mix(S.click(rng, 0.004, 3500, 2800), S.thump(180, 70, 0.03, 0.09, dur) * 0.8,
              hp(white(0.06, rng), 3500, 2) * exp_decay(0.06, 0.012, 0.0) * 0.5)
    rise = S.whoosh(rng, 0.18, 800, 6000, 6000, 0.5, 0.95, 1.2) * 0.3
    n1 = fm_bell(988, dur, 2.0, 2.5, 0.35, 0.08) * 0.35          # B5
    n2 = fm_bell(1480, dur - 0.08, 2.0, 2.5, 0.45, 0.08) * 0.4   # F#6 (perfect fifth up: "success")
    oct_ = fm_bell(2960, dur - 0.08, 3.0, 1.2, 0.25, 0.05) * 0.12
    sparkle = S.grains(rng, 0.5, 26, 5000, 11000, 0.003, 1.0, 1.5) * 0.25
    x = mix(rise, hit, n1, n2, oct_, sparkle, offsets=[0.0, 0.16, 0.16, 0.24, 0.24, 0.24])
    return trim_tail(reverb(x, S.HALL, 0.18))


# ------------------------------------------------------------------ boss music loop

BPM = 140


def boss_theme():
    """War-drum loop (D minor, 16 bars @140 = 27.4 s): taiko-like toms, low drone, saw brass stabs."""
    rng = rng_of(4242)
    beat = 60.0 / BPM
    bar = 4 * beat
    bars = 16
    loop = bars * bar
    n = n_of(loop)
    out = np.zeros((n + n_of(2.5), 2))

    def put(sig, t, p=0.0, g=1.0):
        st = pan(sig * g, p) if sig.ndim == 1 else sig * g
        i = n_of(t) if t > 0 else 0
        e = min(len(out), i + len(st))
        out[i:e] += st[: e - i]

    def taiko(f, v):
        d = 0.7
        return mix(S.thump(f * 1.6, f, 0.03, 0.22, d), S.smack(rng, 120, 900, 0.03, d) * 0.35) * v

    def stab(freqs, d, v):
        s = sum(saw(f * (1 + rng.uniform(-0.004, 0.004)), d, 30) for f in freqs)
        return lp(s, 1400, 2) * ar(d, 0.02, d * 0.6, 2.0) * v * 0.18

    roots = [38, 38, 41, 36, 38, 38, 34, 36]  # D2 D2 F2 C2 D2 D2 Bb1 C2 (midi)
    hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)
    pattern = [0, 0.75, 1.5, 2, 3, 3.5]
    for b in range(bars):
        t0 = b * bar
        r = roots[b % 8]
        for k, p in enumerate(pattern):
            put(taiko(55 if k % 3 == 0 else 80, 0.9 if k == 0 else 0.55), t0 + p * beat, [-0.3, 0.3][k % 2] * 0.5)
        if b % 4 == 3:
            for k in range(8):
                put(taiko(95, 0.25 + 0.06 * k), t0 + 2 * beat + k * beat / 4, 0.2)
        # drone
        d = sine(hz(r), bar) * 0.25 + saw(hz(r), bar, 12) * 0.06
        put(lp(d, 500) * taper(n_of(bar), 0.05), t0, 0.0)
        # brass stabs on 1 and the and-of-2, minor chord
        chord = [hz(r + 12), hz(r + 15), hz(r + 19)]
        put(stab(chord, beat * 0.8, 1.0), t0, -0.2)
        if b >= 8:
            put(stab(chord, beat * 0.5, 0.7), t0 + 1.5 * beat, 0.2)
            put(stab([hz(r + 24), hz(r + 27)], beat * 1.6, 0.5), t0 + 2.5 * beat, 0.0)
        # hi-hat-ish shaker 8ths
        for k in range(8):
            put(hp(white(0.05, rng), 7000, 2) * exp_decay(0.05, 0.012, 0.0) * (0.12 if k % 2 else 0.07), t0 + k * beat / 2, 0.4)
    # fold the tail onto the start so it loops seamlessly
    tail = out[n:]
    out = out[:n]
    out[: len(tail)] += tail
    out = reverb(out, make_ir(1.4, 1.0, rng_of(9), stereo=True, bright=0.3), 0.12)[:n]
    return normalize(out, -1.5)


SOUNDS = {
    "orc_axe_hit_1": (orc_axe_hit, -8, 1301), "orc_axe_hit_2": (orc_axe_hit, -8, 1302), "orc_axe_hit_3": (orc_axe_hit, -8, 1303),
    "boss_slam": (boss_slam, -6, 1310), "boss_windup": (boss_windup, -13, 1311), "boss_shield": (boss_shield, -9, 1312),
    "warlock_roar": (warlock_roar, -9, 1313), "combo_sting": (combo_sting, -10, 1320),
}


def main():
    total = 0
    for name, (fn, target, seed) in SOUNDS.items():
        x = hp(fn(rng_of(seed)), 40.0, 2)
        x = fade(level(x, target), 0.0, 0.004)
        p = os.path.join(SFX, name + ".ogg")
        write_ogg(p, x, 0.45)
        total += os.path.getsize(p)
        print("%-16s %5.2fs %6.1f KB" % (name, len(x) / SR, os.path.getsize(p) / 1024))
    p = os.path.join(MUSIC, "boss_war_drums.ogg")
    write_ogg(p, boss_theme(), 0.2)
    total += os.path.getsize(p)
    print("boss_war_drums %6.1f KB" % (os.path.getsize(p) / 1024))
    print("total %.1f KB" % (total / 1024))


if __name__ == "__main__":
    main()
