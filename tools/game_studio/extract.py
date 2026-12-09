"""zorx Game Studio extractor: real game data (data/**/*.json) first, design docs only for content not yet in data.

Writes catalog.json next to this file. Re-run after any data or doc edit:
    python tools/game_studio/extract.py
The page structure (tabs, generic tables, coming-soon tiles) lives in sections.json; this script only fills data.
Sources (read-only): docs/design/skill_system/phase1_*.md, stats_items_monsters.md, design_v3.md, data/build/*.json.
Nothing here is game logic; numbers are copied as written in the docs (placeholders until the Boss plays).
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOCS = ROOT / "docs" / "design" / "skill_system"
DATA = ROOT / "data" / "build"
OUT = Path(__file__).resolve().parent / "catalog.json"

NOTES = []  # things that did not extract cleanly; shown on the page


def note(msg):
    NOTES.append(msg)


def read(name):
    return (DOCS / name).read_text(encoding="utf-8")


def load_json(name):
    return json.loads((DATA / name).read_text(encoding="utf-8"))


# ---------------------------------------------------------------- markdown helpers
def tables(text):
    """Every markdown table as {heading, path, header, rows(list of dict), raw_rows}. heading = nearest #-heading."""
    out = []
    heads = {}
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        line = lines[i]
        m = re.match(r"^(#+)\s+(.*)", line)
        if m:
            lvl = len(m.group(1))
            heads[lvl] = m.group(2).strip()
            for k in list(heads):
                if k > lvl:
                    del heads[k]
        if line.startswith("|") and i + 1 < len(lines) and re.match(r"^\|[\s\-:|]+\|\s*$", lines[i + 1]):
            header = split_row(line)
            rows = []
            j = i + 2
            while j < len(lines) and lines[j].startswith("|"):
                cells = split_row(lines[j])
                cells += [""] * (len(header) - len(cells))
                rows.append(cells)
                j += 1
            # text right above the table (for "Keystones:" labels)
            k = i - 1
            while k >= 0 and not lines[k].strip():
                k -= 1
            out.append({
                "heading": heads[max(heads)] if heads else "",
                "path": [heads[k2] for k2 in sorted(heads)],
                "header": header,
                "rows": [dict(zip(header, r)) for r in rows],
                "raw_rows": rows,
                "above": lines[k].strip() if k >= 0 else "",
                "line": i + 1,
            })
            i = j
            continue
        i += 1
    return out


def split_row(line):
    s = line.strip()
    if s.startswith("|"):
        s = s[1:]
    if s.endswith("|"):
        s = s[:-1]
    return [c.strip() for c in s.split("|")]


def ticks(cell):
    return re.findall(r"`([^`]+)`", cell or "")


def strip_md(s):
    s = re.sub(r"\*\*(.+?)\*\*", r"\1", s or "")
    return s.replace("`", "").strip()


def section(text, heading_regex, stop_level=None):
    """Raw markdown of the section whose heading matches heading_regex, until the next heading of <= its level."""
    lines = text.splitlines()
    start = None
    lvl = None
    for i, line in enumerate(lines):
        m = re.match(r"^(#+)\s+(.*)", line)
        if m and start is None and re.search(heading_regex, m.group(2)):
            start = i
            lvl = stop_level or len(m.group(1))
            continue
        if start is not None and m and len(m.group(1)) <= lvl:
            return "\n".join(lines[start:i]).strip()
    if start is None:
        note("section not found: " + heading_regex)
        return ""
    return "\n".join(lines[start:]).strip()


# ---------------------------------------------------------------- vocab
AXES = [
    {"id": "might", "name": "Might", "th": "พลัง", "attr": "weight", "attr_name": "Weight", "dir": "N", "card": "gravestroke"},
    {"id": "arcana", "name": "Arcana", "th": "เวท", "attr": "wit", "attr_name": "Wit", "dir": "E", "card": "inkwright"},
    {"id": "spirit", "name": "Spirit", "th": "จิต", "attr": "heart", "attr_name": "Heart", "dir": "S", "card": "vowkeeper"},
    {"id": "grace", "name": "Grace", "th": "คล่อง", "attr": "flick", "attr_name": "Flick", "dir": "W", "card": "swiftquill"},
]
ATTR_TO_AXIS = {"Weight": "might", "Wit": "arcana", "Heart": "spirit", "Flick": "grace"}
AXIS_LETTER = {"M": "might", "A": "arcana", "S": "spirit", "G": "grace"}


def parse_grammar():
    t = read("phase1_connection_grammar.md")
    tbs = tables(t)
    hooks = []
    kinds = [("1.1 Events", "event"), ("1.2 Enemy states", "enemy_state"), ("1.3 Hero states", "hero_state"),
             ("1.4 Resources", "resource")]
    for tb in tbs:
        for prefix, kind in kinds:
            if tb["heading"].startswith(prefix):
                for r in tb["rows"]:
                    hid = ticks(r["id"])[0]
                    h = {"id": hid, "kind": kind}
                    if kind == "event":
                        h.update(desc=r["Raised when"], doc_producers=r["Main producers"], doc_consumers=r["Main consumers"])
                    elif kind == "enemy_state":
                        h.update(desc=r["What it is"], duration=r["Duration rule"], doc_consumers=r["Consumed by (removes it)"],
                                 doc_readers=r["Read by (keeps it)"])
                    elif kind == "hero_state":
                        h.update(desc=r["True while"], doc_producers=r["Producers"], doc_consumers=r["Readers"])
                    else:
                        h.update(desc="Axis home: " + r["Axis home"] + "; cap " + r["Cap"] + "; lost: " + r["Lost"],
                                 home=r["Axis home"].lower(), doc_producers=r["Produced by"], doc_consumers=r["Spent by"])
                    hooks.append(h)
    if len(hooks) != 35:
        note("grammar: expected 35 hooks, parsed %d" % len(hooks))
    # cross-axis map: axis -> produces mainly
    cross = []
    for tb in tbs:
        if tb["header"][:3] == ["Axis", "Produces mainly", "Consumes best"]:
            for r in tb["rows"]:
                ax = strip_md(r["Axis"]).split(" ")[0].lower()
                cross.append({"axis": ax, "produces": ticks(r["Produces mainly"]), "consumes": ticks(r["Consumes best"]),
                              "feeds": strip_md(r["Partner it feeds ->"])})
    home = {}
    for c in cross:
        for h in c["produces"]:
            home.setdefault(h, c["axis"])
    for h in hooks:
        if h["kind"] == "resource":
            h["axis"] = h.pop("home")
        else:
            h["axis"] = home.get(h["id"], "shared")
    conversions = []
    coverage = []
    attributes = []
    weapon_req = []
    skill_req = []
    budgets = []
    for tb in tbs:
        if tb["heading"].startswith("1.5"):
            for r in tb["rows"]:
                conversions.append({"id": ticks(r["id"])[0], "rule": strip_md(r["Rule"]), "where": strip_md(r["Where"]),
                                    "why": strip_md(r["Why it is a connection"])})
        elif tb["heading"].startswith("7. Coverage"):
            for r in tb["rows"]:
                coverage.append({"hook": ticks(r["Hook"])[0], "producers": r["Producers (skill/rune/tree)"],
                                 "consumers": r["Consumers (skill/rune/tree)"], "ok": r["OK"]})
        elif tb["heading"].startswith("6.1"):
            for r in tb["rows"]:
                attributes.append({"axis": r["Axis"].lower(), "name": strip_md(r["Attribute (id)"]).split(" ")[0],
                                   "meaning": r["Ink-theme meaning"], "per_point": r["Converts to (per point)"],
                                   "at_100": r["Example at 100 points"]})
        elif tb["heading"].startswith("6.3"):
            for r in tb["rows"]:
                weapon_req.append(dict(r))
        elif tb["heading"].startswith("6.4"):
            for r in tb["rows"]:
                skill_req.append(dict(r))
        elif tb["heading"].startswith("3. Rules"):
            for r in tb["rows"]:
                budgets.append(dict(r))
    radius = section(t, r"^1\.6 Radius")
    return {
        "hooks": hooks, "cross": cross, "conversions": conversions, "coverage": coverage, "attributes": attributes,
        "weapon_req": weapon_req, "skill_req": skill_req, "piece_rules": budgets,
        "md": {
            "summary_th": section(t, r"^สรุปสำหรับ Boss"),
            "resolution": section(t, r"^4\. Order of resolution"),
            "budgets": section(t, r"^5\. Budgets"),
            "attr_rules": section(t, r"^6\.2 "),
            "pilot": section(t, r"^9\. AI pilot"),
            "radius": radius,
            "cross_ascii": section(t, r"^2\. Which axis"),
        },
    }


