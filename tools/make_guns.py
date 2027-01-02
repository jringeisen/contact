"""Turns the credited gun models (see CREDITS.md) into models/guns/*.glb and their textures.

    node tools/read_gltf.mjs <download>/scene.gltf <work>/<gun>     # once for each gun; also takes a .glb
    python3 tools/make_guns.py <work> [gun ...]                     # needs numpy, scipy, Pillow; the Barrett and the RPG-7 also xatlas, trimesh, embreex

Only the outside of each gun is kept. Every gun ends up on the game's axes: bore on x = y = 0, muzzle
towards -z, trigger in the same place, one unit a metre. Parts that move or come off are separate nodes.
The sources carry makers' names and logos: run tools/plain_guns.gd afterwards, which paints them out.
Pieces are picked as "material part.piece", numbered the way pieces() finds them.
"""
import json
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

Image.MAX_IMAGE_PIXELS = None
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "models", "guns")
AS_IS = np.eye(3)
FLIP = np.diag([-1.0, 1, -1])
MUZZLE_PLUS_X = np.array([[0.0, 0, 1], [0, 1, 0], [-1, 0, 0]])
MUZZLE_MINUS_X = np.array([[0.0, 0, -1], [0, 1, 0], [1, 0, 0]])


def box(z=(-9, 9), y=(-9, 9)):
    """Pieces whose whole length lies in this part of the gun, in metres on the game's axes."""
    return lambda lo, hi: lo[2] >= z[0] and hi[2] <= z[1] and lo[1] >= y[0] and hi[1] <= y[1]


