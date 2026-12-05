"""Before/after sheets + 5-beat strips of the VFX prototypes (vfx-artist 2026-12-05).
usage: python tools/vfx/before_after.py <raw_dir> <out_dir>
Reads <raw>/{before,after}_<WxH>_<name>.png (tools/vfx/vfx_proto_shots.gd) and writes
  <out>/before_after_<proto>_<WxH>.png  rows = before / after, columns = the beat frames (cropped to the action)
  <out>/strip_<proto>_<WxH>.png         the after frames only, labelled with their beat."""
import os, sys
from PIL import Image, ImageDraw, ImageFont

PROTOS = {
    "melee": (["melee_0", "melee_1", "melee_2", "melee_3", "melee_4"], ["impact", "impact+", "payload", "payload+", "fade"]),
    "projectile": (["projectile_1_flight", "projectile_2_impact_0", "projectile_2_impact_1", "projectile_2_impact_2", "projectile_2_impact_3"], ["flight", "impact", "payload", "payload+", "fade"]),
    "zone": (["zone_20_telegraph", "zone_45_telegraph", "zone_64_telegraph", "zone_burst_0", "zone_burst_1", "zone_burst_3"], ["telegraph 30%", "telegraph 68%", "release", "impact", "payload", "fade"]),
    "status": (["status_a", "status_b"], ["markers", "markers later"]),
    "boss": (["boss_windup_08", "boss_windup_26", "boss_windup_48", "boss_impact_0", "boss_impact_1", "boss_impact_2", "boss_impact_3", "boss_impact_4"],
             ["anticipation", "telegraph", "release", "impact (hold)", "impact", "payload", "payload+", "fade"]),
    "loot": (["loot_0", "loot_1", "loot_2"], ["rise", "hold", "dry"]),
}
FULL = {"status"}  # whole frame (markers sit on every fighter)


def crop_box(w, h, proto):
    if proto in FULL:
        return (0, 0, w, h)
    return (int(w * 0.12), int(h * 0.12), int(w * 0.88), int(h * 0.9))


def main(raw, out):
    os.makedirs(out, exist_ok=True)
    font = ImageFont.load_default()
    for size in ["1280x720", "844x390"]:
        for proto, (frames, beats) in PROTOS.items():
            pics = {}
            for tag in ["before", "after"]:
                row = []
                for f in frames:
                    p = os.path.join(raw, "%s_%s_%s.png" % (tag, size, f))
                    row.append(Image.open(p).convert("RGB") if os.path.exists(p) else None)
                pics[tag] = row
            if not any(pics["after"]):
                continue
            sample = next(im for im in pics["after"] if im)
            box = crop_box(sample.width, sample.height, proto)
            cw = 420 if proto not in FULL else 560
            ch = int(cw * (box[3] - box[1]) / (box[2] - box[0]))
            sheet = Image.new("RGB", (cw * len(frames) + 70, (ch + 16) * 2), (26, 22, 20))
            d = ImageDraw.Draw(sheet)
            for r, tag in enumerate(["before", "after"]):
                d.text((6, r * (ch + 16) + ch // 2), tag.upper(), fill=(240, 226, 200), font=font)
                for c, im in enumerate(pics[tag]):
                    if im is None:
                        continue
                    sheet.paste(im.crop(box).resize((cw, ch), Image.LANCZOS), (70 + c * cw, r * (ch + 16) + 16))
                    d.text((74 + c * cw, r * (ch + 16) + 2), beats[c], fill=(240, 226, 200), font=font)
            sheet.save(os.path.join(out, "before_after_%s_%s.png" % (proto, size)))
            strip = Image.new("RGB", (cw * len(frames), ch + 16), (26, 22, 20))
            ds = ImageDraw.Draw(strip)
            for c, im in enumerate(pics["after"]):
                if im is None:
                    continue
                strip.paste(im.crop(box).resize((cw, ch), Image.LANCZOS), (c * cw, 16))
                ds.text((4 + c * cw, 2), "%d. %s" % (c + 1, beats[c]), fill=(240, 226, 200), font=font)
            strip.save(os.path.join(out, "strip_%s_%s.png" % (proto, size)))
            print("sheet", proto, size)


main(sys.argv[1], sys.argv[2])
