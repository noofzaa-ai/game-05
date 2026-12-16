"""Summoner v3 (Boss 2026-12-14): shared glTF helpers for new pieces skinned to the Studio card-hero rig.

New pieces (hair meshes, capes, epaulettes, ...) are written into a copy of a Studio hair-only file
(split/hair_e.glb): every rig node, the skin's joint list and its inverse bind matrices are copied byte for byte,
only the mesh nodes are replaced. rig_hash() of the output equals the class bodies' (checked by write_pieces()).
Vertex positions are in the Studio mesh (bind) space: metres x 0.5 of the GLB units, +x = the character's left,
+y up, +z front (the same space as Base_Body / Head_Anime vertices). JOINTS_0 index the skin's 102 joints.

Pure Python + numpy (no Blender): the Blender builders save .npz pieces, this writes the .glb.
"""
import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from split_studio05_hair import read_glb, write_glb, accessor_bytes, rig_hash  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SPLIT = os.path.join(ROOT, "art", "characters", "studio05", "split")
OUT = os.path.join(SPLIT, "summoner")
BODY = os.path.join(SPLIT, "body_magic.glb")
RIG_FROM = os.path.join(SPLIT, "hair_e.glb")


def joint_names(js):
    return [js["nodes"][j]["name"] for j in js["skins"][0]["joints"]]