# turn, real length, trigger piece, barrel piece, and what each part is made of (first match wins; the rest is "body").
# "cut" slices a piece in two at a distance behind the muzzle: piece, metres, node behind the cut or in front of it.
# "upright" swings pieces that lie folded back a quarter turn up, about the middle of a pin.
# "black" paints the gun like the M4, all but these pieces; "keep" is what else stays, see blacken().
# "seat" is how high a magazine that reaches far up into the gun is held and stretched from.
# "pack" puts the pictures of up to four materials on one sheet: each one's corner there. "black" then paints all of it black, but for these pieces.
GUNS = {
    "ak47": dict(black=[], keep="colors", turn=AS_IS, length=.880, trigger="0.23", bore="0.13", drop=["0.0"],
                 parts=dict(magazine=["0.5"], bolt=["0.28", "0.29"], barrel=["0.13"], front=["0.16", "0.17", "0.26"]),
                 cut=[("0.2", .668, "stock", "behind")]),
    "m4": dict(turn=FLIP, length=.8485, trigger="18.3", bore="30.3", seat=-.0445,  # its rail has a slot every 10 mm at this length
               drop=["%d.*" % i for i in range(8, 16)] + ["1.1", "2.8", "5.4", "7.14", "7.15"] + ["7.%d" % i for i in range(3, 10)]  # holographic sight and foregrip, which are attachments here
                   + "1.0 2.0 2.1 2.6 2.7 3.0 3.1 3.3 4.0 4.1 4.7 5.0 5.1 5.2 5.3 5.6 5.7 5.8 6.0 6.1 6.2 6.5 6.6 6.7 6.8 6.9 7.0 7.1 7.2 7.13 7.16 7.17 7.18".split(),  # a laser, in the way of the sights
               parts=dict(magazine=["1.5", "2.3", "2.5", "3.2", "4.4"], device=["31.3"], barrel=["29.1", "30.3"], bolt=["22.3", "23.3", "24.3"],
                          sight=["0.*", "1.2", "1.4", "2.2", "2.4", "2.9", "2.10", "2.11", "4.2", "4.3", "4.5", "4.6", "5.5", "6.3", "6.4", "7.10", "7.11", "7.12"],
                          stock=["21.*", "22.*", "23.*", "24.*"]),
               upright=[("4.2", ["7.11"]), ("2.4", ["5.5", "6.3", "6.4", "7.10", "7.12"])],
               pack=dict(lambert1=(0, 0), material_2=(2048, 0), material_3=(0, 2048), material_4=(2048, 2048)),
               black=["2.3", "2.5", "3.2", "4.4"]),  # all but the rounds
    "mp5": dict(turn=AS_IS, length=.700, trigger="0.29", bore="0.20", drop=["1.*"],
                parts=dict(rail=["2.0"], magazine=["0.15"], barrel=["0.20"], bolt=["0.0"], stock=["0.3", "0.6", "0.36"]), black=[]),
    "shotgun": dict(black=[], turn=MUZZLE_PLUS_X, length=.970, trigger="0.3", bore="0.7",
                    parts=dict(bolt=["0.8", "0.4"], barrel=["0.6", "0.7", "0.10", "0.9"])),
    "m16": dict(turn=AS_IS, level="6.0", length=1.000, trigger="0.22", bore="6.0",
                parts=dict(magazine=["4.*"], bolt=["1.0"], barrel=["6.0"], front=["5.*"], sight=["7.*"]),
                cut=[("6.0", .0508, "device", "ahead"), ("0.8", .6638, "stock", "behind")], black=[]),
    "m82": dict(black=[], keep="colors", turn=MUZZLE_PLUS_X, length=1.448, trigger="0.13", bore="4.8",
                drop=["1.*", "2.*", "3.*"] + ["5.%d" % i for i in range(14)] + ["7.0", "4.9", "4.0"],
                parts=dict(magazine=["0.19"], bolt=["0.34", "4.4"], barrel=["4.8"], scope=[box(y=(.034, 1)), "11.*"], device=[box((-2, -.80))])),
    "glock": dict(black=[], turn=FLIP, length=.204, trigger="2.7", bore="2.5", drop=["0.*", "2.13"],
                  parts=dict(magazine=["1.*"], bolt=["2.2", "2.4", "2.10", "2.3"], barrel=["2.5"])),
    "deagle": dict(black=[], keep="steel", turn=FLIP, length=.273, trigger="1.0", bore="0.0", drop=["26.*", "27.*"],
                   parts=dict(magazine=["23.*", "24.*", "25.*"], bolt=["%d.*" % i for i in range(15, 23)])),
    "glock18": dict(black=[], turn=FLIP, length=.204, trigger="2.7", bore="2.5", drop=["0.*"],
                    parts=dict(magazine=["1.*"], bolt=["2.2", "2.4", "2.10", "2.3", "2.13", "2.9"], barrel=["2.5"])),
    "m249": dict(black=["0.1"], turn=FLIP, length=.920, trigger="0.94", bore="0.83", drop=["0.126", "0.128"],  # the carrying handle stands in the way of the sights
                 parts=dict(magazine=["0.0", "0.1"], barrel=["0.83"], sight=["0.59", "0.80", "0.7"]), cut=[("0.83", .050, "device", "ahead")]),
    "m1014": dict(black=[], keep="colors", split=80, turn=AS_IS, level=(.0522, -.0689, 1), move=(0, -.017), length=.885, trigger="1.22", bore="0.1",
                  parts=dict(bolt=["0.11", "0.13"], device=["0.1"], loader=["1.%d" % i for i in range(1, 16)])),
    "svd": dict(black=[], keep="colors", turn=FLIP, move=(.0196, 0), length=1.225, trigger="0.13", bore="0.7", parts=dict(magazine=["0.9"], bolt=["0.6"]), cut=[("0.7", .072, "device", "ahead")]),
    "m24": dict(black=[], keep="lenses", turn=MUZZLE_PLUS_X, length=1.090, trigger="4.0", bore="2.1", same=dict(Screw="Gun_Metal", Zinc="Gun_Metal", Scope="Gun_Metal"),
                parts=dict(magazine=["6.0"], bolt=["8.1"], barrel=["2.1"], scope=["9.*", "10.*", "11.*", "12.*"]),
                cut=[("8.0", .7527, "bolt", "behind"), ("2.1", .4627, "body", "behind")]),
    "scar": dict(turn=FLIP, length=.900, trigger="0.37", bore="0.24",
                 parts=dict(magazine=["0.16", "0.26", "0.27", "0.44", "0.45"], device=["0.24"], barrel=["0.25"], sight=[box(y=(.0495, 1))] + ["0.%d" % i for i in (7, 28, 30, 31, 32, 33, 34, 35, 38, 41, 42, 43)]), black=[]),
    "famas": dict(black=[], turn=MUZZLE_PLUS_X, length=.757, trigger="0.12", bore="0.17", parts=dict(magazine=["0.4"], bolt=["0.15"], barrel=["0.17"]),
                  cut=[("0.17", .042, "device", "ahead")]),
    "rpg7": dict(black=[], keep="colors", turn=MUZZLE_PLUS_X, length=1.318, trigger="7.0", bore="0.0", same={"Material": "steel", "Material.001": "steel", "Material.002": "steel"},
                 parts=dict(magazine=["29.*", "30.*", "49.*"])),
    "scorpion": dict(black=[], keep="colors", turn=MUZZLE_PLUS_X, length=.300, trigger="1.22", bore="1.33", parts=dict(magazine=["2.*"], bolt=["0.*"], barrel=["1.33"])),
}


