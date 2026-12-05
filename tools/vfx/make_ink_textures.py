"""Shared ink VFX textures (vfx-artist 2026-12-05, docs/design/vfx/style_bible.md section 6).

  python tools/vfx/make_ink_textures.py            -> art/vfx/ink/ink_atlas.png, art/vfx/ink/glyphs.png (+ a preview sheet)

Both are 256 px (mobile budget: shared small textures). Re-run after editing; never paint the PNGs by hand.

ink_atlas.png, one channel per brush element (each channel is a DENSITY map: the shader thresholds it, so one texture
grows, draws on and dries every effect without flipbooks):
  R = paper grain / fibre noise (tileable): dry-brush breakup, ink-dry dissolve front, wash texture
  G = dry-brush stroke laid along U (left = brush lands heavy, right = dry tail with bristle gaps); V across the stroke
  B = ink splash: centre 1.0 -> outer droplets low (the shader shows B > 1 - grow, so the splash spreads outward)
  A = enso ring (brush circle, uneven width, overlap at the top); the shader draws it on by angle

glyphs.png, a 4 x 4 grid of 64 px status glyphs. R = the glyph fill, G = the same glyph dilated (the dark ink rim drawn
under the colour so it reads on light paper, green grass and dark stone alike). Order = data/vfx/ink_recipes.json
"glyphs" (index = row * 4 + column).
"""
import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "art", "vfx", "ink")
N = 256
RNG = np.random.default_rng(1205)

GLYPHS = ["burn", "chill", "freeze", "shock", "poison", "bleed", "mark", "broken",
          "stagger", "hexed", "taunted", "stun", "sleep", "haste", "guard", "mend"]


def tile_noise(n, cells, rng):
    """Tileable value noise (bicubic-smoothed lattice), 0..1."""
    lattice = rng.random((cells, cells))
    x = np.linspace(0, cells, n, endpoint=False)
    i = np.floor(x).astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    i0, i1 = i % cells, (i + 1) % cells
    a = lattice[np.ix_(i0, i0)]
    b = lattice[np.ix_(i0, i1)]
    c = lattice[np.ix_(i1, i0)]
    d = lattice[np.ix_(i1, i1)]
    fy, fx = f[:, None], f[None, :]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(n, rng, octaves=((4, 0.5), (8, 0.25), (16, 0.15), (32, 0.1))):
    out = np.zeros((n, n))
    for cells, w in octaves:
        out += tile_noise(n, cells, rng) * w
    out -= out.min()
    return out / max(out.max(), 1e-6)


def grain_channel():
    base = fbm(N, RNG)
    # paper fibres: short streaks in random directions (tileable by wrapping)
    fib = np.zeros((N, N))
    for _ in range(420):
        x, y = RNG.integers(0, N, 2)
        ang = RNG.random() * math.pi
        ln = RNG.integers(4, 14)
        for t in range(ln):
            fx = int(x + math.cos(ang) * t) % N
            fy = int(y + math.sin(ang) * t) % N
            fib[fy, fx] = max(fib[fy, fx], 0.7 + 0.3 * RNG.random())
    out = np.clip(base * 0.8 + fib * 0.25, 0, 1)
    out -= out.min()
    return out / out.max()


def stroke_channel():
    u = np.linspace(0, 1, N)[None, :]
    v = np.linspace(-1, 1, N)[:, None]
    # body width: heavy where the brush lands, thinning to a dry point
    width = 0.86 * (1 - u ** 1.6) * (0.55 + 0.45 * np.clip(u * 6, 0, 1)) + 0.06
    edge_noise = (tile_noise(N, 24, RNG) - 0.5)[:, :1].T * 0.0 + (tile_noise(N, 12, RNG) - 0.5) * 0.18
    body = np.clip((width - np.abs(v) + edge_noise) / 0.08, 0, 1)
    # bristles: streaks running along U, one random strength per V row, smeared
    rows = RNG.random(N)
    rows = np.convolve(rows, np.ones(3) / 3, mode="same")
    bristle = rows[:, None] * np.ones((1, N))
    gaps = tile_noise(N, 40, RNG)
    dry = np.clip((bristle * 0.9 + gaps * 0.35) - u * 0.85 + 0.25, 0, 1)
    load = np.clip(1 - u / 0.3, 0, 1) ** 1.5  # the landing is loaded with ink, easing into the dry tail
    dry = dry * (1 - load) + np.maximum(dry, 0.8) * load
    cap = np.clip((u - 0.015 - 0.09 * v ** 2) / 0.025, 0, 1)  # rounded brush landing, not a cut edge
    density = body * cap * np.clip(dry * 1.4, 0, 1)
    # heavier ink pooled at the start: density doubles as "how late it dries"
    density *= 0.75 + 0.25 * (1 - u)
    return np.clip(density, 0, 1)


