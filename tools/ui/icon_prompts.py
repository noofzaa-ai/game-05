"""Prompt builder, generator and auto-check for build-system icon glyphs (docs/design/skill_system/icon_style.md 5c).

prompt = STYLE + PALETTE(theme) + SAFE_AREA + KEY_RULES + SUBJECT(icon)

    python -I tools/ui/icon_prompts.py prompt <icon_id>            print the prompt
    python -I tools/ui/icon_prompts.py gen <round> <icon_id> ...   generate (1 call each, 1 retry on a failed check)
    python -I tools/ui/icon_prompts.py check <png> <icon_id>       run the auto-check on a raw image

Generation calls the router images endpoint with the key from the ROUTER_API_KEY environment variable (Windows user
env var). The key is never printed, logged or written. Raw images go to art_source/codex_review/build_icons/
(gitignored); nothing is copied into art/.
"""
import base64
import json
import os
import sys
import urllib.error
import urllib.request

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
RAW_DIR = os.path.join(ROOT, 'art_source', 'codex_review', 'build_icons')
ENDPOINT = 'https://router-whiz.thairathaws.store/v1/images/generations'
MODEL = 'cx/gpt-6-sol-image'
KEY_RGB = (0, 255, 0)

# ------------------------------------------------------------------ palette (hex). Ink + cream are always allowed.
BASE = {'ink': '#1E1916', 'cream': '#F0E4C8'}
PALETTES_R3 = {  # rounds 1-3 (too dull per Boss)
    # element themes (match the frame washes in build_icon_brush_mock.py)
    'neutral': {'stone grey': '#8C8070', 'light stone': '#C4BCAE', 'wood brown': '#8A5A36'},
    'fire': {'vermilion red': '#C8442A', 'ember orange': '#E27A34', 'warm ochre yellow': '#EBC25A'},
    'frost': {'ice blue': '#4E9CCF', 'pale frost blue': '#A9D2EA', 'snow white-blue': '#E4F1F6'},
    'storm': {'storm violet': '#7E58C8', 'deep indigo': '#4C3C8E', 'lightning ochre yellow': '#EBCB4E'},
    'blight': {'sickly olive': '#7F9436', 'bog green-brown': '#56602E', 'pale bile yellow': '#C9C27A'},
    'element': {'ink blue': '#3C78D8', 'pale blue': '#A6C4F0', 'warm cream': '#F7E5BB'},
    'prism': {'vermilion red': '#D03719', 'ice blue': '#2B93D7', 'storm violet': '#6D3AD0'},
    'legend_blight': {'old gold': '#CF9419', 'sickly olive': '#7E9A1C', 'pale gold': '#F7D683'},
    'heal': {'deep jade teal': '#2E7F70', 'soft sea teal': '#6AAE9C', 'warm cream': '#F0E4C8'},
    # rune category themes
    'shape': {'ink teal': '#2C8A82', 'pale teal': '#8EC4BC', 'stone grey': '#8C8070'},
    'power': {'seal red': '#B8402F', 'brick': '#8E3A2A', 'warm ochre': '#D9A443'},
    'tempo': {'amber': '#D99A30', 'pale amber': '#EFCB7A', 'stone grey': '#8C8070'},
    'affliction': {'plum purple': '#83508F', 'pale plum': '#B99AC0', 'vermilion red': '#C8442A'},
    'ward': {'pine green': '#3F7F55', 'pale sage': '#A3C2A0', 'warm cream': '#F0E4C8'},
    'trigger': {'mustard gold': '#D7AE2E', 'pale gold': '#F0DA8A', 'vermilion red': '#C8442A'},
    'legend': {'old gold': '#C7962F', 'pale gold': '#EED69A', 'seal red': '#B8402F'},
}
PALETTES = {  # Phase 1 batch (Boss 2026-12-01): one saturation step above round 3, no neon
    # element themes (match the frame washes in build_icon_brush_mock.py)
    'neutral': {'stone grey': '#928068', 'light stone': '#C4BCAE', 'wood brown': '#904F1F'},
    'fire': {'vermilion red': '#D03719', 'ember orange': '#EB6F1C', 'warm ochre yellow': '#F4BE33'},
    'frost': {'ice blue': '#2B93D7', 'pale frost blue': '#97D1F3', 'snow white-blue': '#E4F1F6'},
    'storm': {'storm violet': '#6D3AD0', 'deep indigo': '#3B2694', 'lightning ochre yellow': '#F4CA23'},
    'blight': {'sickly olive': '#7E9A1C', 'bog green-brown': '#566420', 'pale bile yellow': '#D1C764'},
    'neutral_red': {'stone grey': '#928068', 'wood brown': '#904F1F', 'vermilion red': '#D03719'},
    'element': {'ink blue': '#3C78D8', 'pale blue': '#A6C4F0', 'warm cream': '#F7E5BB'},
    'prism': {'vermilion red': '#D03719', 'ice blue': '#2B93D7', 'storm violet': '#6D3AD0'},
    'legend_blight': {'old gold': '#CF9419', 'sickly olive': '#7E9A1C', 'pale gold': '#F7D683'},
    'heal': {'deep jade teal': '#188470', 'soft sea teal': '#57B59C', 'warm cream': '#F7E5BB'},
    # rune category themes
    'shape': {'ink teal': '#139085', 'pale teal': '#7FCCC0', 'stone grey': '#928068'},
    'power': {'seal red': '#BF2C17', 'brick': '#942712', 'warm ochre': '#E29C1B'},
    'tempo': {'amber': '#E2981B', 'pale amber': '#F7C75A', 'stone grey': '#928068'},
    'affliction': {'plum purple': '#843F95', 'pale plum': '#BD8FC8', 'vermilion red': '#D03719'},
    'ward': {'pine green': '#2E844B', 'pale sage': '#9BCA97', 'warm cream': '#F7E5BB'},
    'trigger': {'mustard gold': '#E0B01B', 'pale gold': '#F7DA6D', 'vermilion red': '#D03719'},
    'legend': {'old gold': '#CF9419', 'pale gold': '#F7D683', 'seal red': '#BF2C17'},
}

