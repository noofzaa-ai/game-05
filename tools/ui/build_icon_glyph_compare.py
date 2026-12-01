"""Compare code-drawn placeholder glyphs with generated glyphs inside the same code-drawn brush frames.

    python -I tools/ui/build_icon_glyph_compare.py <repo_root>

Reads raw generated glyphs (1024+ px, flat #00FF00 background) from art_source/codex_review/build_icons/<id>_glyph_v1.png,
keys out the green, and writes build/icon_samples/codex_vs_code_128.png and codex_vs_code_48_x3.png plus keyed glyphs
(art_source/codex_review/build_icons/keyed/). Review material only; nothing goes into art/.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

R = sys.argv[1] if len(sys.argv) > 1 else '.'
sys.path.insert(0, os.path.join(R, 'tools', 'ui'))
import build_icon_brush_mock as bm  # noqa: E402

SRC = os.path.join(R, 'art_source', 'codex_review', 'build_icons')
KEYED = os.path.join(SRC, 'keyed')
os.makedirs(KEYED, exist_ok=True)

# mock label -> generated file id
PAIRS = [('Mending Ink', 'mending_ink'), ('Crater Drop', 'crater_drop'), ('Tracer Shot', 'tracer_shot'),
         ('Chain Spark', 'chain_spark'), ('Ember Bolt', 'ember_bolt'), ('Fork [Shape]', 'fork'),
         ('Kindle [Afflic]', 'kindle'), ('On Crit [Trig]', 'spark_on_crit')]


def key_green(img):
    """Chroma key for flat #00FF00.

    Alpha from the colour distance to the key, and only pixels connected to the canvas border count as background,
    so green art enclosed by an ink outline (the jade Mending Ink drop) is kept. Edges are despilled."""
    a = np.asarray(img.convert('RGB'), np.float32) / 255.0
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    key = np.median(np.concatenate([a[:8].reshape(-1, 3), a[-8:].reshape(-1, 3)]), axis=0)
    dist = np.linalg.norm(a - key, axis=2)
    alpha = np.clip((dist - 0.16) / 0.20, 0, 1)
    # background = near-key pixels connected to the border
    lab, _ = ndimage.label(alpha < 0.5)
    border = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    bg = np.isin(lab, border[border > 0])
    bg_grown = np.asarray(Image.fromarray((bg * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 0
    alpha = np.where(bg_grown, alpha, 1.0)          # interior pixels stay opaque
    alpha = np.where(bg, 0.0, alpha)
    edge = bg_grown & ~bg
    g = np.where(edge, np.minimum(g, np.maximum(r, b) + 0.06), g)   # despill the rim only
    out = np.dstack([r, g, b, alpha]) * 255
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGBA')


def main():
    items = {it[0]: (i, it) for i, it in enumerate(bm.ITEMS)}
    code_cells, gen_cells = [], []
    for label, gid in PAIRS:
        idx, item = items[label]
        raw = Image.open(os.path.join(SRC, gid + '_glyph_v1.png'))
        keyed = key_green(raw)
        keyed.save(os.path.join(KEYED, gid + '_glyph_v1_keyed.png'))
        code_cells.append((label + ' (code)', bm.render(item, 1000 + idx)))
        gen_cells.append((label + ' (gen)', bm.render(item, 1000 + idx, glyph_image=keyed, glyph_fill=0.74)))
    dark, paper_bg = (46, 40, 36), (226, 214, 186)
    cols = len(PAIRS)
    s128 = bm.stack([bm.caption(bm.sheet(code_cells, 128, dark, True, cols), 'Code-drawn glyphs, 128 px'),
                     bm.caption(bm.sheet(gen_cells, 128, dark, True, cols), 'Generated glyphs (router gpt-6-sol-image), 128 px'),
                     bm.caption(bm.sheet(gen_cells, 128, paper_bg, True, cols), 'Generated glyphs on paper, 128 px')])
    s128.save(os.path.join(bm.OUT, 'codex_vs_code_128.png'))
    # 48 px: per backdrop, row 1 = code glyphs, row 2 = generated glyphs
    blocks = []
    for bg in (dark, paper_bg):
        blocks.append(bm.stack([bm.sheet(code_cells, 48, bg, False, cols), bm.sheet(gen_cells, 48, bg, False, cols)], gap=0))
    s48 = bm.stack(blocks)
    s48 = s48.resize((s48.width * 3, s48.height * 3), Image.NEAREST)
    s48 = bm.caption(s48, 'x3 view of 48 px. Dark: row 1 code, row 2 generated. Paper: row 3 code, row 4 generated')
    s48.save(os.path.join(bm.OUT, 'codex_vs_code_48_x3.png'))
    print('ok')


def best(gid, rnd):
    """Pick for a round: the last passing attempt, else the latest attempt (code fit still keeps it in the frame)."""
    import json
    st = json.load(open(os.path.join(SRC, 'check_%s.json' % rnd), encoding='utf-8'))['icons'].get(gid, {})
    names = sorted(st)
    passing = [n for n in names if st[n]['ok']]
    name = (passing or names)[-1]
    return name, st[name]


def best_r2(gid):
    return best(gid, 'r2')


def rounds_sheet(rounds, out_name):
    """Side-by-side sheets: round 1 (prompt v1, fixed 74 % scale) and later rounds (fit into the frame's inner edge)."""
    items = {it[0]: (i, it) for i, it in enumerate(bm.ITEMS)}
    rows = {r: [] for r in rounds}
    for label, gid in PAIRS:
        idx, item = items[label]
        for r in rounds:
            if r == 'r1':
                k = key_green(Image.open(os.path.join(SRC, gid + '_glyph_v1.png')))
                rows[r].append((label + ' r1', bm.render(item, 1000 + idx, glyph_image=k, glyph_fill=0.74)))
            else:
                name, m = best(gid, r)
                k = Image.open(os.path.join(KEYED, name + '_keyed.png')).convert('RGBA')
                rows[r].append((label + ' ' + r + ('' if m['ok'] else '*'),
                                bm.render(item, 1000 + idx, glyph_image=k, glyph_fill=0.86, fit=True)))
    dark, paper_bg = (46, 40, 36), (226, 214, 186)
    cols = len(PAIRS)
    parts = []
    for bg, bgname in ((dark, 'dark'), (paper_bg, 'paper')):
        for r in rounds:
            parts.append(bm.caption(bm.sheet(rows[r], 128, bg, True, cols), 'Round %s on %s, 128 px (* = failed auto-check)' % (r[1:], bgname)))
    bm.stack(parts).save(os.path.join(bm.OUT, out_name + '_128.png'))
    blocks = [bm.stack([bm.sheet(rows[r], 48, bg, False, cols) for r in rounds], gap=0) for bg in (dark, paper_bg)]
    s48 = bm.stack(blocks)
    s48 = s48.resize((s48.width * 3, s48.height * 3), Image.NEAREST)
    rl = ', '.join('row %d round %s' % (i + 1, r[1:]) for i, r in enumerate(rounds))
    bm.caption(s48, 'x3 view of 48 px. Dark block then paper block; in each: ' + rl).save(
        os.path.join(bm.OUT, out_name + '_48_x3.png'))
    print('ok', out_name)


def round2():
    rounds_sheet(['r1', 'r2'], 'round2')


if __name__ == '__main__':
    if 'round3' in sys.argv[2:]:
        rounds_sheet(['r1', 'r2', 'r3'], 'round3')
    elif 'round2' in sys.argv[2:]:
        round2()
    else:
        main()
