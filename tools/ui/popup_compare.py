"""Contact sheet for the popup restyle study: build/ui_popups/compare.png (rows = shots, columns = current/A/B/C).
  python tools/ui/popup_compare.py [size=1601x720]"""
import os, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "build", "ui_popups")
size = sys.argv[1] if len(sys.argv) > 1 else "1601x720"
cols = [("current", "CURRENT"), ("option_A", "A  Brush stroke"), ("option_B", "B  Seal stamp"), ("option_C", "C  Scroll strip")]
rows = [("1_ult_cards", "Ultimate on squad cards"), ("2_lone_ult", "Lone-fighter ultimate"), ("3_combo", "Combo banner + numbers"),
        ("4_wave", "Wave banner"), ("5_boss_wave", "BOSS WAVE"), ("6_stage_clear", "STAGE CLEAR"), ("7_names", "Name plates / enemy bars")]
w, h = (int(v) for v in size.split("x"))
cw = 640
ch = int(h * cw / w)
head, side = 44, 190
sheet = Image.new("RGB", (side + cw * len(cols), head + ch * len(rows)), (24, 18, 12))
d = ImageDraw.Draw(sheet)
try:
    font = ImageFont.truetype("arial.ttf", 22)
except OSError:
    font = ImageFont.load_default()
for c, (folder, title) in enumerate(cols):
    d.text((side + c * cw + 12, 10), title, fill=(240, 226, 196), font=font)
    for r, (shot, label) in enumerate(rows):
        path = os.path.join(ROOT, folder, "%s_%s.png" % (size, shot))
        if os.path.exists(path):
            sheet.paste(Image.open(path).convert("RGB").resize((cw, ch), Image.LANCZOS), (side + c * cw, head + r * ch))
for r, (shot, label) in enumerate(rows):
    d.text((10, head + r * ch + ch // 2 - 30), label.replace(" + ", "\n+ ").replace(" / ", "\n/ "), fill=(240, 226, 196), font=font)
out = os.path.join(ROOT, "compare.png" if size == "1601x720" else "compare_%s.png" % size)
sheet.save(out)
print(out)
