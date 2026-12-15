"""python tools/maps/hub_sky/rebuild_hub_landmarks.py --tripo DIR [--no-paint] [--skip-bake] [--capture]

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
    if code != 0:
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
    parser.add_argument('--no-paint', action='store_true', help='skip the storybook paint-over (raw bake)')
    parser.add_argument('--skip-bake', action='store_true', help='reuse the GLBs already in --staging')
    parser.add_argument('--capture', action='store_true', help='also render the review cameras into STAGING/views')
    args = parser.parse_args()
    staging = Path(args.staging)
    bank, work = staging / 'bank', staging / 'work'
    bank.mkdir(parents=True, exist_ok=True)
    work.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, HUB_PAINT_PYTHON=sys.executable)
    if not args.skip_bake:
        bake = [BLENDER, '-b', '--python', TOOLS / 'bake_hub_landmarks.py', '--', args.tripo, bank, work]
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
    run([GODOT, '--headless', '--path', ROOT, '--import'], staging / 'import.log')
    fresh = extracted()
    if not fresh:
        raise SystemExit('the import extracted no landmark textures')
    if not args.no_paint:
        import cv2
        import numpy as np
        for path in fresh:
            tag = path.stem.removeprefix('card_hall_body_').removeprefix('landmarks_')
            painted, raw = work / f'{tag}_painted.png', work / f'{tag}_raw.png'
            if painted.exists() and raw.exists():
                a = cv2.imread(str(path)).astype(np.float32)
                to_painted = float(np.abs(a - cv2.imread(str(painted)).astype(np.float32)).mean())
                to_raw = float(np.abs(a - cv2.imread(str(raw)).astype(np.float32)).mean())
                # JPEG q90 of the painted atlas alone is ~3-4.5 mean; the raw bake is ~13-18 away
                print(f'CHECK {path.name}: {to_painted:.2f} from painted, {to_raw:.2f} from raw', flush=True)
                if to_painted >= 6.0 or to_painted * 2.0 >= to_raw:
                    raise SystemExit(f'{path.name} is not the painted atlas')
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