STYLE_R3_FILL = "fills like ink wash on paper, muted and earthy, never saturated."
STYLE = (
    "Game icon glyph, hand-painted in an East-Asian sumi-ink brush style: calm, bold and playful, chunky rounded "
    "cartoon shapes with a clear simple silhouette. One single subject only. Every shape is outlined with a thick black "
    "sumi-ink brush line of even weight, about 3 percent of the canvas width (about 30 pixels on a 1024 pixel canvas), "
    "with a slightly dry, textured brush edge; the same line weight everywhere. Inside the outlines, flat cel colour "
    "fills like ink wash on paper: clear, warm, moderately saturated colours, never neon or fluorescent. No thin lines and no tiny details: it must read "
    "when shrunk to 48 pixels. "
    "Forbidden: neon colours, glow, bloom, gradients, glossy or specular highlights, realistic metal, engraving, 3D "
    "render, photo realism, dark gothic mood, drop shadows, text, letters, numbers, frames, borders, plates or "
    "circles behind the subject."
)
SAFE_R2 = (  # round 2: made glyphs small and thin; kept for the record
    "Composition: draw the subject SMALL. Its total width and its total height are each at most 55 percent of the "
    "canvas, centred, so it fits inside an imaginary centred circle of 62 percent of the canvas width. Leave a wide "
    "empty margin of background (at least 20 percent of the canvas) on every side; nothing touches or is cut by the "
    "canvas edges."
)
SIZE_R3 = (  # round 3: big and blocky; frame safety is done in code (build_icon_brush_mock.fit_glyph)
    "Composition: one LARGE, compact, blocky subject, centred; its bounding box fills 55 to 62 percent of the canvas "
    "width and height. Heavy, solid, filled shapes with thick chunky parts and few gaps; no thin stems, no thin "
    "bolts, no thin handles, no spindly points. Keep a clear empty margin of background on every side; nothing "
    "touches or is cut by the canvas edges."
)
SIZE_RULES = {'r2': SAFE_R2, 'r3': SIZE_R3, 'p1': SIZE_R3}
HINT_SWORD = ("Any sword is a slim cross-guard sword: the blade is clearly narrower than the cross-guard, with a pointed "
              "tip and a round pommel, so it never looks like a shovel or a gravestone.")