def splash_channel():
    yy, xx = np.mgrid[-1:1:N * 1j, -1:1:N * 1j]
    r = np.sqrt(xx ** 2 + yy ** 2)
    a = np.arctan2(yy, xx)
    wob = sum(np.sin(a * k + RNG.random() * 6.28) * w for k, w in ((3, 0.06), (5, 0.05), (9, 0.03), (14, 0.02)))
    blob_r = 0.42 + wob
    core = np.clip(1 - r / np.maximum(blob_r, 0.05), 0, 1)
    dens = np.where(r < blob_r, 0.45 + 0.55 * core, 0.0)
    # spikes flung out of the blob
    for _ in range(9):
        ang = RNG.random() * 2 * math.pi
        length = 0.55 + RNG.random() * 0.35
        gap = np.abs(((a - ang + math.pi) % (2 * math.pi)) - math.pi) * r
        w = 0.05 * np.clip(1 - (r - blob_r) / (length - 0.3), 0, 1)
        spike = (gap < w) & (r < length) & (r >= blob_r * 0.8)
        dens = np.where(spike, np.maximum(dens, 0.32 * (1 - r / length) + 0.12), dens)
    # droplets: appear last (low density)
    for _ in range(16):
        ang = RNG.random() * 2 * math.pi
        dist = 0.5 + RNG.random() * 0.42
        cx, cy = math.cos(ang) * dist, math.sin(ang) * dist
        rad = 0.015 + RNG.random() * 0.04
        d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
        dens = np.where(d < rad, np.maximum(dens, 0.08 + 0.12 * RNG.random()), dens)
    return np.clip(dens, 0, 1)


def enso_channel():
    yy, xx = np.mgrid[-1:1:N * 1j, -1:1:N * 1j]
    r = np.sqrt(xx ** 2 + yy ** 2)
    a = np.arctan2(yy, xx)  # -pi..pi
    t = (a + math.pi) / (2 * math.pi)  # 0..1 round the circle
    radius = 0.8 + 0.03 * np.sin(a * 2 + 1.0) + 0.015 * np.sin(a * 7)
    width = 0.07 + 0.06 * np.clip(1 - np.abs(t - 0.35) * 2.2, 0, 1)  # heavy on one side, thin dry tail
    ring = np.clip((width - np.abs(r - radius)) / 0.025, 0, 1)
    bristle = tile_noise(N, 10, RNG) * 0.6 + tile_noise(N, 20, RNG) * 0.4
    ring *= np.clip(0.75 + bristle * 0.6 - (1 - t) * 0.45, 0, 1)
    return np.clip(ring, 0, 1)


# --- glyphs -----------------------------------------------------------------------------------------------------------
S = 256  # drawing scale per glyph (downsampled to 64)


def brush_line(draw, pts, w0, w1=None):
    w1 = w0 if w1 is None else w1
    total = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1)) or 1.0
    done = 0.0
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        seg = math.dist(pts[i], pts[i + 1])
        steps = max(2, int(seg / 2))
        for s in range(steps + 1):
            k = s / steps
            x, y = x0 + (x1 - x0) * k, y0 + (y1 - y0) * k
            w = (w0 + (w1 - w0) * ((done + seg * k) / total)) / 2
            draw.ellipse([x - w, y - w, x + w, y + w], fill=255)
        done += seg


def arc_pts(cx, cy, r, a0, a1, n=40):
    return [(cx + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r, cy + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r) for i in range(n + 1)]


