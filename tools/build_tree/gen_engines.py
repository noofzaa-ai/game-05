"""Export the hook data of the 50 design skills + 61 design runes and the 40-engine catalogue
(docs/design/skill_system/phase1_skills.md, phase1_runes.md, phase1_engines.md) to data/build/engines_catalogue.json,
the fixture of the diversity test (tests/test_build_tree.gd, phase1_engines.md section 5.9).

    python tools/build_tree/gen_engines.py

Reuses the markdown parsers of tools/game_studio/extract.py (read-only). Tree pieces are referenced by node id and
read from data/build/tree.json by the test, so the tree's own hooks are checked against each loop step.
Deterministic; re-run after editing those docs.
"""
import json
import re
import sys
from collections import OrderedDict
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tools" / "game_studio"))
import extract  # noqa: E402

OUT = ROOT / "data" / "build" / "engines_catalogue.json"
TREE = ROOT / "data" / "build" / "tree.json"
WEAPON_ID = {"Sword & shield": "blade", "Greatsword": "greatsword", "Longbow": "longbow", "Staff": "magic",
             "Dagger": "dagger", "Spear": "spear", "Hammer": "hammer", "Tome/orb": "tome", "Tome / orb": "tome"}
ATTR = {"Weight": "weight", "Wit": "wit", "Flick": "flick", "Heart": "heart"}
# design rune names that carry an annotation in the engine text
RUNE_NAME_FIX = {"Spark on Consume (new)": "Spark on Consume (new)"}


def clean(name):
    return re.sub(r"\s*\((keystone|re-designed[^)]*|new)\)", "", name).strip()


def main():
    grammar = extract.parse_grammar()
    hook_ids = {h["id"] for h in grammar["hooks"]}
    skills = extract.parse_skills()["skills"]
    runes = extract.parse_runes(hook_ids)["runes"]
    engines = extract.parse_engines()["engines"]
    tree = json.loads(TREE.read_text(encoding="utf-8"))
    tnodes = tree["nodes"]
    by_name = {}
    for nid, n in tnodes.items():
        if n["kind"] in ("notable", "keystone", "confluence"):
            by_name[n["name"]] = nid
    sk_by = {s["name"]: s["id"] for s in skills}
    ru_by = {clean(r["name"]): r["id"] for r in runes}
    out_sk = OrderedDict()
    for s in skills:
        req = s.get("req_attr")
        out_sk[s["id"]] = OrderedDict([("name", s["name"]), ("requires", s["requires"]), ("damaging", s["set"] != "none"),
                                       ("attr_req", {ATTR[req["attr"]]: int(req["value"])} if req else {}),
                                       ("consumes", s["consumes"]), ("produces", s["produces"])])
    out_ru = OrderedDict()
    for r in runes:
        out_ru[r["id"]] = OrderedDict([("name", clean(r["name"])), ("category", r["category"]),
                                       ("attr", ATTR.get(r["attr"] or "", "")), ("legend", bool(r["legend"])),
                                       ("needs_kit", r["needs_kit"] or ""),
                                       ("consumes", r["consumes"]), ("produces", r["produces"]),
                                       ("any_state", bool(r["consumes_any_state"]))])
    errors = []
    out_en = []
    for e in engines:
        def piece(name):
            n = clean(name)
            if n in sk_by:
                return {"layer": "skill", "id": sk_by[n]}
            if n in ru_by:
                return {"layer": "rune", "id": ru_by[n]}
            if n in by_name:
                return {"layer": "tree", "id": by_name[n]}
            errors.append("%s: unknown piece %s" % (e["id"], name))
            return {"layer": "?", "id": n}
        # "Open Gate (re-designed, no gauge) (keystone)" was split on the comma by the parser: re-join
        raw_nodes = []
        for x in e["nodes"]:
            if raw_nodes and raw_nodes[-1].count("(") > raw_nodes[-1].count(")"):
                raw_nodes[-1] += ", " + x
            else:
                raw_nodes.append(x)
        nodes = [piece(x)["id"] for x in raw_nodes]
        loop = []
        for st in e["loop"]:
            p = piece(st["piece"])
            loop.append(OrderedDict([("layer", p["layer"]), ("id", p["id"]), ("in", st["in"]), ("out", st["out"])]))
        rune_on = []
        for r in e["runes"]:
            m = re.match(r"(.+?) on (.+)$", r)
            rune_on.append(OrderedDict([("rune", ru_by.get(clean(m.group(1)), clean(m.group(1)))),
                                        ("skill", sk_by.get(m.group(2).strip(), m.group(2).strip()))]))
        tree_ids = list(dict.fromkeys(nodes + [s["id"] for s in loop if s["layer"] == "tree"]))
        out_en.append(OrderedDict([
            ("id", e["id"]), ("name", e["name"]), ("home", e["home"]), ("weapon", WEAPON_ID[e["weapon"]]),
            ("kind", e["kind"]), ("axes", e["axes"]),
            ("skills", [sk_by.get(s, s) for s in e["skills"]]), ("runes", rune_on), ("tree", tree_ids),
            ("loop", loop), ("doc_cost50", e["cost50"]),
        ]))
        if e.get("judged_in"):  # optional "**Judged in:** orc_wave" line: the Build Lab scenario of the loop check
            out_en[-1]["scenario"] = e["judged_in"].split()[0]
    if errors:
        print("\n".join(errors))
        return 1
    wreq = OrderedDict()
    kits = OrderedDict()
    for k in grammar["weapon_req"]:
        wid = WEAPON_ID[k["Weapon"]] if k["Weapon"] in WEAPON_ID else None
        if wid is None:
            continue
        attrs = [ATTR[a.strip()] for a in k["Attribute(s)"].split("+")]
        bands = OrderedDict()
        for b in range(1, 5):
            cell = k["Band %d" % b].strip()
            vals = [] if cell in ("-", "") else [int(x) for x in cell.split("+")]
            bands["band%d" % b] = OrderedDict((a, v) for a, v in zip(attrs, vals))
        wreq[wid] = bands
    for kt in extract.parse_skills()["kit_tags"]:
        m = re.search(r"`(\w+)`", kt["weapon"])
        kits[m.group(1)] = kt["tags"]
    doc = OrderedDict([
        ("_comment", "GENERATED by tools/build_tree/gen_engines.py from phase1_skills.md, phase1_runes.md and "
                     "phase1_engines.md (design pieces not yet in skills.json/runes.json). Fixture of the diversity "
                     "test: hook data of the 50 design skills and 61 design runes + the 40 catalogued engines. Tree "
                     "pieces are node ids of data/build/tree.json (their hooks live there)."),
        ("weapon_kits", kits), ("weapon_req", wreq), ("skills", out_sk), ("runes", out_ru), ("engines", out_en)])
    OUT.write_text(json.dumps(doc, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8", newline="\n")
    print("wrote %s: %d skills, %d runes, %d engines" % (OUT, len(out_sk), len(out_ru), len(out_en)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
