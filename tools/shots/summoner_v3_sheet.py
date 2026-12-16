"""Summoner v3 review sheets from tools/shots/summoner_v3_shots.gd frames (art_source/summoner/v3/_frames).

py -3.11 -I tools/shots/summoner_v3_sheet.py batch NAME OUTFIT_ID HAIR_ID [HAIR_ID ...]   one batch sheet (outfit + hairs)
py -3.11 -I tools/shots/summoner_v3_sheet.py outfit ID          one outfit sheet
py -3.11 -I tools/shots/summoner_v3_sheet.py all                all-outfits lineup + all-hairs sheet
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FRAMES = os.path.join(ROOT, "art_source", "summoner", "v3", "_frames")
OUT = os.path.join(ROOT, "art_source", "summoner", "v3")
PAPER = (239, 230, 214)
INK = (28, 18, 12)
RULE = (90, 70, 52)
DATA = json.load(open(os.path.join(ROOT, "data", "cosmetics", "summoner.json")))
NAMES = {o["id"]: o["name"] for o in DATA["outfits"]}
HAIRS = {h.get("id", h.get("letter")): h["name"] for h in DATA["hairs"]}


def font(size):
    return ImageFont.truetype(r"C:\Windows\Fonts\segoeui.ttf", size)


def frame(name, box):
    path = os.path.join(FRAMES, name)
    canvas = Image.new("RGB", box, PAPER)
    if not os.path.exists(path):
        ImageDraw.Draw(canvas).text((20, box[1] // 2), "missing " + name, fill=INK, font=font(18))
        return canvas
    im = Image.open(path).convert("RGB")
    im.thumbnail(box, Image.Resampling.LANCZOS)
    canvas.paste(im, ((box[0] - im.width) // 2, (box[1] - im.height) // 2))
    return canvas


def sheet(title, rows, out, note=""):
    """rows = [(row label, cell size, [(cell label, frame name)])]"""
    pad, head, rowhead = 16, 64 + (30 if note else 0), 40
    width = max(pad + len(cells) * (cell[0] + pad) for _, cell, cells in rows)
    height = head + sum(rowhead + cell[1] + pad for _, cell, _ in rows)
    img = Image.new("RGB", (width, height), PAPER)
    d = ImageDraw.Draw(img)
    d.text((pad, 12), title, fill=INK, font=font(30))
    if note:
        d.text((pad, 54), note, fill=RULE, font=font(18))
    y = head
    for label, cell, cells in rows:
        d.text((pad, y + 4), label, fill=INK, font=font(22))
        y += rowhead
        for i, (text, name) in enumerate(cells):
            x = pad + i * (cell[0] + pad)
            img.paste(frame(name, cell), (x, y))
            d.rectangle([x, y, x + cell[0] - 1, y + cell[1] - 1], outline=RULE, width=2)
            d.text((x + 8, y + 4), text, fill=INK, font=font(18))
        y += cell[1] + pad
    img.save(os.path.join(OUT, out))
    print("wrote", os.path.join(OUT, out), img.size)


VIEWS = [("Front", "front"), ("Three-quarter", "three"), ("Back", "back")]
MOTION = [("Walk", "walk"), ("Run", "run"), ("Cast", "cast"), ("Attack", "attack")]


def outfit_rows(oid):
    return [("Card camera (card ink)", (440, 620), [(t, "%s_card_%s.png" % (oid, v)) for t, v in VIEWS]),
            ("Hub / fight camera position (battle ink), zoomed", (420, 560), [(t, "%s_fight_%s.png" % (oid, v)) for t, v in VIEWS]),
            ("Deformation: magic class clips (card ink), three-quarter", (330, 465),
             [(t, "%s_motion_%s_three.png" % (oid, v)) for t, v in MOTION]),
            ("Deformation, from behind", (330, 465), [(t, "%s_motion_%s_back.png" % (oid, v)) for t, v in MOTION])]


def hair_rows(hid):
    return [(HAIRS.get(hid, hid), (330, 390),
             [("Front", "hair_%s_front.png" % hid), ("3/4", "hair_%s_three.png" % hid), ("Back", "hair_%s_back.png" % hid),
              ("Run (chain motion)", "hair_%s_run.png" % hid), ("Cast", "hair_%s_cast.png" % hid),
              ("Fight camera", "hair_%s_fight.png" % hid)])]


def main(argv):
    note = "Colour-neutral hair shown in #6b4226 (the Studio hair-colour picker sets it). Real Godot render, studio05 rig."
    if argv[0] == "batch":
        name, oid, hids = argv[1], argv[2], argv[3:]
        rows = outfit_rows(oid)
        for hid in hids:
            rows += hair_rows(hid)
        sheet("Summoner v3 %s - %s + hairs: %s" % (name, NAMES.get(oid, oid), ", ".join(HAIRS.get(h, h) for h in hids)),
              rows, "%s.png" % name, note)
    elif argv[0] == "outfit":
        oid = argv[1]
        sheet("Summoner v3 - %s" % NAMES.get(oid, oid), outfit_rows(oid), "outfit_%s.png" % oid, note)
    elif argv[0] == "all":
        hair = DATA.get("default_hair", "e").upper()
        sheet("Summoner v3 - all outfits (" + ", ".join(NAMES[o] for o in NAMES) + ")",
              [("Card camera (card ink)", (1500, 560), [("", "lineup_card.png")]),
               ("Hub / fight camera position (battle ink), zoomed", (1500, 560), [("", "lineup_fight.png")])],
              "all_outfits.png", "Studio hair %s (the summoner default) in #6b4226. Real Godot render, studio05 rig." % hair)
    elif argv[0] == "fix":
        oid = argv[1]
        legs = (60, 330, 400, 620)  # the legs in a card frame (shorts hem to shoes)
        crops = []
        for view in ("front", "three", "back"):
            for tag, folder in (("before", "before"), ("after", "")):
                src = os.path.join(FRAMES, folder, "%s_card_%s.png" % (oid, view))
                out = "legs_%s_%s.png" % (tag, view)
                Image.open(src).convert("RGB").crop(legs).resize((680, 440), Image.Resampling.LANCZOS).save(os.path.join(FRAMES, out))
                crops.append(("%s, %s" % (tag.upper(), view), out))
        rows = [("Legs BEFORE / AFTER (card camera crop)", (680, 440), crops[0:2] + crops[2:3]),
                ("", (680, 440), crops[3:6])] + outfit_rows(oid)
        sheet("Summoner v3 - %s (fixed: full chibi legs, clean hems)" % NAMES.get(oid, oid), rows, "outfit_%s_fix.png" % oid,
              "Studio hair %s in #6b4226. Socks and shorts are new lofted pieces sized like the other outfits' legs." %
              DATA.get("default_hair", "e").upper())


if __name__ == "__main__":
    main(sys.argv[1:])
