"""Generate the round tree (543 content nodes + the level-gate travel trails, Boss 2026-12-10) (data/build/tree.json) from the hand-authored spec (data/build/tree_spec.json).

    python tools/build_tree/gen_tree.py            # writes data/build/tree.json, prints counts + path-cost table
    python tools/build_tree/gen_tree.py --check    # exit 1 if tree.json differs from a fresh build (CI drift check)

Deterministic: same spec -> byte-identical tree.json (insertion order fixed, no randomness, floats rounded).
Design: docs/design/skill_system/phase1_tree.md (content) and phase1_tree_full.md (how this generator lays it out,
PoE2 principles applied, measured path costs). The generator owns LAYOUT only (wheels, roads, connectors, spines,
centre); every effect line, name, hook and keystone is authored in the spec. Numbers are placeholders.
"""
import json
import math
import sys
from collections import OrderedDict, deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPEC = ROOT / "data" / "build" / "tree_spec.json"
OUT = ROOT / "data" / "build" / "tree.json"

AXES = ["might", "arcana", "spirit", "grace"]
OPP = {"might": "spirit", "spirit": "might", "arcana": "grace", "grace": "arcana"}
RIM_OF = {}  # (axis, side) filled from spec
ROMAN = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV"]
# 18 road/guard smalls per axis region: 8 defence, 6 stat-set, 4 verb (phase1_tree.md §2), interleaved
AXIS_ROAD_PATTERN = ["defence", "stat", "verb", "defence", "stat", "defence", "verb", "stat", "defence",
                     "defence", "stat", "verb", "defence", "stat", "defence", "verb", "stat", "defence"]
RING_R = 30.0
G_STEP = 24.0  # shortest comfortable chain step (tree units) for generated trails (drawing only)


def rad(d):
    return d * math.pi / 180.0


def polar(r, deg):
    return (r * math.cos(rad(deg)), r * math.sin(rad(deg)))


def to_polar(p):
    return (math.hypot(p[0], p[1]), math.degrees(math.atan2(p[1], p[0])))


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def quad(a, c, b, t):
    """Quadratic Bezier a -> b with control c."""
    return (((1 - t) ** 2) * a[0] + 2 * (1 - t) * t * c[0] + t * t * b[0],
            ((1 - t) ** 2) * a[1] + 2 * (1 - t) * t * c[1] + t * t * b[1])


def unit(v):
    n = math.hypot(v[0], v[1]) or 1.0
    return (v[0] / n, v[1] / n)


