"""Cuts the 4 card emblems (Boss 2026-12-09, Set B brush marks) out of art_source/card_emblems/emblems_sheet_b.png.

Writes, per card id, into art/ui/card_emblems/:
  <card>.png       the whole medallion (leather disc + brass ring + mark), round cut, transparent outside, 192 px
  <card>_mark.png  the ink mark alone on transparent (for a medallion the screen already draws), 160 px
Run: python tools/ui/cut_card_emblems.py
"""
from PIL import Image, ImageDraw, ImageFilter
import os

SRC = "art_source/card_emblems/emblems_sheet_b.png"
OUT = "art/ui/card_emblems"
CENTRES = {"gravestroke": (165, 243), "inkwright": (481, 243), "vowkeeper": (797, 243), "swiftquill": (1113, 243)}
OUTER_R = 121  # the brass ring's outer edge in the sheet
INNER_R = 84   # the parchment face inside the ring
MEDAL_PX = 192
MARK_PX = 160
INK = (26, 16, 10)


def main() -> None:
    sheet = Image.open(SRC).convert("RGB")
    os.makedirs(OUT, exist_ok=True)
    for card, (cx, cy) in CENTRES.items():
        box = (cx - OUTER_R, cy - OUTER_R, cx + OUTER_R + 1, cy + OUTER_R + 1)
        medal = sheet.crop(box).convert("RGBA")
        size = medal.size[0]
        k = 4
        mask = Image.new("L", (size * k, size * k), 0)
        ImageDraw.Draw(mask).ellipse((k, k, size * k - k, size * k - k), fill=255)
        mask = mask.resize((size, size), Image.LANCZOS)
        medal.putalpha(mask)
        medal.resize((MEDAL_PX, MEDAL_PX), Image.LANCZOS).save(f"{OUT}/{card}.png", optimize=True)
        # mark only: ink darkness inside the parchment face -> alpha
        face = sheet.crop((cx - INNER_R, cy - INNER_R, cx + INNER_R + 1, cy + INNER_R + 1))
        fs = face.size[0]
        mark = Image.new("RGBA", face.size, INK + (0,))
        px = mark.load()
        fp = face.load()
        for y in range(fs):
            for x in range(fs):
                if (x - INNER_R) ** 2 + (y - INNER_R) ** 2 > (INNER_R - 6) ** 2:
                    continue
                r, g, b = fp[x, y]
                lum = 0.299 * r + 0.587 * g + 0.114 * b
                a = max(0.0, min(1.0, (135.0 - lum) / 85.0))
                px[x, y] = INK + (int(a * 255),)
        bbox = mark.getbbox()
        if bbox:
            w = max(bbox[2] - bbox[0], bbox[3] - bbox[1]) + 8
            cxm, cym = (bbox[0] + bbox[2]) // 2, (bbox[1] + bbox[3]) // 2
            mark = mark.crop((cxm - w // 2, cym - w // 2, cxm + w // 2, cym + w // 2))
        mark.resize((MARK_PX, MARK_PX), Image.LANCZOS).save(f"{OUT}/{card}_mark.png", optimize=True)
        print(card, os.path.getsize(f"{OUT}/{card}.png"), os.path.getsize(f"{OUT}/{card}_mark.png"))


if __name__ == "__main__":
    main()