def glyph(name):
    im = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(im)
    c = S / 2
    if name == "burn":
        d.polygon([(c, 28), (c + 62, 130), (c + 58, 190), (c, 228), (c - 58, 190), (c - 62, 130), (c - 22, 92)], fill=255)
        d.polygon([(c + 6, 120), (c + 30, 175), (c, 205), (c - 28, 178)], fill=0)
    elif name == "chill":
        for k in range(3):
            ang = math.radians(90 + k * 60)
            brush_line(d, [(c + math.cos(ang) * 96, c + math.sin(ang) * 96), (c - math.cos(ang) * 96, c - math.sin(ang) * 96)], 30, 22)
        for k in range(6):
            ang = math.radians(90 + k * 60)
            px, py = c + math.cos(ang) * 62, c + math.sin(ang) * 62
            for s in (-1, 1):
                a2 = ang + s * math.radians(40)
                brush_line(d, [(px, py), (px + math.cos(a2) * 30, py + math.sin(a2) * 30)], 16, 10)
    elif name == "freeze":
        pts = [(c, 22), (c + 70, 90), (c + 56, 196), (c, 234), (c - 56, 196), (c - 70, 90)]
        d.polygon(pts, fill=255)
        brush_line(d, [(c, 40), (c, 214)], 10)
        d.line([(c - 60, 96), (c + 60, 96)], fill=0, width=10)
        d.line([(c, 46), (c, 214)], fill=0, width=9)
    elif name == "shock":
        brush_line(d, [(c + 40, 22), (c - 34, 120), (c + 26, 124), (c - 42, 234)], 44, 20)
    elif name == "poison":
        d.polygon([(c, 26), (c + 72, 150), (c + 60, 200), (c, 230), (c - 60, 200), (c - 72, 150)], fill=255)
        d.ellipse([c - 74, 120, c + 74, 232], fill=255)
        d.ellipse([c - 30, 150, c + 2, 182], fill=0)
        d.ellipse([c + 14, 182, c + 34, 202], fill=0)
    elif name == "bleed":
        for ox, oy, s in ((-34, 0, 1.0), (46, 60, 0.6)):
            x0, y0 = c + ox, 40 + oy
            d.polygon([(x0, y0), (x0 + 52 * s, y0 + 100 * s), (x0, y0 + 150 * s), (x0 - 52 * s, y0 + 100 * s)], fill=255)
            d.ellipse([x0 - 52 * s, y0 + 62 * s, x0 + 52 * s, y0 + 162 * s], fill=255)
    elif name == "mark":
        brush_line(d, arc_pts(c, c, 78, -80, 250), 26, 16)
        for ang in (0, 90, 180, 270):
            a = math.radians(ang)
            brush_line(d, [(c + math.cos(a) * 112, c + math.sin(a) * 112), (c + math.cos(a) * 44, c + math.sin(a) * 44)], 24, 14)
        d.ellipse([c - 16, c - 16, c + 16, c + 16], fill=255)
    elif name == "broken":
        d.polygon([(c - 84, 34), (c + 84, 34), (c + 80, 130), (c, 226), (c - 80, 130)], fill=255)
        d.line([(c + 8, 34), (c - 18, 92), (c + 22, 132), (c - 10, 226)], fill=0, width=20)
    elif name == "stagger":
        pts = [(c + math.cos(t) * (14 + t * 13), c + math.sin(t) * (14 + t * 13)) for t in np.linspace(0, 4.4 * math.pi / 2 * 2, 80)]
        brush_line(d, pts, 16, 30)
    elif name == "hexed":
        d.polygon([(c - 108, c), (c - 40, c - 56), (c + 40, c - 56), (c + 108, c), (c + 40, c + 56), (c - 40, c + 56)], fill=255)
        d.ellipse([c - 44, c - 44, c + 44, c + 44], fill=0)
        d.ellipse([c - 24, c - 24, c + 24, c + 24], fill=255)
        brush_line(d, [(c - 70, 60), (c, 26), (c + 70, 60)], 14)
        brush_line(d, [(c - 70, 196), (c, 230), (c + 70, 196)], 14)
    elif name == "taunted":
        brush_line(d, [(c, 26), (c - 4, 170)], 58, 30)
        d.ellipse([c - 30, 192, c + 30, 246], fill=255)
    elif name == "stun":
        star = []
        for k in range(10):
            rr = 104 if k % 2 == 0 else 44
            ang = math.radians(-90 + k * 36)
            star.append((c + math.cos(ang) * rr, c + 10 + math.sin(ang) * rr))
        d.polygon(star, fill=255)
    elif name == "sleep":
        brush_line(d, [(c - 70, 60), (c + 60, 60), (c - 70, 196), (c + 70, 196)], 34, 26)
        brush_line(d, [(c + 54, 16), (c + 104, 16), (c + 54, 70), (c + 104, 70)], 16)
    elif name == "haste":
        for oy in (0, 78):
            brush_line(d, [(c - 92, 130 + oy - 20), (c, 46 + oy - 20), (c + 92, 130 + oy - 20)], 40, 26)
    elif name == "guard":
        d.polygon([(c - 90, 30), (c, 14), (c + 90, 30), (c + 86, 128), (c, 238), (c - 86, 128)], fill=255)
        d.polygon([(c - 54, 58), (c, 48), (c + 54, 58), (c + 50, 124), (c, 196), (c - 50, 124)], fill=0)
        d.polygon([(c - 30, 76), (c, 70), (c + 30, 76), (c + 28, 122), (c, 168), (c - 28, 122)], fill=255)
    elif name == "mend":
        brush_line(d, [(c, 24), (c, 232)], 62, 48)
        brush_line(d, [(c - 104, c), (c + 104, c)], 62, 48)
    return im


