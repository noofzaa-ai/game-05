"""Import the Sky Island hub ElevenLabs takes (mp3) as the game's ogg files.

Usage:  python -I tools/audio/hub_elevenlabs_import.py <dir with the 6 mp3s> <repo root>

What it does (the mp3s are treated as data; nothing is regenerated):
- Ambience loops (hub_wind_birds stereo, hub_waterfall mono because it plays as a 3D point):
  the raw files jump at the wrap (waterfall end is ~12 dB louder than its start, and both
  have a sample step), so the loop is rebuilt as a crossfade loop: the last XF seconds are
  equal-power crossfaded into the first XF seconds and then dropped, so the sample after the
  last one is exactly the continuation of the audio (no click, no level step). The cut
  points are snapped to zero crossings first. Verified by seam_report().
- SFX: leading silence trimmed (UI responsiveness), tail faded where it falls into the
  mp3 noise floor, loudness-matched to the existing UI cues, true-peak capped at -1 dBFS.
- Loudness is measured with ffmpeg's ebur128 (BS.1770), the same tool used for the
  reference numbers.
"""
import os
import re
import subprocess
import sys
import tempfile

import numpy as np
import soundfile as sf

SR = 44100
XF = 1.8  # loop crossfade seconds (22 s take -> 20.2 s loop; tests want >= 20 s)

# name -> (kind, target LUFS of the file, channels)
# Ambience files are normalised like ambience_ink_garden (-25.7) and set under the music by
# their volume_db in data/audio/audio.json. SFX targets sit with ui_equip/ui_open/ui_upgrade
# (-25..-18 LUFS), the reveals a little hotter because they are the payoff.
JOBS = {
    "hub_wind_birds": ("loop", -26.0, 2, "audio/ambience"),
    "hub_waterfall": ("loop", -26.0, 1, "audio/ambience"),
    "gacha_stamp": ("sfx", -19.0, 1, "audio/sfx"),
    "gacha_slide": ("sfx", -23.0, 1, "audio/sfx"),
    "gacha_rare": ("sfx", -19.0, 2, "audio/sfx"),
    "gacha_legendary": ("sfx", -17.0, 2, "audio/sfx"),
}


def decode(path):
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, "x.wav")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-ar", str(SR),
                        "-c:a", "pcm_f32le", wav], check=True)
        x, _ = sf.read(wav, dtype="float64", always_2d=True)
    return x


def lufs(x):
    """Integrated loudness via ffmpeg ebur128 (pads short clips so the gate has data)."""
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, "x.wav")
        sf.write(wav, x, SR, subtype="FLOAT")
        out = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", wav, "-af",
                              "ebur128=peak=true", "-f", "null", "-"],
                             capture_output=True, text=True).stderr
    i = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", out)[-1])
    pk = float(re.findall(r"Peak:\s+(-?[\d.inf]+) dBFS", out)[-1])
    return i, pk


def rms_db(a):
    return 20 * np.log10(np.sqrt(np.mean(a ** 2)) + 1e-12)


def zero_cross_near(m, idx, search):
    lo, hi = max(1, idx - search), min(len(m) - 1, idx + search)
    seg = m[lo:hi]
    zc = np.where(np.signbit(seg[:-1]) != np.signbit(seg[1:]))[0]
    if len(zc) == 0:
        return idx
    return lo + zc[np.argmin(np.abs(lo + zc - idx))] + 1


def make_loop(x):
    m = x.mean(1)
    n = len(x)
    xf = int(XF * SR)
    # Snap the loop end (start of the dropped tail) to a zero crossing.
    end = zero_cross_near(m, n - xf, 400)
    xf = n - end
    t = np.linspace(0.0, np.pi / 2, xf, endpoint=False)[:, None]
    fin, fout = np.sin(t), np.cos(t)  # equal power: the takes are noise-like/uncorrelated
    y = x[:end].copy()
    y[:xf] = x[:xf] * fin + x[end:] * fout
    return y


def seam_report(y, label):
    m = y.mean(1)
    w = int(0.05 * SR)
    step = abs(m[0] - m[-1])
    typical = np.median(np.abs(np.diff(m)))
    jump = rms_db(y[:w]) - rms_db(y[-w:])
    print(f"  seam {label}: |wrap step| {step:.4f} (median |diff| {typical:.4f}), "
          f"RMS 50ms start-end {jump:+.1f} dB")
    return step, typical, jump


def process_sfx(x):
    m = np.abs(x).max(1)
    pk = m.max()
    thr = pk * 10 ** (-40 / 20)
    start = max(0, np.argmax(m > thr) - int(0.002 * SR))
    x = x[start:]
    # Tail: the takes end in an mp3 noise floor (gacha_stamp's is only ~30 dB under its hit
    # and becomes audible hiss once the quiet take is brought up). Estimate the floor from the
    # last 200 ms, cut 80 ms after the envelope last rises 6 dB above it (or 50 dB under the
    # peak, whichever is higher), and fade into the cut.
    w = int(0.02 * SR)
    env = np.array([np.sqrt(np.mean(x[i:i + w] ** 2)) for i in range(0, len(x), w)])
    noise = np.median(env[-10:])
    floor = max(env.max() * 10 ** (-50 / 20), noise * 2.0)
    above = np.where(env > floor)[0]
    end = min(len(x), (above[-1] + 1) * w + int(0.08 * SR)) if len(above) else len(x)
    x = x[:end].copy()
    fade = min(int(0.08 * SR), len(x) // 4)
    x[-fade:] *= np.linspace(1, 0, fade)[:, None] ** 2
    x[: int(0.001 * SR)] *= np.linspace(0, 1, int(0.001 * SR))[:, None]
    return x


def to_channels(x, ch):
    if ch == 1 and x.shape[1] == 2:
        return x.mean(1, keepdims=True)
    return x


def normalise(x, target):
    i, _ = lufs(x)
    y = x * 10 ** ((target - i) / 20)
    pk = np.abs(y).max()
    ceiling = 10 ** (-1.5 / 20)
    if pk > ceiling:  # soft knee limiter only on the few peaks above the ceiling
        y = np.where(np.abs(y) > ceiling * 0.8,
                     np.sign(y) * (ceiling * 0.8 + (ceiling * 0.2) *
                                   np.tanh((np.abs(y) - ceiling * 0.8) / (ceiling * 0.2))), y)
    return y


def encode(y, out, q):
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, "x.wav")
        sf.write(wav, y, SR, subtype="FLOAT")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis",
                        "-q:a", str(q), "-map_metadata", "-1", out], check=True)


def main(src, repo):
    for name, (kind, target, ch, sub) in JOBS.items():
        x = decode(os.path.join(src, name + ".mp3"))
        print(f"{name}: in {len(x) / SR:.2f}s, {lufs(x)[0]:.1f} LUFS")
        x = to_channels(x, ch)
        if kind == "loop":
            seam_report(x, "raw")
            x = make_loop(x)
            seam_report(x, "fixed")
            x = normalise(x, target)
            q = 2 if ch == 2 else 3
        else:
            x = process_sfx(x)
            x = normalise(x, target)
            q = 5
        out = os.path.join(repo, sub, name + ".ogg")
        encode(x, out, q)
        dec = decode(out)
        i, pk = lufs(dec)
        print(f"  out {out}: {len(dec) / SR:.3f}s, {i:.1f} LUFS, peak {pk:.1f} dBFS, "
              f"{os.path.getsize(out) / 1024:.1f} KB")
        if kind == "loop":
            seam_report(dec, "after vorbis decode")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