# ---------------------------------------------------------------- skills
def parse_set(parts, element, section_name):
    p = parts.lower()
    if any(w in p for w in ("heal", "shield", "buff", "taunt", "link")) or p.strip() in ("-", ""):
        return "none"
    has_p = "phys" in p
    has_m = "mag" in p
    if has_p and has_m:
        return "adaptive" if "on focus" in p or "phys/mag" in p else "both"
    if has_m:
        return "magic"
    if has_p:
        return "physical"
    # "1", "1, pulses", "1 phys, 2 hits" -> section default
    if section_name.startswith("1.1"):
        return "adaptive"
    if "spell" in section_name.lower():
        return "magic"
    return "physical"


DELIVERY_FAMILIES = [  # first match wins; derived for filtering only (docs write delivery as free text)
    ("trap", ["trap"]), ("movement", ["dash", "leap", "vault", "sidestep", "backflip", "backstep"]),
    ("ground zone", ["ground", "zone"]), ("projectile", ["projectile", "arrow", "thrown", "shot", "bolt"]),
    ("line", ["line"]), ("area / nova", ["area", "nova", "arc", "spin", "pulse"]), ("ally / self", ["ally", "self", "warcry"]),
    ("single", ["single", "thrust", "overhead", "hitscan", "counter", "cut"]),
]


def delivery_family(s):
    if s["requires"] == "weapon":
        return "kit (adaptive)"
    text = (s["delivery"] + " " + " ".join(s["tags"])).lower()
    for fam, words in DELIVERY_FAMILIES:
        if any(w in s["delivery"].lower() for w in words):
            return fam
    for fam, words in DELIVERY_FAMILIES:
        if any(w in text for w in words):
            return fam
    return "other"


def parse_skills():
    t = read("phase1_skills.md")
    out = []
    kit_tags = []
    coverage = []
    for tb in tables(t):
        h = tb["heading"]
        if re.match(r"^1\.\d+ ", h):
            m = re.search(r"`requires: ([a-z_]+)`", h)
            req = m.group(1) if m else "?"
            group = re.sub(r"\s*\(.*", "", h.split(" ", 1)[1]).strip()
            group = re.sub(r"\s+—.*", "", group)
            later = "later weapon" in h
            for r in tb["rows"]:
                sid = ticks(r["id"])[0]
                el_raw = r["Element"].strip()
                els = []
                for e in re.split(r"\+", el_raw):
                    e = e.strip().split(" ")[0]
                    if e and e != "-":
                        els.append(e)
                req_attr = r["Req attr"].strip()
                ra = None
                if req_attr not in ("-", ""):
                    mm = re.match(r"(\w+)\s+(\d+)", req_attr)
                    ra = {"attr": mm.group(1), "value": int(mm.group(2)), "axis": ATTR_TO_AXIS.get(mm.group(1))}
                out.append({
                    "num": int(r["#"]), "id": sid, "name": r["Name"], "group": group, "section": h.split(" ")[0],
                    "requires": req, "later_weapon": later, "req_attr": ra, "parts": r["Parts" if "Parts" in r else "Parts (set)"],
                    "set": parse_set(r.get("Parts", r.get("Parts (set)", "")), el_raw, h),
                    "elements": els or ["-"], "element_raw": el_raw, "delivery": r["Delivery"],
                    "tags": [x.strip() for x in r["Tags"].split(",") if x.strip()],
                    "consumes": ticks(r["Consumes"]), "produces": ticks(r["Produces"]), "ai": r["AI shape note"],
                })
        elif tb["heading"].startswith("0. Rules") and tb["header"][0].startswith("Weapon"):
            for r in tb["rows"]:
                kit_tags.append({"weapon": r["Weapon (family id)"], "tags": [x.strip() for x in r["Kit tags"].split(",")],
                                 "status": r["Status"]})
        elif tb["heading"].startswith("3. Per-weapon"):
            for r in tb["rows"]:
                coverage.append(dict(r))
    for s in out:
        s["delivery_family"] = delivery_family(s)
    if len(out) != 50:
        note("skills: expected 50, parsed %d" % len(out))
    subset = re.findall(r"`([a-z_]+)`", section(t, r"^4\. Phase 1 prototype").split("\n")[1])
    for s in out:
        s["phase1"] = s["id"] in subset
    return {"skills": out, "kit_tags": kit_tags, "coverage": coverage, "phase1_subset": subset,
            "md": {"rules": section(t, r"^0\. Rules"), "counts": section(t, r"^2\. Counts")}}