def glyph_atlas():
    grain = Image.fromarray((fbm(S, RNG) * 255).astype(np.uint8))
    fill = Image.new("L", (S * 4, S * 4), 0)
    for i, name in enumerate(GLYPHS):
        g = glyph(name)
        # dry-brush breakup of the edges: erode where grain is low near the boundary
        soft = np.asarray(g.filter(ImageFilter.GaussianBlur(5)), dtype=np.float32) / 255
        n = np.asarray(grain, dtype=np.float32) / 255
        keep = np.clip((soft - 0.5 + (n - 0.5) * 0.35) * 6 + 0.5, 0, 1)
        g = Image.fromarray((keep * 255).astype(np.uint8))
        fill.paste(g, ((i % 4) * S, (i // 4) * S))
    rim = fill.filter(ImageFilter.MaxFilter(25)).filter(ImageFilter.GaussianBlur(3))
    fill_s = fill.resize((256, 256), Image.LANCZOS)
    rim_s = rim.resize((256, 256), Image.LANCZOS)
    a = Image.fromarray(np.maximum(np.asarray(fill_s), np.asarray(rim_s)))
    return Image.merge("RGBA", (fill_s, rim_s, Image.new("L", (256, 256), 0), a))


def main():
    os.makedirs(OUT, exist_ok=True)
    chans = [grain_channel(), stroke_channel(), splash_channel(), enso_channel()]
    arr = np.stack([(np.clip(c, 0, 1) * 255).astype(np.uint8) for c in chans], axis=-1)
    # 6 bits per channel (density thresholds do not need 8) keeps the lossless PNG under the 64 KB colour-texture rule
    # (tests/test_asset_size.gd) without a lossless allowlist entry; VRAM compression would break the thresholds.
    q = (arr >> 2) << 2
    q = q | (q >> 6)
    Image.fromarray(q.astype(np.uint8), "RGBA").save(os.path.join(OUT, "ink_atlas.png"), optimize=True, compress_level=9)
    glyph_atlas().save(os.path.join(OUT, "glyphs.png"))
    # review sheet (not shipped): each channel as black ink on paper + the glyphs coloured
    paper = np.array([242, 230, 208], dtype=np.float32)
    ink = np.array([26, 22, 18], dtype=np.float32)
    tiles = []
    for c in chans:
        t = paper[None, None, :] * (1 - c[..., None]) + ink[None, None, :] * c[..., None]
        tiles.append(t.astype(np.uint8))
    g = np.asarray(Image.open(os.path.join(OUT, "glyphs.png")), dtype=np.float32) / 255
    col = np.array([222, 86, 38], dtype=np.float32)
    gt = paper[None, None, :] * (1 - g[..., 3:4]) + (ink * g[..., 1:2] * (1 - g[..., 0:1]) + col * g[..., 0:1])[..., :3] * 0 + paper * 0
    gt = paper[None, None, :] * (1 - g[..., 1:2]) + ink[None, None, :] * g[..., 1:2]
    gt = gt * (1 - g[..., 0:1]) + col[None, None, :] * g[..., 0:1]
    tiles.append(gt.astype(np.uint8))
    sheet = np.concatenate(tiles, axis=1)
    os.makedirs(os.path.join(ROOT, "build", "vfx_proto"), exist_ok=True)
    Image.fromarray(sheet).save(os.path.join(ROOT, "build", "vfx_proto", "ink_textures_review.png"))
    print("wrote", OUT)


if __name__ == "__main__":
    main()