HINT_TRIANGLE = ("The subject is wide and low: wider than it is tall, its mass in the lower two thirds, so it fits a "
                 "triangle with the point at the top.")
HINT_STAR = "Every star has short, very broad, thick points (a fat chunky star, not a thin sparkle)."


def shape_hints(frame, subject):
    out = []
    if 'sword' in subject:
        out.append(HINT_SWORD)
    if frame == 'affliction':
        out.append(HINT_TRIANGLE)
    if 'star' in subject:
        out.append(HINT_STAR)
    return out
KEY = (
    "Background: flat solid pure chroma-key green #00FF00, one uniform colour edge to edge, no texture, no vignette. "
    "The subject must not contain any bright, lime, neon or yellow-green colour close to the background green. No "
    "motion streaks, no speed lines, no sparkles, particles, dust puffs or droplets separated from the subject, no "
    "cast shadow on the background."
)
TAIL = "Use the image generation tool, not code."

# ------------------------------------------------------------------ icons (subject text is the only per-icon part)
ICONS = {
    'mending_ink': ('heal', "a fat rounded drop of deep jade-teal healing ink with a big cream heart in its middle and "
                            "one small cream plus sign attached to the drop's upper right side."),
    'crater_drop': ('neutral', "a chunky stubby greatsword plunged point-down into a round cracked crater of brown "
                               "earth, two chunky rock chunks touching the crater rim; stone-grey blade, wood-brown "
                               "grip and earth."),
    'tracer_shot': ('neutral', "one short chunky arrow pointing diagonally up to the right, its head touching a round "
                               "vermilion-red and cream target mark; wood-brown shaft, cream fletching. Accent red "
                               "#C8442A allowed for the target only."),
    'chain_spark': ('storm', "three round storm-violet orbs in a diagonal row joined by two thick zig-zag lightning "
                             "bolts in ochre yellow."),
    'ember_bolt': ('fire', "a round fireball flying to the right with a short fat flame tail attached behind it; "
                           "vermilion outer flame, ember-orange inner flame, ochre-yellow core."),
    'fork': ('shape', "a rune sigil: one thick ink arrow shaft that splits into two short arrowheads in a Y shape, "
                      "teal arrowheads."),
    'kindle': ('fire', "a rune sigil: one short fat horizontal black brush stroke with a compact chunky flame sitting "
                       "on top of it; vermilion and ember-orange flame with an ochre-yellow core."),
    'spark_on_crit': ('trigger', "a rune sigil: a fat four-pointed mustard-gold star with one small vermilion "
                                 "lightning zig-zag attached to its upper right point."),
}


ICONS_R3 = {
    'mending_ink': ICONS['mending_ink'],
    'crater_drop': ('neutral', "a short, very wide, chunky cartoon greatsword with a broad blade, plunged point-down "
                               "into a round cracked crater of brown earth; big blocky rock chunks on the crater rim; "
                               "stone-grey blade, wood-brown grip and earth."),
    'tracer_shot': ('neutral', "one short, thick, chunky arrow pointing diagonally up to the right, its big head "
                               "touching a large round vermilion-red and cream target mark; wood-brown shaft as thick "
                               "as a finger, cream fletching. Accent red #C8442A allowed for the target only."),
    'chain_spark': ('storm', "three big round storm-violet orbs in a tight diagonal row, overlapping slightly, joined "
                             "by two short, fat, wide zig-zag lightning bolts in ochre yellow."),
    'ember_bolt': ICONS['ember_bolt'],
    'fork': ('shape', "a rune sigil: one fat, wide ink shaft that splits into two big chunky teal arrowheads in a "
                      "broad Y shape; the arms are as thick as the shaft."),
    'kindle': ('fire', "a rune sigil: one fat horizontal black brush stroke with a big, wide, chunky flame sitting on "
                       "it, the flame as wide as the stroke; vermilion and ember-orange flame with an ochre-yellow "
                       "core."),
    'spark_on_crit': ('trigger', "a rune sigil: a big fat four-pointed mustard-gold star with short, broad points, and "
                                 "one chunky vermilion lightning zig-zag attached to its upper right point."),
}


