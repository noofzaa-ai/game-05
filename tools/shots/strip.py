"""Joins PNG frames into one strip: python tools/shots/strip.py OUT.png frame1.png frame2.png ... [--scale 0.5]
(animator review sheets and before/after skill strips; labels each frame with its index)."""
import sys
from PIL import Image, ImageDraw

args = sys.argv[1:]
scale = 1.0
if "--scale" in args:
    i = args.index("--scale")
    scale = float(args[i + 1])
    del args[i:i + 2]
label = ""
if "--label" in args:
    i = args.index("--label")
    label = args[i + 1]
    del args[i:i + 2]
out, files = args[0], args[1:]
imgs = [Image.open(f).convert("RGB") for f in files]
imgs = [im.resize((int(im.width * scale), int(im.height * scale))) for im in imgs]
w = sum(im.width for im in imgs)
h = max(im.height for im in imgs) + (24 if label else 0)
sheet = Image.new("RGB", (w, h), (20, 20, 20))
d = ImageDraw.Draw(sheet)
x = 0
top = 24 if label else 0
if label:
    d.text((6, 5), label, fill=(255, 255, 255))
for n, im in enumerate(imgs):
    sheet.paste(im, (x, top))
    d.text((x + 4, top + 4), str(n), fill=(255, 40, 40))
    x += im.width
sheet.save(out)
print(out, sheet.size)