# ---------------------------------------------------------------- runes
NEED_WORDS = set(json.loads((DATA / "tags.json").read_text(encoding="utf-8"))["tags"]) | {"weapon"}
def parse_runes(hook_ids):
    t = read("phase1_runes.md")
    out = []
    for tb in tables(t):
        m = re.match(r"^(\d)\. (\w+) \((\d+)", tb["heading"])
        if not m:
            continue
        cat = m.group(2).lower()
        default_attr = None
        mm = re.search(r"attribute (?:default )?(\w+)", tb["heading"])
        if mm:
            default_attr = mm.group(1)
        for r in tb["rows"]:
            rid = ticks(r["id"])[0]
            if cat == "legend":
                rcat = r["Cat"].lower()
                reads = r["Reads"]
                adds = r["Adds / Changes"]
                attr_req = r["Attr req"]
                attrs = re.findall(r"(Weight|Wit|Flick|Heart) (\d+)", attr_req)
                attr = attrs[0][0] if attrs else None
                ink = 3
                eff = r["Effect"]
                price = r["Price"]
                needs = "-"
            elif cat == "trigger":
                rcat = "trigger"
                reads = r["Reads (Energy gain)"]
                adds = r["Adds"]
                attr = r["Attr"]
                attr_req = None
                ink = int(r["Ink"])
                eff = "Energy from " + strip_md(reads)
                price = "skill becomes triggered (20% less; never raises triggers; 1 s min interval)"
                needs = r["Needs"]
            else:
                rcat = cat
                reads = r["Reads"]
                adds = r["Adds / Changes"]
                attr = r["Attr"]
                attr_req = None
                ink = int(r["Ink"])
                eff = next(v for k, v in r.items() if k.startswith("Effect"))
                price = r["Price"]
                needs = r["Needs"]
            cons = [h for h in ticks(reads) if h in hook_ids]
            prod = [h for h in ticks(adds) if h in hook_ids]
            any_state = "any enemy state" in reads
            out.append({
                "id": rid, "name": r["Name"], "category": rcat, "legend": cat == "legend", "needs": strip_md(needs),
                "needs_tags": [w for w in dict.fromkeys(re.findall(r"[a-z_]+", strip_md(needs).split("; kit")[0]))
                               if w in NEED_WORDS],
                "needs_kit": (re.search(r"kit (\w+)", strip_md(needs)) or [None, None])[1],
                "reads_raw": strip_md(reads), "adds_raw": strip_md(adds), "consumes": cons, "produces": prod,
                "consumes_any_state": any_state, "effect": strip_md(eff), "price": strip_md(price), "ink": ink,
                "attr": attr, "axis": ATTR_TO_AXIS.get(attr), "attr_req": attr_req,
                "tiers": "I: none / II: 15 %s / III: 35 %s" % (attr, attr) if cat != "legend" else attr_req,
            })
    if len(out) != 61:
        note("runes: expected 61, parsed %d" % len(out))
    subset_line = [l for l in t.splitlines() if l.startswith("Phase 1 subset")]
    sub_text = t[t.find("Phase 1 subset"):]
    subset = re.findall(r"`([a-z_]+)`", sub_text.split("Every subset")[0])
    for r in out:
        r["phase1"] = r["id"] in subset
        r["group"] = "legend" if r["legend"] else r["category"]
    return {"runes": out, "phase1_subset": subset, "md": {"rules": section(t, r"^0\. Rules"),
                                                         "summary": section(t, r"^9\. Summary")}}


# ---------------------------------------------------------------- tree
REGIONS = [
    # id, name, kind, axes, doc heading prefix
    ("might", "Might", "axis", ["might"], "3.1"),
    ("arcana", "Arcana", "axis", ["arcana"], "3.2"),
    ("spirit", "Spirit", "axis", ["spirit"], "3.3"),
    ("grace", "Grace", "axis", ["grace"], "3.4"),
    ("runed_steel", "Runed Steel", "rim", ["might", "arcana"], "4.1"),
    ("slow_ink", "Slow Ink", "rim", ["arcana", "spirit"], "4.2"),
    ("wayfarer", "Wayfarer", "rim", ["spirit", "grace"], "4.3"),
    ("hunt", "Hunt", "rim", ["grace", "might"], "4.4"),
    ("bastion", "Bastion Bridge", "bridge", ["might", "spirit"], "4.5"),
    ("prism", "Prism Bridge", "bridge", ["arcana", "grace"], "4.6"),
    ("still_pool", "Still Pool", "centre", ["might", "arcana", "spirit", "grace"], "5."),
]
NEIGH = {"might": ["arcana", "grace"], "arcana": ["might", "spirit"], "spirit": ["arcana", "grace"], "grace": ["spirit", "might"]}
OPP = {"might": "spirit", "spirit": "might", "arcana": "grace", "grace": "arcana"}


def path_cost(region, card_axis):
    """Design-estimate path costs, design_v3 §2.3 / phase1_tree §1 (from the card's start to the region's first payoff)."""
    rid, _, kind, axes, _ = region
    if kind == "axis":
        if rid == card_axis:
            return 5, "own core"
        if rid == OPP[card_axis]:
            return 18, "opposite core"
        return 17, "adjacent foreign core"
    if kind == "rim":
        return (10, "adjacent hybrid (entry; Confluence 13)") if card_axis in axes else (22, "far hybrid")
    if kind == "bridge":
        return (7, "own bridge entry") if card_axis in axes else (13, "other bridge entry (via centre)")
    return 11, "centre"


def parse_keystone_prose(text):
    """`id` Name — gain... New loop: ... blocks in a 'Keystones:' / 'Keystone:' paragraph."""
    out = []
    parts = re.split(r"(?=`[a-z_]+` [A-Z][A-Za-z' ]+ —)", text)
    for p in parts:
        m = re.match(r"`([a-z_]+)` ([A-Z][A-Za-z' ]+?) —\s*(.*)", p, re.S)
        if not m:
            continue
        body = re.sub(r"\s+", " ", m.group(3)).strip()
        body = re.split(r"\s*Socket:", body)[0]
        loop = ""
        lm = re.search(r"New loop:\s*(.*)", body)
        if lm:
            loop = lm.group(1).strip()
            body = body[:lm.start()].strip()
        out.append({"id": m.group(1), "name": m.group(2).strip(), "text": body, "loop": loop})
    return out