def load(folder):
    raw = open(folder + "/d.bin", "rb").read()
    def get(at, kind, width):
        return np.frombuffer(raw, kind, at[1], at[0]).reshape(-1, width)
    return [dict(mat=p["mat"], P=get(p["pos"], "<f4", 3).astype(float), N=get(p["nor"], "<f4", 3).astype(float),
                 U=get(p["uv"], "<f4", 2).astype(float), I=get(p["idx"], "<u4", 3).astype(int)) for p in json.load(open(folder + "/d.json"))]


def sheet(mat, spec):
    """What a material's pictures are filed under; materials that share them become one."""
    name = mat["base"] or mat["name"]
    return spec.get("same", {}).get(name, name)


def pieces(P, I):
    """Which connected piece each triangle belongs to."""
    q = np.round(P / (np.ptp(P, axis=0).max() * 1e-5)).astype(np.int64)
    w = np.unique(q, axis=0, return_inverse=True)[1].reshape(-1)
    J = w[I]
    n = w.max() + 1
    pairs = coo_matrix((np.ones(len(J) * 2), (np.r_[J[:, 0], J[:, 1]], np.r_[J[:, 1], J[:, 2]])), (n, n))
    return connected_components(pairs, False)[1][J[:, 0]]


def cut(tri, z):
    """Splits triangles (corners x [position, normal, uv]) at a plane across the gun: (ahead, behind)."""
    ahead, behind = [], []
    for t in tri:
        side = t[:, 2] < z
        if side.all() or not side.any():
            (ahead if side.all() else behind).append(t)
            continue
        for out, keep in ((ahead, side), (behind, ~side)):
            poly = []
            for a in range(3):
                b = (a + 1) % 3
                if keep[a]:
                    poly.append(t[a])
                if keep[a] != keep[b]:
                    poly.append(t[a] + (t[b] - t[a]) * (z - t[a, 2]) / (t[b, 2] - t[a, 2]))
            out += [np.stack([poly[0], poly[k], poly[k + 1]]) for k in range(1, len(poly) - 1)]
    return np.array(ahead).reshape(-1, 3, 8), np.array(behind).reshape(-1, 3, 8)


def write_glb(path, nodes, names):
    """nodes: {name: (origin, {material: triangles})}"""
    g = dict(asset=dict(version="2.0"), scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], accessors=[], bufferViews=[],
             materials=[dict(name=str(i)) for i in range(len(names))])
    raw = bytearray()

    def put(a, kind, shape, target, limits=False):
        g["bufferViews"].append(dict(buffer=0, byteOffset=len(raw), byteLength=a.nbytes, target=target))
        raw.extend(a.tobytes())
        raw.extend(b"\0" * (-len(raw) % 4))
        g["accessors"].append(dict(bufferView=len(g["bufferViews"]) - 1, componentType=kind, count=len(a), type=shape))
        if limits:
            g["accessors"][-1].update(min=a.min(0).tolist(), max=a.max(0).tolist())
        return len(g["accessors"]) - 1

    for name, (origin, mats) in nodes.items():
        prims = []
        for m, tri in mats.items():
            v = tri.reshape(-1, 8).copy()
            v[:, :3] -= origin
            v[:, 3:6] /= np.maximum(np.linalg.norm(v[:, 3:6], axis=1, keepdims=True), 1e-9)
            v, idx = np.unique(v.round(6).astype("<f4"), axis=0, return_inverse=True)
            prims.append(dict(attributes=dict(POSITION=put(v[:, :3], 5126, "VEC3", 34962, True), NORMAL=put(v[:, 3:6], 5126, "VEC3", 34962),
                                              TEXCOORD_0=put(v[:, 6:], 5126, "VEC2", 34962)),
                              indices=put(idx.reshape(-1).astype("<u4"), 5125, "SCALAR", 34963), material=m))
        g["meshes"].append(dict(name=name, primitives=prims))
        g["nodes"].append(dict(name=name, mesh=len(g["meshes"]) - 1, translation=[float(x) for x in origin]))
        g["scenes"][0]["nodes"].append(len(g["nodes"]) - 1)
    g["buffers"] = [dict(byteLength=len(raw))]
    head = json.dumps(g, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(raw)) + struct.pack("<II", len(head), 0x4E4F534A) + head)
        f.write(struct.pack("<II", len(raw), 0x004E4942) + bytes(raw))