SPEC_FILES = {'phase1': 'icon_specs_phase1.json', 'full': 'icon_specs_full.json'}


def load_specs(which=('phase1', 'full')):
    """id -> spec (+ kind, + set) from the spec files; later files never override earlier ids."""
    out = {}
    for w in which:
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), SPEC_FILES[w])
        if not os.path.exists(path):
            continue
        d = json.load(open(path, encoding='utf-8'))
        for k in ('skills', 'runes'):
            for e in d[k]:
                out.setdefault(e['id'], dict(e, kind=k, set=w))
    return out


def palette_text(theme, palettes=None):
    cols = (palettes or PALETTES)[theme]
    parts = ', '.join('%s %s' % (n, h) for n, h in cols.items())
    return ("Colour palette (use only these flat tones plus black ink %s and cream %s, at most 3 colour tones besides "
            "the ink): %s." % (BASE['ink'], BASE['cream'], parts))


def build_prompt(icon_id, version='p1'):
    if version == 'p1':
        sp = load_specs()[icon_id]
        return ' '.join([STYLE, palette_text(sp['theme']), SIZE_RULES[version], KEY, 'Subject: ' + sp['subject']]
                        + shape_hints(sp['frame'], sp['subject']) + [TAIL])
    theme, subject = (ICONS_R3 if version == 'r3' else ICONS)[icon_id]
    style = STYLE.replace('fills like ink wash on paper: clear, warm, moderately saturated colours, never neon or '
                          'fluorescent.', STYLE_R3_FILL)
    return ' '.join([style, palette_text(theme, PALETTES_R3), SIZE_RULES[version], KEY, 'Subject: ' + subject, TAIL])


def allowed_colours(icon_id, version='p1'):
    if version == 'p1':
        theme, subject, pal = load_specs()[icon_id]['theme'], '', PALETTES
    else:
        (theme, subject), pal = ICONS[icon_id], PALETTES_R3
    hexes = list(BASE.values()) + list(pal[theme].values()) + ['#FFFFFF']
    if 'Accent red' in subject:
        hexes.append('#C8442A')
    return np.array([[int(h[i:i + 2], 16) for i in (1, 3, 5)] for h in hexes], np.float32)