def parse_tree(hook_ids):
    t = read("phase1_tree.md")
    tbs = tables(t)
    notables = []
    keystones = []
    for tb in tbs:
        reg = None
        for r in REGIONS:
            if tb["heading"].startswith(r[4]) and (r[4] != "5." or "Still Pool" in tb["heading"]):
                reg = r
        if reg is None:
            continue
        if "Cluster" in tb["header"]:
            for r in tb["rows"]:
                nid = ticks(r["id"])[0]
                name = strip_md(r["Name"])
                conf = "(Confluence)" in name
                notables.append({
                    "id": nid, "name": name.replace(" (Confluence)", ""), "confluence": conf, "region": reg[0],
                    "cluster": r["Cluster"], "role": r["Role"], "consumes": [h for h in ticks(r["Consumes"]) if h in hook_ids],
                    "produces": [h for h in ticks(r["Produces"]) if h in hook_ids], "grip": r.get("Grip", "-"),
                    "effect": strip_md(r["Effect"]),
                })
        elif "Gain" in tb["header"]:
            for r in tb["rows"]:
                keystones.append({"id": ticks(r["id"])[0], "name": strip_md(r["Name"]), "region": reg[0],
                                  "text": strip_md(r["Gain"]), "price": strip_md(r["Price"]),
                                  "loop": strip_md(r.get("New loop", r.get("New loop it creates", "")))})
    # prose keystones in 4.x
    for reg in REGIONS[4:10]:
        sec = section(t, "^" + re.escape(reg[4]) + " ")
        idx = sec.find("Keystone")
        if idx < 0:
            note("tree: no keystone prose in " + reg[1])
            continue
        for k in parse_keystone_prose(sec[idx:]):
            k["region"] = reg[0]
            k["price"] = ""
            keystones.append(k)
    for k in keystones:
        k["hooks"] = [h for h in ticks(k["loop"] + " " + k["text"]) if h in hook_ids]
        k["hooks"] = list(dict.fromkeys(k["hooks"]))
        # first hook in the loop text = the input, the rest = what it creates (approximation, see notes)
        segs = [x for x in k["loop"].replace("`", "").split("->")] if "->" in k["loop"] else []
        first = [h for h in re.findall(r"[a-z_]+", segs[0]) if h in hook_ids] if segs else []
        rest = [h for sg in segs[1:] for h in re.findall(r"[a-z_]+", sg) if h in hook_ids]
        k["consumes"] = first[-1:]
        k["produces"] = [h for h in dict.fromkeys(rest) if h not in k["consumes"]]
    note("tree: keystone hooks are read from each keystone's 'New loop' prose (first hook = input, the rest = output); "
         "the docs do not give keystones consumes/produces columns. Prices of the 8 hybrid/bridge keystones are inside their text.")
    sockets = []
    for m in re.finditer(r"Sockets?:\s*((?:`[a-z_]+`(?: \([^)]*\))?[,.]?\s*)+)", t):
        for sid in re.findall(r"`([a-z_]+)`(?: \(([^)]*)\))?", m.group(1)):
            sockets.append({"id": sid[0], "where": sid[1]})
    size = []
    for tb in tbs:
        if tb["heading"].startswith("1. Size"):
            size = [dict(r) for r in tb["rows"]]
    weapon_cov = []
    for tb in tbs:
        if tb["heading"].startswith("7. Weapon coverage"):
            weapon_cov = [dict(r) for r in tb["rows"]]
    inkstones = []
    for tb in tbs:
        if tb["heading"].startswith("8. Inkstones"):
            inkstones = [{"id": ticks(r["id"])[0], "name": r["Name"], "transform": strip_md(r["Transform"]),
                          "example": strip_md(r["Example"])} for r in tb["rows"]]
    attr_per_node = []
    for tb in tbs:
        if tb["heading"].startswith("0. Rules"):
            attr_per_node = [dict(r) for r in tb["rows"]]
    counts_nodes = {"Small": None}
    regions = []
    for reg in REGIONS:
        rid, name, kind, axes, pref = reg
        cl = []
        for n in notables:
            if n["region"] == rid and n["cluster"] not in cl:
                cl.append(n["cluster"])
        sec = section(t, "^" + re.escape(pref) + " ") if pref != "5." else section(t, r"^5\. Still Pool")
        head = sec.splitlines()[0] if sec else name
        intro = ""
        for line in sec.splitlines()[1:]:
            if line.startswith("|"):
                break
            intro += line + " "
        regions.append({
            "id": rid, "name": name, "kind": kind, "axes": axes, "heading": head.lstrip("# ").strip(),
            "intro": intro.strip(), "clusters": cl,
            "cost": {a["card"]: {"points": path_cost(reg, a["id"])[0], "why": path_cost(reg, a["id"])[1]} for a in AXES},
            "sockets": [s for s in sockets if s["id"].startswith(rid.split("_")[0]) or (rid == "still_pool" and s["id"].startswith("pool"))],
        })
    if len(sockets) != 12:
        note("tree: expected 12 sockets, parsed %d" % len(sockets))
    if len(notables) != 96:
        note("tree: expected 96 notables, parsed %d" % len(notables))
    if len(keystones) != 25:
        note("tree: expected 25 keystones, parsed %d" % len(keystones))
    return {"regions": regions, "notables": notables, "keystones": keystones, "sockets": sockets, "size": size,
            "weapon_coverage": weapon_cov, "inkstones": inkstones, "attr_per_node": attr_per_node,
            "md": {"rules": section(t, r"^0\. Rules"), "smalls": section(t, r"^2\. Small-node"),
                   "counts": section(t, r"^6\. Counts"), "slice": section(t, r"^9\. Phase 1 slice"),
                   "confluence_rule": section(t, r"^4\. Hybrid").split("\n\n")[1] if "\n\n" in section(t, r"^4\. Hybrid") else ""}}


# ---------------------------------------------------------------- engines
CARD_IDS = {"Gravestroke": "gravestroke", "Inkwright": "inkwright", "Vowkeeper": "vowkeeper", "Swiftquill": "swiftquill"}


def parse_engines():
    t = read("phase1_engines.md")
    summary = {}
    for tb in tables(t):
        if tb["heading"].startswith("2. Summary"):
            for r in tb["rows"]:
                summary[r["#"]] = r
    out = []
    for m in re.finditer(r"### (E\d\d) (.+?)\n(.*?)(?=\n### |\n## )", t, re.S):
        eid, name, body = m.group(1), m.group(2).strip(), m.group(3)

        def field(label):
            mm = re.search(r"\*\*" + re.escape(label) + r":\*\*\s*(.*?)(?=\s*\||\n|$)", body)
            return mm.group(1).strip() if mm else ""
        loop_line = re.search(r"\*\*Loop:\*\*\s*(.*)", body).group(1)
        steps = []
        for seg in loop_line.split(") -> "):
            s = re.match(r"\s*(.+?) \(`([a-z_]+)` -> `([a-z_]+)`", seg)
            if s:
                steps.append({"piece": s.group(1).strip(), "in": s.group(2), "out": s.group(3)})
        n_arrows = loop_line.count("` -> `")
        if n_arrows != len(steps):
            note("engines: %s parsed %d of %d loop steps" % (eid, len(steps), n_arrows))
        cost = re.search(r"G / I / V / S:\*\*\s*([\d /]+);\s*band 3 at cap 30:\s*([\d /]+)", body)
        c50 = [int(x) for x in cost.group(1).split("/")] if cost else []
        c30 = [int(x) for x in cost.group(2).split("/")] if cost else []
        last = [l for l in body.strip().splitlines() if l.startswith("- ") and "**" not in l]
        span = field("Axis span")
        sm = summary.get(eid, {})
        axes = [AXIS_LETTER[x] for x in re.findall(r"[MASG]", sm.get("Axes", ""))]
        out.append({
            "id": eid, "name": name, "home": CARD_IDS.get(field("Home card"), field("Home card")), "weapon": field("Weapon"),
            "span": span, "axes": axes, "kind": sm.get("Kind", ""),
            "skills": [x.strip() for x in field("Skills").split(",")],
            "runes": [x.strip() for x in field("Runes").split(",")],
            "nodes": [x.strip() for x in field("Key nodes").split(",")],
            "loop": steps, "loop_raw": loop_line.strip(), "cost50": c50, "cost30": c30, "judged_in": field("Judged in"),
            "note": last[0][2:].strip() if last else "",
        })
        out[-1]["hooks"] = list(dict.fromkeys([x["in"] for x in steps] + [x["out"] for x in steps]))
        if not steps:
            note("engines: %s loop did not parse" % eid)
    if len(out) != 40:
        note("engines: expected 40, parsed %d" % len(out))
    return {"engines": out, "md": {"targets": section(t, r"^1\. Targets"), "estimator": section(t, r"^4\. Estimator"),
                                   "test": section(t, r"^5\. Automated")}}