def reach(tri):
    return tri.reshape(-1, 8)[:, :3].min(0), tri.reshape(-1, 8)[:, :3].max(0)


def shape(gun, folder):
    """{node: {material: triangles}} on the game's axes, and the material names."""
    spec = GUNS[gun]
    found, names = [], []
    for i, p in enumerate(load(folder)):
        name = sheet(p["mat"], spec)
        if name not in names:
            names.append(name)
        v = np.hstack([p["P"], p["N"], p["U"]])[p["I"]]
        which = pieces(p["P"], p["I"])
        found += [("%d.%d" % (i, k), names.index(name), v[which == k]) for k in range(which.max() + 1)]

    def matches(rule, key, tri):
        if callable(rule):
            return rule(*reach(tri))
        return rule == key or rule.endswith("*") and key.startswith(rule[:-1])

    found = [f for f in found if not any(matches(r, f[0], None) for r in spec.get("drop", []))]
    for f in found:
        f[2][..., :3] = f[2][..., :3] @ spec["turn"].T
        f[2][..., 3:6] = f[2][..., 3:6] @ spec["turn"].T
    if spec.get("level"):  # the source points slightly up and to one side
        if isinstance(spec["level"], tuple):  # the way from muzzle to butt, measured
            z = spec["turn"] @ np.array(spec["level"]) / np.linalg.norm(spec["level"])
        else:  # along the longest side of this piece
            bore = next(f[2] for f in found if f[0] == spec["level"]).reshape(-1, 8)[:, :3]
            z = np.linalg.svd(bore - bore.mean(0), full_matrices=False)[2][0]
            z *= np.sign(z[2])
        x = np.cross([0, 1, 0], z)
        x /= np.linalg.norm(x)
        for f in found:
            f[2][..., :3] = f[2][..., :3] @ np.stack([x, np.cross(z, x), z]).T
            f[2][..., 3:6] = f[2][..., 3:6] @ np.stack([x, np.cross(z, x), z]).T
    for pin, folded in spec.get("upright", []):
        lo, hi = reach(next(f[2] for f in found if f[0] == pin))
        swing = np.array([[1.0, 0, 0], [0, 0, 1], [0, -1, 0]])
        for f in found:
            if f[0] in folded:
                f[2][..., :3] = (f[2][..., :3] - (lo + hi) / 2) @ swing.T + (lo + hi) / 2
                f[2][..., 3:6] = f[2][..., 3:6] @ swing.T
    ends = reach(np.concatenate([f[2] for f in found]))
    k = spec["length"] / (ends[1][2] - ends[0][2])
    piece = {f[0]: f[2] for f in found}
    lo, hi = reach(piece[spec["bore"]])
    centre = (lo + hi) / 2
    if gun == "shotgun":  # its bore piece is the rib: the barrel hangs below
        lo, hi = reach(piece["0.6"])
        centre[:2] = (lo[0] + hi[0]) / 2, hi[1] - .0112 / k
    lo, hi = reach(piece[spec["trigger"]])
    move = np.array([centre[0], centre[1], (lo[2] + hi[2]) / 2 - .0145 / k])
    move[1:] -= np.array(spec.get("move", (0, 0))) / k  # up and back, where those pieces are not quite on the bore or trigger
    muzzle = (ends[0][2] - move[2]) * k
    for f in found:
        f[2][..., :3] = (f[2][..., :3] - move) * k
    nodes = {}

    def add(node, m, tri):
        if len(tri):
            nodes.setdefault(node, {}).setdefault(m, []).append(tri)

    for key, m, tri in found:
        node = next((n for n, rules in spec["parts"].items() if any(matches(r, key, tri) for r in rules)), "body")
        for piece_key, behind, other, where in spec.get("cut", []):
            if piece_key == key:
                a, b = cut(tri, muzzle + behind)
                add(other, m, a if where == "ahead" else b)
                tri = b if where == "ahead" else a
        add(node, m, tri)
    return {n: {m: np.concatenate(t) for m, t in mats.items()} for n, mats in nodes.items()}, names


