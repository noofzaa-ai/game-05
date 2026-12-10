"""Concept vs Blender source preview sheet for the level-15 dagger / hammer (tools/blender/build_weapons_lv15.py).
  python -I tools/blender/lv15_preview_sheet.py     (from the repo root, after preview_weapon_source.py)
-> build/tier2_weapons/blender/sheet_<name>.png: top row the concept front / left, bottom row the render gem side / side / 3-4."""
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = os.path.join(ROOT, "build", "tier2_weapons", "blender")
S = 384
for name in ("dagger_lv15", "hammer_lv15"):
    concept = os.path.join(ROOT, "art_source", "weapons_concepts", name)
    top = [os.path.join(concept, "%s_%s.png" % (name, v)) for v in ("front", "left", "right")]
    bottom = [os.path.join(DIR, "%s_%s.png" % (name, v)) for v in ("gemside", "side", "34")]
    sheet = Image.new("RGB", (3 * S, 2 * S + 40), (40, 40, 40))
    d = ImageDraw.Draw(sheet)
    d.text((8, 4), "%s  concept (top: front / left / right)  vs  Blender source (bottom: front / side / 3-4)" % name, fill=(230, 230, 230))
    for row, files in enumerate((top, bottom)):
        for col, f in enumerate(files):
            if os.path.exists(f):
                sheet.paste(Image.open(f).convert("RGB").resize((S, S), Image.LANCZOS), (col * S, 40 + row * S))
    out = os.path.join(DIR, "sheet_%s.png" % name)
    sheet.save(out)
    print(out)
