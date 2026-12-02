"""Brush-style mock of the build-system icon system (skills + runes), drawn entirely in code.

Placeholder art for the Boss to judge the overall look (docs/design/skill_system/icon_style.md).
Not final icons: do not import into art/. Output goes to build/icon_samples/ (gitignored).

    python -I tools/ui/build_icon_brush_mock.py <repo_root>

Everything is drawn at 1024 px (4x of the 256 design grid) and downscaled to 256/128/48.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

R = sys.argv[1] if len(sys.argv) > 1 else '.'
OUT = os.path.join(R, 'build', 'icon_samples')
os.makedirs(OUT, exist_ok=True)

N = 1024          # working canvas
K = N / 256.0     # design grid (256) -> working canvas

INK = (30, 25, 22)
CREAM = (240, 228, 200)
PAPER = (236, 222, 190)
GOLD = (214, 160, 52)
# Colour scheme (Boss 2026-12-02). Washes sit between the black ink rim and the cream field, so the rim gives the
# contrast on dark and on paper. Hex in docs/design/skill_system/icon_style.md section 2b.
EL = {'neutral': (110, 102, 92),     # #6E665C ink grey
      'fire': (222, 86, 38),         # #DE5626 orange-red (unchanged)
      'frost': (120, 188, 230),      # #78BCE6 pale sky blue
      'storm': (230, 190, 42),       # #E6BE2A yellow
      'blight': (164, 194, 48),      # #A4C230 acid yellow-green
      'heal': (224, 122, 158)}       # #E07A9E pink (heal / support / no-damage skills)
CAT = {'shape': (40, 150, 140),      # #28968C teal (unchanged)
       'element': (120, 188, 230),   # element runes use their own element colour (spec 'accent'); this is the fallback
       'power': (176, 42, 32),       # #B02A20 deep red
       'tempo': (188, 196, 204),     # #BCC4CC silver-white
       'affliction': (140, 80, 170), # #8C50AA purple (the only purple)
       'ward': (176, 120, 58),       # #B0783A bronze
       'trigger': (80, 80, 180),     # #5050B4 indigo
       'legend': GOLD}               # #D6A034 gold + 8-point star (unchanged)


# ---------------------------------------------------------------- noise / canvas helpers
def vnoise(n, scale, rng):
    """Smooth 1D value noise in [-1, 1], n samples, one random knot every `scale` samples."""
    knots = rng.uniform(-1, 1, int(n / max(scale, 1)) + 3)
    x = np.arange(n) / max(scale, 1)
    i = np.floor(x).astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    return knots[i] * (1 - f) + knots[i + 1] * f


class Canvas:
    def __init__(self):
        self.rgb = np.zeros((N, N, 3), np.float32)
        self.a = np.zeros((N, N), np.float32)

    def paint(self, mask, color, opacity=1.0):
        m = np.clip(mask, 0, 1) * opacity
        c = np.array(color, np.float32) / 255.0
        out_a = m + self.a * (1 - m)
        safe = np.maximum(out_a, 1e-6)[..., None]
        self.rgb = (c * m[..., None] + self.rgb * (self.a * (1 - m))[..., None]) / safe
        self.a = out_a

    def image(self):
        arr = np.dstack([self.rgb, self.a]) * 255
        return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA')


def to_mask(img):
    return np.asarray(img, np.float32) / 255.0


def new_l():
    return Image.new('L', (N, N), 0)


# ---------------------------------------------------------------- paths
def resample(pts, step=3.0, closed=False):
    p = np.asarray(pts, np.float64)
    if closed:
        p = np.vstack([p, p[:1]])
    seg = np.linalg.norm(np.diff(p, axis=0), axis=1)
    d = np.concatenate([[0], np.cumsum(seg)])
    n = max(int(d[-1] / step), 2)
    t = np.linspace(0, d[-1], n)
    return np.stack([np.interp(t, d, p[:, 0]), np.interp(t, d, p[:, 1])], 1)


def chaikin(pts, it=2, closed=True):
    p = np.asarray(pts, np.float64)
    for _ in range(it):
        q = np.roll(p, -1, 0) if closed else p[1:]
        a = p if closed else p[:-1]
        new = np.empty((len(a) * 2, 2))
        new[0::2] = 0.75 * a + 0.25 * q
        new[1::2] = 0.25 * a + 0.75 * q
        p = new if closed else np.vstack([pts[0], new, pts[-1]])
    return p


def round_poly(pts, rad, steps=6):
    """Polygon with corners rounded by `rad` design px (keeps the shape readable, unlike Chaikin on few points)."""
    p = [np.asarray(q, np.float64) for q in pts]
    out = []
    n = len(p)
    for i in range(n):
        a, b, c = p[i - 1], p[i], p[(i + 1) % n]
        u = (a - b) / np.linalg.norm(a - b)
        v = (c - b) / np.linalg.norm(c - b)
        r = min(rad, np.linalg.norm(a - b) / 3, np.linalg.norm(c - b) / 3)
        p0, p2 = b + u * r, b + v * r
        for k in range(steps + 1):
            t = k / steps
            out.append(tuple((1 - t) ** 2 * p0 + 2 * (1 - t) * t * b + t ** 2 * p2))
    return out


def normals(p):
    t = np.gradient(p, axis=0)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    return np.stack([-t[:, 1], t[:, 0]], 1)


def g(pts):
    """Design grid (256) -> canvas coordinates."""
    return [(x * K, y * K) for x, y in pts]


# ---------------------------------------------------------------- the brush
def brush(pts, width, rng, dry=0.55, bristles=26, taper_end=0.35, wobble=3.0, closed_src=False):
    """Dry-brush stroke along a canvas-space polyline. Returns an L mask image.

    width: canvas px. dry: 0 = wet solid stroke, 1 = very dry streaky tail.
    Bristles run along the stroke; each dries out at its own rate (edges first), leaving streaks and gaps
    like the popup look A strokes (art/ui/ink_popups/brush_stroke.png)."""
    p = resample(pts, 2.5)
    n = len(p)
    nr = normals(p)
    t = np.linspace(0, 1, n)
    # wobble of the whole stroke + pressure (blunt start, tapered end)
    p = p + nr * (vnoise(n, 60, rng) * wobble * K)[:, None]
    press = np.clip(0.80 + 0.2 * np.minimum(t / 0.08, 1), 0, 1)
    press *= 1 - (1 - taper_end) * np.clip((t - 0.7) / 0.3, 0, 1) ** 1.5
    w = width * press * (1 + 0.10 * vnoise(n, 40, rng))
    img = new_l()
    d = ImageDraw.Draw(img)
    bw = max(2, int(width / bristles * 1.6))
    for i in range(bristles):
        u = (i + 0.5) / bristles * 2 - 1
        u += rng.uniform(-0.6, 0.6) / bristles
        edge = abs(u)
        rate = dry * (0.35 + 1.3 * edge ** 2) * rng.uniform(0.6, 1.5)
        ink = 1.15 - rate * t ** 1.4 + 0.30 * vnoise(n, rng.uniform(15, 60), rng)
        alive = ink > 0.35
        if edge > 0.8:  # ragged edge: outer bristles skip more
            alive &= vnoise(n, 12, rng) > -0.55 + 0.6 * (edge - 0.8)
        off = p + nr * (u * w / 2)[:, None]
        run = []
        for k in range(n):
            if alive[k]:
                run.append((float(off[k, 0]), float(off[k, 1])))
            elif run:
                if len(run) > 1:
                    d.line(run, fill=255, width=bw, joint='curve')
                run = []
        if len(run) > 1:
            d.line(run, fill=255, width=bw, joint='curve')
    # round blunt start cap (the brush lands)
    r0 = w[0] / 2 * 0.95
    d.ellipse((p[0, 0] - r0, p[0, 1] - r0, p[0, 0] + r0, p[0, 1] + r0), fill=255)
    return img


def brush_closed(pts, width, rng, strokes=3, gap=0.025, dry=0.5, overlap=0.06):
    """Closed outline painted as `strokes` clockwise strokes, all the same direction, with one brush-lift gap."""
    p = resample(pts, 2.5, closed=True)
    n = len(p)
    start = rng.integers(0, n)
    p = np.roll(p, -start, 0)
    img = new_l()
    span = (1 - gap) / strokes
    for s in range(strokes):
        a = s * span
        b = min(1 - gap, a + span + overlap)
        seg = p[int(a * n):max(int(b * n), int(a * n) + 3)]
        img = Image.fromarray(np.maximum(np.asarray(img), np.asarray(
            brush(seg, width, rng, dry=dry, taper_end=0.45, wobble=1.5))))
    return img


def wash(pts, width, rng):
    """Watercolour-like band: soft-edged stroke with pooled darker edges and some grain."""
    m = to_mask(brush_closed(pts, width, rng, strokes=2, gap=0.0, dry=0.15))
    soft = to_mask(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3 * K / 4)))
    grain = rng.uniform(0.80, 1.0, (N, N)).astype(np.float32)
    return np.clip(soft * grain * 0.92, 0, 1)


def fill_poly(pts, rough=1.5, rng=None):
    img = new_l()
    ImageDraw.Draw(img).polygon([tuple(map(float, q)) for q in pts], fill=255)
    if rough and rng is not None:
        img = img.filter(ImageFilter.GaussianBlur(rough * K / 2))
        m = to_mask(img) + rng.uniform(-0.25, 0.25, (N, N)).astype(np.float32)
        return (m > 0.5).astype(np.float32)
    return to_mask(img)


def blob(cx, cy, r, rng, k=18):
    """Brush dab: a round-ish ink blot with an uneven rim."""
    a = np.linspace(0, 2 * math.pi, k, endpoint=False)
    rr = r * (1 + 0.14 * rng.uniform(-1, 1, k))
    return chaikin(np.stack([cx + rr * np.cos(a), cy + rr * np.sin(a)], 1), 3)


# ---------------------------------------------------------------- frame shapes (design grid, then canvas)
def ngon(n, r, rot, c=(128, 128)):
    return [(c[0] + r * math.cos(math.radians(rot + i * 360 / n)), c[1] + r * math.sin(math.radians(rot + i * 360 / n)))
            for i in range(n)]


def rrect(r, rad, c=(128, 128), steps=10):
    pts = []
    for cx, cy, a0 in ((c[0] + r - rad, c[1] - r + rad, -90), (c[0] + r - rad, c[1] + r - rad, 0),
                       (c[0] - r + rad, c[1] + r - rad, 90), (c[0] - r + rad, c[1] - r + rad, 180)):
        for s in range(steps + 1):
            a = math.radians(a0 + 90 * s / steps)
            pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return pts


def shape(kind, inset=0.0):
    """Closed outline for a frame kind, `inset` design px inward (scaled about the shape centre)."""
    if kind == 'attack':
        p = rrect(110 - inset, max(6, 26 - inset * 0.6))
    elif kind == 'dual':
        p = rrect(110 - inset, max(8, 54 - inset * 0.8))
    elif kind in ('spell', 'element'):
        p = ngon(72, 114 - inset, 0)
    elif kind == 'utility':
        p = round_poly(ngon(6, 120 - inset, -90), 14)
    elif kind == 'shape':
        p = round_poly(ngon(4, 126 - inset * 1.4, -90), 14)
    elif kind == 'power':
        p = rrect(106 - inset, 10)
    elif kind == 'tempo':
        p = round_poly(ngon(6, 120 - inset, 0), 14)
    elif kind == 'affliction':
        p = round_poly(ngon(3, 138 - inset * 2.0, -90, (128, 152)), 16)
    elif kind == 'ward':
        s = 1 - inset / 112
        base = [(20, 22), (128, 10), (236, 22), (236, 120), (128, 246), (20, 120)]
        p = round_poly([(128 + (x - 128) * s, 128 + (y - 128) * s) for x, y in base], 14)
    elif kind == 'trigger':
        p = round_poly(ngon(8, 122 - inset, 22.5), 10)
    elif kind == 'legend':
        p = []
        for i in range(16):
            rr = (126 if i % 2 == 0 else 98) - inset * (1.2 if i % 2 == 0 else 1.0)
            a = math.radians(-90 + i * 22.5)
            p.append((128 + rr * math.cos(a), 128 + rr * math.sin(a)))
    else:
        raise ValueError(kind)
    return np.asarray(g(p))


def paper(cv, kind, rng):
    m = fill_poly(shape(kind, 8), 2, rng)
    grain = np.asarray(Image.fromarray(rng.integers(0, 255, (N // 4, N // 4), dtype=np.uint8)).resize(
        (N, N), Image.BICUBIC), np.float32) / 255.0
    cv.paint(m, PAPER)
    cv.paint(m * (grain > 0.62) * 0.18, (196, 176, 136))   # faint fibre / grain specks
    return m


def frame(cv, kind, accent, rng):
    field = paper(cv, kind, rng)
    cv.paint(wash(shape(kind, 13), 22 * K, rng) * field, accent)          # coloured ink wash inside the rim
    cv.paint(to_mask(brush_closed(shape(kind, 2), 16 * K, rng, strokes=3, dry=0.9)), INK)  # dry black rim
    return field


# ---------------------------------------------------------------- glyph helpers
def part(cv, pts, color, rng, outline=9, clip=None, dry=0.35):
    """Flat-colour shape with a brush ink outline."""
    c = np.asarray(g(pts))
    m = fill_poly(c, 1, rng)
    if clip is not None:
        m = m * clip
    cv.paint(m, color)
    if outline:
        cv.paint(to_mask(brush_closed(chaikin(c, 1), outline * K, rng, strokes=2, gap=0.01, dry=dry)), INK)


def stroke(cv, pts, width, rng, color=INK, dry=0.55, taper=0.25):
    cv.paint(to_mask(brush(np.asarray(g(pts)), width * K, rng, dry=dry, taper_end=taper)), color)


def dab(cv, cx, cy, r, color, rng, outline=True):
    b = blob(cx * K, cy * K, r * K, rng)
    if outline:
        cv.paint(fill_poly(blob(cx * K, cy * K, (r + 4.5) * K, rng), 1, rng), INK)
    cv.paint(fill_poly(b, 1, rng), color)


# ---------------------------------------------------------------- glyphs (design grid 256, field centre 128,128)
def g_crater_drop(cv, rng):
    part(cv, [(40, 200), (70, 176), (128, 170), (186, 176), (216, 200), (180, 214), (76, 214)], (150, 104, 66), rng)
    for x, y, s in ((60, 160, 13), (196, 150, 15), (84, 134, 9), (174, 124, 9)):
        part(cv, [(x - s, y), (x, y - s), (x + s, y + 2), (x + 2, y + s)], (176, 132, 90), rng, outline=6)
    part(cv, [(112, 60), (144, 60), (144, 164), (128, 192), (112, 164)], (196, 202, 210), rng)   # blade
    part(cv, [(84, 50), (172, 50), (172, 68), (84, 68)], (150, 96, 50), rng)                    # guard
    part(cv, [(118, 18), (138, 18), (138, 50), (118, 50)], (110, 70, 40), rng, outline=7)       # grip
    stroke(cv, [(72, 24), (72, 104)], 10, rng, dry=0.7)
    stroke(cv, [(186, 24), (186, 96)], 10, rng, dry=0.7)


def g_tracer_shot(cv, rng):
    stroke(cv, [(30, 170), (130, 104)], 9, rng, dry=0.85)
    stroke(cv, [(44, 204), (132, 136)], 7, rng, dry=0.9)
    stroke(cv, [(56, 206), (186, 76)], 20, rng, color=(150, 100, 56), dry=0.15, taper=0.9)          # shaft
    part(cv, [(176, 62), (224, 34), (200, 86)], (200, 206, 214), rng)                          # head
    part(cv, [(52, 186), (40, 222), (70, 214), (78, 200)], CREAM, rng, outline=7)              # fletching
    part(cv, [(70, 172), (66, 196), (86, 196), (90, 180)], CREAM, rng, outline=7)
    cv.paint(to_mask(brush_closed(np.asarray(g(ngon(36, 24, 0, (206, 196)))), 9 * K, rng, dry=0.4)), (214, 72, 40))
    dab(cv, 206, 196, 7, (214, 72, 40), rng, outline=False)


def g_chain_spark(cv, rng):
    nodes = [(66, 72), (190, 96), (96, 196)]
    for a, b in ((0, 1), (1, 2)):
        (x0, y0), (x1, y1) = nodes[a], nodes[b]
        zz = [(x0, y0)]
        for k in range(1, 5):
            t = k / 5
            off = (-1) ** k * 16
            nx, ny = -(y1 - y0), (x1 - x0)
            L = math.hypot(nx, ny)
            zz.append((x0 + (x1 - x0) * t + nx / L * off, y0 + (y1 - y0) * t + ny / L * off))
        zz.append((x1, y1))
        stroke(cv, zz, 22, rng, dry=0.1, taper=0.8)
        stroke(cv, zz, 11, rng, color=(250, 226, 80), dry=0.2, taper=0.8)
    for x, y in nodes:
        dab(cv, x, y, 22, EL['storm'], rng)
        dab(cv, x - 5, y - 6, 7, (250, 226, 80), rng, outline=False)


def g_mending_ink(cv, rng):
    drop = [(128, 26)] + [(128 + 74 * math.cos(math.radians(a)), 150 + 66 * math.sin(math.radians(a)))
                          for a in range(-30, 211, 15)]
    part(cv, drop, (70, 170, 120), rng, outline=11)
    heart = []
    for a in range(0, 360, 12):
        t = math.radians(a)
        x = 16 * math.sin(t) ** 3
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        heart.append((128 + x * 2.6, 152 + y * 2.6))
    part(cv, heart, CREAM, rng, outline=8)
    for x, y in ((40, 70), (214, 60)):
        stroke(cv, [(x - 14, y), (x + 14, y)], 10, rng, color=(70, 170, 120), dry=0.2)
        stroke(cv, [(x, y - 14), (x, y + 14)], 10, rng, color=(70, 170, 120), dry=0.2)


def g_ebb_cut(cv, rng):
    arc_o = [(128 + 96 * math.cos(math.radians(a)), 128 + 96 * math.sin(math.radians(a))) for a in range(200, 341, 10)]
    arc_i = [(128 + 64 * math.cos(math.radians(a)), 150 + 60 * math.sin(math.radians(a))) for a in range(340, 199, -10)]
    part(cv, arc_o + arc_i, (210, 222, 232), rng, outline=10)
    for x, y, s in ((84, 176, 26), (150, 186, 30), (200, 160, 20)):
        part(cv, [(x, y - s), (x + s * 0.45, y), (x, y + s * 0.9), (x - s * 0.45, y)], EL['frost'], rng, outline=7)
    stroke(cv, [(40, 112), (214, 112)], 6, rng, color=(250, 250, 255), dry=0.6)


def g_ember_bolt(cv, rng):
    tail = [(150, 98), (60, 40), (90, 92), (28, 108), (92, 132), (44, 196), (150, 160)]
    part(cv, tail, (248, 170, 60), rng)
    part(cv, [(200 + 46 * math.cos(math.radians(a)), 136 + 46 * math.sin(math.radians(a))) for a in range(0, 360, 15)],
         EL['fire'], rng, outline=11)
    dab(cv, 188, 124, 14, (252, 214, 110), rng, outline=False)


def g_fork(cv, rng):
    stroke(cv, [(128, 206), (128, 142)], 22, rng, dry=0.3, taper=0.9)
    stroke(cv, [(128, 150), (86, 92)], 20, rng, dry=0.3, taper=0.9)
    stroke(cv, [(128, 150), (170, 92)], 20, rng, dry=0.3, taper=0.9)
    for tip, ang in (((70, 74), -129), ((186, 74), -51)):
        x, y = tip
        a = math.radians(ang)
        l, wdt = 34, 24
        bx, by = x - l * math.cos(a), y - l * math.sin(a)
        part(cv, [(x, y), (bx - wdt * math.sin(a), by + wdt * math.cos(a)), (bx + wdt * math.sin(a), by - wdt * math.cos(a))],
             CAT['shape'], rng, outline=8)


def g_frost_ink(cv, rng):
    drop = [(128, 30)] + [(128 + 70 * math.cos(math.radians(a)), 146 + 62 * math.sin(math.radians(a)))
                          for a in range(-30, 211, 15)]
    part(cv, drop, (60, 64, 80), rng, outline=11)
    for a in range(0, 180, 60):
        r = math.radians(a)
        stroke(cv, [(128 - 50 * math.cos(r), 150 - 50 * math.sin(r)), (128 + 50 * math.cos(r), 150 + 50 * math.sin(r))],
               13, rng, color=(176, 226, 250), dry=0.25, taper=0.6)


def g_kindle(cv, rng):
    stroke(cv, [(62, 196), (196, 186)], 26, rng, dry=0.9, taper=0.3)
    flame = [(128, 30), (168, 92), (178, 140), (150, 176), (106, 176), (78, 142), (90, 100), (108, 120)]
    part(cv, flame, (236, 96, 40), rng, outline=11)
    part(cv, [(130, 96), (152, 140), (128, 168), (108, 144)], (252, 200, 80), rng, outline=0)


def g_on_crit(cv, rng):
    star = []
    for i in range(8):
        r = 92 if i % 2 == 0 else 30
        a = math.radians(-90 + i * 45)
        star.append((120 + r * math.cos(a), 140 + r * math.sin(a)))
    part(cv, star, (246, 200, 60), rng, outline=11)
    part(cv, [(196, 20), (166, 70), (186, 70), (164, 112), (222, 54), (198, 54), (220, 20)], (250, 236, 150), rng, outline=8)


def g_brush_shield(cv, rng):
    part(cv, [(58, 50), (128, 34), (198, 50), (196, 126), (128, 214), (60, 126)], (96, 170, 104), rng, outline=11)
    stroke(cv, [(84, 140), (120, 92), (176, 76)], 20, rng, color=CREAM, dry=0.6, taper=0.4)


def g_prism(cv, rng):
    for col, ang in ((EL['fire'], -30), (EL['frost'], 0), (EL['storm'], 30)):
        a = math.radians(ang)
        stroke(cv, [(128, 132), (128 + 96 * math.cos(a), 132 + 96 * math.sin(a))], 18, rng, color=col, dry=0.35)
    stroke(cv, [(30, 150), (98, 136)], 14, rng, color=CREAM, dry=0.4)
    part(cv, [(110, 64), (162, 176), (58, 176)], (226, 232, 240), rng, outline=11)


# ---------------------------------------------------------------- pips, badges, tiers
def pip(cv, el, rng):
    if el == 'neutral':
        return
    cx, cy = 38, 38
    dab(cv, cx, cy, 30, CREAM, rng)
    c = EL[el]
    if el == 'fire':
        part(cv, [(cx, cy - 20), (cx + 18, cy + 14), (cx - 18, cy + 14)], c, rng, outline=6)
    elif el == 'frost':
        part(cv, [(cx, cy - 22), (cx + 16, cy), (cx, cy + 22), (cx - 16, cy)], c, rng, outline=6)
    elif el == 'storm':
        part(cv, [(cx + 6, cy - 24), (cx - 15, cy + 4), (cx - 1, cy + 4), (cx - 7, cy + 24), (cx + 15, cy - 5),
                  (cx + 1, cy - 5)], c, rng, outline=5)
    elif el == 'blight':
        part(cv, [(cx, cy - 22)] + [(cx + 15 * math.cos(math.radians(a)), cy + 6 + 15 * math.sin(math.radians(a)))
                                   for a in range(-20, 201, 20)], c, rng, outline=6)


def badge(cv, req, rng):
    if req == 'none':
        return
    cx, cy = 216, 216
    dab(cv, cx, cy, 34, CREAM, rng)
    if req in ('melee', 'weapon'):
        stroke(cv, [(cx - 20, cy + 20), (cx + 20, cy - 20)], 10, rng, dry=0.2, taper=0.5)
        stroke(cv, [(cx - 22, cy + 4), (cx - 4, cy + 22)], 9, rng, dry=0.2)
        if req == 'weapon':
            dab(cv, cx + 13, cy + 13, 8, EL['storm'], rng, outline=False)
    elif req == 'one_hand':   # short sword + small round buckler
        stroke(cv, [(cx - 14, cy + 14), (cx + 18, cy - 18)], 8, rng, dry=0.15, taper=0.5)
        stroke(cv, [(cx - 16, cy + 2), (cx - 2, cy + 16)], 7, rng, dry=0.15)
        dab(cv, cx - 14, cy - 12, 10, (120, 80, 44), rng)
    elif req == 'two_hand':   # long blade + long two-hand grip (no digit: digits do not read at small sizes)
        stroke(cv, [(cx - 24, cy + 24), (cx + 24, cy - 24)], 11, rng, dry=0.15, taper=0.5)
        stroke(cv, [(cx - 22, cy + 2), (cx - 2, cy + 22)], 9, rng, dry=0.15)
        stroke(cv, [(cx - 27, cy + 27), (cx - 14, cy + 14)], 13, rng, color=(120, 80, 44), dry=0.1)
    elif req == 'shield':
        part(cv, [(cx - 20, cy - 20), (cx + 20, cy - 20), (cx + 20, cy + 2), (cx, cy + 24), (cx - 20, cy + 2)],
             (120, 80, 44), rng, outline=6)
    elif req == 'bow':
        arc = [(cx - 6 + 22 * math.cos(math.radians(a)), cy + 24 * math.sin(math.radians(a))) for a in range(-80, 81, 10)]
        stroke(cv, arc, 9, rng, dry=0.2, taper=0.6)
        stroke(cv, [(cx - 3, cy - 23), (cx - 3, cy + 23)], 4, rng, dry=0.1)
        stroke(cv, [(cx - 22, cy), (cx + 24, cy)], 7, rng, dry=0.2, taper=0.5)
    elif req == 'light':      # dagger: short leaf blade, short grip
        part(cv, [(cx + 18, cy - 18), (cx + 6, cy + 0), (cx - 2, cy - 8)], (200, 196, 186), rng, outline=5)
        part(cv, [(cx + 18, cy - 18), (cx + 8, cy - 2), (cx + 0, cy - 10)], (200, 196, 186), rng, outline=0)
        stroke(cv, [(cx - 8, cy - 4), (cx + 4, cy + 8)], 8, rng, dry=0.1)
        stroke(cv, [(cx - 2, cy + 2), (cx - 16, cy + 16)], 9, rng, color=(120, 80, 44), dry=0.1)
    elif req == 'reach':      # spear: long shaft, broad head
        stroke(cv, [(cx - 26, cy + 26), (cx + 10, cy - 10)], 7, rng, color=(120, 80, 44), dry=0.1)
        part(cv, [(cx + 26, cy - 26), (cx + 4, cy - 16), (cx + 16, cy - 4)], (200, 196, 186), rng, outline=5)
    elif req == 'blunt':      # hammer: block head on a short shaft
        stroke(cv, [(cx - 20, cy + 22), (cx + 6, cy - 4)], 8, rng, color=(120, 80, 44), dry=0.1)
        part(cv, [(cx - 4, cy - 26), (cx + 26, cy + 4), (cx + 14, cy + 16), (cx - 16, cy - 14)], (150, 140, 124), rng,
             outline=6)
    elif req == 'focus':      # tome / orb: round orb on a small book
        part(cv, [(cx - 22, cy + 8), (cx + 22, cy + 8), (cx + 22, cy + 22), (cx - 22, cy + 22)], (120, 80, 44), rng,
             outline=5)
        dab(cv, cx, cy - 8, 15, EL['storm'], rng)


def tiers(cv, tier, rng):
    if tier <= 0:
        return
    col = GOLD if tier == 3 else CREAM
    w = 30
    x0 = 128 - (tier - 1) * w / 2
    for i in range(tier):
        dab(cv, x0 + i * w, 232, 14, col, rng)
    if tier >= 2:
        for x, y in ((38, 66), (218, 66)):
            dab(cv, x, y, 12, col, rng)
    if tier >= 3:   # brush crest: a gold flick with an ink edge on the top of the rim
        cv.paint(to_mask(brush(np.asarray(g([(102, 22), (128, 2), (154, 22)])), 20 * K, rng, dry=0.1, taper_end=0.5)), INK)
        cv.paint(to_mask(brush(np.asarray(g([(108, 20), (128, 6), (148, 20)])), 10 * K, rng, dry=0.1, taper_end=0.5)), GOLD)


# ---------------------------------------------------------------- build
ITEMS = [
    # label, frame kind, accent, glyph, element, weapon req, tier
    ('Crater Drop', 'attack', EL['neutral'], g_crater_drop, 'neutral', 'melee', 0),
    ('Tracer Shot', 'attack', EL['neutral'], g_tracer_shot, 'neutral', 'bow', 0),
    ('Chain Spark', 'spell', EL['storm'], g_chain_spark, 'storm', 'none', 0),
    ('Mending Ink', 'utility', (90, 170, 120), g_mending_ink, 'neutral', 'none', 0),
    ('Ebb Cut', 'dual', EL['frost'], g_ebb_cut, 'frost', 'weapon', 0),
    ('Ember Bolt', 'spell', EL['fire'], g_ember_bolt, 'fire', 'none', 0),
    ('Fork [Shape]', 'shape', CAT['shape'], g_fork, None, None, 1),
    ('Kindle [Afflic]', 'affliction', CAT['affliction'], g_kindle, None, None, 1),
    ('On Crit [Trig]', 'trigger', CAT['trigger'], g_on_crit, None, None, 1),
    ('Brush Shld [Ward]', 'ward', CAT['ward'], g_brush_shield, None, None, 1),
    ('Frost Ink I', 'element', EL['frost'], g_frost_ink, None, None, 1),
    ('Frost Ink II', 'element', EL['frost'], g_frost_ink, None, None, 2),
    ('Frost Ink III', 'element', EL['frost'], g_frost_ink, None, None, 3),
    ('Prism [Legend]', 'legend', CAT['legend'], g_prism, None, None, 0),
]


def glyph_from_image(gl, img, fill=0.80):
    """Put an RGBA glyph image (e.g. a keyed generated glyph) on the canvas, scaled to `fill` of the canvas."""
    bbox = img.getbbox() or (0, 0, img.width, img.height)
    img = img.crop(bbox)
    sc = fill * N / max(img.width, img.height)
    img = img.resize((max(1, int(img.width * sc)), max(1, int(img.height * sc))), Image.LANCZOS)
    layer = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    layer.alpha_composite(img, ((N - img.width) // 2, (N - img.height) // 2))
    arr = np.asarray(layer, np.float32) / 255.0
    gl.rgb = arr[..., :3]
    gl.a = arr[..., 3]


SAFE_INSET = 22   # design px inside the frame outline: clears the ink rim (inset 2 + 16 wide) with a small margin
SAFE_INSET_BY_KIND = {'affliction': 15, 'shape': 18}   # narrow-tipped frames: less margin so glyphs get more room


def fit_glyph(img, kind, max_fill=0.80, margin=0.0, grid=256):
    """Scale and place a keyed glyph so that every opaque pixel lies inside this frame's inner safe polygon
    (shape(kind, SAFE_INSET)). Binary-searches the largest scale (capped at max_fill of the canvas) on a coarse grid,
    centred on the safe polygon's centroid. Returns an RGBA layer of size N."""
    bbox = img.getbbox() or (0, 0, img.width, img.height)
    img = img.crop(bbox)
    safe = Image.new('L', (grid, grid), 0)
    inset = SAFE_INSET_BY_KIND.get(kind, SAFE_INSET) + margin
    ImageDraw.Draw(safe).polygon([tuple(q) for q in (shape(kind, inset) * grid / N)], fill=255)
    sm = np.asarray(safe) > 0
    ys, xs = np.nonzero(sm)
    cx, cy = xs.mean(), ys.mean()
    am = img.split()[3]

    def fits(scale):
        w, h = max(1, int(img.width * scale)), max(1, int(img.height * scale))
        a = np.asarray(am.resize((w, h), Image.BILINEAR)) > 40
        x0, y0 = int(round(cx - w / 2)), int(round(cy - h / 2))
        if x0 < 0 or y0 < 0 or x0 + w > grid or y0 + h > grid:
            return False
        return not np.any(a & ~sm[y0:y0 + h, x0:x0 + w])

    lo, hi = 0.0, max_fill * grid / max(img.width, img.height)
    if fits(hi):
        lo = hi
    else:
        for _ in range(14):
            mid = (lo + hi) / 2
            lo, hi = (mid, hi) if fits(mid) else (lo, mid)
    sc = lo * N / grid
    big = img.resize((max(1, int(img.width * sc)), max(1, int(img.height * sc))), Image.LANCZOS)
    layer = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    layer.alpha_composite(big, (int(cx * N / grid - big.width / 2), int(cy * N / grid - big.height / 2)))
    return layer