# ---------------------------------------------------------------- weapons
WEAPONS = [
    # id, name, th, grammar 6.3 row name, skills §3 row, tree §7 row, family id, status
    ("blade", "Sword & shield", "ดาบ+โล่", "Sword & shield", "Sword & shield", "Sword & shield"),
    ("greatsword", "Greatsword", "ดาบใหญ่", "Greatsword", "Greatsword", "Greatsword"),
    ("longbow", "Longbow", "ธนู", "Longbow", "Longbow", "Longbow"),
    ("magic", "Staff", "คทา", "Staff", "Staff", "Staff"),
    ("dagger", "Dagger", "มีดสั้น", "Dagger", "Dagger", "Dagger"),
    ("spear", "Spear", "หอก", "Spear", "Spear", "Spear"),
    ("hammer", "Hammer", "ค้อน", "Hammer", "Hammer", "Hammer"),
    ("tome", "Tome / orb", "ตำรา/ลูกแก้ว", "Tome / orb", "Tome / orb", "Tome / orb"),
]


def build_weapons(grammar, skills, tree, kits):
    out = []
    for wid, name, th, greq, scov, tcov in WEAPONS:
        req = next((r for r in grammar["weapon_req"] if r["Weapon"] == greq), {})
        cov = next((r for r in skills["coverage"] if r["Weapon"] == scov), {})
        tc = next((r for r in tree["weapon_coverage"] if r["Weapon"] == tcov), {})
        kt = next((k for k in skills["kit_tags"] if f"`{wid}`" in k["weapon"]), {})
        tags = kt.get("tags", [])
        usable = [s["id"] for s in skills["skills"] if s["requires"] == "none" or s["requires"] == "weapon" or s["requires"] in tags]
        attrs = [a.strip() for a in req.get("Attribute(s)", "").split("+")]
        is_focus = "focus" in tags
        out.append({
            "id": wid, "name": name, "th": th, "kit_tags": tags, "status": kt.get("status", ""),
            "implemented": wid in kits.get("families", {}),
            "set": "magic (MATK / MPEN)" if is_focus else "physical (ATK / PEN)",
            "attrs": attrs, "axes": [ATTR_TO_AXIS.get(a) for a in attrs],
            "req": {"band1": req.get("Band 1"), "band2": req.get("Band 2"), "band3": req.get("Band 3"), "band4": req.get("Band 4")},
            "why": req.get("Why", ""),
            "skills_weapon": strip_md(cov.get("Weapon attacks total", "")), "skills_total": cov.get("Total usable", ""),
            "skills_usable_count": len(usable), "skills_usable": usable,
            "grips": {"might": tc.get("Might"), "arcana": tc.get("Arcana"), "spirit": tc.get("Spirit"), "grace": tc.get("Grace")},
            "hybrid_grips": tc.get("Hybrid/bridge grip smalls", ""),
        })
        if str(len(usable)) != str(cov.get("Total usable", "")).strip():
            note("weapons: %s usable skills computed %d vs doc table %s" % (name, len(usable), cov.get("Total usable")))
    return out


# ---------------------------------------------------------------- stats / monsters
def _points(pts, after, level):
    if level <= pts[0][0]:
        return pts[0][1]
    for (a, va), (b, vb) in zip(pts, pts[1:]):
        if level <= b:
            return va + (vb - va) * (level - a) / (b - a)
    return pts[-1][1] + after * (level - pts[-1][0])


def monster_profile(d, mid):
    """Mirror of logic/build/stat_tables.gd profile() (curve v3, Boss 2026-12-09)."""
    mon = d["monsters"][mid]
    fam = d["families"][mon["family"]]
    rank = d["ranks"][mon["rank"]]
    band = d["bands"][fam["band"]]
    c = d["curve"]
    lv = band["level"]
    df = c["def_lv1"] + c["def_per_level"] * (lv - 1)
    guard = _points(c["guard_points"], c["guard_per_level_after"], lv)
    base = {"def": df, "mdef": df, "crit_guard": guard, "crit_resist": guard * c["resist_mul"],
            "damage_reduction": _points(c["reduction_points"], c["reduction_per_level_after"], lv),
            "status_resist": band["status_resist"]}
    out = {"id": mid, "family": mon["family"], "rank": mon["rank"], "band": fam["band"], "favours": mon.get("favours", ""),
           "note": mon.get("note", "")}
    for st, v in base.items():
        k = "mul_" + st
        a = "add_" + st
        out[st] = round(max(0, v * fam.get(k, 1.0) * rank.get(k, 1.0) * mon.get(k, 1.0)
                            + fam.get(a, 0) + rank.get(a, 0) + mon.get(a, 0)), 2)
    er = _points(c["element_resist_points"], c["element_resist_per_level_after"], lv)
    er *= fam.get("mul_element_resist", 1.0) * rank.get("mul_element_resist", 1.0) * mon.get("mul_element_resist", 1.0)
    out["element_resist"] = {el: round(er + fam.get("element_resist", {}).get(el, 0) + mon.get("element_resist", {}).get(el, 0), 2)
                             for el in ("neutral", "fire", "frost", "storm", "blight")}
    return out


def parse_stats():
    t = read("stats_items_monsters.md")
    tbs = tables(t)
    balance = []
    boss_doc = []
    item_doc = []
    crit_bands = []
    mvp = []
    for tb in tbs:
        h = tb["header"]
        if h[:2] in (["Target", "crit (chance)"], ["Target", "physical pierce"]):
            balance = [dict(r) for r in tb["rows"]]
        elif h[:2] == ["Boss", "DEF"]:
            boss_doc = [dict(r) for r in tb["rows"]]
        elif h[:2] == ["Stat", "Main b1 / b2 / b3 / b4"]:
            item_doc = [dict(r) for r in tb["rows"]]
        elif h[:2] == ["Band", "Mains 3 x"]:
            crit_bands = [dict(r) for r in tb["rows"]]
        elif h[:2] == ["Band", "Boss vs tank (crit %)"]:
            mvp = [dict(r) for r in tb["rows"]]
    md = load_json("monster_defense.json")
    items = load_json("item_stats.json")
    rules = load_json("rules.json")
    profiles = [monster_profile(md, m) for m in md["monsters"]]
    return {
        "rules": rules["damage"], "skill_rules": rules["skills"], "item_stats": items, "monster_data": md,
        "profiles": profiles, "balance": balance, "boss_doc": boss_doc, "item_doc": item_doc, "crit_bands": crit_bands,
        "monsters_vs_players": mvp,
        "md": {"formula": section(t, r"^1\. The formula"), "vocab": section(t, r"^2\. Stat vocabulary"),
               "items": section(t, r"^3\. Items"), "monsters": section(t, r"^4\. Monster"),
               "balance": section(t, r"^5\. Balance"), "open": section(t, r"^6\. Open questions")},
    }