def mesh_arrays(js, binary, mesh_name):
    """First primitive of the named mesh node: dict of numpy arrays (positions, normals, joints, weights, indices)."""
    for n in js["nodes"]:
        if n.get("name") == mesh_name and "mesh" in n:
            pr = js["meshes"][n["mesh"]]["primitives"][0]
            a = pr["attributes"]

            def get(i, n_comp, dtype=None):
                acc = js["accessors"][i]
                dt = dtype or {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[acc["componentType"]]
                return np.frombuffer(accessor_bytes(js, binary, i), dt).reshape(-1, n_comp) if n_comp > 1 else \
                    np.frombuffer(accessor_bytes(js, binary, i), dt)

            out = {"POSITION": get(a["POSITION"], 3), "NORMAL": get(a["NORMAL"], 3),
                   "JOINTS_0": get(a["JOINTS_0"], 4).astype(np.int32), "WEIGHTS_0": get(a["WEIGHTS_0"], 4),
                   "indices": get(pr["indices"], 1).astype(np.int64)}
            if "TEXCOORD_0" in a:
                out["TEXCOORD_0"] = get(a["TEXCOORD_0"], 2)
            return out
    raise KeyError(mesh_name)


def bind_positions(js, binary):
    """Joint name -> bind-pose position (mesh space)."""
    skin = js["skins"][0]
    ibm = np.frombuffer(accessor_bytes(js, binary, skin["inverseBindMatrices"]), np.float32).reshape(-1, 4, 4)
    out = {}
    for i, name in enumerate(joint_names(js)):
        m = np.linalg.inv(ibm[i].T)
        out[name] = m[:3, 3].copy()
    return out


def export_body(path_npz):
    """Base_Body + Head_Anime of body_magic.glb (bind space, weights) and the bind joint positions for the builders."""
    js, b = read_glb(BODY)
    body = mesh_arrays(js, b, "Base_Body")
    head = mesh_arrays(js, b, "Head_Anime")
    names = joint_names(js)
    binds = bind_positions(js, b)
    np.savez(path_npz, body_pos=body["POSITION"], body_idx=body["indices"], body_j=body["JOINTS_0"], body_w=body["WEIGHTS_0"],
             head_pos=head["POSITION"], head_idx=head["indices"], head_j=head["JOINTS_0"], head_w=head["WEIGHTS_0"],
             joint_names=np.array(names), joint_pos=np.array([binds[n] for n in names]))


def srgb_to_linear(c):
    c = np.asarray(c, np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def hex_linear(h):
    h = h.lstrip("#")
    return [float(x) for x in srgb_to_linear([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])]


def write_pieces(path, pieces):
    """pieces = [{"name", "primitives": [{"material": {name, color(hex), double}, "pos", "nor", "joints", "weights",
    "indices", "color"(optional Nx3 0..1)}]}]. Writes a GLB with the Studio rig copied from RIG_FROM."""
    js, binary = read_glb(RIG_FROM)
    js = json.loads(json.dumps(js))
    mesh_nodes = [i for i, n in enumerate(js["nodes"]) if "mesh" in n]
    assert len(mesh_nodes) == 1
    holder = mesh_nodes[0]
    parent = next(i for i, n in enumerate(js["nodes"]) if holder in n.get("children", []))
    template = js["nodes"][holder]
    # keep the rig: only the IBM accessor is carried over (bytes copied)
    ibm = accessor_bytes(js, binary, js["skins"][0]["inverseBindMatrices"])
    ibm_acc = dict(js["accessors"][js["skins"][0]["inverseBindMatrices"]])
    blobs, accessors, views = [], [], []
    offset = 0

    def add(data, acc, target=None):
        nonlocal offset
        pad = -offset % 4
        if pad:
            blobs.append(b"\0" * pad)
            offset += pad
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target:
            view["target"] = target
        views.append(view)
        blobs.append(data)
        offset += len(data)
        acc = dict(acc)
        acc["bufferView"] = len(views) - 1
        acc.pop("byteOffset", None)
        accessors.append(acc)
        return len(accessors) - 1

    ibm_index = add(ibm, ibm_acc)
    js["skins"][0]["inverseBindMatrices"] = ibm_index
    materials, meshes, new_nodes = [], [], []
    mat_index = {}
    for piece in pieces:
        prims = []
        for p in piece["primitives"]:
            pos = np.ascontiguousarray(p["pos"], np.float32)
            nor = np.ascontiguousarray(p["nor"], np.float32)
            nor = nor / np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
            jo = np.ascontiguousarray(p["joints"], np.uint8)
            we = np.ascontiguousarray(p["weights"], np.float32)
            we = we / np.maximum(we.sum(1, keepdims=True), 1e-9)
            idx = np.ascontiguousarray(np.asarray(p["indices"]).ravel(), np.uint32)
            assert idx.max() < len(pos)
            attrs = {
                "POSITION": add(pos.tobytes(), {"componentType": 5126, "count": len(pos), "type": "VEC3",
                                                "min": pos.min(0).tolist(), "max": pos.max(0).tolist()}, 34962),
                "NORMAL": add(nor.tobytes(), {"componentType": 5126, "count": len(pos), "type": "VEC3"}, 34962),
                "JOINTS_0": add(jo.tobytes(), {"componentType": 5121, "count": len(pos), "type": "VEC4"}, 34962),
                "WEIGHTS_0": add(we.tobytes(), {"componentType": 5126, "count": len(pos), "type": "VEC4"}, 34962),
            }
            if p.get("color") is not None:
                col = np.ascontiguousarray(p["color"], np.float32)[:, :3]
                attrs["COLOR_0"] = add(col.tobytes(), {"componentType": 5126, "count": len(pos), "type": "VEC3"}, 34962)
            ind = add(idx.tobytes(), {"componentType": 5125, "count": len(idx), "type": "SCALAR"}, 34963)
            m = p["material"]
            if m["name"] not in mat_index:
                mat_index[m["name"]] = len(materials)
                materials.append({"name": m["name"], "doubleSided": bool(m.get("double", True)),
                                  "pbrMetallicRoughness": {"baseColorFactor": hex_linear(m["color"]) + [1.0],
                                                           "metallicFactor": 0.0, "roughnessFactor": 0.8}})
            prims.append({"attributes": attrs, "indices": ind, "material": mat_index[m["name"]]})
        meshes.append({"name": piece["name"], "primitives": prims})
        node = {k: v for k, v in template.items() if k not in ("mesh", "name")}
        node.update({"name": piece["name"], "mesh": len(meshes) - 1, "skin": 0})
        new_nodes.append(node)
    # replace the template mesh node by the first piece, append the others as siblings
    js["nodes"][holder] = new_nodes[0]
    for node in new_nodes[1:]:
        js["nodes"].append(node)
        js["nodes"][parent]["children"].append(len(js["nodes"]) - 1)
    js["meshes"] = meshes
    js["materials"] = materials
    js["accessors"] = accessors
    js["bufferViews"] = views
    out = b"".join(blobs)
    js["buffers"] = [{"byteLength": len(out)}]
    js["asset"]["generator"] = "tools/characters/summoner_v3"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    write_glb(path, js, out)
    rj, rb = read_glb(path)
    bj, bb = read_glb(BODY)
    assert rig_hash(rj, rb) == rig_hash(bj, bb), "rig changed"
    tris = {p["name"]: sum(np.asarray(q["indices"]).size // 3 for q in p["primitives"]) for p in pieces}
    return tris


def load_npz_pieces(path):
    """Pieces saved by the Blender builders (blender_lib.save_pieces)."""
    data = np.load(path, allow_pickle=True)
    return list(data["pieces"])
