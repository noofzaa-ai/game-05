"""python tools/maps/hub_sky/rebuild_hub_landmarks.py --tripo DIR [--fallback DIR] [--paint S] [--fallback-paint S]
       [--no-paint] [--skip-bake] [--capture]

One command, raw Tripo GLBs in, game-ready Sky Island landmarks out (tech-artist 2026-12-15). See README_landmarks.md.

1. Blender: bake_hub_landmarks.py (weld, decimate, fresh UVs, bake the Tripo paint, storybook paint-over hook
   paint_over.py on every atlas) -> staging/landmarks.glb + card_hall_body.glb.
2. Blender: build_hub_ink_hulls.py (coarse closed hull copies for the brush ink) -> staging/landmark_ink.glb.
3. Copy the three GLBs into art/maps/hub_sky/, delete the textures Godot extracted from the old GLBs (otherwise the
   import keeps the old, unpainted files; their .import files stay, so uids and VRAM compression are kept), drop the
   GLBs' imported scenes (an unchanged GLB would not re-extract) and run `godot --headless --import`.
4. Verify the extracted atlases equal the painted ones, run tools/maps/hub_sky/mood_audit.gd (report next to the
   staging folder) and, with --capture, the review cameras (tools/maps/hub_sky/capture_lighting.gd, windowed off-screen).

Needs Blender 5.x, Godot 4.7 (console build), Python with numpy + opencv-python (this interpreter runs paint_over.py).
Paths can be overridden with BLENDER / GODOT environment variables. Exit code != 0 on any failed step.
"""
import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
TOOLS = ROOT / 'tools' / 'maps' / 'hub_sky'
ART = ROOT / 'art' / 'maps' / 'hub_sky'
GLBS = ('landmarks.glb', 'card_hall_body.glb', 'landmark_ink.glb')
BLENDER = os.environ.get('BLENDER', r'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe')
GODOT = os.environ.get('GODOT', shutil.which('Godot_v4.7.2-stable_win64_console.exe') or 'godot')


def run(cmd, log, env=None):
    print('>>', ' '.join(str(c) for c in cmd), flush=True)
    with open(log, 'w', encoding='utf-8') as out:
        code = subprocess.run([str(c) for c in cmd], stdout=out, stderr=subprocess.STDOUT, env=env, cwd=ROOT).returncode
    # Blender exits 0 even when its Python script raised: look for the traceback too.
    if code != 0 or 'Traceback (most recent call last)' in Path(log).read_text(encoding='utf-8', errors='replace'):
        raise SystemExit(f'step failed ({code}), see {log}')