# ------------------------------------------------------------------ key + check
def key_green(img):
    """Flat #00FF00 key. Only near-key pixels connected to the border become transparent; rim is despilled."""
    from PIL import ImageFilter
    a = np.asarray(img.convert('RGB'), np.float32) / 255.0
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    key = np.median(np.concatenate([a[:8].reshape(-1, 3), a[-8:].reshape(-1, 3)]), axis=0)
    dist = np.linalg.norm(a - key, axis=2)
    alpha = np.clip((dist - 0.16) / 0.20, 0, 1)
    lab, _ = ndimage.label(alpha < 0.5)
    border = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    bg = np.isin(lab, border[border > 0])
    # enclosed pockets of (almost) exact key colour = background seen through a gap in the art (e.g. inside a slash
    # arc); the prompt forbids key-like greens in the subject, so these are removed too (min area 0.05 % of canvas)
    pocket = dist < 0.10
    plab, pn = ndimage.label(pocket & ~bg)
    if pn:
        sizes = ndimage.sum(np.ones_like(dist), plab, index=np.arange(1, pn + 1))
        big = np.nonzero(sizes >= 0.0005 * dist.size)[0] + 1
        bg = bg | np.isin(plab, big)
    grown = np.asarray(Image.fromarray((bg * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 0
    alpha = np.where(grown, alpha, 1.0)
    alpha = np.where(bg, 0.0, alpha)
    edge = grown & ~bg
    g = np.where(edge, np.minimum(g, np.maximum(r, b) + 0.06), g)
    out = np.dstack([r, g, b, alpha]) * 255
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGBA')


LIMITS = {'outside_safe_pct': 2.0, 'near_key_pct': 0.3, 'palette_p90': 75.0}   # round 2 (max values)
LIMITS_R3 = {'near_key_pct': 0.3, 'palette_p90': 75.0, 'edge_touch_px': 0}     # round 3 (max values)
MIN_R3 = {'coverage_pct': 14.0}
LIMITS_P1 = {'near_key_pct': 0.3, 'palette_p90': 90.0, 'edge_touch_px': 0}     # Phase 1 batch: palette loosened                                                # round 3 (min values)


def check(keyed, icon_id, version='r3'):
    """Auto-check a keyed glyph. Returns (ok, metrics). r3: the safe circle is only reported (code fits the glyph);
    the glyph must cover >= 14 % of the canvas and must not touch the canvas edge (cropped)."""
    arr = np.asarray(keyed, np.float32)
    h, w = arr.shape[:2]
    alpha = arr[..., 3] / 255.0
    solid = alpha > 0.5
    n = max(int(solid.sum()), 1)
    yy, xx = np.mgrid[0:h, 0:w]
    rad = np.hypot(xx - w / 2, yy - h / 2)
    safe_r = 0.31 * w                    # circle of 62 % of the canvas
    outside = (solid & (rad > safe_r)).sum() / n * 100
    rgb = arr[..., :3]
    near_key = (solid & (np.linalg.norm(rgb - np.array(KEY_RGB, np.float32), axis=2) < 140) &
                (rgb[..., 1] > rgb[..., 0] + 40) & (rgb[..., 1] > rgb[..., 2] + 40)).sum() / n * 100
    core = ndimage.binary_erosion(alpha > 0.99, iterations=4)
    pal = allowed_colours(icon_id, version)
    px = rgb[core]
    if len(px) > 60000:
        px = px[np.random.default_rng(0).choice(len(px), 60000, replace=False)]
    d = np.min(np.linalg.norm(px[:, None, :] - pal[None, :, :], axis=2), axis=1) if len(px) else np.zeros(1)
    m = {'outside_safe_pct': round(float(outside), 2), 'near_key_pct': round(float(near_key), 3),
         'palette_p90': round(float(np.percentile(d, 90)), 1), 'palette_mean': round(float(d.mean()), 1),
         'coverage_pct': round(float(n / (h * w) * 100), 1)}
    e = max(1, int(0.01 * w))
    m['edge_touch_px'] = int(solid[:e].sum() + solid[-e:].sum() + solid[:, :e].sum() + solid[:, -e:].sum())
    if version in ('r3', 'p1'):
        lim = LIMITS_P1 if version == 'p1' else LIMITS_R3
        ok = all(m[k] <= v for k, v in lim.items()) and all(m[k] >= v for k, v in MIN_R3.items())
    else:
        ok = all(m[k] <= v for k, v in LIMITS.items())
    return ok, m


# ------------------------------------------------------------------ generation
def call_router(prompt):
    key = os.environ.get('ROUTER_API_KEY', '')
    if not key:
        raise SystemExit('ROUTER_API_KEY not set')
    body = json.dumps({'model': MODEL, 'prompt': prompt, 'size': '1024x1024', 'n': 1}).encode()
    req = urllib.request.Request(ENDPOINT, data=body, headers={'Authorization': 'Bearer ' + key,
                                                               'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=300) as r:
            d = json.load(r)
    except urllib.error.HTTPError as e:   # print status + body only (never the request headers)
        body = e.read()[:300].decode('utf-8', 'replace').replace('\n', ' ') if e.code in (401, 402, 403, 429) else ''
        raise RuntimeError('HTTP %d %s' % (e.code, body))
    except (urllib.error.URLError, TimeoutError) as e:
        raise RuntimeError('network error %s' % type(e).__name__)
    b = d.get('data', [{}])[0].get('b64_json')
    if not b:
        raise RuntimeError('no image in response')
    return base64.b64decode(b)


def generate(round_tag, icon_ids, max_calls=16, version=None):
    """One call per icon, one retry when the auto-check fails. Resumable: attempts already on disk count as made
    (`calls_used` in check_<round>.json also counts failed HTTP calls)."""
    os.makedirs(os.path.join(RAW_DIR, 'keyed'), exist_ok=True)
    log_path = os.path.join(RAW_DIR, 'check_%s.json' % round_tag)
    state = json.load(open(log_path, encoding='utf-8')) if os.path.exists(log_path) else {'calls_used': 0, 'icons': {}}

    def save():
        state['limits'] = LIMITS
        json.dump(state, open(log_path, 'w', encoding='utf-8'), indent=1)

    for icon in icon_ids:
        ver = version or {'r2': 'r2', 'r3': 'r3'}.get(round_tag, 'p1')
        prompt = build_prompt(icon, ver)
        for attempt in (1, 2):
            name = '%s_glyph_%s_a%d' % (icon, round_tag, attempt)
            path = os.path.join(RAW_DIR, name + '.png')
            if not os.path.exists(path):
                if state['calls_used'] >= max_calls:
                    print('call budget reached at', name)
                    save()
                    return
                state['calls_used'] += 1
                save()
                try:
                    png = call_router(prompt)
                except RuntimeError as err:                   # 504 etc: the call stays counted; move on
                    if any(c in str(err) for c in ('HTTP 401', 'HTTP 402', 'HTTP 403', 'HTTP 429')):
                        state.setdefault('errors', []).append({'file': name, 'error': str(err)})
                        save()
                        raise SystemExit('STOP quota/auth error at %s: %s' % (name, err))
                    state.setdefault('errors', []).append({'file': name, 'error': str(err)})
                    save()
                    print(name, 'ERROR', err, flush=True)
                    continue
                open(path, 'wb').write(png)
                with open(os.path.join(RAW_DIR, 'prompts.txt'), 'a', encoding='utf-8') as f:
                    f.write(name + '\t' + prompt + '\n')
            keyed = key_green(Image.open(path))
            keyed.save(os.path.join(RAW_DIR, 'keyed', name + '_keyed.png'))
            ok, m = check(keyed, icon, ver)
            state['icons'].setdefault(icon, {})[name] = {'ok': ok, **m}
            save()
            print(name, 'PASS' if ok else 'FAIL', m, flush=True)
            if ok:
                break
    print('calls used', state['calls_used'])


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    cmd = sys.argv[1]
    if cmd == 'prompt':
        print(build_prompt(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else 'p1'))
    elif cmd == 'gen':
        tag = sys.argv[2]
        which = tuple(os.environ.get('ICON_SPECS', 'phase1,full').split(','))
        ids = sys.argv[3:] or (list(load_specs(which)) if tag not in ('r2', 'r3') else list(ICONS))
        generate(tag, ids, max_calls=int(os.environ.get('ICON_MAX_CALLS', '16')))
    elif cmd == 'rekey':     # re-key + re-check every raw image of a round with the current key_green / check
        tag = sys.argv[2]
        log_path = os.path.join(RAW_DIR, 'check_%s.json' % tag)
        state = json.load(open(log_path, encoding='utf-8'))
        ver = {'r2': 'r2', 'r3': 'r3'}.get(tag, 'p1')
        for icon, tries in state['icons'].items():
            for name in tries:
                keyed = key_green(Image.open(os.path.join(RAW_DIR, name + '.png')))
                keyed.save(os.path.join(RAW_DIR, 'keyed', name + '_keyed.png'))
                ok, m = check(keyed, icon, ver)
                tries[name] = {'ok': ok, **m}
                print(name, 'PASS' if ok else 'FAIL', m)
        json.dump(state, open(log_path, 'w', encoding='utf-8'), indent=1)
    elif cmd == 'check':
        ok, m = check(key_green(Image.open(sys.argv[2])), sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else 'p1')
        print('PASS' if ok else 'FAIL', m)
    else:
        raise SystemExit(__doc__)


if __name__ == '__main__':
    main()
