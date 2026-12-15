"""python paint_over.py IN.png OUT.png [--strength 1.0]

Storybook paint-over for a baked Tripo albedo (tech-artist 2026-12-15, Boss: raw Tripo "Model" exports only, our
script does the rest). Turns the photo-noisy, mottled Tripo paint into soft flat colour regions in the hub palette:

1. Baked light out: large-scale dark pools (baked shadow / AO) are lifted toward the texture's median lightness and
   the deepest crevice darks are compressed, so the game's sun and ink shader do the shading.
2. Flatten: edge-preserving mean shift (keeps timber frames, window frames, roof tile rows; kills speckle).
3. Palette: k-means into a few flat regions per texture; each region colour is pulled toward the nearest colour of
   the hub palette (concept hub_dir_1.png + the game's muted fantasy set), then mixed back softly so the regions
   keep a little painted variation.
4. No outlines are drawn (the game's ink hull adds them).

Needs numpy + opencv-python (already used by the team tools); Pillow is not required.
"""
import argparse

import cv2
import numpy as np

# Hub palette (sRGB). First block: k-means of the chosen concept (C:\Users\wanwi\tmp\codex_hub2\hub_dir_1.png,
# island only). Second block: the concept's roof, timber, foliage and the game's muted fantasy set
# (blue-grey, leather brown, natural wood, brass, warm parchment).
PALETTE = [
    'efc5a1', 'deb48e', 'f9dab3', 'b89884', '987c68', '8e5e3c', '634b35', 'bc7647', '6f6e41', 'df985c',
    '686470', '928a42', 'bdd0ea', 'b8a84b', '878693', 'eeeff1', '99b0ce', 'e6ce58',
    'c2553a', 'd9703f', '4d6a9a', '3f5679', '4a3426', '5c3d2a', '6f8f3a', '8fae4e', 'c9a24a', '5f8fa0',
    'efe0c4', '7c8aa0', '9a6b45', 'b8875a', 'e8dcc6', 'a84a3a',
]
CLUSTERS = 20
PULL = 0.45      # how far each region colour moves toward its palette neighbour
FLAT = 0.62      # how much of the flat region colour replaces the filtered paint
LIFT = 0.6       # share of a baked dark pool lifted back to the median lightness
DARK_KNEE = 72.0  # LAB L (0-255 scale) under which crevice darks are compressed
MUTE = 0.92      # chroma scale: muted, not neon


def _lab(rgb):
    return cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB).astype(np.float32)


def _rgb(lab):
    return cv2.cvtColor(np.clip(lab, 0, 255).astype(np.uint8), cv2.COLOR_LAB2RGB)


def palette_lab():
    rgb = np.array([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for h in PALETTE], np.uint8).reshape(1, -1, 3)
    return _lab(rgb).reshape(-1, 3)


def paint(rgb, strength=1.0):
    lab = _lab(rgb)
    light = lab[..., 0]
    pool = cv2.GaussianBlur(light, (0, 0), 18)
    light = light + np.clip(np.median(light) - pool, 0, None) * LIFT * strength
    light = np.where(light < DARK_KNEE, DARK_KNEE - (DARK_KNEE - light) * (1 - 0.45 * strength), light)
    lab[..., 0] = light
    flat = cv2.pyrMeanShiftFiltering(_rgb(lab), sp=6, sr=17, maxLevel=1)
    flat = cv2.bilateralFilter(flat, 7, 28, 5)
    lab = _lab(flat)
    pixels = lab.reshape(-1, 3)
    crit = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 30, 0.5)
    cv2.setRNGSeed(1215)
    _, labels, centres = cv2.kmeans(pixels, CLUSTERS, None, crit, 3, cv2.KMEANS_PP_CENTERS)
    pal = palette_lab()
    nearest = pal[np.argmin(((centres[:, None, :] - pal[None, :, :]) ** 2).sum(-1), axis=1)]
    centres = centres + (nearest - centres) * PULL * strength
    region = centres[labels.ravel()].reshape(lab.shape)
    lab = lab + (region - lab) * FLAT * strength
    lab[..., 1:] = 128 + (lab[..., 1:] - 128) * (1 - (1 - MUTE) * strength)
    out = _rgb(lab)
    return cv2.bilateralFilter(out, 5, 18, 3)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('src')
    parser.add_argument('dst')
    parser.add_argument('--strength', type=float, default=1.0)
    args = parser.parse_args()
    bgr = cv2.imread(args.src, cv2.IMREAD_COLOR)
    if bgr is None:
        raise SystemExit('cannot read ' + args.src)
    out = paint(cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB), args.strength)
    cv2.imwrite(args.dst, cv2.cvtColor(out, cv2.COLOR_RGB2BGR))
    print('PAINTED', args.src, '->', args.dst, flush=True)


if __name__ == '__main__':
    main()