def squeeze(nodes, axis, start, end, by):
    """Shortens the gun by taking `by` metres out between start and end."""
    for mats in nodes.values():
        for tri in mats.values():
            v = tri[..., axis]
            tri[..., axis] = np.where(v < start, v + by, np.where(v < end, end - (end - v) * (1 - by / (end - start)), v))


def textures(gun, folder, names, used):
    for p in load(folder):
        m = p["mat"]
        name = sheet(m, GUNS[gun])
        if name != (m["base"] or m["name"]) or names.index(name) not in used:
            continue
        i = names.index(name)
        used.remove(i)
        base = picture(folder, m["base"], [255 * c ** (1 / 2.2) for c in m["color"][:3]])
        orm = picture(folder, m["mr"], [255, 255, 255])
        orm = Image.merge("RGB", [c.point(lambda v, f=f: round(v * f)) for c, f in zip(orm.split(), (1, m["rough"], m["metal"]))])
        bump = picture(folder, m["nrm"], [128, 128, 255])
        base, orm = LOOK.get(gun, lambda b, o, name: (b, o))(shrink(base, 2048), shrink(orm, 2048), m["name"])
        size = 1024 if gun == "deagle" else 2048  # three small sheets for one pistol
        if "black" in GUNS[gun]:
            base, orm = match(gun, base, orm, size, load(folder), {q["mat"]["name"] for q in load(folder) if sheet(q["mat"], GUNS[gun]) == name})
        save(gun, i, shrink(base, size), orm, shrink(bump, size))


def pack(gun, folder, nodes, names):
    """Puts the pictures of all materials on one sheet, so that each part is drawn in one go."""
    side, size = 4096, 2048
    sheets = [Image.new("RGB", (side, side)) for _ in range(3)]
    where = {}
    for p in load(folder):
        m = p["mat"]
        i = names.index(sheet(m, GUNS[gun]))
        if m["name"] not in GUNS[gun]["pack"] or i in where:
            continue
        where[i] = GUNS[gun]["pack"][m["name"]]
        for on, name in zip(sheets, (m["base"], m["mr"], m["nrm"])):
            on.paste(shrink(picture(folder, name, None), size), where[i])
    if "black" in GUNS[gun]:
        blacken(sheets, load(folder), GUNS[gun]["pack"], size, GUNS[gun]["black"])
    save(gun, 0, *sheets, 2048)
    out = {}
    for node, mats in nodes.items():
        for m, tri in mats.items():
            uv = tri[..., 6:]
            uv -= np.floor(uv.min(1, keepdims=True) + 1e-4)  # mirrored halves lie one picture further along
            tri[..., 6:] = (uv.clip(0, 1) * size + where[m]) / side
        out[node] = {0: np.concatenate(list(mats.values()))}
    return out, ["all"]


BLACK = 40  # how light the paint is, out of 255: as on the SCAR, the MP5 and the M249
GLOSS = 120  # how rough the M4 is, out of 255


def match(gun, base, orm, size, parts, materials):
    """One gun's pictures in the M4's black."""
    side = min(max(base.width, orm.width), size)
    sheets = [im.resize((side, side), Image.LANCZOS) for im in (base, orm)]
    blacken(sheets, parts, {m: (0, 0) for m in materials}, side, GUNS[gun]["black"], GLOSS, GUNS[gun].get("keep", ""), GUNS[gun].get("split"))
    return sheets


