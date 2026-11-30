"""Before/after sheet for the battle buttons + name tags (build/ui_popups/battle_buttons/compare.png).
  python tools/ui/battle_buttons_compare.py"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "build", "ui_popups", "battle_buttons")
rows = [("1601x720_1_battle", "1601x720 overview"), ("1601x720_2_close", "1601x720 close"), ("1920x1080_1_battle", "1920x1080 overview"), ("1920x1080_2_close", "1920x1080 close")]
cw, side, head = 900, 200, 40
heights = [int(cw * 720 / 1601), int(cw * 720 / 1601), int(cw * 1080 / 1920), int(cw * 1080 / 1920)]
sheet = Image.new("RGB", (side + cw * 2, head + sum(heights)), (24, 18, 12))
d = ImageDraw.Draw(sheet)
try:
    font = ImageFont.truetype("arial.ttf", 22)
except OSError:
    font = ImageFont.load_default()
for c, (folder, title) in enumerate([("before", "BEFORE (current)"), ("after", "AFTER (A, ink)")]):
    d.text((side + c * cw + 10, 10), title, fill=(240, 226, 196), font=font)
    y = head
    for (shot, label), h in zip(rows, heights):
        p = os.path.join(ROOT, folder, shot + ".png")
        if os.path.exists(p):
            sheet.paste(Image.open(p).convert("RGB").resize((cw, h), Image.LANCZOS), (side + c * cw, y))
        if c == 0:
            d.text((10, y + h // 2 - 12), label, fill=(240, 226, 196), font=font)
        y += h
sheet.save(os.path.join(ROOT, "compare.png"))
print(os.path.join(ROOT, "compare.png"))