def render(item, seed, glyph_image=None, glyph_fill=0.80, fit=False, show_badge=True, show_tiers=True):
    """Draw one icon. With `glyph_image` (RGBA PIL image) that image replaces the code-drawn glyph."""
    label, kind, accent, glyph, el, req, tier = item
    rng = np.random.default_rng(seed)
    cv = Canvas()
    field = frame(cv, kind, accent, rng)
    gl = Canvas()
    if glyph_image is None:
        glyph(gl, np.random.default_rng(seed + 7))
    elif fit:
        arr = np.asarray(fit_glyph(glyph_image, kind, glyph_fill), np.float32) / 255.0
        gl.rgb, gl.a = arr[..., :3], arr[..., 3]
    else:
        glyph_from_image(gl, glyph_image, glyph_fill)
    # composite glyph clipped to the paper field
    m = gl.a * np.clip(field * 1.0, 0, 1)
    rgb = gl.rgb
    out_a = m + cv.a * (1 - m)
    cv.rgb = (rgb * m[..., None] + cv.rgb * (cv.a * (1 - m))[..., None]) / np.maximum(out_a, 1e-6)[..., None]
    cv.a = out_a
    if el is not None:
        pip(cv, el, rng)
        if show_badge:      # weapon badge only for >= 64 px outputs (unreadable at 48 px; weapon goes in the tooltip)
            badge(cv, req, rng)
    if show_tiers:
        tiers(cv, tier, rng)
    return cv.image()