# ---------------------------------------------------------------- decisions
def parse_decisions():
    v3 = read("design_v3.md")
    plan = read("phase1_plan.md")
    stats = read("stats_items_monsters.md")
    gram = read("phase1_connection_grammar.md")
    out = {
        "log": section(v3, r"^Boss decision log"),
        "v31": section(v3, r"^v3\.1 changes"),
        "damage_v2": section(v3, r"^Damage model v2"),
        "v3_open": section(v3, r"^12\. Decisions for Boss"),
        "plan_open": section(plan, r"^8\. Open questions"),
        "stats_open": section(stats, r"^6\. Open questions"),
        "attributes": section(gram, r"^6\.1 The four attributes"),
        "plan_scope": section(plan, r"^1\. Prototype scope"),
        "plan_changes": section(plan, r"^3\. Code/data changes"),
        "plan_summary_th": section(plan, r"^สรุปสำหรับ Boss"),
        "v3_summary_th": section(v3, r"^สรุปสำหรับ Boss"),
    }
    # every dated Boss line across the eight docs, for the timeline
    stamps = []
    for name in ["design_v3.md", "phase1_connection_grammar.md", "phase1_skills.md", "phase1_runes.md", "phase1_tree.md",
                 "phase1_engines.md", "phase1_plan.md", "stats_items_monsters.md"]:
        for i, line in enumerate(read(name).splitlines()):
            if re.search(r"Boss[^.]{0,20}20\d\d-\d\d-\d\d|Boss \d\d\d\d-\d\d-\d\d|decided 20\d\d", line):
                stamps.append({"doc": name, "line": i + 1, "text": line.strip()[:400]})
    out["stamps"] = stamps
    return out


# ---------------------------------------------------------------- implemented now (data/build)
def implemented():
    out = {name: load_json(name + ".json") for name in ["cards", "kits", "skills", "runes", "tags", "rules"]}
    out["tree"] = load_json("tree_test.json")  # the full tree is catalog.tree.real; keep this small
    return out


def real_tree():
    """The generated 543-node tree (data/build/tree.json) in a compact shape for the Tree tab: nodes with position,
    type, region, attributes, effect lines and hooks; edges; regions; the measured path-cost table."""
    t = load_json("tree.json")
    nodes = []
    for nid, n in t["nodes"].items():
        row = {"id": nid, "k": n["kind"], "n": n["name"], "r": n["region"], "x": n["pos"][0], "y": n["pos"][1]}
        for src, dst in [("cluster", "cl"), ("role", "ro"), ("attributes", "at"), ("text", "tx"), ("consumes", "c"),
                         ("produces", "p"), ("weapons", "w"), ("grip", "g"), ("requires", "rq"), ("price", "pr"),
                         ("loop", "lp"), ("choice", "ch"), ("radius", "rad"), ("axis", "ax"), ("axes", "axs")]:
            if src in n:
                row[dst] = n[src]
        if n.get("mods"):
            row["m"] = [mod_text(m) for m in n["mods"]]
        nodes.append(row)
    kinds = {}
    for n in t["nodes"].values():
        kinds[n["kind"]] = kinds.get(n["kind"], 0) + 1
    return {"nodes": nodes, "edges": t["edges"], "regions": t["regions"], "path_costs": t["meta"]["path_costs"],
            "counts": kinds}


STAT_WORDS = {"damage": "damage", "max_hp": "max HP", "crit_rate": "crit rate", "crit_damage": "crit damage",
              "pen": "PEN", "mpen": "MPEN", "atk": "ATK", "matk": "MATK", "def": "DEF", "mdef": "MDEF"}


def mod_text(m):
    st = m["stat"]
    if st in ("stat_as", "gain_as", "convert"):
        base = "%d%% of %s %s %s" % (round(m["value"] * 100), m.get("from", "other"),
                                    {"stat_as": "counts as", "gain_as": "gained as", "convert": "converted to"}[st], m["to"])
    else:
        word = STAT_WORDS.get(st, st.replace("_", " "))
        if m.get("type"):
            word = "%s %s" % (m["type"], word)
        k = m.get("kind")
        v = m["value"]
        if k == "add":
            base = "%+g %s" % (v, word)
        elif k == "increased":
            base = "%+g%% %s" % (round(v * 100, 1), word)
        else:
            base = "%g%% %s %s" % (abs(round(v * 100, 1)), "more" if v >= 0 else "less", word)
    cond = []
    if m.get("tags"):
        cond.append("with " + " + ".join(m["tags"]))
    if m.get("not_tags"):
        cond.append("not " + "/".join(m["not_tags"]))
    if m.get("against"):
        cond.append("vs " + "/".join(m["against"]))
    if m.get("while"):
        cond.append("while " + "/".join(m["while"]))
    if m.get("kit"):
        cond.append("wielding " + "/".join(m["kit"]))
    return base + (" (" + ", ".join(cond) + ")" if cond else "")


# ---------------------------------------------------------------- hook index
def hook_index(hooks, skills, runes, tree, engines):
    idx = {h["id"]: {"producers": [], "consumers": [], "engines": []} for h in hooks}

    def add(hid, side, piece):
        if hid in idx:
            idx[hid][side].append(piece)
        else:
            note("hook index: unknown hook `%s` on %s" % (hid, piece["id"]))
    for s in skills:
        for h in s["consumes"]:
            add(h, "consumers", {"layer": "skill", "id": s["id"], "name": s["name"], "axis": (s["req_attr"] or {}).get("axis") or "none"})
        for h in s["produces"]:
            add(h, "producers", {"layer": "skill", "id": s["id"], "name": s["name"], "axis": (s["req_attr"] or {}).get("axis") or "none"})
    for r in runes:
        cons = list(r["consumes"])
        if r["consumes_any_state"]:
            cons += [h["id"] for h in hooks if h["kind"] == "enemy_state"]
        for h in cons:
            add(h, "consumers", {"layer": "rune", "id": r["id"], "name": r["name"], "axis": r["axis"] or "none"})
        for h in r["produces"]:
            add(h, "producers", {"layer": "rune", "id": r["id"], "name": r["name"], "axis": r["axis"] or "none"})
    regax = {rg["id"]: rg["axes"] for rg in tree["regions"]}
    for n in tree["notables"] + tree["keystones"]:
        layer = "keystone" if n in tree["keystones"] else "node"
        ax = regax[n["region"]]
        axis = ax[0] if len(ax) == 1 else "/".join(ax) if len(ax) == 2 else "centre"
        for h in n["consumes"]:
            add(h, "consumers", {"layer": layer, "id": n["id"], "name": n["name"], "axis": axis, "region": n["region"]})
        for h in n["produces"]:
            add(h, "producers", {"layer": layer, "id": n["id"], "name": n["name"], "axis": axis, "region": n["region"]})
    for e in engines:
        for hid in dict.fromkeys([s["in"] for s in e["loop"]] + [s["out"] for s in e["loop"]]):
            if hid in idx:
                idx[hid]["engines"].append(e["id"])
    return idx


