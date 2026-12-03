"""zorx Game Studio: planner data (read-only mirror of what logic/build/sim/sim_content.gd checks).

Writes tools/game_studio/plan_data.json for js/plan.js: skill tags/requirements, rune needs/attributes/Ink, kit tags,
weapon requirements, the tree nodes that change Ink or rune rules, the squad partner presets, the sim builds (to load as
a starting plan) and the scenarios. Re-run after any data/build change:
    python tools/game_studio/plan_data.py
The planner's checks are a PREVIEW; the fight sim (tools/balance/build_lab.gd --plan=) is authoritative.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "data" / "build"
OUT = Path(__file__).resolve().parent / "plan_data.json"

# logic/build/vocab.gd RUNE_STAGE / RUNE_CATEGORIES (fixed rune order)
RUNE_STAGE = {"shape": 0, "element": 1, "power": 2, "tempo": 2, "affliction": 3, "ward": 4, "trigger": 5}
RUNE_CATEGORIES = ["shape", "element", "power", "tempo", "affliction", "ward", "trigger"]
FLAG_KEYS = {"extra_rune", "extra_rune_cats", "max_skills", "rune_req_less", "weight_as_heart", "manual_trigger"}


def gd_list(text, name):
    """A `const NAME: Array[String] = [...]` list from logic/build/build_plan.gd (the plan rules' source)."""
    m = re.search(r"const %s: Array\[String\] = \[(.*?)\]" % name, text, re.S)
    return re.findall(r'"([^"]+)"', m.group(1)) if m else []


def load(name):
    return json.loads((DATA / name).read_text(encoding="utf-8"))


def main():
    skills = load("skills_full.json")["skills"]
    runes = load("runes_full.json")["runes"]
    cat = load("engines_catalogue.json")
    kits_now = load("kits.json")["families"]
    tree = load("tree.json")
    procs = load("sim_procs.json")["nodes"]
    builds = load("sim_builds.json")
    scen = load("sim_scenarios.json")["scenarios"]
    rules = load("rules.json")
    sim_rules = load("sim_rules.json")

    bp = (ROOT / "logic" / "build" / "build_plan.gd").read_text(encoding="utf-8")
    crit_nodes, hybrid_nodes = gd_list(bp, "CRIT_NODES"), gd_list(bp, "HYBRID_NODES")
    if not crit_nodes:
        print("WARN: CRIT_NODES not found in logic/build/build_plan.gd (edge auto-derivation will say pierce)")
    out_skills = {}
    for sid, s in skills.items():
        els = []
        for p in s.get("parts", []):
            for el, v in (p.get("split") or {"neutral": 1.0}).items():
                if v > 0 and el not in els:
                    els.append(el)
        out_skills[sid] = {"name": s["name"], "requires": s["requires"], "tags": s["tags"], "cd": s.get("cd"),
                           "attr_req": s.get("attr_req", {}), "damaging": bool(s.get("parts")), "els": els,
                           "sim": s.get("sim", "full"), "note": s.get("note", "")}
    out_runes = {}
    for rid, r in runes.items():
        fx = r.get("fx", {})
        row = {"name": r["name"], "category": r["category"], "attr": r.get("attr", ""), "ink": r.get("ink", 1),
               "legend": bool(r.get("legend", False)), "sim": r.get("sim", "full"), "note": r.get("note", "")}
        for k in ["attr2", "needs_any", "needs_all", "needs_none", "needs_kit"]:
            if k in r:
                row[k] = r[k]
        if fx.get("add_tags"):
            row["add_tags"] = fx["add_tags"]
        if "convert" in fx:
            row["convert"] = fx["convert"]
            row["convert_value"] = fx.get("convert_value", 1.0)
        if "no_convert" in fx:
            row["no_convert"] = True
        out_runes[rid] = row
    nodes = {}
    for nid, n in tree["nodes"].items():
        ink = sum(m.get("value", 0) for m in n.get("mods", []) if m.get("stat") == "ink")
        flags = {k: v for k, v in procs.get(nid, {}).get("flags", {}).items() if k in FLAG_KEYS}
        if ink or flags:
            nodes[nid] = {k: v for k, v in (("ink", ink), ("flags", flags)) if v}
    presets = {}
    for bid in builds.get("order", list(builds["builds"])):
        b = builds["builds"][bid]
        presets[bid] = {"name": b.get("name", bid), "kind": b.get("kind", ""), "card": b["card"], "weapon": b["weapon"],
                        "gear": b.get("gear", ""), "scenario": b.get("scenario", ""), "tree": b["tree"],
                        "skills": b["skills"]}
    data = {
        "generated_by": "tools/game_studio/plan_data.py from data/build/*.json (do not edit by hand)",
        "rules": {
            "points": int(tree["meta"].get("points_at_cap", 57)), "points_insight": 73,
            "ink_base": 4, "ink_per_level": 0.4, "ink_sim_base": 24,
            "sockets_by_level": [[1, 1], [10, 2], [22, 3]], "tier_level": {"2": 12, "3": 28},
            "tier_attr": {"2": 15, "3": 35}, "legend_attr": [30, 15],
            "max_skills": 4, "max_runes": rules["skills"]["max_runes_per_skill"],
            "rune_stage": RUNE_STAGE, "rune_categories": RUNE_CATEGORIES, "types": rules["damage"]["types"],
            "max_fight_s": sim_rules.get("max_fight_s", 180),
        },
        "edge": {"crit_nodes": crit_nodes, "hybrid_nodes": hybrid_nodes, "focus_kits": gd_list(bp, "FOCUS_KITS") or ["magic", "tome"]},
        "kits": cat["weapon_kits"], "weapons_now": sorted(kits_now), "weapon_req": cat["weapon_req"],
        "skills": out_skills, "runes": out_runes, "nodes": nodes,
        "partners": [{"id": p["id"], "name": p["name"], "card": p["card"], "weapon": p["weapon"]} for p in builds["partners"]],
        "presets": presets,
        "scenarios": {k: {"zone": v["zone"], "kind": v["kind"], "band": v["band"]} for k, v in scen.items()},
    }
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print("wrote", OUT, "skills", len(out_skills), "runes", len(out_runes), "nodes", len(nodes), "presets", len(presets),
          "bytes", OUT.stat().st_size)
    return 0


if __name__ == "__main__":
    sys.exit(main())
