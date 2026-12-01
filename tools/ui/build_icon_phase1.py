"""Compose the Phase 1 icon subset (16 skills + 20 runes) from generated glyphs + code-drawn brush frames.

    python -I tools/ui/build_icon_phase1.py [round_tag=p1]

Inputs : tools/ui/icon_specs_phase1.json, art_source/codex_review/build_icons/keyed/<id>_glyph_<tag>_a<N>_keyed.png
         (pick = last passing attempt, else latest), check_<tag>.json.
Outputs (review only, never art/):
  art_source/codex_review/build_icons/final/skills/<id>_{128,256}.png   badge on (>= 64 px sizes)
  art_source/codex_review/build_icons/final/skills/<id>_48.png          badge off
  art_source/codex_review/build_icons/final/runes/<id>_{48,128,256}.png base icon, no tier marks
  art_source/codex_review/build_icons/final/tiers/<frame>_t{1,2,3}_{48,128,256}.png  shared tier overlays
  art_source/codex_review/build_icons/final/manifest.json
  build/icon_samples/phase1_36_128.png, phase1_36_48_x3.png (dark + paper; runes shown at tier I, plus a tier row)
"""
import json
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
sys.argv = [sys.argv[0], ROOT] + sys.argv[1:]
sys.path.insert(0, HERE)
import build_icon_brush_mock as bm  # noqa: E402

TAG = sys.argv[2] if len(sys.argv) > 2 else 'p1'
SRC = os.path.join(ROOT, 'art_source', 'codex_review', 'build_icons')
FINAL = os.path.join(SRC, 'final')
CAT_EL = {'fire': 'fire', 'frost': 'frost', 'storm': 'storm'}


def pick(state, gid):
    st = state['icons'].get(gid, {})
    if not st:
        return None, None
    names = sorted(st)
    passing = [n for n in names if st[n]['ok']]
    name = (passing or names)[-1]
    return name, st[name]


def spec_item(sp, kind):
    if kind == 'skills':
        accent = bm.EL[sp['element']] if sp['frame'] != 'utility' else (90, 170, 120)
        return (sp['name'], sp['frame'], accent, None, sp['element'], sp['req'], 0)
    accent = bm.EL[sp['accent']] if sp.get('accent') else bm.CAT[sp['frame']]
    return (sp['name'], sp['frame'], accent, None, None, None, 0)


def save_sizes(img, path_noext, sizes):
    for px in sizes:
        img.resize((px, px), Image.LANCZOS).save('%s_%d.png' % (path_noext, px))


def main():
    specs = json.load(open(os.path.join(HERE, 'icon_specs_phase1.json'), encoding='utf-8'))
    state = json.load(open(os.path.join(SRC, 'check_%s.json' % TAG), encoding='utf-8'))
    for d in ('skills', 'runes', 'tiers'):
        os.makedirs(os.path.join(FINAL, d), exist_ok=True)
    manifest = {'_note': 'Phase 1 icon subset, REVIEW ONLY (not imported). Frames code-drawn (tools/ui/build_icon_brush_mock.py), '
                         'glyphs generated (tools/ui/icon_prompts.py). Skills: badge on 128/256, off at 48. Runes: base icon + '
                         'shared tier overlay tiers/<frame>_t<N>_<px>.png drawn on top.',
                'skills': {}, 'runes': {}}
    cells = {'skills': [], 'runes': []}
    cells48 = {'skills': [], 'runes': []}
    seed = 2000
    for kind in ('skills', 'runes'):
        for sp in specs[kind]:
            seed += 1
            name, m = pick(state, sp['id'])
            if name is None:
                print('MISSING glyph', sp['id'])
                continue
            glyph = Image.open(os.path.join(SRC, 'keyed', name + '_keyed.png')).convert('RGBA')
            item = spec_item(sp, kind)
            label = sp['name'] + ('' if m['ok'] else ' *')
            base = os.path.join(FINAL, kind, sp['id'])
            full = bm.render(item, seed, glyph_image=glyph, glyph_fill=0.86, fit=True, show_badge=True)
            if kind == 'skills':
                save_sizes(full, base, (128, 256))
                small = bm.render(item, seed, glyph_image=glyph, glyph_fill=0.86, fit=True, show_badge=False)
                save_sizes(small, base, (48,))
            else:
                save_sizes(full, base, (48, 128, 256))
                small = full
            manifest[kind][sp['id']] = {'name': sp['name'], 'frame': sp['frame'], 'glyph': name, 'check_ok': m['ok'],
                                        'element': sp.get('element'), 'req': sp.get('req')}
            if kind == 'runes':   # contact sheet shows tier I
                ov = bm.tier_overlay(1, seed)
                full = full.copy(); full.alpha_composite(ov)
                small = small.copy(); small.alpha_composite(ov)
            cells[kind].append((label, full))
            cells48[kind].append((label, small))
    # shared tier overlays per rune frame shape (the marks sit on the rim, same positions for every shape)
    for frame in sorted({sp['frame'] for sp in specs['runes']}):
        for t in (1, 2, 3):
            save_sizes(bm.tier_overlay(t, 77), os.path.join(FINAL, 'tiers', '%s_t%d' % (frame, t)), (48, 128, 256))
    manifest['tiers'] = {'overlay': 'tiers/<frame>_t<1|2|3>_<px>.png', 'note': 'same overlay works on every frame shape'}
    json.dump(manifest, open(os.path.join(FINAL, 'manifest.json'), 'w', encoding='utf-8'), indent=1)

    # tier demo row: three runes at I / II / III
    demo = []
    names = {sp['id']: sp['name'] for sp in specs['runes']}
    for rid in ('frost_ink', 'fork', 'on_crit'):
        path = os.path.join(FINAL, 'runes', rid + '_256.png')
        if not os.path.exists(path):
            continue
        for t in (1, 2, 3):
            base_im = Image.open(path).convert('RGBA').resize((1024, 1024), Image.LANCZOS)
            base_im.alpha_composite(bm.tier_overlay(t, 77))
            demo.append(('%s %s' % (names[rid], 'I' * t), base_im))

    dark, paper_bg = (46, 40, 36), (226, 214, 186)
    parts = []
    for bg, bgn in ((dark, 'dark'), (paper_bg, 'paper')):
        parts.append(bm.caption(bm.sheet(cells['skills'], 128, bg, True, 8), '16 skills on %s, 128 px (weapon badge on; * = failed auto-check)' % bgn))
        parts.append(bm.caption(bm.sheet(cells['runes'], 128, bg, True, 10), '20 runes on %s, 128 px (tier I shown)' % bgn))
    parts.append(bm.caption(bm.sheet(demo, 128, dark, True, 9), 'Tier I / II / III overlays'))
    bm.stack(parts).save(os.path.join(bm.OUT, 'phase1_36_128.png'))
    blocks = []
    for bg in (dark, paper_bg):
        blocks.append(bm.stack([bm.sheet(cells48['skills'], 48, bg, False, 10),
                                bm.sheet(cells48['runes'], 48, bg, False, 10)], gap=0))
    blocks.append(bm.sheet(demo, 48, dark, False, 9))
    s48 = bm.stack(blocks)
    s48 = s48.resize((s48.width * 3, s48.height * 3), Image.NEAREST)
    bm.caption(s48, 'x3 view of 48 px (badges hidden). Dark: skills, runes. Paper: skills, runes. Then tier I/II/III demo').save(
        os.path.join(bm.OUT, 'phase1_36_48_x3.png'))
    print('ok', len(cells['skills']), 'skills', len(cells['runes']), 'runes')


if __name__ == '__main__':
    main()