# ---------------------------------------------------------------- real data first: status per row
def scalar_rows(d, keep=None):
    """{id: {...}} -> [{id, <first-level scalar or short-list fields>}] for generic tables."""
    rows = []
    for k, v in d.items():
        if k.startswith("_") or not isinstance(v, dict):
            continue
        r = {"id": k}
        for f, x in v.items():
            if f.startswith("_") or (keep and f not in keep):
                continue
            if isinstance(x, (str, int, float, bool)):
                r[f] = x
            elif isinstance(x, list) and all(isinstance(y, (str, int, float)) for y in x) and len(x) <= 8:
                r[f] = ", ".join(str(y) for y in x)
        rows.append(r)
    return rows


def data_json(rel):
    p = ROOT / "data" / rel
    return json.loads(p.read_text(encoding="utf-8")) if p.exists() else None


# design rune id -> Phase 0 data id (same rune, different id)
RUNE_ALIASES = {"on_crit": "spark_on_crit"}


def mark_status(skills, runes, weapons, impl):
    ds = impl["skills"]["skills"]
    dr = impl["runes"]["runes"]
    for s in skills:
        s["status"] = "data" if s["id"] in ds else "design"
        s["data_id"] = s["id"] if s["id"] in ds else None
    for r in runes:
        did = RUNE_ALIASES.get(r["id"], r["id"])
        r["status"] = "data" if did in dr else "design"
        r["data_id"] = did if did in dr else None
    for w in weapons:
        w["status"] = "data" if w["implemented"] else "design"
    design_s = {s["id"] for s in skills}
    design_r = {RUNE_ALIASES.get(r["id"], r["id"]) for r in runes}
    extra_s = [{"id": k, "name": v["name"], "requires": v["requires"], "tags": v["tags"],
                "delivery": v["delivery"]["type"], "cooldown": v.get("cooldown"),
                "elements": [e for e in v.get("payload", {}).get("split", {"-": 1})] or ["-"],
                "power": v.get("payload", {}).get("power")}
               for k, v in ds.items() if k not in design_s]
    extra_r = [{"id": k, "name": v["name"], "category": v["category"], "ink": v["ink"],
                "needs": ", ".join(v.get("needs_any", []) + v.get("needs_all", []))}
               for k, v in dr.items() if k not in design_r]
    return {"data_only_skills": extra_s, "data_only_runes": extra_r}


def future_datasets():
    """Rows for the planned sections, straight from game data (shown as coming-soon tiles with counts until a
    section's status in sections.json is set to live)."""
    out = {}
    cat = data_json("items/catalog.json") or {}
    out["items"] = scalar_rows(cat.get("items", {}))
    combat = data_json("combat/combat.json") or {}
    out["monsters"] = scalar_rows(combat.get("enemies", {}))
    zones = data_json("world/zones.json") or {}
    z = zones.get("zones", {})
    out["zones"] = scalar_rows(z) if isinstance(z, dict) else [x for x in z if isinstance(x, dict)]
    out["maps"] = [{"id": p.stem} for p in sorted((ROOT / "data" / "maps").glob("*.json")) if p.stem != "index"]
    eff = data_json("combat/effects.json") or {}
    out["statuses"] = scalar_rows(eff.get("effects", {}))
    audio = data_json("audio/audio.json") or {}
    cues = audio.get("cues", {})
    out["audio"] = scalar_rows(cues) if isinstance(cues, dict) else []
    vfx = data_json("combat/vfx.json") or {}
    mvfx = data_json("combat/monster_vfx.json") or {}
    out["vfx"] = [{"id": k, "kind": "skill colour", "value": json.dumps(v)[:80]} for k, v in vfx.get("skill_colors", {}).items()] +         [dict({"id": k, "kind": "monster vfx"}, **{f: x for f, x in v.items() if isinstance(x, (str, int, float))})
         for k, v in mvfx.get("effects", {}).items() if isinstance(v, dict)]
    return out


ICON_DIR = Path(__file__).resolve().parent / "img" / "icons"
RUNE_DATA_ALIAS = {"spark_on_crit": "on_crit"}


def attach_icons(skills, runes):
    """Link each skill/rune row to its review icon (tools/ui/studio_icons.py output). Rows without one get
    icon = {"missing": true, "frame": ...} and the page draws a placeholder frame."""
    man_path = ICON_DIR / "manifest.json"
    man = json.loads(man_path.read_text(encoding="utf-8")) if man_path.exists() else {"skills": {}, "runes": {}, "tiers": {}}
    def frame_of_skill(s):   # same rule as the icon system: frame by damage set
        return {"physical": "attack", "adaptive": "attack", "magic": "spell", "both": "dual"}.get(s.get("set"), "utility")
    have = 0
    for kind, rows in (("skills", skills), ("runes", runes)):
        for r in rows:
            e = man[kind].get(r["id"]) or man[kind].get(RUNE_DATA_ALIAS.get(r["id"], ""))
            if e and e.get("files"):
                r["icon"] = {"files": e["files"], "frame": e.get("frame"), "status": man.get("status", "review")}
                have += 1
            else:
                fr = frame_of_skill(r) if kind == "skills" else ("legend" if r.get("legend") else r.get("category"))
                r["icon"] = {"missing": True, "frame": fr}
    note("icons: %d of %d skill/rune rows have a review icon (tools/game_studio/img/icons, not approved for the game)"
         % (have, len(skills) + len(runes)))
    return {"status": man.get("status", "review"), "status_th": man.get("status_th", ""), "tiers": man.get("tiers", {}),
            "bytes": man.get("bytes", 0), "count": have, "palette": man.get("palette", {})}


LAB_IN = ROOT / "build" / "build_lab" / "results.json"
LAB_OUT = Path(__file__).resolve().parent / "build_lab.json"


def _round_grid(g):
    """The 3 x 2 build grid (attack x edge) of the lab report, numbers rounded."""
    if not g:
        return None
    out = {"cells": g.get("cells", []), "base": g.get("base", ""), "note": g.get("note", ""), "scenarios": {}}
    for s, sc in g.get("scenarios", {}).items():
        row = {"kind": sc.get("kind"), "cells": {}}
        if "of" in sc:
            row["of"] = sc["of"]
        for c, x in sc.get("cells", {}).items():
            row["cells"][c] = {k: (round(v, 3) if isinstance(v, float) else v) for k, v in x.items() if k != "by_card"}
            if x.get("by_card"):
                row["cells"][c]["by_card"] = {k: round(v, 3) for k, v in x["by_card"].items()}
        if sc.get("undercapped_keen"):
            u = sc["undercapped_keen"]
            row["undercapped_keen"] = {k: (round(v, 3) if isinstance(v, float) else v) for k, v in u.items() if k != "by_card"}
        out["scenarios"][s] = row
    return out