def tier_overlay(tier, seed=0):
    """Transparent tier I/II/III overlay (pips, rim studs, crest), shared by every rune frame."""
    cv = Canvas()
    tiers(cv, tier, np.random.default_rng(seed))
    return cv.image()


def font(sz):
    try:
        return ImageFont.truetype(os.path.join(R, 'art', 'fonts', 'ChangaOne-Italic.ttf'), sz)
    except OSError:
        return ImageFont.load_default()


def sheet(cells, px, bg, labels, cols=7):
    pad = 12 if px > 64 else 8
    lab = 22 if labels else 0
    rows = math.ceil(len(cells) / cols)
    sh = Image.new('RGBA', (cols * (px + pad) + pad, rows * (px + pad + lab) + pad), bg + (255,))
    d = ImageDraw.Draw(sh)
    f = font(15)
    for i, (n, im) in enumerate(cells):
        x = pad + (i % cols) * (px + pad)
        y = pad + (i // cols) * (px + pad + lab)
        sh.alpha_composite(im.resize((px, px), Image.LANCZOS), (x, y))
        if labels:
            d.text((x, y + px + 2), n, fill=CREAM if sum(bg) < 300 else INK, font=f)
    return sh


def stack(images, gap=8, bg=(0, 0, 0)):
    w = max(i.width for i in images)
    h = sum(i.height for i in images) + gap * (len(images) - 1)
    out = Image.new('RGBA', (w, h), bg + (255,))
    y = 0
    for i in images:
        out.alpha_composite(i, (0, y))
        y += i.height + gap
    return out


def caption(img, text, bg=(20, 18, 16)):
    bar = Image.new('RGBA', (img.width, 30), bg + (255,))
    ImageDraw.Draw(bar).text((10, 5), text, fill=CREAM, font=font(18))
    return stack([bar, img], gap=0)


def main():
    cells = []
    for i, it in enumerate(ITEMS):
        im = render(it, 1000 + i)
        name = 'brush_' + it[0].split(' [')[0].lower().replace(' ', '_')
        im.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, name + '_256.png'))
        im.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, name + '_128.png'))
        cells.append((it[0], im))
    dark, paper_bg = (46, 40, 36), (226, 214, 186)
    sheet(cells, 128, dark, True).save(os.path.join(OUT, 'brush_mock_sheet_128.png'))
    s48d = sheet(cells, 48, dark, False)
    s48p = sheet(cells, 48, paper_bg, False)
    s48 = stack([s48d, s48p])
    s48.save(os.path.join(OUT, 'brush_mock_sheet_48.png'))
    x3 = s48.resize((s48.width * 3, s48.height * 3), Image.NEAREST)
    x3.save(os.path.join(OUT, 'brush_mock_sheet_48_x3_view.png'))
    clean = os.path.join(OUT, 'mock_layout_sheet_48_x3_view.png')
    clean128 = os.path.join(OUT, 'mock_layout_sheet_128.png')
    if os.path.exists(clean) and os.path.exists(clean128):
        b128 = Image.open(os.path.join(OUT, 'brush_mock_sheet_128.png')).convert('RGBA')
        cmp128 = stack([caption(Image.open(clean128).convert('RGBA'), 'Earlier clean mock, 128 px (old painted stand-in glyphs)'),
                        caption(b128, 'Brush mock, 128 px (code-drawn placeholder glyphs)')])
        cmp128.save(os.path.join(OUT, 'brush_vs_clean_128.png'))
        cmp48 = stack([caption(Image.open(clean).convert('RGBA'), 'Earlier clean mock, 48 px (x3 view)'),
                       caption(x3, 'Brush mock, 48 px (x3 view)')])
        cmp48.save(os.path.join(OUT, 'brush_vs_clean_48_x3.png'))
    print('ok', OUT)


if __name__ == '__main__':
    main()