def blacken(sheets, parts, corners, size, but, gloss=None, keep="", split=None):
    """Paints every piece the same black, whatever its color was. Wear, dirt and engravings stay, as lighter and darker than the paint.
    With `gloss`, bare metal is told from the rest of its piece and painted alike, stains on parts that were nearly
    black already stay faint, and what shines more or less than that comes halfway to it.
    `keep` is what else stays: "lenses", "colors" (those and wood, green paint, brass, shells) or "steel", with softer wear.
    `split` paints what is lighter than that apart from the rest of its piece, for pieces of two shades."""
    side = sheets[0].width
    which = Image.new("I", (side, side), 0)
    draw = ImageDraw.Draw(which)
    kept = [0]
    for i, p in enumerate(parts):
        if p["mat"]["name"] not in corners:
            continue
        piece = pieces(p["P"], p["I"])
        uv = p["U"][p["I"]]
        uv = (uv - np.floor(uv.min(1, keepdims=True) + 1e-4)).clip(0, 1) * (size - 1) + corners[p["mat"]["name"]]
        for k in range(piece.max() + 1):
            kept.append(f"{i}.{k}" in but)
            for t in uv[piece == k]:
                draw.polygon([tuple(c) for c in t], fill=len(kept) - 1, outline=len(kept) - 1)
    which = np.asarray(which)
    near = distance_transform_edt(which == 0, return_distances=False, return_indices=True)
    which = which[near[0], near[1]]  # the margins too, for when it is drawn small
    if gloss:
        which = which * 2 + (np.asarray(sheets[1])[..., 2] > 127)
        kept = np.repeat(kept, 2)
    base = np.asarray(sheets[0]).astype(np.float32)
    if split:
        which = which * 2 + (gaussian_filter(base.mean(2), side / 700) > split)
        kept = np.repeat(kept, 2)
    if keep == "colors":
        soft = gaussian_filter(base, (side / 700, side / 700, 0))
        which = which * 2 + ((np.ptp(soft, axis=2) > .27 * soft.max(2)) & (soft.max(2) > 22))
        kept = np.repeat(kept, 2)
        kept[1::2] = True
    light = base @ np.array([.3, .59, .11], np.float32)
    order = np.argsort(which, axis=None, kind="stable")
    ends = np.searchsorted(which.ravel()[order], np.arange(len(kept) + 1))
    def middle(of):
        return np.array([np.median(of.ravel()[order[a:b]]) if b > a else 1 for a, b in zip(ends, ends[1:])])

    usual = middle(light)
    if keep in ("lenses", "colors"):
        kept = kept | (middle(np.asarray(sheets[1])[..., 1]) < 6)
    if gloss:
        calm = np.maximum(80 - usual, 40)[which]
        paint = BLACK * ((light + calm) / (usual[which] + calm)) ** .8
    else:
        paint = BLACK * (light / np.maximum(usual, 4)[which]) ** .8
    if keep == "steel":
        steel = which % 2 == 1
        base = np.where(steel[..., None], base * (((light + 40) / (usual[which] + 40)) ** .6 * (usual[which] + 1) / (light + 1))[..., None], base).clip(0, 255)
        kept = kept | (np.arange(len(kept)) % 2 == 1)
    kept = np.array(kept)[which]
    sheets[0].paste(Image.fromarray(np.where(kept[..., None], base, paint.clip(0, 150)[..., None]).round().astype(np.uint8)))
    orm = np.array(sheets[1])
    orm[..., 2] = np.where(kept, orm[..., 2], 0)  # paint, not bare metal
    if gloss:
        rough = orm[..., 1].astype(np.float32)
        rough = np.where(kept, rough, rough + (gloss - middle(rough)[which]) / 2)
        orm[..., 1] = rough.clip(0, 255).round().astype(np.uint8)
    sheets[1].paste(Image.fromarray(orm))


def picture(folder, name, plain):
    """A material's picture, or a small plain one where it has none."""
    if name is None:
        return Image.new("RGB", (16, 16), tuple(round(c) for c in plain))
    return Image.open(os.path.join(folder, name.replace(".ktx2", ".jpg"))).convert("RGB")