def build_lab_snapshot():
    """Build Lab section: a compact copy of the latest tools/balance/build_lab.gd results (build/ is gitignored, so the
    studio reads this committed snapshot). Keeps per-build rows (DPS, TTK, taken, win, loop, damage by source, hooks,
    triggers, casts, piece links) and the summary blocks. Skipped (old snapshot kept) when no lab run exists."""
    if not LAB_IN.exists():
        note("build lab: no build/build_lab/results.json yet (run tools/balance/build_lab.gd); kept the old snapshot")
        return
    rep = json.loads(LAB_IN.read_text(encoding="utf-8"))
    builds = json.loads((DATA / "sim_builds.json").read_text(encoding="utf-8"))
    keep = ["id", "scenario", "kind", "ref", "attack", "edge", "engine", "name", "card", "weapon", "gear", "axes", "axis_kind", "intended",
            "seeds", "wins", "win_rate", "ttk", "taken", "deaths", "damage", "squad_damage", "share", "dps", "dps_ratio",
            "loop_rate", "loop_steps", "by_source", "produced", "consumed", "triggers", "casts", "trigger_rejected"]
    rows = []
    for r in rep["rows"]:
        row = {k: r.get(k) for k in keep}
        row["links"] = {k: v for k, v in r.get("links", {}).items() if not k.endswith(">cast") or k.startswith("rune")}
        for k in ["dps", "ttk", "taken", "damage", "squad_damage", "share", "dps_ratio", "win_rate", "loop_rate"]:
            if isinstance(row.get(k), float):
                row[k] = round(row[k], 3)
        for k in ["by_source", "produced", "consumed", "triggers", "casts", "loop_steps", "links"]:
            row[k] = {a: round(b, 2) for a, b in (row.get(k) or {}).items()}
        rows.append(row)
    snap = {"generated_by": "tools/game_studio/extract.py from build/build_lab/results.json (tools/balance/build_lab.gd)",
            "command": rep.get("command", ""), "runtime_ms": rep.get("runtime_ms"), "fights": rep.get("fights"),
            "seeds": rep.get("seeds"), "engine_seeds": rep.get("engine_seeds"), "scenarios": rep.get("scenarios"),
            "outliers": rep.get("outliers"), "engines": rep.get("engines"), "axis": rep.get("axis"), "grid": _round_grid(rep.get("grid")),
            "cross": rep.get("cross"), "ref_seeds": rep.get("ref_seeds"),
            "hooks": rep.get("hooks"), "approx": rep.get("approx"), "unmet": rep.get("unmet"),
            "build_ids": builds.get("order", []), "loops": {k: v.get("loop", []) for k, v in builds["builds"].items()},
            "trees": {k: len(v.get("tree", [])) for k, v in builds["builds"].items()},
            "skills": {k: v.get("skills", []) for k, v in builds["builds"].items()}, "rows": rows}
    LAB_OUT.write_text(json.dumps(snap, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print("wrote", LAB_OUT, "rows", len(rows))


def main():
    if "--lab" in sys.argv:
        build_lab_snapshot()
        return 0
    build_lab_snapshot()
    grammar = parse_grammar()
    hook_ids = {h["id"] for h in grammar["hooks"]}
    skills = parse_skills()
    runes = parse_runes(hook_ids)
    tree = parse_tree(hook_ids)
    engines = parse_engines()
    kits = load_json("kits.json")
    weapons = build_weapons(grammar, skills, tree, kits)
    stats = parse_stats()
    decisions = parse_decisions()
    v3 = read("design_v3.md")
    cards = []
    for tb in tables(v3):
        if tb["heading"].startswith("1.2 The four cards"):
            for r in tb["rows"]:
                cid = ticks(r["Card (id)"])[0]
                cards.append({"id": cid, "name": strip_md(r["Card (id)"]).split(" ")[0], "start": r["Start"],
                              "default_weapon": r["Default weapon"], "flavour": r["One-line flavour"],
                              "leads_to": r["Start area leads to"],
                              "axis": next(a["id"] for a in AXES if a["card"] == cid)})
    impl = implemented()
    extra = mark_status(skills["skills"], runes["runes"], weapons, impl)
    tree["real"] = real_tree()
    real_ids = {n["id"] for n in tree["real"]["nodes"]}
    for n in tree["notables"] + tree["keystones"]:
        n["status"] = "data" if n["id"] in real_ids else "design"
    missing = [n["id"] for n in tree["notables"] + tree["keystones"] if n["id"] not in real_ids]
    if missing:
        note("tree: design pieces missing from data/build/tree.json: " + ", ".join(missing))
    note("runes: design `on_crit` (Spark on Crit) = data `spark_on_crit`; data `split_shot` has no design row (design uses Volley).")
    idx = hook_index(grammar["hooks"], skills["skills"], runes["runes"], tree, engines["engines"])
    icons = attach_icons(skills["skills"], runes["runes"])
    counts = {
        "skills": len(skills["skills"]), "runes": len(runes["runes"]), "hooks": len(grammar["hooks"]),
        "engines": len(engines["engines"]), "keystones": len(tree["keystones"]), "notables": len(tree["notables"]),
        "confluences": sum(1 for n in tree["notables"] if n["confluence"]),
        "clusters": sum(len(r["clusters"]) for r in tree["regions"]), "weapons": len(weapons), "cards": len(cards),
        "conversions": len(grammar["conversions"]),
    }
    expected = {"skills": 50, "runes": 61, "hooks": 35, "engines": 40, "keystones": 25, "notables": 96, "confluences": 6,
                "clusters": 35, "weapons": 8, "cards": 4, "conversions": 12}
    for k, v in expected.items():
        if counts[k] != v:
            note("count mismatch: %s = %d, docs say %d" % (k, counts[k], v))
    catalog = {
        "generated_from": ["docs/design/skill_system/" + n for n in [
            "phase1_connection_grammar.md", "phase1_skills.md", "phase1_runes.md", "phase1_tree.md", "phase1_engines.md",
            "phase1_plan.md", "stats_items_monsters.md", "design_v3.md"]] + ["data/build/*.json"],
        "counts": counts, "expected": expected, "axes": AXES, "cards": cards, "grammar": grammar, "skills": skills,
        "runes": runes, "tree": tree, "engines": engines, "weapons": weapons, "stats": stats, "decisions": decisions,
        "hook_index": idx, "icons": icons, "implemented": impl, "data_only": extra, "datasets": future_datasets(), "notes": NOTES,
    }
    OUT.write_text(json.dumps(catalog, ensure_ascii=False, indent=1), encoding="utf-8")
    print("wrote", OUT, "counts", json.dumps(counts))
    for n in NOTES:
        print("NOTE:", n)
    return 0


if __name__ == "__main__":
    sys.exit(main())
