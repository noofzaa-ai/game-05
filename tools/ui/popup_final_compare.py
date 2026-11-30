"""Before/after sheet for the shipped popup look A: build/ui_popups/final_compare.png.
Rows = shots; columns = before (current) and after (final_A) at 1601x720, plus the after at 1864x860 and portrait 720x1280.
  python tools/ui/popup_final_compare.py"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "build", "ui_popups")
rows = [("1_ult_cards", "Ultimate on cards"), ("2_lone_ult", "Lone ultimate"), ("3_combo", "Combo + numbers"), ("4_wave", "Wave"),
        ("5_boss_wave", "BOSS WAVE"), ("6_stage_clear", "STAGE CLEAR"), ("8_thai", "Thai names + loot"), ("9_wipe_mid", "Wipe-in (mid)"),
        ("7_names", "Name plates / bars")]
cols = [("current", "1601x720", "BEFORE 1601x720"), ("final_A", "1601x720", "AFTER A 1601x720"), ("final_A", "1864x860", "AFTER A 1864x860"),
        ("final_A", "720x1280", "AFTER A portrait")]
cw, ch, side, head = 560, 252, 170, 40
widths = [cw, cw, cw, int(ch * 720 / 1280)]
sheet = Image.new("RGB", (side + sum(widths), head + ch * len(rows)), (24, 18, 12))
d = ImageDraw.Draw(sheet)
try:
    font = ImageFont.truetype("arial.ttf", 20)
except OSError:
    font = ImageFont.load_default()
x = side
for (folder, size, title), w in zip(cols, widths):
    d.text((x + 8, 10), title, fill=(240, 226, 196), font=font)
    for r, (shot, _) in enumerate(rows):
        path = os.path.join(ROOT, folder, "%s_%s.png" % (size, shot))
        if os.path.exists(path):
            im = Image.open(path).convert("RGB")
            if folder == "current" and shot in ("8_thai", "9_wipe_mid"):
                continue
            sheet.paste(im.resize((w, ch), Image.LANCZOS), (x, head + r * ch))
    x += w
for r, (_, label) in enumerate(rows):
    d.text((10, head + r * ch + ch // 2 - 10), label, fill=(240, 226, 196), font=font)
out = os.path.join(ROOT, "final_compare.png")
sheet.save(out)
print(out)