def shrink(im, size):
    return im.resize((size, size), Image.LANCZOS) if im.width > size else im


def save(gun, i, base, orm, bump, gloss=1024):
    base.save(f"{OUT}/{gun}_{i}_base.jpg", quality=93)
    shrink(orm, gloss).save(f"{OUT}/{gun}_{i}_orm.jpg", quality=93)
    bump.save(f"{OUT}/{gun}_{i}_normal.jpg", quality=95)


def black_glock(base, orm, _name):
    """The source has a brown frame; a Glock 19 is black."""
    b = np.asarray(base).astype(np.float32)
    grey = b @ np.float32([.3, .59, .11])
    brown = np.clip((b[..., 0] - b[..., 2] - 2) / 6, 0, 1)
    b = (grey * (1 - .45 * brown))[..., None].repeat(3, 2)
    return Image.fromarray(np.clip(b, 0, 255).astype(np.uint8)), orm


def black_famas(base, orm, _name):
    """The source is a pale grey with bright scratches; the real one is matt black with little wear."""
    grey = np.asarray(base).astype(np.float32).mean(2)
    grey = np.clip(36 + (grey - np.median(grey)) * .22, 14, 80)
    return Image.fromarray(grey[..., None].repeat(3, 2).astype(np.uint8)), orm


def worn_steel(base, orm, _name):
    """The source is polished enough to mirror a blue sky. Service guns are duller."""
    b = np.asarray(base).astype(np.float32)
    grey = (b @ np.float32([.3, .59, .11]))[..., None]
    o = np.asarray(orm).astype(np.float32)
    o[..., 1] = 95 + o[..., 1] * .6
    return tuple(Image.fromarray(a.clip(0, 255).astype(np.uint8)) for a in (grey + (b - grey) * .4, o))


LOOK = {"glock": black_glock, "glock18": black_glock, "famas": black_famas, "m249": worn_steel, "scar": worn_steel}


def main():
    import shine_guns
    work = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    for gun in sys.argv[2:] or GUNS:
        nodes, names = shape(gun, os.path.join(work, gun))
        if gun == "glock":  # the source is the longer, full-size frame with an extended magazine
            squeeze(nodes, 2, -.088, -.030, .015)
            squeeze({n: m for n, m in nodes.items() if n != "magazine"}, 1, -.100, -.065, .010)
            for tri in nodes["magazine"].values():  # up along the slope of the grip
                tri[..., 2] -= np.clip(-.040 - tri[..., 1], 0, .060) / .060 * .009
            squeeze({"magazine": nodes["magazine"]}, 1, -.100, -.040, .030)
        if gun in ("m82", "rpg7"):
            import paint_barrett
            painted = []
            nodes, names = paint_barrett.paint(nodes, lambda i, *maps: painted.append((i, maps)), gun, names)
            for i, (base, orm, bump) in painted:
                parts = [dict(mat=dict(name=""), P=t.reshape(-1, 8)[:, :3], U=t.reshape(-1, 8)[:, 6:], I=np.arange(len(t) * 3).reshape(-1, 3)) for mats in nodes.values() for t in [mats[i]] if i in mats]
                save(gun, i, *match(gun, base, orm, 2048, parts, {""}), bump)
        elif "pack" in GUNS[gun]:
            nodes, names = pack(gun, os.path.join(work, gun), nodes, names)
        else:
            textures(gun, os.path.join(work, gun), names, {m for mats in nodes.values() for m in mats})
        out = {}
        for n, mats in nodes.items():
            lo, hi = reach(np.concatenate(list(mats.values())))
            origin = np.zeros(3)
            if n == "magazine":
                origin = np.array([0, GUNS[gun].get("seat", hi[1] - .012), (lo[2] + hi[2]) / 2])
            elif n in ("barrel", "bolt"):
                origin[2] = hi[2] if n == "barrel" else 0
            out[n] = (origin.round(4), mats)
            print(gun, n.ljust(9), sum(map(len, mats.values())), "from", (lo * 1000).round(1).tolist(), "to", (hi * 1000).round(1).tolist())
        write_glb(f"{OUT}/{gun}.glb", out, names)
        shine_guns.shine(gun, OUT)


if __name__ == "__main__":
    main()
