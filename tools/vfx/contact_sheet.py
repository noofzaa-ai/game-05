"""Contact sheets for the VFX audit (vfx-artist 2026-12-05).
usage: python tools/vfx/contact_sheet.py <raw_dir> <out_dir> <prefix>
Groups <tag>_<journey>_<cat>_<n>_<k>.png by category family and writes one sheet per family: rows = moments, columns =
the 3 frames (+2/+8/+18 rendered frames after the event), each labelled."""
import sys, re, os
from collections import defaultdict
from PIL import Image, ImageDraw, ImageFont

FAMILIES = [("basic_hits", r"^(hit_|crit)"), ("class_skills", r"^skill_"), ("race_ults", r"^ult_"), ("combo", r"^combo"),
            ("statuses", r"^status_"), ("monster_attacks", r"^(mhit_|shot_|windup_(?!.*(warlock|warden|chief|boss|hw_))|blow_(?!.*(warlock|warden|chief|boss|hw_)))"),
            ("boss_telegraphs", r"^(windup_|blow_|area_).*(warlock|warden|chief|boss|hw_|bramble|goblin_mage_hex|goblin_hex)"),
            ("death_loot", r"^(death|loot)")]

def main(raw, out, prefix):
    os.makedirs(out, exist_ok=True)
    pat = re.compile(r"^(?P<tag>[a-z]+)_(?P<j>[a-z]+_waves)_(?P<cat>.+)_(?P<n>\d+)_(?P<k>\d)\.png$")
    moments = defaultdict(dict)
    for f in sorted(os.listdir(raw)):
        m = pat.match(f)
        if m: moments[(m["tag"], m["j"], m["cat"], m["n"])][int(m["k"])] = os.path.join(raw, f)
    font = ImageFont.load_default()
    for fam, rx in FAMILIES:
        rows = [(k, v) for k, v in sorted(moments.items(), key=lambda kv: (kv[0][2], kv[0][1])) if re.search(rx, k[2])]
        if not rows: continue
        rows = rows[:14]
        sample = Image.open(next(iter(rows[0][1].values())))
        w = 420; h = int(sample.height * w / sample.width)
        sheet = Image.new("RGB", (w * 3, (h + 18) * len(rows)), (24, 22, 26))
        d = ImageDraw.Draw(sheet)
        for r, (key, frames) in enumerate(rows):
            for k in range(3):
                if k in frames:
                    sheet.paste(Image.open(frames[k]).convert("RGB").resize((w, h), Image.LANCZOS), (k * w, r * (h + 18) + 18))
            d.text((4, r * (h + 18) + 3), "%s  %s  (#%s, frames +2/+8/+18)" % (key[2], key[1], key[3]), fill=(240, 230, 200), font=font)
        sheet.save(os.path.join(out, "%s_%s.png" % (prefix, fam)))
        print("sheet", fam, len(rows))

main(*sys.argv[1:4])
