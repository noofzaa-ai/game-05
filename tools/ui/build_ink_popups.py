"""Ink popup textures (ux-ui 2026-11-30, popup restyle study): white RGB + alpha (tinted in code).
  python tools/ui/build_ink_popups.py   -> art/ui/ink_popups/{brush_stroke,ink_splash,seal,bar_brush}.png
Deterministic (fixed seeds). Display art only."""
import math, os, random
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "ui", "ink_popups")


def save(alpha, name):
    a = np.clip(alpha, 0, 255).astype(np.uint8)
    rgba = np.dstack([np.full_like(a, 255)] * 3 + [a])
    Image.fromarray(rgba, "RGBA").save(os.path.join(OUT, name), optimize=True)


def _noise(shape, cells, rng):
    """Smooth value noise in 0..1 (bicubic-upsampled random grid)."""
    h, w = shape
    g = (rng.random((cells[0], cells[1])) * 255).astype(np.uint8)
    return np.asarray(Image.fromarray(g).resize((w, h), Image.BICUBIC), dtype=np.float32) / 255


def fbm(shape, rng, base=(4, 8), octaves=4):
    out = np.zeros(shape, np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        out += amp * _noise(shape, (base[0] * 2 ** o, base[1] * 2 ** o), rng)
        tot += amp
        amp *= 0.5
    return out / tot


def stroke(w, h, seed, dry=0.55):
    """A dry-brush horizontal stroke: a loaded, slightly rising body that tapers to a split, streaky tail."""
    rng = np.random.default_rng(seed)
    x = np.linspace(0, 1, w)[None, :]
    y = np.linspace(-1, 1, h)[:, None]
    # body half-thickness: lands fast, swells, then thins toward the tail
    half = 0.86 * np.clip(x / 0.04, 0, 1) ** 0.5 * (1 - 0.55 * np.clip((x - 0.55) / 0.45, 0, 1) ** 1.6)
    centre = 0.10 * np.sin(x * math.pi * 1.1) - 0.05  # a gentle arc
    edge_wobble = (fbm((h, w), rng, (2, 10), 2) - 0.5) * 0.22
    inside = np.abs(y - centre) + edge_wobble < half
    # bristle streaks: noise stretched along x
    streak = np.asarray(Image.fromarray((rng.random((h, 1)) * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR), dtype=np.float32) / 255
    streak = np.asarray(Image.fromarray((streak * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)), dtype=np.float32) / 255
    dryness = np.clip((x - 0.35) / 0.65, 0, 1) * dry + 0.04 + 0.25 * np.abs(y - centre) ** 3
    grain = fbm((h, w), rng, (6, 80), 3)
    keep = streak * 0.8 + grain * 0.35 > dryness * 1.25 + 0.15
    a = np.where(inside & keep, 255.0, 0.0)
    a = np.asarray(Image.fromarray(a.astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.9)), dtype=np.float32)
    return a


def splash(size, seed):
    """A wet ink wash: a noisy blot (ragged, bleeding edge) wider than tall, a darker core, a few thrown drops."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[-1:1:size * 1j, -1:1:size * 1j]
    r = np.sqrt((xx / 1.0) ** 2 + (yy / 0.62) ** 2)
    n = fbm((size, size), rng, (5, 5), 5)
    field = 1.0 - r + (n - 0.5) * 0.75
    a = np.clip((field - 0.22) * 7, 0, 1) ** 0.6 * 255  # a soft bleeding wash edge
    core = np.clip((field - 0.42) * 6, 0, 1)
    a = a * (0.82 + 0.18 * core)  # a lighter rim, darker core (wash pooling)
    img = Image.fromarray(a.astype(np.uint8))
    d = ImageDraw.Draw(img)
    rnd = random.Random(seed)
    c = size / 2
    for _ in range(18):
        ang = rnd.uniform(0, math.tau)
        ln = rnd.uniform(0.62, 0.9) * c
        dr = rnd.uniform(0.006, 0.022) * size
        ex, ey = c + math.cos(ang) * ln, c + math.sin(ang) * ln * 0.62
        d.ellipse([ex - dr, ey - dr, ex + dr, ey + dr], fill=230)
    return np.asarray(img.filter(ImageFilter.GaussianBlur(1.1)), dtype=np.float32)


def seal(size, seed):
    """A hanko: a solid square with a carved inner rim line, rough eroded edge and speckle (tinted vermilion/race)."""
    rng = np.random.default_rng(seed)
    img = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(img)
    m = size * 0.08
    d.rounded_rectangle([m, m, size - m, size - m], radius=size * 0.08, fill=255)
    i = size * 0.17
    d.rounded_rectangle([i, i, size - i, size - i], radius=size * 0.05, outline=0, width=max(3, size // 42))
    a = np.asarray(img.filter(ImageFilter.GaussianBlur(1.5)), dtype=np.float32)
    n = np.asarray(Image.fromarray((rng.random((size // 8, size // 8)) * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC), dtype=np.float32) / 255
    a = np.where(a > 255 * (0.25 + 0.5 * n), 255, 0).astype(np.float32)  # eroded edge
    a *= np.where(rng.random(a.shape) < 0.06, 0.35, 1.0)  # worn stamp speckle
    return np.asarray(Image.fromarray(a.astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7)), dtype=np.float32)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save(stroke(1024, 200, 11), "brush_stroke.png")
    save(stroke(512, 96, 23, dry=0.35), "bar_brush.png")
    save(splash(512, 5), "ink_splash.png")
    save(seal(256, 3), "seal.png")
    print("ok", OUT)
