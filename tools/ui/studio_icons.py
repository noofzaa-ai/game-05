"""Copy the review icons into the Game Studio (tools/game_studio/img/icons/) and write its icon manifest.

    python -I tools/ui/studio_icons.py

Source: art_source/codex_review/build_icons/final/ (review-only output of build_icon_phase1.py; gitignored).
Copies <kind>/<id>_{48,128}.png and tiers/<frame>_t{1,2,3}_{48,128}.png, then writes
tools/game_studio/img/icons/manifest.json (id -> files, frame, glyph check result). The studio files are committed;
nothing goes to art/. Icons are marked "review" until the Boss approves them for the game.
"""
import json
import os

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = os.path.join(ROOT, 'art_source', 'codex_review', 'build_icons', 'final')
DST = os.path.join(ROOT, 'tools', 'game_studio', 'img', 'icons')
SIZES = (48, 128)


def copy_small(src, dst):
    """Copy as an 8-bit palette PNG (256 colours, alpha kept): about 5x smaller, visually identical at these sizes."""
    Image.open(src).convert('RGBA').quantize(colors=256, method=Image.Quantize.FASTOCTREE).save(dst, 'PNG', optimize=True)
    return os.path.getsize(dst)


def main():
    man = json.load(open(os.path.join(SRC, 'manifest.json'), encoding='utf-8'))
    for d in ('skills', 'runes', 'tiers'):
        os.makedirs(os.path.join(DST, d), exist_ok=True)
    out = {'status': 'review', 'status_th': 'review / ยังไม่อนุมัติเข้าเกม',
           'note': 'Review copies of tools/ui icon pipeline output (frames code-drawn, glyphs generated). Not in art/.',
           'sizes': list(SIZES), 'skills': {}, 'runes': {}, 'tiers': {}}
    total = 0
    for kind in ('skills', 'runes'):
        for gid, e in man[kind].items():
            files = {}
            for px in SIZES:
                src = os.path.join(SRC, kind, '%s_%d.png' % (gid, px))
                if os.path.exists(src):
                    rel = '%s/%s_%d.png' % (kind, gid, px)
                    total += copy_small(src, os.path.join(DST, rel))
                    files[str(px)] = 'img/icons/' + rel
            out[kind][gid] = dict(e, files=files)
    for fn in sorted(os.listdir(os.path.join(SRC, 'tiers'))):
        stem, ext = os.path.splitext(fn)
        frame_t, px = stem.rsplit('_', 1)
        if ext != '.png' or int(px) not in SIZES:
            continue
        total += copy_small(os.path.join(SRC, 'tiers', fn), os.path.join(DST, 'tiers', fn))
        frame, t = frame_t.rsplit('_t', 1)
        out['tiers'].setdefault(frame, {}).setdefault(t, {})[px] = 'img/icons/tiers/' + fn
    out['bytes'] = total
    json.dump(out, open(os.path.join(DST, 'manifest.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print('copied', len(out['skills']), 'skills', len(out['runes']), 'runes', 'bytes', total)


if __name__ == '__main__':
    main()