def extracted():
    """Textures Godot wrote next to the GLBs on the last import (landmarks_*.jpg, card_hall_body_*.jpg)."""
    return [p for p in ART.iterdir() if p.suffix.lower() in ('.jpg', '.png') and p.stem.split('_')[0] in ('landmarks', 'card')]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--tripo', default=r'C:\Users\wanwi\Downloads\zorx-sky-island',
        help='folder with the raw Tripo downloads (NN_name/name_tripo.glb, see LIBRARY in bake_hub_landmarks.py)')
    parser.add_argument('--staging', default=str(ROOT / 'art_source' / 'hub_sky' / 'rebuild'),
        help='work folder; keep it directly under art_source/hub_sky/ for --capture')
    parser.add_argument('--fallback', default='', help='second Tripo folder for landmarks missing from --tripo')
    parser.add_argument('--paint', type=float, default=1.0, help='paint-over strength for --tripo models (0 = none)')
    parser.add_argument('--fallback-paint', type=float, default=1.0, help='paint-over strength for fallback models')
    parser.add_argument('--limits', default='', help='triangle budget overrides, e.g. Townhouse:6500')
    parser.add_argument('--no-paint', action='store_true', help='skip the storybook paint-over (raw bake)')
    parser.add_argument('--skip-bake', action='store_true', help='reuse the GLBs already in --staging')
    parser.add_argument('--capture', action='store_true', help='also render the review cameras into STAGING/views')
    args = parser.parse_args()
    staging = Path(args.staging).resolve()
    bank, work = staging / 'bank', staging / 'work'
    bank.mkdir(parents=True, exist_ok=True)
    work.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, HUB_PAINT_PYTHON=sys.executable)
    if not args.skip_bake:
        bake = [BLENDER, '-b', '--python', TOOLS / 'bake_hub_landmarks.py', '--', args.tripo, bank, work]
        bake += [f'--paint={args.paint}', f'--fallback-paint={args.fallback_paint}']
        if args.fallback:
            bake.append(f'--fallback={args.fallback}')
        if args.limits:
            bake.append(f'--limits={args.limits}')
        if args.no_paint:
            bake.append('--no-paint')
        run(bake, staging / 'bake.log', env)
        run([BLENDER, '-b', '--python', TOOLS / 'build_hub_ink_hulls.py', '--', bank], staging / 'hulls.log')
    for name in GLBS:
        if not (bank / name).exists():
            raise SystemExit(f'missing {bank / name}')
    for old in extracted():
        old.unlink()  # its .import stays: same uid and VRAM-compressed settings for the new picture
    for name in GLBS:
        shutil.copy2(bank / name, ART / name)
        # Force the scene import (an unchanged GLB is skipped and would extract nothing).
        settings = ART / (name + '.import')
        if settings.exists():
            for line in settings.read_text(encoding='utf-8').splitlines():
                if line.startswith('dest_files='):
                    for dest in line.split('"')[1::2]:
                        (ROOT / dest.removeprefix('res://')).unlink(missing_ok=True)
    # Godot's scene import extracts an embedded image only sometimes (seen: only the atlases whose bytes changed),
    # so put every baked atlas (the same JPEG bytes the GLB embeds) under the name the GLB refers to ourselves.
    for baked in work.glob('*.jpg'):
        prefix = 'card_hall_body_' if baked.stem.startswith('CardHall') else 'landmarks_'
        shutil.copy2(baked, ART / (prefix + baked.name))
    run([GODOT, '--headless', '--path', ROOT, '--import'], staging / 'import.log')
    fresh = extracted()
    if len(fresh) != len(list(work.glob('*.jpg'))):
        raise SystemExit(f'expected {len(list(work.glob("*.jpg")))} landmark atlases, found {len(fresh)}')
    # Each extracted atlas must be the one the bake wrote (work/<tag>.jpg), not a leftover from an older import.
    import cv2
    import numpy as np
    for path in fresh:
        tag = path.stem.removeprefix('card_hall_body_').removeprefix('landmarks_')
        baked = work / f'{tag}.jpg'
        if baked.exists():
            diff = float(np.abs(cv2.imread(str(path)).astype(np.float32) - cv2.imread(str(baked)).astype(np.float32)).mean())
            print(f'CHECK {path.name}: {diff:.2f} mean difference from the baked atlas (JPEG re-encode only: < 6)', flush=True)
            if diff >= 6.0:
                raise SystemExit(f'{path.name} is not the freshly baked atlas')
    report = staging / 'mood_audit.md'
    audit = subprocess.run([GODOT, '--headless', '--path', ROOT, '--script', 'res://tools/maps/hub_sky/mood_audit.gd',
        '--', '--report=' + str(report)], cwd=ROOT, capture_output=True, text=True)
    print('\n'.join(l for l in audit.stdout.splitlines() if l.startswith(('MOOD', '|', 'KNOWN', '\t', '{', '}'))))
    print('mood audit:', 'all in range' if audit.returncode == 0 else 'drift listed in ' + str(report))
    if args.capture:
        run([GODOT, '--path', ROOT, '--position', '-3000,0', '--resolution', '1600x900',
            '--script', 'res://tools/maps/hub_sky/capture_lighting.gd', '--', '--root=' + staging.name, '--out=views', '--mask'],
            staging / 'capture.log')
    print('DONE: art/maps/hub_sky/ rebuilt; run the suite (tests/test_hub_sky.gd) before committing.')


if __name__ == '__main__':
    main()
