"""Copies the [params] of the existing Studio texture imports (split/outfit_summoner_coat_*.jpg.import: lossy 0.85,
size limit 1024, mipmaps; normal maps keep their normal-map flag) onto every texture import in split/summoner/.
test_asset_size needs lossy colour textures; the web build needs the 1024 limit. Run after a Godot --import."""
import glob
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SPLIT = os.path.join(ROOT, "art", "characters", "studio05", "split")
REF = {"basecolor": "outfit_summoner_coat_summoner_coat_basecolor.jpg.import",
       "normal": "outfit_summoner_coat_texture_pbr_20250901_normal.jpg.import",
       "roughness": "outfit_summoner_coat_texture_pbr_20250901_metallic.png-texture_pbr_20250901_roughness.jpg.import"}


def params(text):
    return text[text.index("[params]"):]


changed = 0
for path in glob.glob(os.path.join(SPLIT, "summoner", "*.jpg.import")) + glob.glob(os.path.join(SPLIT, "summoner", "*.png.import")):
    kind = "normal" if "_normal" in path else ("roughness" if "roughness" in path else "basecolor")
    ref = open(os.path.join(SPLIT, REF[kind]), encoding="utf-8").read()
    text = open(path, encoding="utf-8").read()
    new = text[:text.index("[params]")] + params(ref)
    if new != text:
        open(path, "w", encoding="utf-8", newline="\n").write(new)
        changed += 1
print("imports matched:", changed)