def seg_cross(p1, p2, p3, p4):
    """Proper intersection of segments p1p2 and p3p4 (shared endpoints do not count)."""
    def o(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    return o(p1, p2, p3) * o(p1, p2, p4) < 0 and o(p3, p4, p1) * o(p3, p4, p2) < 0


def add(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k)


class Tree:
    def __init__(self, spec):
        self.spec = spec
        self.nodes = OrderedDict()
        self.edges = []
        self.edge_set = set()
        self.attr = spec["attributes"]  # axis -> attribute id
        self.av = spec["attr_values"]

    # ---------------------------------------------------------------- primitives
    def node(self, nid, kind, name, region, pos, **f):
        assert nid not in self.nodes, "duplicate node id " + nid
        n = OrderedDict()
        n["kind"] = kind
        n["name"] = name
        n["region"] = region
        for k in ["axis", "axes", "cluster", "role", "attributes", "choice", "mods", "text", "consumes", "produces",
                  "weapons", "grip", "requires", "price", "loop"]:
            if k in f and f[k] not in (None, [], {}, ""):
                n[k] = f[k]
        n["pos"] = [round(pos[0], 1), round(pos[1], 1)]
        r, d = to_polar(pos)
        n["polar"] = [round(r, 1), round(d, 1)]
        self.nodes[nid] = n
        return nid

    def grip_line(self, region):
        """The grip small line of a region (spec grip_lines, Boss 2026-12-09 A/B/C v3), else grip_small_line."""
        return json.loads(json.dumps(self.spec.get("grip_lines", {}).get(region, self.spec["grip_small_line"])))

    def link(self, a, b):
        assert a in self.nodes and b in self.nodes, (a, b)
        key = tuple(sorted([a, b]))
        assert key not in self.edge_set, "repeated edge %s" % (key,)
        self.edge_set.add(key)
        self.edges.append([a, b])

    def pos(self, nid):
        return tuple(self.nodes[nid]["pos"])

    def attrs(self, d):
        return OrderedDict((k, v) for k, v in sorted(d.items()) if v)

    def hooks(self, src):
        return {"consumes": list(src.get("consumes", [])), "produces": list(src.get("produces", []))}

    # ---------------------------------------------------------------- shared pieces
    def ring(self, prefix, centre, face, mirror, names, lines, region, cluster, attributes, axis=None, axes=None,
             radius=RING_R, role="lead_in"):
        """A wheel: 5 lead-in smalls in a cycle m1..m5. m1 faces `face` (a point); mirror flips the walking side."""
        ang0 = math.degrees(math.atan2(face[1] - centre[1], face[0] - centre[0]))
        ids = []
        for k in range(5):
            a = ang0 + mirror * 72.0 * k
            p = add(centre, polar(radius, a))
            nid = "%s_m%d" % (prefix, k + 1)
            self.node(nid, "small", names[k], region, p, axis=axis, axes=axes, cluster=cluster, role=role,
                      attributes=attributes, mods=lines[k % len(lines)])
            ids.append(nid)
        for k in range(5):
            self.link(ids[k], ids[(k + 1) % 5])
        return ids, centre

    def out_of(self, ring_node, centre, dist, spread=0.0):
        """Point `dist` beyond a ring node, away from the wheel centre, rotated by `spread` degrees."""
        p = self.pos(ring_node)
        d = unit((p[0] - centre[0], p[1] - centre[1]))
        a = math.atan2(d[1], d[0]) + rad(spread)
        return add(p, (math.cos(a), math.sin(a)), dist)

    def chain(self, ids_names, a_pos, b_pos, region, ctrl=None, **f):
        """Place a list of (id, name, extra) between two points (exclusive), returns ids."""
        out = []
        n = len(ids_names)
        for i, (nid, name, extra) in enumerate(ids_names):
            t = (i + 1) / (n + 1)
            p = quad(a_pos, ctrl, b_pos, t) if ctrl else lerp(a_pos, b_pos, t)
            ff = dict(f)
            ff.update(extra)
            self.node(nid, ff.pop("kind", "small"), name, region, p, **ff)
            out.append(nid)
        return out

    def route_score(self, a_pos, b_pos, n, ctrl, skip):
        """Edge crossings (x100) + crowding of a would-be chain of n nodes a -> b (drawing only, never costs)."""
        pts = [a_pos] + [quad(a_pos, ctrl, b_pos, (i + 1) / (n + 1)) for i in range(n)] + [b_pos]
        hits = 0
        for e in self.edges:
            if e[0] in skip or e[1] in skip:
                continue
            ea, eb = self.pos(e[0]), self.pos(e[1])
            for p, q in zip(pts, pts[1:]):
                if seg_cross(p, q, ea, eb):
                    hits += 1
        crowd = 0.0
        for p, q in zip(pts, pts[1:]):  # an even, readable chain: no step much shorter than a normal edge
            crowd += max(0.0, G_STEP - math.hypot(q[0] - p[0], q[1] - p[1])) * 4.0
        for q in pts[1:-1]:
            near = min(math.hypot(v["pos"][0] - q[0], v["pos"][1] - q[1]) for v in self.nodes.values())
            crowd += max(0.0, 20.0 - near)
        return hits * 1000 + crowd

    def path(self, ids):
        for a, b in zip(ids, ids[1:]):
            self.link(a, b)

    # ---------------------------------------------------------------- axis regions
    def build_axis(self, ax):
        s = self.spec["axes"][ax]
        A = s["angle"]
        own = self.attr[ax]
        av = self.av
        L = self.spec["layout"]
        G = L["geometry"]
        # start + Threshold: the start sits on the small inner ring next to the Still Pool, facing OUT; the Threshold
        # walks outward (away from the centre and the neighbouring starts) to the hub T3. It is the start's only door.
        st = self.node("start_" + ax, "start", s["start_name"], ax, polar(G["start_r"], A), axis=ax)
        t_ids = []
        for i, r in enumerate([G["start_r"] + G["threshold_step"] * (k + 1) for k in range(3)]):
            t_ids.append(self.node("%s_t%d" % (ax, i + 1), "small", s["threshold_names"][i], ax, polar(r, A), axis=ax,
                                   role="threshold", attributes=self.attrs({own: av["threshold"]}),
                                   mods=self.spec["threshold_lines"][i]))
        self.path([st] + t_ids)
        t3 = t_ids[-1]
        # wheel centres (P1/P2 flank the hub T3; P3/P5 outer flanks; P4 outer centre), all outward of the start
        centres = {k: polar(G[k][0], A + G[k][1]) for k in ("P1", "P2", "P3", "P4", "P5")}
        mirror = {"P1": -1, "P2": 1, "P3": -1, "P4": 1, "P5": 1}
        t3r = to_polar(self.pos(t3))[0]
        face = {"P1": self.pos(t3), "P2": self.pos(t3), "P4": polar(t3r, A + 4),
                "P3": centres["P1"], "P5": centres["P2"]}
        # road/guard smalls: assigned one pattern each in a fixed order (roads first, then keystone guards)
        pat_iter = iter(AXIS_ROAD_PATTERN)
        pat_count = {"defence": 0, "stat": 0, "verb": 0}

        def patterned(nid_base):
            kind = next(pat_iter)
            block = {"defence": s["defence"], "stat": s["stat_set"], "verb": s["verb"]}[kind]
            k = pat_count[kind]
            pat_count[kind] += 1
            nm = block["names"][k % len(block["names"])] + " " + ROMAN[k // len(block["names"])]
            extra = {"role": kind, "mods": block["lines"][k % len(block["lines"])]}
            if kind == "verb":
                extra["produces"] = list(block["produces"])
                extra["text"] = block["text"]
            return (nid_base, nm, extra)

        wheels = {}
        cl_by_id = {}
        for cl in s["clusters"]:
            slot = cl["slot"]
            cid = cl["id"]
            cl_by_id[cid] = cl
            names = ["%s %s" % (cl["name"] if cl.get("grips") else cl["word"], w) for w in self.spec["strokes"]]
            ids, centre = self.ring("%s_%s" % (ax, cid), centres[slot], face[slot], mirror[slot], names, cl["line"],
                                    ax, cid, self.attrs({own: av["axis_small"]}), axis=ax)
            wheels[slot] = (ids, centre, cl)
        # T3 -> P1/P2 entries
        self.link(t3, wheels["P1"][0][0])
        self.link(t3, wheels["P2"][0][0])
        # roads
        roads = {}
        ports = {("P1", "P2"): ("m2", "m2"), ("P1", "P3"): ("m3", "m1"), ("P2", "P5"): ("m3", "m1"),
                 ("T3", "P4"): (None, "m1"), ("P3", "P4"): ("m3", "m2"), ("P5", "P4"): ("m3", "m5")}
        # The central spoke T3 -> P4 passes THROUGH the P1-P2 cross road's node (a "+" junction drawn as a node, so
        # the spoke never crosses the cross road): T3 - X - spoke... - P4, X also joins P1 m2 and P2 m2.
        cross_id = "%s_road_p1_p2_1" % ax
        cross_pos = lerp(self.pos(wheels["P1"][0][1]), self.pos(wheels["P2"][0][1]), 0.5)
        for a, b, n in L["axis_roads"]:
            pa, pb = ports[(a, b)]
            aid = t3 if a == "T3" else wheels[a][0][int(pa[1]) - 1]
            bid = wheels[b][0][int(pb[1]) - 1]
            items = [patterned("%s_road_%s_%s_%d" % (ax, a.lower(), b.lower(), i + 1)) for i in range(n)]
            if (a, b) == ("P1", "P2"):
                assert n == 1
                ids = self.chain(items, cross_pos, cross_pos, ax, axis=ax, attributes=self.attrs({own: av["axis_small"]}))
            elif a == "T3":
                ids = self.chain(items, cross_pos, self.pos(bid), ax, axis=ax,
                                 attributes=self.attrs({own: av["axis_small"]}))
            else:
                ids = self.chain(items, self.pos(aid), self.pos(bid), ax, axis=ax,
                                 attributes=self.attrs({own: av["axis_small"]}))
            roads["%s-%s" % (a, b)] = (aid, ids, bid)
        for key, (aid, ids, bid) in roads.items():
            if key == "T3-P4":
                self.path([aid, cross_id] + ids + [bid])
            else:
                self.path([aid] + ids + [bid])
        roads = {k: v[1] for k, v in roads.items()}
        # notables
        for slot, (ids, centre, cl) in wheels.items():
            if cl.get("grips"):
                self.build_grips(ax, cl, ids, centre)
                continue
            slots = {1: [0], 2: [0, 3], 3: [0, 1, 3]}[len(cl["notables"])]
            for nb, k in zip(cl["notables"], slots):
                p = self.out_of(ids[k], centre, 34)
                self.node(nb["id"], "notable", nb["name"], ax, p, axis=ax, cluster=cl["id"], role=nb["role"],
                          attributes=self.attrs({own: av["axis_notable"]}), mods=nb.get("mods", []),
                          text=nb["text"], **self.hooks(nb))
                self.link(ids[k], nb["id"])
        # keystones: short spur off the host wheel's m4 (m3 when m4 already hosts a notable spur is fine too)
        for ks in s["keystones"]:
            host = next(sl for sl, w in wheels.items() if w[2]["id"] == ks["after"])
            ids, centre, cl = wheels[host]
            anchor = ids[2] if len(cl["notables"]) == 3 else ids[3]
            prev = anchor
            for g in range(ks["guard"]):
                item = patterned("%s_guard_%s_%d" % (ax, ks["id"], g + 1))
                p = self.out_of(anchor, centre, 30 * (g + 1), spread=-18 * mirror[host])
                ff = dict(item[2])
                self.node(item[0], "small", item[1], ax, p, axis=ax, attributes=self.attrs({own: av["axis_small"]}),
                          **ff)
                self.link(prev, item[0])
                prev = item[0]
            p = self.out_of(anchor, centre, 30 * (ks["guard"] + 1) + 4, spread=-18 * mirror[host])
            self.node(ks["id"], "keystone", ks["name"], ax, p, axis=ax, mods=ks.get("mods", []), text=ks["text"],
                      price=ks["price"], loop=ks["loop"], **self.hooks(ks))
            self.link(prev, ks["id"])
        assert next(pat_iter, None) is None, "axis %s: road/guard smalls do not match the 18-pattern list" % ax
        # sockets (leaves; an Inkstone never adds an edge)
        for so in s["sockets"]:
            kind, a, b = so["at"].split(":")
            if kind == "road":
                host = roads[a][int(b) - 1]
                hp = self.pos(host)
                p = add(hp, unit((-hp[1], hp[0])), 26)
            else:
                w = next(w for w in wheels.values() if w[2]["id"] == a)
                host = w[0][int(b[1]) - 1]
                p = self.out_of(host, w[1], 28, spread=30)
            self.node(so["id"], "socket", so["name"], ax, p, axis=ax, text="Inkstone socket: " + so["where"] + ".")
            self.link(host, so["id"])
        return {"t3": t3, "P1": wheels["P1"][0][0], "P2": wheels["P2"][0][0], "angle": A, "start": st,
                "ring": {sl: (w[0], w[1]) for sl, w in wheels.items()}, "used": set()}

    def build_grips(self, ax, cl, ring_ids, centre):
        """Grip wheel: 3 grip notables (heavy/close/far), each fed by the grip smalls of its weapons (a fan)."""
        own = self.attr[ax]
        av = self.av
        groups = self.spec["grip_groups"]
        G_FAN_GAP = self.spec["layout"]["geometry"]["grip_fan_gap"]
        weapons = self.spec["weapons"]
        for nb in cl["notables"]:
            g = groups[nb["grip"]]
            via = ring_ids[int(g["via"][1]) - 1]
            vp = self.pos(via)
            # fan direction: away from the wheel centre, bent outward (radially) so no fan points back at the hub
            loc = unit((vp[0] - centre[0], vp[1] - centre[1]))
            d = unit(add(loc, unit(vp), self.spec["layout"]["geometry"]["grip_fan_out"]))
            # ...then turned (deterministic 3-degree sweep) to the direction whose fan crosses the fewest existing
            # edges and keeps clear of existing nodes, so the fan never lies across a road
            base = math.atan2(d[1], d[0])
            nw = len(g["weapons"])
            best = None
            for step in range(-50, 51):
                cand = base + rad(3 * step)
                dd = (math.cos(cand), math.sin(cand))
                tip = add(vp, dd, 66)
                segs = []
                for i in range(nw):
                    gp = add(add(vp, dd, 33), (-dd[1], dd[0]), (i - (nw - 1) / 2.0) * 26)
                    segs += [(vp, gp), (gp, tip)]
                hits = sum(1 for e in self.edges if via not in e for sa, sb in segs
                           if seg_cross(sa, sb, self.pos(e[0]), self.pos(e[1])))
                clear = min(math.hypot(q["pos"][0] - tip[0], q["pos"][1] - tip[1]) for q in self.nodes.values())
                score = hits * 100 + max(0.0, G_FAN_GAP - clear) + abs(step) * 0.2
                if best is None or score < best[0] - 1e-9:
                    best = (score, dd)
            d = best[1]
            npos = add(vp, d, 66)
            self.node(nb["id"], "notable", nb["name"], ax, npos, axis=ax, cluster=cl["id"], role=nb["role"],
                      attributes=self.attrs({own: av["axis_notable"]}), mods=nb.get("mods", []), text=nb["text"],
                      weapons=list(g["weapons"]), grip=nb["grip"], **self.hooks(nb))
            for i, wid in enumerate(g["weapons"]):
                w = weapons[wid]
                other = next((a for a in w["attrs"] if a != own), own)
                at = {own: av["axis_small"]}
                at[other] = at.get(other, 0) + av["grip_small_extra"]
                off = (i - (len(g["weapons"]) - 1) / 2.0) * 26
                p = add(add(vp, d, 33), (-d[1], d[0]), off)
                line = self.grip_line(ax)
                line["kit"] = list(w["grip_kit"])
                gid = "%s_grip_%s" % (ax, wid)
                self.node(gid, "small", "%s Grip of %s" % (w["name"], own.capitalize()), ax, p, axis=ax,
                          cluster=cl["id"], role="grip", attributes=self.attrs(at), mods=[line], weapons=[wid],
                          grip=nb["grip"])
                self.link(via, gid)
                self.link(gid, nb["id"])

    # ---------------------------------------------------------------- rim hybrids + connectors
    def build_rim(self, rid, t3_of):
        r = self.spec["rims"][rid]
        R = r["angle"]
        a0, a1 = r["axes"]
        at2 = self.attrs({self.attr[a0]: self.av["hybrid_small"], self.attr[a1]: self.av["hybrid_small"]})
        at3 = self.attrs({self.attr[a0]: self.av["hybrid_notable"], self.attr[a1]: self.av["hybrid_notable"]})

        def side_sign(ax):
            diff = (self.spec["axes"][ax]["angle"] - R + 540) % 360 - 180
            return 1 if diff > 0 else -1

        G = self.spec["layout"]["geometry"]
        rings = {}
        for cl in r["clusters"]:
            ax = cl["side"]
            sg = side_sign(ax)
            centre = polar(G["rim_ring"][0], R + sg * G["rim_ring"][1])
            face = polar(G["rim_face"][0], R + sg * G["rim_face"][1])
            names = ["%s %s" % (cl["word"], w) for w in self.spec["strokes"]]
            ids, c = self.ring("%s_%s" % (rid, cl["id"]), centre, face, -sg, names, cl["line"], rid, cl["id"], at2,
                               axes=[a0, a1])
            rings[ax] = (ids, c, cl, sg)
        # the two entries are joined (a route along the rim)
        self.link(rings[a0][0][0], rings[a1][0][0])
        # notables on each ring
        for ax, (ids, c, cl, sg) in rings.items():
            slots = {1: [0], 2: [0, 1], 3: [0, 1, 2]}[len(cl["notables"])]
            for nb, k in zip(cl["notables"], slots):
                p = self.out_of(ids[k], c, 34, spread=10 * sg)
                self.node(nb["id"], "notable", nb["name"], rid, p, axes=[a0, a1], cluster=cl["id"], role=nb["role"],
                          attributes=at3, mods=nb.get("mods", []), text=nb["text"], **self.hooks(nb))
                self.link(ids[k], nb["id"])
        # outer road through the Confluence (a second route between the two halves): m4 - x1 - CONF - x2 - x3 - m4
        cf = r["confluence"]
        conf_side = next(ax for ax, w in rings.items() if w[2]["id"] == cf["cluster"])
        other = a1 if conf_side == a0 else a0
        ex = r["extra"]
        du = r["dual"]
        road_items = []
        seq = [("dual", 0), ("dual", 1), ("dual", 2), ("dual", 3), ("extra", 0), ("dual", 4), ("extra", 1),
               ("dual", 5), ("extra", 2)]
        for i, (kind, k) in enumerate(seq):
            blk = du if kind == "dual" else ex
            nm = blk["names"][k % len(blk["names"])] + " " + ROMAN[k // len(blk["names"])]
            road_items.append((nm, {"role": "dual" if kind == "dual" else ex["pattern"],
                                    "mods": blk["lines"][k % len(blk["lines"])]}))
        it = iter(road_items)
        pa = self.pos(rings[conf_side][0][3])
        pb = self.pos(rings[other][0][3])
        mid = polar(G["rim_confluence_r"], R)
        x1 = next(it)
        x1id = self.node("%s_x1" % rid, "small", x1[0], rid, lerp(pa, mid, 0.5), axes=[a0, a1], attributes=at2, **x1[1])
        conf_id = self.node(cf["id"], "confluence", cf["name"], rid, mid, axes=[a0, a1], cluster=cf["cluster"],
                            role=cf["role"], attributes=at3, mods=cf.get("mods", []), text=cf["text"],
                            requires=OrderedDict(sorted(cf["requires"].items())), **self.hooks(cf))
        x2 = next(it)
        x3 = next(it)
        x2id = self.node("%s_x2" % rid, "small", x2[0], rid, lerp(mid, pb, 1 / 3), axes=[a0, a1], attributes=at2, **x2[1])
        x3id = self.node("%s_x3" % rid, "small", x3[0], rid, lerp(mid, pb, 2 / 3), axes=[a0, a1], attributes=at2, **x3[1])
        self.path([rings[conf_side][0][3], x1id, conf_id, x2id, x3id, rings[other][0][3]])
        # grip arc between the halves (inner route): m5 - 4 grip smalls - m5
        gw = r["grip_weapons"]
        pa = self.pos(rings[a0][0][4])
        pb = self.pos(rings[a1][0][4])
        items = []
        for i, wid in enumerate(gw):
            w = self.spec["weapons"][wid]
            line = self.grip_line(rid)
            line["kit"] = list(w["grip_kit"])
            items.append(("%s_grip_%s" % (rid, wid), "%s %s Grip" % (r["name"], w["name"]),
                          {"role": "grip", "mods": [line], "weapons": [wid]}))
        out = self.chain(items, pa, pb, rid, ctrl=polar(G["rim_grip_r"], R), axes=[a0, a1], attributes=at2)
        self.path([rings[a0][0][4]] + out + [rings[a1][0][4]])
        # keystones: spur of 3 guards off m3 of their side
        for ks in r["keystones"]:
            ids, c, cl, sg = rings[ks["side"]]
            anchor = ids[2]
            prev = anchor
            for g in range(3):
                nm, ff = next(it)
                gid = "%s_guard_%s_%d" % (rid, ks["id"], g + 1)
                self.node(gid, "small", nm, rid, self.out_of(anchor, c, 30 * (g + 1), spread=G["rim_spur"] * sg), axes=[a0, a1],
                          attributes=at2, **ff)
                self.link(prev, gid)
                prev = gid
            self.node(ks["id"], "keystone", ks["name"], rid, self.out_of(anchor, c, 124, spread=G["rim_spur"] * sg),
                      axes=[a0, a1], mods=ks.get("mods", []), text=ks["text"], price=ks["price"], loop=ks["loop"],
                      **self.hooks(ks))
            self.link(prev, ks["id"])
        assert next(it, None) is None, rid + ": rim road smalls left over"
        # connectors (laid last so their routing sees the whole rim): 5 travel nodes from each axis to its ring m1 (+1/+1, player may take +2 of one instead)
        cn = self.spec["connectors"]
        for ax in (a0, a1):
            ids, c, cl, sg = rings[ax]
            hub = t3_of[ax]
            A = hub["angle"]
            # Each trail leaves from a wheel on the rim's side (flank P1/P2 or outer P3/P5, layout.rim_port_slots), not
            # from T3, so each core has several entries (rim trail x2, bridge spine) and no single chokepoint.
            # Boss 2026-12-10 level gates: the trail is as long as it takes for the rim's first node to cost
            # layout.rim_entry points (Lv15) from the axis start; its first `connector` nodes carry the connector lines,
            # any extra ones are plain travel (+1/+1 only). Port + bend: fewest edge crossings, then fewest trail
            # nodes, then least crowding (deterministic; the drawing never changes a cost).
            near = (R - A + 540) % 360 - 180 < 0
            lo, hi = self.spec["layout"]["rim_entry"]
            n_line = self.spec["layout"]["connector"]
            sp_ids = []
            for kind in self.spec["layout"]["rim_port_slots"]:
                slot = {"flank": "P1" if near else "P2", "outer": "P3" if near else "P5"}[kind]
                sp_ids += [i for i in hub["ring"][slot][0] if i not in hub["used"]]
            ep = self.pos(ids[0])
            best = None
            for port in sorted(sp_ids):
                n_conn = max(n_line, lo - 1 - hub["dist"][port])
                if hub["dist"][port] + n_conn + 1 > hi:
                    continue
                sp = self.pos(port)
                mr, md = to_polar(lerp(sp, ep, 0.5))
                for dr in G["connector_bend"]:
                    for da in G["connector_turn"]:
                        ctrl = polar(mr + dr, md + da)
                        sc = self.route_score(sp, ep, n_conn, ctrl, {port, ids[0]}) + n_conn * 30
                        if best is None or sc < best[0] - 1e-9:
                            best = (sc, port, ctrl, n_conn)
            assert best, "%s -> %s: no port lands the rim entry in %s" % (ax, rid, [lo, hi])
            _sc, port, ctrl, n_conn = best
            hub["used"].add(port)
            sp = self.pos(port)
            tag = self.spec["axes"][ax]["connector_tag"]
            items = []
            for k in range(n_conn):
                line = json.loads(json.dumps(cn["lines"][k % 2]).replace("@tag", tag)) if k < n_line else []
                choice = OrderedDict([("from", sorted([self.attr[a0], self.attr[a1]])),
                                      ("value", self.av["connector_choice"])])
                items.append(("conn_%s_%s_%d" % (ax, rid, k + 1), "%s Trail %s" % (r["name"], ROMAN[k]),
                              {"kind": "travel", "role": "connector", "mods": line, "choice": choice}))
            out = self.chain(items, sp, ep, "conn_%s_%s" % (ax, rid), ctrl=ctrl,
                             axes=[a0, a1], attributes=self.attrs({self.attr[a0]: self.av["connector"],
                                                                  self.attr[a1]: self.av["connector"]}))
            self.path([port] + out + [ids[0]])

    # ---------------------------------------------------------------- bridges
    def build_bridge(self, bid, t3_of):
        b = self.spec["bridges"][bid]
        a0, a1 = b["axes"]
        at2 = self.attrs({self.attr[a0]: self.av["hybrid_small"], self.attr[a1]: self.av["hybrid_small"]})
        at3 = self.attrs({self.attr[a0]: self.av["hybrid_notable"], self.attr[a1]: self.av["hybrid_notable"]})
        n = self.spec["layout"]["spine"]
        G = self.spec["layout"]["geometry"]
        gates = {}
        dual_k = 0
        weapons = list(b["grip_weapons"])
        clusters = {c["side"]: c for c in b["clusters"]}
        for side in (a0, a1):
            A = self.spec["axes"][side]["angle"]
            cl = clusters[side]
            ids = []
            # the spine leaves the hub T3 (outward of the start) and curls back AROUND the start to a gate just inside
            # it: the centre is physically next to the start but 6 nodes + 3 Threshold away (always curls clockwise)
            hub = t3_of[side]
            t3p = polar(G["spine_from"][0], A + G["spine_from"][1])
            gate_p = polar(G["spine_gate_r"], A)
            ctrl = polar(G["spine_ctrl"][0], A + G["spine_ctrl"][1])
            for i in range(n):
                p = quad(t3p, ctrl, gate_p, (i + 1) / n)
                nid = "%s_%s_s%d" % (bid, side, i + 1)
                if i in b["grip_spine_index"]:
                    wid = weapons.pop(0)
                    w = self.spec["weapons"][wid]
                    line = self.grip_line(bid)
                    line["kit"] = list(w["grip_kit"])
                    self.node(nid, "small", "%s %s Grip" % (b["name"].split()[0], w["name"]), bid, p, axes=[a0, a1],
                              role="grip", attributes=at2, mods=[line], weapons=[wid])
                elif i == n - 1:
                    self.node(nid, "small", "%s Gate" % cl["word"], bid, p, axes=[a0, a1], cluster=cl["id"],
                              role="gate", attributes=at2, mods=cl["line"][1])
                else:
                    sp = b["spine"]
                    nm = sp["names"][dual_k % len(sp["names"])] + " " + ROMAN[dual_k // len(sp["names"])]
                    self.node(nid, "small", nm, bid, p, axes=[a0, a1], role="dual", attributes=at2,
                              mods=sp["lines"][dual_k % len(sp["lines"])])
                    dual_k += 1
                ids.append(nid)
            self.path(ids)
            gates[side] = ids[-1]
            # side cluster wheel off spine node at index bridge_wheel_at-1 (s2)
            host = ids[self.spec["layout"]["bridge_wheel_at"] - 1]
            hp = self.pos(host)
            hr, hd = to_polar(hp)
            centre = polar(hr + G["bridge_wheel"][0], hd + G["bridge_wheel"][1])
            names = ["%s %s" % (cl["word"], w) for w in self.spec["strokes"]]
            ring, c = self.ring("%s_%s" % (bid, cl["id"]), centre, hp, 1, names, cl["line"], bid, cl["id"], at2,
                                axes=[a0, a1], radius=26)
            self.link(host, ring[0])
            for nb, k in zip(cl["notables"], [0, 1, 3]):
                kind = nb.get("kind", "notable")
                self.node(nb["id"], kind, nb["name"], bid, self.out_of(ring[k], c, 30), axes=[a0, a1], cluster=cl["id"],
                          role=nb["role"], attributes=at3, mods=nb.get("mods", []), text=nb["text"],
                          requires=OrderedDict(sorted(nb["requires"].items())) if "requires" in nb else None,
                          **self.hooks(nb))
                self.link(ring[k], nb["id"])
            if b["keystone"]["side"] == side:
                ks = b["keystone"]
                self.node(ks["id"], "keystone", ks["name"], bid, self.out_of(ring[2], c, 34), axes=[a0, a1],
                          mods=ks.get("mods", []), text=ks["text"], price=ks["price"], loop=ks["loop"],
                          **self.hooks(ks))
                self.link(ring[2], ks["id"])
            if b["socket"]["side"] == side:
                so = b["socket"]
                self.node(so["id"], "socket", so["name"], bid, self.out_of(ring[4], c, 28), axes=[a0, a1],
                          text="Inkstone socket: " + so["where"] + ".")
                self.link(ring[4], so["id"])
        # the crossing: opposite gates meet in the middle of the Still Pool
        self.link(gates[a0], gates[a1])
        return gates

    def bridge_trail(self, bid, b, side, hub, anchor):
        """Boss 2026-12-10 level gates: a travel trail (region conn_<axis>_<bridge>) from the deepest outer-wheel node back
        in to the bridge spine, long enough that the spine's first node costs layout.bridge_entry points (Lv20).
        Returns the trail's last node (joined to the spine's gate by the caller)."""
        a0, a1 = b["axes"]
        # a free outer-wheel node (deeper = fewer added travel nodes) and a bend: fewest crossings, then fewest nodes,
        # then least crowding (deterministic)
        G = self.spec["layout"]["geometry"]
        A = hub["angle"]
        free = sorted(i for sl in self.spec["layout"]["bridge_port_slots"] for i in hub["ring"][sl][0])
        best = None
        for i in free:
            k = self.spec["layout"]["bridge_entry"] - 1 - hub["dist"][i]
            r0, r1, rs, a0_, a1_, as_ = G["bridge_trail_ctrl"]
            for cr, ca in [(r, d) for r in range(r0, r1 + 1, rs) for d in range(a0_, a1_ + 1, as_)]:
                ctrl = polar(cr, A + ca)
                sc = self.route_score(self.pos(i), anchor, k, ctrl, {i}) + k * G["bridge_node_weight"]
                if best is None or sc < best[0] - 1e-9:
                    best = (sc, i, ctrl, k)
        _sc, port, ctrl, k = best
        hub["used"].add(port)
        assert k >= 1, (bid, side, k)
        cn = self.spec["connectors"]
        tag = self.spec["axes"][side]["connector_tag"]
        n_line = self.spec["layout"]["connector"]
        items = []
        for i in range(k):
            # the first `connector` nodes carry the connector lines (like a rim trail), the rest are plain travel
            line = json.loads(json.dumps(cn["lines"][i % 2]).replace("@tag", tag)) if i < n_line else []
            choice = OrderedDict([("from", sorted([self.attr[a0], self.attr[a1]])), ("value", self.av["connector_choice"])])
            items.append(("conn_%s_%s_%d" % (side, bid, i + 1), "%s Trail %s" % (b["name"].split()[0], ROMAN[i]),
                          {"kind": "travel", "role": "connector", "mods": line, "choice": choice}))
        out = self.chain(items, self.pos(port), anchor, "conn_%s_%s" % (side, bid), ctrl=ctrl, axes=[a0, a1],
                         attributes=self.attrs({self.attr[a0]: self.av["connector"], self.attr[a1]: self.av["connector"]}))
        self.path([port] + out)
        return out[-1]

    # ---------------------------------------------------------------- Still Pool
    def build_pool(self, gates_of):
        pl = self.spec["pool"]
        all4 = self.attrs({a: self.av["pool_small"] for a in self.attr.values()})
        all4x = self.attrs({a: self.av["pool_small"] + 1 for a in self.attr.values()})
        all4n = self.attrs({a: self.av["pool_notable"] for a in self.attr.values()})
        corners = {"ne": (-45, "might", "arcana"), "se": (45, "arcana", "spirit"), "sw": (135, "spirit", "grace"),
                   "nw": (-135, "grace", "might")}
        inner = {}
        guard_seq = iter([("Quiet Ink", 0), ("Quiet Ink", 0), ("Quiet Ink", 0), ("Quiet Ink", 0),
                          ("Clear Water", 1), ("Clear Water", 1)])
        guard_n = {}
        for key, (ang, x, y) in corners.items():
            cid = self.node("pool_corner_" + key, "small", "%s %s" % (pl["corner_names"][0], key.upper()), "still_pool",
                            polar(120, ang), cluster="basics", role="lead_in", attributes=all4,
                            mods=pl["corner_lines"][key])
            self.link(gates_of[x], cid)
            self.link(gates_of[y], cid)
            bn = pl["basics"][key]
            self.node(bn["id"], "notable", bn["name"], "still_pool", polar(168, ang), cluster="basics",
                      role=bn["role"], attributes=all4n, mods=bn.get("mods", []), text=bn["text"], **self.hooks(bn))
            self.link(cid, bn["id"])
            iid = self.node("pool_inner_" + key, "small", "%s %s" % (pl["inner_names"][0], key.upper()), "still_pool",
                            polar(80, ang), role="energy", attributes=all4, mods=pl["inner_line"])
            self.link(cid, iid)
            inner[key] = iid
            inb = pl["inner_notables"][key]
            self.node(inb["id"], "notable", inb["name"], "still_pool", polar(110, ang - 22), cluster=inb["cluster"],
                      role=inb["role"], attributes=all4n, mods=inb.get("mods", []), text=inb["text"], **self.hooks(inb))
            self.link(iid, inb["id"])
        for a, b in [("ne", "se"), ("se", "sw"), ("sw", "nw"), ("nw", "ne")]:
            self.link(inner[a], inner[b])
        for ks in pl["keystones"]:
            ang = corners[ks["corner"]][0]
            prev = inner[ks["corner"]]
            for g in range(ks["guard"]):
                nm, li = next(guard_seq)
                guard_n[nm] = guard_n.get(nm, 0) + 1
                extra = all4x if li == 1 else all4
                gid = "pool_guard_%s_%d" % (ks["id"], g + 1)
                self.node(gid, "small", "%s %s" % (nm, ROMAN[guard_n[nm] - 1]), "still_pool", polar(68 - 13 * g, ang),
                          role="ink" if li == 0 else "attributes", attributes=extra, mods=pl["guard_lines"][li])
                self.link(prev, gid)
                prev = gid
            self.node(ks["id"], "keystone", ks["name"], "still_pool", polar(44, ang), role=ks.get("role"),
                      mods=ks.get("mods", []), text=ks["text"], price=ks["price"], loop=ks["loop"], **self.hooks(ks))
            self.link(prev, ks["id"])
        assert next(guard_seq, None) is None
        for so in pl["sockets"]:
            ang = corners[so["inner"]][0]
            self.node(so["id"], "socket", so["name"], "still_pool", polar(92, ang + 20),
                      text="Inkstone socket: " + so["where"] + ".")
            self.link(inner[so["inner"]], so["id"])

    # ---------------------------------------------------------------- drawing tidy (positions only)
    def tidy(self, rounds=80):
        """Deterministic overlap removal for the drawing: pushes apart nodes whose discs overlap (plus a margin) and
        nodes that sit on a foreign edge. Starts and Thresholds stay fixed. Never touches edges."""
        R = {"start": 15, "small": 6, "travel": 4.5, "notable": 11, "confluence": 13, "keystone": 14, "socket": 9.5}
        margin = self.spec["layout"]["geometry"]["tidy_margin"]
        ids = list(self.nodes)
        fixed = {i for i in ids if self.nodes[i]["kind"] == "start" or self.nodes[i].get("role") == "threshold"}
        P = {i: list(self.nodes[i]["pos"]) for i in ids}
        rad_ = {i: R[self.nodes[i]["kind"]] for i in ids}
        nb = {i: set() for i in ids}
        for a, b in self.edges:
            nb[a].add(b)
            nb[b].add(a)
        for _ in range(rounds):
            moved = 0.0
            for x in range(len(ids)):
                i = ids[x]
                for y in range(x + 1, len(ids)):
                    j = ids[y]
                    dx, dy = P[j][0] - P[i][0], P[j][1] - P[i][1]
                    want = rad_[i] + rad_[j] + margin
                    if abs(dx) > want or abs(dy) > want:
                        continue
                    d = math.hypot(dx, dy)
                    if d >= want:
                        continue
                    if d < 1e-6:
                        dx, dy, d = 1.0, 0.0, 1.0
                    push = (want - d) / 2.0
                    ux, uy = dx / d, dy / d
                    fi, fj = i in fixed, j in fixed
                    if fi and fj:
                        continue
                    ki, kj = (0.0, 2.0) if fi else ((2.0, 0.0) if fj else (1.0, 1.0))
                    P[i][0] -= ux * push * ki; P[i][1] -= uy * push * ki
                    P[j][0] += ux * push * kj; P[j][1] += uy * push * kj
                    moved += push
            for a, b in self.edges:
                ax_, ay_ = P[a]
                bx_, by_ = P[b]
                ex, ey = bx_ - ax_, by_ - ay_
                L2 = ex * ex + ey * ey or 1.0
                for k in ids:
                    if k == a or k == b or k in fixed:
                        continue
                    px, py = P[k]
                    if (px < min(ax_, bx_) - 20 or px > max(ax_, bx_) + 20 or py < min(ay_, by_) - 20
                            or py > max(ay_, by_) + 20):
                        continue
                    u = ((px - ax_) * ex + (py - ay_) * ey) / L2
                    if u <= 0.05 or u >= 0.95:
                        continue
                    cx, cy = ax_ + u * ex, ay_ + u * ey
                    d = math.hypot(px - cx, py - cy)
                    want = rad_[k] + margin * 0.75
                    if d >= want:
                        continue
                    if d < 1e-6:
                        nx, ny = -ey / math.sqrt(L2), ex / math.sqrt(L2)
                    else:
                        nx, ny = (px - cx) / d, (py - cy) / d
                    P[k][0] += nx * (want - d)
                    P[k][1] += ny * (want - d)
                    moved += want - d
            if moved < 0.5:
                break
        for i in ids:
            n = self.nodes[i]
            n["pos"] = [round(P[i][0], 1), round(P[i][1], 1)]
            r, d = to_polar(P[i])
            n["polar"] = [round(r, 1), round(d, 1)]

    # ---------------------------------------------------------------- whole tree
    def build(self):
        t3 = {}
        for ax in AXES:
            t3[ax] = self.build_axis(ax)
        # axis-internal costs (points from the start), used to place the level-gated trails exactly
        adj = adjacency(self.nodes, self.edges)
        for ax in AXES:
            t3[ax]["dist"] = bfs(adj, self.nodes, t3[ax]["start"])
        # rims before bridges: the long Lv20 bridge trails route around the finished rim trails
        for rid in self.spec["rims"]:
            self.build_rim(rid, t3)
        gates = {}
        for bid in self.spec["bridges"]:
            gates.update(self.build_bridge(bid, t3))
        # Boss 2026-12-10 level gates: each bridge half is entered only by its travel trail, which joins the spine's
        # gate end (next to the Still Pool) so that the bridge's first node costs layout.bridge_entry points (Lv20).
        # Laid after both bridges so the routing sees them (drawing only).
        for bid, b in self.spec["bridges"].items():
            for side in b["axes"]:
                self.link(self.bridge_trail(bid, b, side, t3[side], self.pos(gates[side])), gates[side])
        self.build_pool(gates)
        self.tidy()
        return self


# ---------------------------------------------------------------- regions + measurement
def regions_of(spec):
    out = OrderedDict()
    for ax in AXES:
        s = spec["axes"][ax]
        out[ax] = OrderedDict([("kind", "axis"), ("name", s["name"]), ("axes", [ax]), ("card", s["card"])])
    for rid, r in spec["rims"].items():
        out[rid] = OrderedDict([("kind", "rim"), ("name", r["name"]), ("axes", r["axes"])])
    for rid, r in spec["rims"].items():
        for ax in r["axes"]:
            out["conn_%s_%s" % (ax, rid)] = OrderedDict([("kind", "connector"), ("name", "%s - %s trail" % (
                spec["axes"][ax]["name"], r["name"])), ("axes", r["axes"])])
    for bid, b in spec["bridges"].items():
        out[bid] = OrderedDict([("kind", "bridge"), ("name", b["name"]), ("axes", b["axes"])])
    for bid, b in spec["bridges"].items():
        for ax in b["axes"]:
            out["conn_%s_%s" % (ax, bid)] = OrderedDict([("kind", "connector"), ("name", "%s - %s trail" % (
                spec["axes"][ax]["name"], b["name"])), ("axes", b["axes"])])
    out["still_pool"] = OrderedDict([("kind", "centre"), ("name", spec["pool"]["name"]), ("axes", list(AXES))])
    return out


def adjacency(nodes, edges):
    adj = {n: [] for n in nodes}
    for a, b in edges:
        adj[a].append(b)
        adj[b].append(a)
    for n in adj:
        adj[n].sort()
    return adj


def bfs(adj, nodes, src):
    dist = {src: 0}
    q = deque([src])
    while q:
        cur = q.popleft()
        for nb in adj[cur]:
            if nb in dist:
                continue
            if nodes[nb]["kind"] == "start":
                continue
            dist[nb] = dist[cur] + 1
            q.append(nb)
    return dist


def region_links(nodes, edges):
    links = {}
    for a, b in edges:
        ra, rb = nodes[a]["region"], nodes[b]["region"]
        if ra != rb:
            links.setdefault(ra, set()).add(rb)
            links.setdefault(rb, set()).add(ra)
    return links


def socket_radius(adj, nodes, sid, hops):
    dist = {sid: 0}
    q = deque([sid])
    while q:
        cur = q.popleft()
        if dist[cur] == hops:
            continue
        for nb in adj[cur]:
            if nb not in dist:
                dist[nb] = dist[cur] + 1
                q.append(nb)
    return sorted(n for n in dist if n != sid and nodes[n]["kind"] in ("small", "notable"))


def cost_table(nodes, adj, regions):
    """Points from each card start to each region: first node (entry) and first notable/Confluence (first payoff)."""
    cards = {r["card"]: ax for ax, r in regions.items() if r["kind"] == "axis"}
    table = OrderedDict()
    for card, ax in cards.items():
        d = bfs(adj, nodes, "start_" + ax)
        row = OrderedDict()
        for rid, reg in regions.items():
            if reg["kind"] == "connector":
                continue
            ids = [n for n in nodes if nodes[n]["region"] == rid and n in d and nodes[n]["kind"] != "start"]
            pay = [n for n in ids if nodes[n]["kind"] in ("notable", "confluence")]
            ks = [n for n in ids if nodes[n]["kind"] == "keystone"]
            row[rid] = OrderedDict([("entry", min(d[n] for n in ids)), ("notable", min(d[n] for n in pay)),
                                    ("keystone", min(d[n] for n in ks) if ks else None)])
        table[card] = row
    return table


def band_of(regions, card_axis, rid):
    reg = regions[rid]
    if reg["kind"] == "axis":
        if rid == card_axis:
            return "own core"
        return "opposite core" if OPP[card_axis] == rid else "adjacent core"
    if reg["kind"] == "rim":
        return "adjacent hybrid" if card_axis in reg["axes"] else "far hybrid"
    if reg["kind"] == "bridge":
        return "own bridge" if card_axis in reg["axes"] else "other bridge"
    return "centre"


def build_tree():
    spec = json.loads(SPEC.read_text(encoding="utf-8"))
    t = Tree(spec).build()
    nodes = t.nodes
    adj = adjacency(nodes, t.edges)
    regions = regions_of(spec)
    links = region_links(nodes, t.edges)
    for rid in regions:
        regions[rid]["links"] = sorted(links.get(rid, []))
    radius = spec["layout"]["socket_radius"]
    for nid, n in nodes.items():
        if n["kind"] == "socket":
            n["radius"] = socket_radius(adj, nodes, nid, radius)
    table = cost_table(nodes, adj, regions)
    meta = OrderedDict([
        ("generated_by", "tools/build_tree/gen_tree.py from data/build/tree_spec.json (do not edit by hand)"),
        ("socket_radius", radius),
        ("points_at_cap", 57),
        ("path_costs", table),
    ])
    tree = OrderedDict([
        ("_comment", "The round tree: 543 content nodes + 80 level-gate travel nodes (Boss 2026-12-10: rims at Lv15, "
                     "Bastion/Prism at Lv20; docs/design/skill_system/phase1_tree_full.md section 7). GENERATED by "
                     "tools/build_tree/gen_tree.py from tree_spec.json; edit the spec and re-run. Node mods use the "
                     "logic/build modifier language (tags, never skill ids); `while` = hero-state condition, `kit` = "
                     "held-weapon kit condition, `against` = target tag or enemy state. `consumes`/`produces` = hook "
                     "ids (phase1_connection_grammar.md). Edges are undirected; nothing may add an edge at runtime; "
                     "sockets are leaves. The Phase 0 20-node test tree is data/build/tree_test.json."),
        ("meta", meta),
        ("regions", regions),
        ("nodes", nodes),
        ("edges", t.edges),
    ])
    return tree, spec


def dump(tree):
    # one node per line keeps diffs readable and the file small
    out = ["{"]
    out.append('\t"_comment": %s,' % json.dumps(tree["_comment"], ensure_ascii=False))
    out.append('\t"meta": %s,' % json.dumps(tree["meta"], ensure_ascii=False))
    out.append('\t"regions": {')
    rl = list(tree["regions"].items())
    for i, (k, v) in enumerate(rl):
        out.append('\t\t%s: %s%s' % (json.dumps(k), json.dumps(v, ensure_ascii=False), "," if i < len(rl) - 1 else ""))
    out.append("\t},")
    out.append('\t"nodes": {')
    nl = list(tree["nodes"].items())
    for i, (k, v) in enumerate(nl):
        out.append('\t\t%s: %s%s' % (json.dumps(k), json.dumps(v, ensure_ascii=False), "," if i < len(nl) - 1 else ""))
    out.append("\t},")
    out.append('\t"edges": [')
    el = tree["edges"]
    for i in range(0, len(el), 6):
        chunk = ", ".join(json.dumps(e) for e in el[i:i + 6])
        out.append("\t\t%s%s" % (chunk, "," if i + 6 < len(el) else ""))
    out.append("\t]")
    out.append("}")
    return "\n".join(out) + "\n"


def summary(tree):
    nodes = tree["nodes"]
    kinds = OrderedDict()
    for n in nodes.values():
        kinds[n["kind"]] = kinds.get(n["kind"], 0) + 1
    print("nodes %d, edges %d, by kind %s" % (len(nodes), len(tree["edges"]), json.dumps(kinds)))
    regs = OrderedDict()
    for n in nodes.values():
        regs[n["region"]] = regs.get(n["region"], 0) + 1
    print("by region", json.dumps(regs))
    regions = tree["regions"]
    print("path costs (entry / first notable / nearest keystone):")
    for card, row in tree["meta"]["path_costs"].items():
        ax = next(a for a, r in regions.items() if r.get("card") == card)
        print("  " + card)
        for rid, c in row.items():
            print("    %-12s %-15s %2d / %2d / %s" % (rid, band_of(regions, ax, rid), c["entry"], c["notable"],
                                                     c["keystone"]))


def main():
    tree, _ = build_tree()
    text = dump(tree)
    if "--check" in sys.argv:
        cur = OUT.read_text(encoding="utf-8") if OUT.exists() else ""
        if cur != text:
            print("tree.json is stale: re-run tools/build_tree/gen_tree.py")
            return 1
        print("tree.json up to date")
        return 0
    OUT.write_text(text, encoding="utf-8", newline="\n")
    summary(tree)
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
