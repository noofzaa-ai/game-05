"""Adds the dual_dagger and spear clip sets to data/build/skill_anims.json (animator 2026-12-10).
Each motion family -> one clip of the set; segments built from the clip's marks (art/animations/player_clips_<set>.json) in
the file's format: a fast anticipation into the release (windup_end) RELEASE s after the event, the key pose held HOLD s
of clip at half speed, then the follow-through to "finish" at 1.2x.  python -I tools/anims/skill_anims_sets.py"""
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PATH = os.path.join(ROOT, "data", "build", "skill_anims.json")
RELEASE, LEAD, HOLD = 0.10, 0.24, 0.16
SETS = {
    "dual_dagger": {"default": "dd_stab_l", "families": {
        "cut": "dd_stab_r", "flurry": "dd_flurry", "rise": "dd_cross", "arc": "dd_spin_slash", "spin": "dd_spin_slash",
        "nova": "dd_spin_slash", "heavy": "dd_x_cut", "thrust": "dd_twin_thrust", "lance": "dd_twin_thrust", "dash": "dd_dash_stab",
        "back": "dd_backstep", "leap": "dd_drop_stab", "zone": "dd_drop_stab", "ground": "dd_drop_stab", "trap": "dd_drop_stab",
        "throw": "dd_stab_l", "ally": "dd_cross", "warcry": "dd_cross", "stance": "dd_x_cut"},
        # Boss brief: twin_flick = twin thrust, feint_step / venom_nick = backstep, vein_needle = a quick off-hand stab
        "skills": {"twin_flick": "thrust", "feint_step": "back", "venom_nick": "back", "vein_needle": "throw"},
        "notes": {"thrust": "Twin Flick: both blades thrust together", "back": "Feint Step / Venom Nick: hop back, blades up",
                  "flurry": "right, left, right, left, both down", "throw": "Vein Needle: quick left-hand stab", "neutral": "quick left-hand stab"}},
    "spear": {"default": "sp_thrust", "families": {
        "thrust": "sp_thrust", "lance": "sp_long_thrust", "cut": "sp_step_thrust", "rise": "sp_rise_thrust", "arc": "sp_sweep",
        "spin": "sp_sweep", "nova": "sp_sweep", "heavy": "sp_lunge", "dash": "sp_charge", "leap": "sp_plunge", "back": "sp_vault",
        "flurry": "sp_whirl", "zone": "sp_plunge", "ground": "sp_plunge", "trap": "sp_plunge", "throw": "sp_step_thrust",
        "ally": "sp_rise_thrust", "warcry": "sp_rise_thrust", "stance": "sp_sweep"},
        "skills": {"long_thrust": "lance", "vaulting_spear": "back"},
        "notes": {"lance": "Long Thrust: the deepest lunge", "back": "Vaulting Spear: butt planted, pushed back off it",
                  "flurry": "whirl overhead, then the drive", "neutral": "straight thrust"}},
}


def segs(marks, clip):
    m = marks[clip]
    rel, begin, finish = m["windup_end"], m.get("begin", 0.0), m.get("finish", m["length"])
    start = max(begin, rel - LEAD)
    hold_end = min(rel + HOLD, finish)
    out = [[clip, round(start, 3), round(rel, 3), round((rel - start) / RELEASE, 3), [round(rel, 3)]],
           [clip, round(rel, 3), round(hold_end, 3), 0.5, []]]
    if finish > hold_end + 0.01:
        out.append([clip, round(hold_end, 3), round(finish, 3), 1.2, []])
    return out


def main():
    data = json.load(open(PATH, encoding="utf-8"))
    families = sorted(set(data["skills"].values()) | {"neutral"})
    for set_id, spec in SETS.items():
        marks = json.load(open(os.path.join(ROOT, "art", "animations", "player_clips_%s.json" % set_id), encoding="utf-8"))
        motions = {}
        for fam in families:
            clip = spec["families"].get(fam, spec["default"])
            entry = {"segs": segs(marks, clip)}
            if fam in spec["notes"]:
                entry["note"] = spec["notes"][fam]
            motions[fam] = entry
        data["sets"][set_id] = {"motions": motions, "skills": spec["skills"]}
    text = json.dumps(data, ensure_ascii=False, indent=1)
    open(PATH, "w", encoding="utf-8", newline="\n").write(text + "\n")
    print("sets:", list(data["sets"].keys()))


main()
