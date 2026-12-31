"""Makes the plants of Gannet Island: light models out of flat cards, whose pictures are drawn from plants with up to
millions of triangles (Poly Haven, CC0). Writes models/plants/<name>.glb and textures/plants/<kind>.png.
Run: NODE_MODULES=<folder with meshoptimizer> python3 tools/make_plants.py [fir pine rowan thorn bush low]
Then: godot --headless --import. Growth (scripts/level/growth.gd) puts them on the ground.

Each model has two surfaces: the wood, and the leaves. In the colours of its corners, red is how much light gets there,
green how far it gives in the wind, blue how much it flutters. `<name>` is for near by and `<name>_far` for further
away: three upright pictures through its middle and one that lies flat, for looking down on it."""
import json
import os
import struct
import subprocess
import sys
import tempfile
import urllib.request

import numpy as np
from scipy.cluster.vq import kmeans2
from PIL import Image

import plant_cards as cards

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS, PICTURES = os.path.join(HERE, "..", "models", "plants"), os.path.join(HERE, "..", "textures", "plants")
KEEP = os.environ.get("KEEP", "/tmp/props")
SHEET = 2048
UP = np.array([0, 1, 0], np.float32)
AGENT = {"User-Agent": "contact-make-plants"}


def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=300).read()


def fetch(name, clear=()):
    """A model of Poly Haven's with its pictures, and those that say where a picture is clear."""
    folder = os.path.join(KEEP, name)
    main = os.path.join(folder, name + ".gltf")
    files = None
    if not os.path.exists(main):
        files = json.loads(get("https://api.polyhaven.com/files/" + name))
        f = files["gltf"]["1k"]["gltf"]
        for part, about in f["include"].items():
            path = os.path.normpath(os.path.join(folder, part))
            assert path.startswith(folder + os.sep)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            open(path, "wb").write(get(about["url"]))
        open(main, "wb").write(get(f["url"]))
    for map_ in clear:
        if not any(os.path.exists(f"{folder}/textures/{map_}.{e}") for e in ("exr", "png", "jpg")):
            files = files or json.loads(get("https://api.polyhaven.com/files/" + name))
            url = next(iter(files[map_]["1k"].values()))["url"]
            open(f"{folder}/textures/{map_}.{url.rsplit('.', 1)[1]}", "wb").write(get(url))
    return name


def model(name, **clear):
    fetch(name, clear.values())
    found = {}
    for word, map_ in clear.items():
        found[word] = next(f for f in (f"{map_}.{e}" for e in ("exr", "png", "jpg")) if os.path.exists(f"{KEEP}/{name}/textures/{f}"))
    return cards.load(KEEP, name, found)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


class Mesh:
    def __init__(self):
        self.P, self.N, self.U, self.C, self.I = [], [], [], [], []
        self.n = 0

    def add(self, P, N, U, C, I):
        self.P.append(np.asarray(P, np.float32)); self.N.append(np.asarray(N, np.float32))
        self.U.append(np.asarray(U, np.float32)); self.C.append(np.asarray(C, np.float32))
        self.I.append(np.asarray(I, np.int64).ravel() + self.n)
        self.n += len(P)

    def all(self):
        return [np.concatenate(a) for a in (self.P, self.N, self.U, self.C, self.I)]

    def part(self, picture):
        P, N, U, C, I = self.all()
        return {"P": P, "N": N, "U": U, "I": I, "S": C[:, 0], "picture": picture}


def write(name, *meshes):
    """One .glb with a surface for each mesh. Fronts are wound as Godot wants them after its own import."""
    blob, views, accessors, prims = b"", [], [], []
    for m in meshes:
        P, N, U, C, I = m.all()
        C = np.concatenate([C, np.ones((len(C), 1), np.float32)], 1)
        at = {}
        for key, a, kind, code in [("POSITION", P, "VEC3", 5126), ("NORMAL", N, "VEC3", 5126), ("TEXCOORD_0", U, "VEC2", 5126), ("COLOR_0", C, "VEC4", 5126), ("I", I.astype(np.uint32), "SCALAR", 5125)]:
            views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes})
            accessors.append({"bufferView": len(views) - 1, "componentType": code, "count": len(a), "type": kind})
            if key == "POSITION":
                accessors[-1].update(min=a.min(0).tolist(), max=a.max(0).tolist())
            at[key] = len(accessors) - 1
            blob += a.tobytes()
        indices = at.pop("I")
        prims.append({"attributes": at, "indices": indices, "material": len(prims)})
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}], "meshes": [{"primitives": prims, "name": name}],
         "materials": [{"name": f"{name}_{i}"} for i in range(len(prims))], "buffers": [{"byteLength": len(blob)}], "bufferViews": views, "accessors": accessors}
    text = json.dumps(g, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path = os.path.join(MODELS, name + ".glb")
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    if not os.path.exists(path + ".import"):  # Growth has its own two kinds for near and far, and shaders that bend them
        open(path + ".import", "w").write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\nmeshes/ensure_tangents=false\nmeshes/generate_lods=false\nmeshes/create_shadow_meshes=false\n')
    print(f"{name}: {[len(m.all()[4]) // 3 for m in meshes]} triangles")


def picture(name, image):
    path = os.path.join(PICTURES, name + ".png")
    image.save(path, optimize=True)
    if not os.path.exists(path + ".import"):
        like = open(os.path.join(HERE, "..", "textures", "island", "leaves.png.import")).read()
        open(path + ".import", "w").write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + like[like.index("[params]"):])


def simplify(parts, triangles):
    """Bark and branches with far fewer triangles."""
    P = np.concatenate([p["P"] for p in parts]); N = np.concatenate([p["N"] for p in parts]); U = np.concatenate([p["U"] for p in parts])
    at = np.cumsum([0] + [len(p["P"]) for p in parts])
    I = np.concatenate([p["I"] + a for p, a in zip(parts, at)])
    with tempfile.TemporaryDirectory() as d:
        P.tofile(d + "/p"); np.concatenate([N, U], 1).astype(np.float32).tofile(d + "/a"); I.astype(np.uint32).tofile(d + "/i")
        subprocess.run(["node", os.path.join(HERE, "thin.mjs"), d, str(triangles)], check=True)
        I = np.fromfile(d + "/o", np.uint32)
    used, I = np.unique(I, return_inverse=True)
    return P[used], unit(N[used]), U[used], I


def tube(path, radii, sides, around, shade=1.0, along=1.0):
    """A stem through some points. Its bark goes `around` times round it, and a repeat is `along` metres long."""
    path, radii = np.asarray(path, np.float32), np.asarray(radii, np.float32)
    P, N, U = [], [], []
    done = 0.0
    right = unit(np.cross(path[1] - path[0], [.31, .17, .93]))
    for i, p in enumerate(path):
        way = unit(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)])
        right = unit(right - way * right.dot(way))
        ahead = np.cross(way, right)
        done += np.linalg.norm(p - path[i - 1]) if i else 0
        a = np.arange(sides + 1) * 2 * np.pi / sides
        out = np.cos(a)[:, None] * right + np.sin(a)[:, None] * ahead
        P.append(p + out * radii[i]); N.append(out); U.append(np.stack([np.arange(sides + 1) / sides * around, np.full(sides + 1, -done / along)], 1))
    k = sides + 1
    I = [[r * k + s, (r + 1) * k + s, r * k + s + 1, r * k + s + 1, (r + 1) * k + s, (r + 1) * k + s + 1] for r in range(len(path) - 1) for s in range(sides)]
    P = np.concatenate(P)
    return P, np.concatenate(N), np.concatenate(U), I


def bends(P, tall):
    """How far each place gives in the wind, for a plant that tall: as a mast does."""
    return np.clip(P[:, 1] / tall, 0, 1.3) ** 1.6


def wooden(mesh, P, N, U, I, tall, shade=1.0):
    C = np.stack([np.full(len(P), shade, np.float32) * np.clip(.62 + P[:, 1] * .3, .62, 1), bends(P, tall), np.zeros(len(P))], 1)
    mesh.add(P, N, U, C, I)


def card(mesh, at, right, up, size, cell, light, tall, middle, flutter=1.0, mirrored=False, shift=(0, 0)):
    """A flat piece. It is lit as part of the round crown whose middle is at `middle`, not as the flat thing it is."""
    q = np.array([[-.5, -.5], [.5, -.5], [.5, .5], [-.5, .5]], np.float32)
    P = at + (q[:, :1] * size[0] + shift[0]) * right + (q[:, 1:] * size[1] + shift[1]) * up
    x, y, w, h = cell
    u = q[:, 0] * (-1 if mirrored else 1) + .5
    U = np.stack([x + u * w, y + (.5 - q[:, 1]) * h], 1) / SHEET
    flat = np.cross(right, up)
    out = unit(P - middle)
    N = unit(out * .75 + UP * .45 + flat * np.sign(flat.dot(at - middle) + 1e-6) * .35)
    C = np.stack([np.full(4, light), bends(P, tall), np.full(4, flutter)], 1)
    mesh.add(P, N, U, C, [0, 2, 1, 0, 3, 2])


def crown_light(at, middle, reach, tall_from, tall_to):
    """Darker inside and low down."""
    out = np.linalg.norm((at - middle) / reach)
    high = np.clip((at[1] - tall_from) / (tall_to - tall_from), 0, 1)
    return float(np.clip(.42 + .5 * out ** 1.5, .4, 1.0) * (.72 + .33 * high))


def corners(n):
    """The places of the near pictures on a sheet, eight by four, 256 pixels each."""
    return (n % 8 * 256, n // 8 * 256, 256, 256)


def by_leaf(parts):
    """Notes for each triangle the middle of the leaf or needle spray it belongs to, so that none is cut in two."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    for p in parts:
        t = p["I"].reshape(-1, 3)
        n = len(p["P"])
        links = coo_matrix((np.ones(len(t) * 2, bool), (np.r_[t[:, 0], t[:, 0]], np.r_[t[:, 1], t[:, 2]])), (n, n))
        k, own = connected_components(links, False)
        own = own[t[:, 0]]
        mid = p["P"][t].mean(1)
        count = np.maximum(np.bincount(own, minlength=k), 1)
        middles = np.stack([np.bincount(own, mid[:, i], k) / count for i in range(3)], 1)
        spare = np.random.default_rng(1).random(k)
        p["leaf"], p["spare"] = middles[own], spare[own]
    return parts


def sort_leaves(leaves, wood, k, seed, flat):
    """Gathers leaves into `k` clumps. For each: its middle, a frame (outward, across, off it) and its size."""
    mid = np.concatenate([p["P"][p["I"].reshape(-1, 3)].mean(1) for p in leaves])
    rng = np.random.default_rng(seed)
    some = mid[rng.choice(len(mid), min(len(mid), 40000), False)]
    centres, _ = kmeans2(some, k, 12, minit="++", seed=seed)
    owner = np.argmin(((some[:, None] - centres[None]) ** 2).sum(2), 1) if len(some) * k < 2e7 else kmeans2(some, centres, 1, minit="matrix")[1]
    out = []
    for i in range(k):
        q = some[owner == i]
        if len(q) < 30:
            continue
        c = np.median(q, 0)
        off = np.linalg.eigh(np.cov((q - c).T))[1][:, 0]
        if flat:  # boughs lie flat, whatever a few needles say
            off = unit(off * np.sign(off[1] + 1e-6) + UP * .8)
        way = c * [1, 0, 1]
        way = way if np.linalg.norm(way) > .15 else np.array([np.cos(i * 2.4), 0, np.sin(i * 2.4)])
        right = unit(way - off * way.dot(off))
        across = np.cross(off, right)
        s, t = (q - c) @ right, (q - c) @ across
        lo, hi = np.percentile(s, 2), np.percentile(s, 98)
        lo2, hi2 = np.percentile(t, 2), np.percentile(t, 98)
        c = c + right * (lo + hi) / 2 + across * (lo2 + hi2) / 2
        out.append({"at": c, "right": right, "up": across, "off": off, "size": np.array([hi - lo, hi2 - lo2]) * 1.12 + .04, "n": len(q)})
    return out


def draw_clumps(parts, clumps, first, count, deep):
    """Pictures of the fullest clumps. The others borrow the one whose shape is nearest."""
    order = sorted(range(len(clumps)), key=lambda i: -clumps[i]["n"] / np.prod(clumps[i]["size"]) ** .5)[:count * 2]
    rng = np.random.default_rng(3)
    chosen = sorted(rng.choice(order, min(count, len(order)), False))
    cells, shapes = [], []
    for n, i in enumerate(chosen):
        c = clumps[i]
        frame = np.stack([c["right"], c["up"], c["off"]])
        h = c["size"] / 2
        r = np.append(h, deep)
        near = []
        for p in parts:  # leaves that belong to a ragged round patch, and the twigs under them
            tris = p["I"].reshape(-1, 3)
            m = ((p["leaf"] if "leaf" in p else p["P"][tris].mean(1)) - c["at"]) @ frame.T / r
            out = (np.abs(m[:, :2]) ** 2.4).sum(1) ** (1 / 2.4)
            keep = (np.abs(m[:, 2]) < 1) & (out + (p["spare"] * .45 if "leaf" in p else .12) < .98)
            if keep.any():
                near.append({**p, "I": tris[keep].ravel()})
        x, y, w, t = corners(first + n)
        colour, cover = _local(near, c, frame, h, w - 8, t - 8)
        cells.append(((x + 4, y + 4), colour, cover))
        shapes.append(c["size"][0] / c["size"][1])
    return cells, np.array(shapes)


def _local(parts, c, frame, h, w, t):
    moved = [{**p, "P": p["P"] - c["at"].astype(np.float32)} for p in parts]
    if not moved:
        return np.zeros((t, w, 3), np.float32), np.zeros((t, w), np.float32)
    colour, cover = cards.draw(moved, frame, (-h[0], h[0], -h[1], h[1]), w, t, 3)
    return colour, cover


def far(name, near, sheets, slot, tall, middle, reach):
    """The far kind of a plant, drawn from its near kind. `sheets` are the pictures of its wood and leaves."""
    wood, leaves = near
    parts = [wood.part(sheets[0])] + ([leaves.part(sheets[1])] if leaves else [])
    if leaves:  # clumps stand out from each other, bright on top, as no light will fall on them one by one
        own = np.random.default_rng(len(name)).uniform(.5, 1.35, len(parts[1]["S"]) // 4 + 1).repeat(4)[:len(parts[1]["S"])]
        parts[1]["S"] = (parts[1]["S"] * own * np.clip(.62 + .62 * parts[1]["N"][:, 1], .35, 1.2)).astype(np.float32)
    P = np.concatenate([p["P"] for p in parts])
    r = float(np.abs(P[:, [0, 2]]).max() * 1.02)
    top = float(P[:, 1].max() * 1.01)
    cells, mesh = [], Mesh()
    for i in range(3):
        a = i * np.pi / 3
        right = np.array([np.cos(a), 0, np.sin(a)], np.float32)
        cell = (slot * 4 + i) % 12 * 170, 1024 + (slot * 4 + i) // 12 * 512, 170, 512
        colour, cover = cards.draw(parts, [right, UP, np.cross(right, UP)], (-r, r, 0, top), 162, 504, 4, .5)
        cells.append(((cell[0] + 4, cell[1] + 4), colour, cover))
        inner = (cell[0] + 4, cell[1] + 4, 162, 504)
        q = np.array([[-r, 0], [r, 0], [r, top / 2], [-r, top / 2], [r, top], [-r, top]], np.float32)
        P = q[:, :1] * right + q[:, 1:] * UP
        N = unit((P - middle) * [1, .6, 1] / reach + UP * .55)
        U = np.stack([inner[0] + (q[:, 0] / r * .5 + .5) * inner[2], inner[1] + (1 - q[:, 1] / top) * inner[3]], 1) / SHEET
        C = np.stack([np.ones(6), bends(P, tall), np.zeros(6)], 1)
        mesh.add(P, N, U, C, [0, 2, 1, 0, 3, 2, 3, 4, 2, 3, 5, 4])
    cell = (slot * 4 + 3) % 12 * 170, 1024 + (slot * 4 + 3) // 12 * 512, 170, 170
    colour, cover = cards.draw(parts, [[1, 0, 0], [0, 0, -1], [0, 1, 0]], (-r, r, -r, r), 162, 162, 4, .6)
    cells.append(((cell[0] + 4, cell[1] + 4), colour, cover))
    y = float(middle[1])
    P = np.array([[-r, y, r], [r, y, r], [r, y, -r], [-r, y, -r]], np.float32)
    U = np.array([[0, 1], [1, 1], [1, 0], [0, 0]], np.float32) * 162
    U = (U + [cell[0] + 4, cell[1] + 4]) / SHEET
    mesh.add(P, np.tile(UP, (4, 1)), U, np.stack([np.full(4, .95), bends(P, tall), np.zeros(4)], 1), [0, 2, 1, 0, 3, 2])
    return mesh, cells


def linear(image):
    a = np.asarray(image.convert("RGBA"), np.float32) / 255
    return np.concatenate([a[..., :3] ** 2.2, a[..., 3:]], 2)


def finish(kind, plants, cells, bark):
    """Draws the far kinds from the near ones, then writes the lot. `plants` is [name, wood, leaves, tall, middle, reach]."""
    first = linear(cards.sheet(cells, (SHEET, SHEET)))
    for slot, (name, wood, leaves, tall, middle, reach) in enumerate(plants):
        mesh, more = far(name, (wood, leaves), (bark, first), slot, tall, middle, reach)
        cells = cells + more
        write(name, *([wood, leaves] if leaves else [wood]))
        write(name + "_far", mesh)
    picture(kind, cards.sheet(cells, (SHEET, SHEET)))


def tinted(parts, by):
    return [{**p, "picture": p["picture"] * np.array([*by, 1], np.float32)} for p in parts]


# --- The kinds ---------------------------------------------------------------

def bark_picture():
    fetch_bark = os.path.join(HERE, "..", "textures", "plants", "bark_colour.jpg")
    return linear(Image.open(fetch_bark))


def pieces(part):
    """Which of the loose pieces of a mesh each of its triangles and places belongs to, and how many there are."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    places, same = np.unique(np.round(part["P"], 4), axis=0, return_inverse=True)
    t = same.ravel()[part["I"].reshape(-1, 3)]
    links = coo_matrix((np.ones(len(t) * 2), (np.r_[t[:, 0], t[:, 0]], np.r_[t[:, 1], t[:, 2]])), (len(places), len(places)))
    n, own = connected_components(links, False)
    return places, own, own[t[:, 0]], n


def boughs(own):
    """The boughs of a grown tree that start at its trunk, each with all that hangs on it: where it starts, a frame
    (outward, across, off it), its size, and which triangles of the needles and the bark are its."""
    from scipy.spatial import cKDTree
    trunk = next(p for p in own if "trunk" in p["mat"])["P"]
    bark = next(p for p in own if p["mat"].endswith("_bark"))
    twig = next(p for p in own if p["mat"].endswith("_twig"))
    heights = np.linspace(0, twig["P"][:, 1].max(), 24)
    near = [trunk[np.abs(trunk[:, 1] - h) < .5] for h in heights]
    some = np.array([len(q) > 0 for q in near])
    stem = [np.interp(heights, heights[some], [np.median(q[:, j]) for q in near if len(q)]) for j in (0, 2)]
    gap = lambda q: np.hypot(q[:, 0] - np.interp(q[:, 1], heights, stem[0]), q[:, 2] - np.interp(q[:, 1], heights, stem[1]))
    places, piece, of, n = pieces(bark)
    least = np.full(n, 1e9)
    np.minimum.at(least, piece, gap(places))
    main = np.flatnonzero(least < .22)
    held = np.isin(piece, main)
    tree = cKDTree(places[held])
    owner = np.full(n, -1)
    away, which = tree.query(places)
    for i in range(n):  # twigs of twigs belong to the bough that they start at
        q = np.flatnonzero(piece == i)
        owner[i] = i if i in main else piece[held][which[q[np.argmin(away[q])]]]
    middles = twig["P"][twig["I"].reshape(-1, 3)].mean(1)
    needles = owner[piece[cKDTree(places).query(middles, workers=-1)[1]]]
    out = []
    for i in main:
        q = middles[needles == i]
        if len(q) < 200:
            continue
        wood = places[piece == i]
        base = wood[np.argmin(gap(wood))]
        reach = gap(q)
        right = unit(np.median(q[reach > np.percentile(reach, 92)], 0) - base)
        across = unit(np.cross(UP, right))
        off = np.cross(right, across)
        m = (q - base) @ np.stack([right, across, off]).T
        out.append({"at": base, "right": right, "up": across, "off": off, "n": len(q), "long": np.percentile(m[:, 0], 99.5),
                    "wide": np.percentile(np.abs(m[:, 1]), 98), "deep": np.percentile(np.abs(m[:, 2]), 97),
                    "parts": [{**twig, "I": twig["I"].reshape(-1, 3)[needles == i].ravel()}, {**bark, "I": bark["I"].reshape(-1, 3)[owner[of] == i].ravel()}]})
    return out


def rolled(P, N, I, around, along):
    """The same surface with bark laid round it `around` times, as round a post, with a repeat every `along` metres."""
    I = np.asarray(I).reshape(-1, 3)
    heights = np.linspace(P[:, 1].min(), P[:, 1].max(), 12)
    near = [P[np.abs(P[:, 1] - h) < .8] for h in heights]  # no stem is quite straight
    heights, near = zip(*[(h, q) for h, q in zip(heights, near) if len(q) > 5])
    x, z = (P[:, j] - np.interp(P[:, 1], heights, [(q[:, j].min() + q[:, j].max()) / 2 for q in near]) for j in (0, 2))
    a = np.arctan2(z, x)[I] / (2 * np.pi)
    a = a - np.round(a - a[:, :1])  # none of its triangles reaches back round the whole stem
    U = np.stack([a * around, -P[:, 1][I] / along], 2).reshape(-1, 2)
    return P[I].reshape(-1, 3), N[I].reshape(-1, 3), U, np.arange(I.size)


def grown(kind, source, sizes, young):
    """Conifers as they stand in a wood, from grown ones. Each bough is a picture of a real bough, on a card folded
    along its stem, and most have a second one upright. The cards are cut to what is on their pictures."""
    parts = model(source, twig="twig_alpha")
    plants, cells = [], []
    wide, high = 512, 256
    for k, letter in enumerate("abc"):
        own = [p for p in parts if f"_{letter}_" in p["node"]]
        trunk = next(p for p in own if "trunk" in p["mat"])
        foot = trunk["P"][trunk["P"][:, 1] < .4]
        for p in own:
            p["P"] = ((p["P"] - np.array([foot[:, 0].mean(), 0, foot[:, 2].mean()])) * sizes[k]).astype(np.float32)
        tall = float(max(p["P"][:, 1].max() for p in own))
        all_ = boughs(own)
        full = sorted(all_, key=lambda b: -b["n"] / (b["long"] * b["wide"]))[:len(all_) // 2]
        full.sort(key=lambda b: b["long"])
        rng = np.random.default_rng(k)
        shots = []
        for b in [full[int(i)] for i in np.linspace(len(full) * .2, len(full) - 1, 5)]:
            n = len(cells)
            x, y = n % 4 * wide + 4, n // 4 * high + 4
            moved = [{**p, "P": p["P"] - b["at"].astype(np.float32)} for p in b["parts"]]
            colour, cover = cards.draw(moved, [b["right"], b["up"], b["off"]], (0, b["long"], -b["wide"], b["wide"]), wide - 8, high - 8, 3)
            cells.append(((x, y), colour, cover))
            shots.append({"at": (x, y), "shape": b["long"] / b["wide"], "cover": cover > .12})
        look = {"x": wide - 8, "y": high - 8}

        def piece(mesh, b, shot, u0, u1, v0, v1, place, mirrored, middle, dim):
            """The part of a picture from u0 to u1 along and v0 to v1 across, cut to what is there."""
            c = shot["cover"][:, int(u0 * look["x"]):int(u1 * look["x"])]
            c = c[int((v0 + 1) / 2 * look["y"]):int((v1 + 1) / 2 * look["y"])]
            rows, cols = np.flatnonzero(c.any(1)), np.flatnonzero(c.any(0))
            if c.sum() < 40:
                return
            v0, v1 = v0 + rows[0] / look["y"] * 2, v0 + (rows[-1] + 1) / look["y"] * 2
            u0, u1 = u0 + cols[0] / look["x"], u0 + (cols[-1] + 1) / look["x"]
            q = np.array([[u0, v0], [u1, v0], [u1, v1], [u0, v1]], np.float32)
            U = np.stack([shot["at"][0] + q[:, 0] * look["x"], shot["at"][1] + (q[:, 1] + 1) / 2 * look["y"]], 1) / SHEET
            P = b["at"] + place(q[:, 0], q[:, 1] * mirrored)
            N = unit(unit(P - middle) * .6 + UP * .55)
            light = (.36 + .64 * q[:, 0] ** .9) * (.7 + .3 * np.clip((P[:, 1] / tall - .25) / .75, 0, 1)) * dim
            mesh.add(P, N, U, np.stack([light, bends(P, tall), q[:, 0]], 1), [0, 1, 2, 0, 2, 3])

        def crown(mesh, some):
            for b in some:
                shot = shots[np.argsort([abs(np.log(s["shape"] * b["wide"] / b["long"])) for s in shots])[rng.integers(3)]]
                mirrored = 1 if rng.random() < .5 else -1
                middle = np.array([0, b["at"][1] - b["long"] * .5, 0])
                R = np.stack([b["right"], b["up"], b["off"]])
                bough = lambda u, v: np.stack([u * b["long"], v * b["wide"], -.1 * b["long"] * u ** 2 - .22 * np.abs(v) * b["wide"] + .03 * b["long"]], 1) @ R
                for u0, u1 in ((0, .5), (.5, 1)) if b["long"] > 1.6 * sizes[k] else ((0, 1),):
                    for v0, v1 in ((-1, 0), (0, 1)):
                        piece(mesh, b, shot, u0, u1, v0, v1, bough, mirrored, middle, 1.0)
                if b["long"] > 1.1 * sizes[k]:
                    down = unit(b["off"] + b["up"] * rng.uniform(-.5, .5))
                    side = max(b["deep"], b["wide"] * .35)
                    upright = lambda u, v: np.outer(u * b["long"], b["right"]) + np.outer(v * side - .05, down)
                    piece(mesh, b, shot, 0, 1, -1, 1, upright, mirrored, middle, .9)

        wood, leaves = Mesh(), Mesh()
        P, N, U, I = simplify([trunk], 420)
        P, N, U, I = rolled(P, N, I, 2, 1.4)
        wooden(wood, P, N, U, I, tall)
        P, N, U, I = simplify([p for p in own if "dead" in p["mat"]], 160)
        wooden(wood, P, N, P[:, :2] * .8, I, tall, .7)
        crown(leaves, all_)
        plants.append((f"{kind}_{letter}", wood, leaves, tall, np.array([0, tall * .6, 0]), np.array([tall * .2, tall * .45, tall * .2])))
        if young and k == 1:  # the crown alone, standing on the ground, as those that grow in the open look
            wood, leaves = Mesh(), Mesh()
            low = np.percentile([b["at"][1] for b in all_], 12)
            s = young / (tall - low)
            for b in all_:
                for word in ("at",):
                    b[word] = (b[word] - UP * low) * s
                for word in ("long", "wide", "deep"):
                    b[word] = b[word] * s * (1.35 if word != "deep" else 1.2)
            before, tall, sizes = tall, young, [*sizes[:k], sizes[k] * s, *sizes[k + 1:]]
            crown(leaves, [b for b in all_ if b["at"][1] > .05])
            wooden(wood, *tube([[0, h, 0] for h in np.linspace(-.2, tall * .95, 6)], [.07 * (1 - max(h, 0) / tall) + .006 for h in np.linspace(-.2, tall * .95, 6)], 6, 2, along=1.4), tall)
            extra = ("fir_young", wood, leaves, tall, np.array([0, tall * .5, 0]), np.array([tall * .28, tall * .55, tall * .28]))
    finish(kind, plants + ([extra] if young else []), cells, bark_picture())


def fir():
    grown("fir", "fir_tree_01", [.8, .92, .86], 4.6)


def pine():
    grown("pine", "pine_tree_01", [.78, .95, .84], 0)


def leafy(kind, source, clear, trunk, names, triangles, clumps_n, tint, shapes_of, blob=.45, fuller=1.45):
    """Broad-leaved plants: real stems with fewer triangles, and the leaves on cards."""
    parts = tinted(model(source, **clear), tint)
    nodes = list(dict.fromkeys(p["node"] for p in parts))
    plants, cells, first = [], [], 0
    each = 32 // len(names)
    for k, (name, node) in enumerate(names):
        own = [p for p in parts if p["node"] == nodes[node]]
        Q = np.concatenate([p["P"] for p in own])
        base = Q[Q[:, 1] < Q[:, 1].min() + .06].mean(0)
        base[1] = max(Q[:, 1].min(), 0)
        own = [{**p, "P": (p["P"] - base).astype(np.float32)} for p in own]
        leaves = [p for p in own if any(word in p["mat"] for word in clear)]
        wood = [p for p in own if p["mat"] in trunk]
        by_leaf(leaves)
        clumps = sort_leaves(leaves, wood, clumps_n, k + 5, False)
        got, shapes = draw_clumps([p for p in own], clumps, first, each, blob)
        cells += got
        for shape_name, change in shapes_of(name):
            w, l = Mesh(), Mesh()
            tall = Q[:, 1].max() - base[1]
            P, N, U, I = simplify(wood, triangles)
            P2 = change(P)
            wooden(w, P2, N, U, I.reshape(-1, 3), change(np.array([[0, tall, 0]]))[0, 1])
            all_ = change(np.array([c["at"] for c in clumps]))
            middle = np.median(all_, 0)
            reach = np.percentile(np.abs(all_ - middle), 92, 0) + .3
            grown = change(np.array([[0, tall, 0]]))[0, 1]
            rng = np.random.default_rng(k)
            much = grown / tall
            for c, at in zip(clumps, all_):
                pick = np.argsort(np.abs(np.log(shapes / (c["size"][0] / c["size"][1]))))[:4][rng.integers(min(4, len(shapes)))]
                light = crown_light(at, middle, reach, middle[1] - reach[1], middle[1] + reach[1])
                size = c["size"] * much * fuller
                card(l, at, c["right"], c["up"], size, corners(first + pick), light, grown, middle, mirrored=rng.random() < .5)
                off = unit(c["off"] + rng.normal(0, .5, 3))  # a second one across it, so that no clump is seen edge on
                right = unit(np.cross(off, c["up"]) * .2 + c["off"])
                up = unit(np.cross(np.cross(right, c["up"]), right))
                card(l, at, right, up, size * [.8, .95], corners(first + rng.integers(len(shapes))), light * .95, grown, middle)
            plants.append((shape_name, w, l if not shape_name.startswith("snag") else None, grown, middle, reach))
        first += len(got)
    bark = [p for p in parts if p["mat"] in trunk][0]["picture"]
    finish(kind, plants, cells, bark)
    for part, theirs in (("colour", "diff"), ("normal", "nor_gl")):
        stem = {"rowan": "", "thorn": "", "bush": ""}[kind]
        im = Image.open(f"{KEEP}/{source}/textures/{source}_{stem}{theirs}_1k.jpg").convert("RGB")
        jpg(im, f"{kind}_bark_{part}", 1024 if part == "colour" else 512)


def jpg(im, name, across):
    path = os.path.join(PICTURES, name + ".jpg")
    im.resize((across, across), Image.LANCZOS).save(path, quality=90, subsampling=0)
    if not os.path.exists(path + ".import"):
        like = open(os.path.join(HERE, "..", "textures", "scanned", f"brick_{'normal' if 'normal' in name else 'colour'}.jpg.import")).read()
        open(path + ".import", "w").write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + like[like.index("[params]"):])


def rowan():
    def shapes_of(name):
        yield "rowan_a", lambda P: P * [1.55, 1.6, 1.55]
        yield "rowan_b", lambda P: np.stack([P[:, 2] * 1.35 + (P[:, 1] * .06) ** 2 * 3, P[:, 1] * 1.8, -P[:, 0] * 1.35], 1)
        yield "rowan_c", lambda P: np.stack([-P[:, 0] * 1.75, P[:, 1] * 1.35, P[:, 2] * 1.6], 1)
        # Dead ones, without a leaf.
        yield "snag_a", lambda P: np.stack([P[:, 2] * 1.0, P[:, 1] * 1.55, P[:, 0] * 1.2], 1)
        yield "snag_b", lambda P: np.stack([P[:, 0] * 1.25 + P[:, 1] * .13, P[:, 1] * 1.2, -P[:, 2] * .9], 1)
    leafy("rowan", "tree_small_02", {"leaves": "leaves_alpha"}, ["tree_small_02_trunk", "tree_small_02_branches"], [("rowan", 0)], 900, 230, (.80, .74, .70), shapes_of, .13, 1.4)


def thorn():
    """Low trees that the sea wind has bent over: they lean towards +x."""
    def lean(by, tall, wide):
        return lambda P: np.stack([P[:, 0] * wide + np.maximum(P[:, 1], 0) ** 1.6 * by, P[:, 1] * tall - np.maximum(P[:, 0], 0) * .12 * (P[:, 1] > 1), P[:, 2] * wide * .85], 1)

    def shapes_of(name):
        yield "thorn_a", lean(.30, 1.0, .9)
        turned = lean(.42, .92, .85)
        yield "thorn_b", lambda P: turned(np.stack([-P[:, 2], P[:, 1], P[:, 0]], 1))
    leafy("thorn", "island_tree_02", {"leaves": "leaves_alpha"}, ["island_tree_02", "island_tree_02_branches"], [("thorn", 0)], 1000, 200, (.72, .80, .70), shapes_of, .13, 1.4)


def bush():
    def shapes_of(name):
        yield name, lambda P: P * [.78, .62, .78]
    leafy("bush", "searsia_lucida", {"leaves": "Alpha", "twigs": "Alpha"}, ["searsia_lucida"], [("bush_a", 0), ("bush_b", 1), ("bush_c", 2)], 160, 44, (.62, .72, .60), shapes_of, .4)


def low():
    """Grass, weeds and ferns: all on one sheet."""
    names, cells, made = {}, [], []
    grass = model("grass_medium_01", grass="Alpha")
    dry = model("grass_medium_02", grass="Alpha")
    nettle = model("nettle_plant", nettle="Alpha")
    dandelion = model("dandelion_01", dandelion="Alpha")
    weed = model("weed_plant_02", weed="Alpha")
    rng = np.random.default_rng(4)

    def of(parts, word):
        own = [p for p in parts if word in p["node"]]
        P = np.concatenate([p["P"] for p in own])
        lo = P[:, 1].min()
        base = P[P[:, 1] < lo + .02].mean(0)
        return [{**p, "P": (p["P"] - [base[0], max(lo, 0), base[2]]).astype(np.float32)} for p in own]

    def bed(slot, wide, tall, clumps, tint=(1, 1, 1)):
        """A strip of many clumps side by side: slot (column, row, columns), 256 pixels high."""
        parts = []
        for source, count, size in clumps:
            for i in range(count):
                x = (i + rng.random()) / count * wide - wide / 2
                a, s = rng.uniform(0, 6.3), size * rng.uniform(.75, 1.15) * (1.08 - .5 * (abs(x) / wide * 2) ** 2)
                R = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]]) * s
                for p in source[rng.integers(len(source))]:
                    parts.append({**p, "P": (p["P"] @ R.T + [np.sign(x) * wide / 2 * (abs(x) / wide * 2) ** 1.25 * .84, 0, rng.uniform(-.1, .1)]).astype(np.float32), "N": (p["N"] @ R.T).astype(np.float32)})
        x, y, n = slot
        w = 256 * n
        colour, cover = cards.draw(parts, np.eye(3), (-wide / 2, wide / 2, 0, tall), w - 8, 252, 5, .45)
        cells.append(((x * 256 + 4, y * 256 + 4), colour * tint, cover))

    green = [of(grass, w) for w in ("small_a", "small_b", "mid_a", "mid_c", "large_a", "large_c")]
    stalks = [of(grass, w) for w in ("tall_a", "tall_b", "tall_c", "mid_b")]
    pale = [of(dry, "_" + w) for w in "abcde"]
    meadow = (.92, .80, .62)
    # Row 0 and 1: meadow, green and dry. Row 2: short turf, dune grass. Row 3: weeds. Below: ferns.
    bed((0, 0, 2), .8, .4, [(green, 26, 1.25), (stalks, 5, 1.1), (pale, 5, .9)], meadow)
    bed((2, 0, 2), .8, .4, [(green, 24, 1.3), (stalks, 9, 1.15), (pale, 3, .9)], meadow)
    bed((4, 0, 2), .8, .4, [(green, 15, 1.2), (pale, 16, .95), (stalks, 4, 1.1)], (.95, .80, .62))
    bed((6, 0, 2), .8, .4, [(green, 7, 1.1), (pale, 24, .95)], (.92, .78, .60))
    bed((0, 1, 2), .8, .4, [(green, 34, .85)], meadow)
    bed((2, 1, 2), .8, .4, [(green, 30, .8), (pale, 4, .6)], meadow)
    bed((4, 1, 2), .8, .4, [(pale, 30, 1.0)], (.80, .74, .58))
    bed((6, 1, 2), .8, .4, [(pale, 26, 1.05), (green, 4, 1.0)], (.80, .74, .58))
    bed((0, 2, 2), .6, .3, [([of(dandelion, w) for w in ("_c_", "_d_", "_e_", "_a_")], 5, 1.0), (green, 9, .7)], (.85, .85, .75))
    bed((2, 2, 2), .6, .3, [([of(weed, f"_{w}_") for w in "abcde"], 7, 1.0), (green, 7, .8)], (.85, .85, .75))
    bed((4, 2, 2), 1.0, .5, [([of(nettle, w) for w in ("tall_a", "tall_b", "medium_a")], 22, 2.0), (green, 8, 1.1)], (.80, .85, .70))
    # Bracken: a frond is worked out, as no free model of one was found.
    for n in range(2):
        cells.append(((n * 512 + 1024, 768), *frond(np.random.default_rng(n), 504, 248, brown=.15 + .55 * n)))
    cells.append(((0, 768), *litter(rng)))
    image = cards.sheet(cells, (SHEET, 1024))
    picture("low", image)

    def tuft(name, cells_of, wide, tall, blades, leaning=.25):
        m = Mesh()
        for i in range(blades):
            a = np.pi * i / blades + .3
            right = np.array([np.cos(a), 0, np.sin(a)])
            up = unit(UP + np.cross(right, UP) * leaning * (1 if i % 2 else -1))
            x, y, n = cells_of[i % len(cells_of)]
            q = np.array([[-.5, 0], [.5, 0], [.5, 1], [-.5, 1]], np.float32)
            P = q[:, :1] * wide * right + q[:, 1:] * tall * up + np.cross(right, UP) * .06 * (i - blades / 2)
            U = np.stack([(x + q[:, 0] * .98 * n + .5 * n) * 256 / SHEET, (y + 1 - q[:, 1] * .985) * 256 / 1024], 1)
            m.add(P, np.tile(UP, (4, 1)), U, np.stack([np.where(q[:, 1] > .5, 1.0, .45), q[:, 1], q[:, 1]], 1), [0, 2, 1, 0, 3, 2])
        write(name, m)

    tuft("grass_meadow", [(0, 0, 2), (2, 0, 2)], .8, .34, 2)
    tuft("grass_dry", [(4, 0, 2), (6, 0, 2)], .8, .34, 2)
    tuft("grass_short", [(0, 1, 2), (2, 1, 2)], .8, .26, 2)
    tuft("grass_dune", [(4, 1, 2), (6, 1, 2)], .8, .42, 2)
    tuft("weeds", [(0, 2, 2), (2, 2, 2)], .55, .26, 2)
    tuft("nettles", [(4, 2, 2)], .9, .46, 3)
    for n in range(2):
        fern(f"fern_{'ab'[n]}", n)


def frond(rng, w, h, brown):
    """A frond of bracken, seen from above, its foot at the left. Drawn four times as large."""
    from PIL import ImageDraw
    k = 4
    colour, cover = Image.new("RGB", (w * k, h * k)), Image.new("L", (w * k, h * k))
    a, b = ImageDraw.Draw(colour), ImageDraw.Draw(cover)
    green, old = np.array([88, 112, 42]), np.array([142, 98, 48])

    def shape(points, tone):
        points = [tuple(p) for p in points]
        a.polygon(points, fill=tuple(int(c) for c in np.clip(tone, 0, 255)))
        b.polygon(points, fill=255)

    def leaf(at, way, long, wide, tone):
        across = np.array([-way[1], way[0]])
        shape([at - across * wide * .5, at + way * long * .5 - across * wide * .55, at + way * long, at + way * long * .5 + across * wide * .55, at + across * wide * .5], tone)

    W, H = w * k, h * k
    n = 24
    for i in range(n):
        f = (i + .5) / n
        x = W * (.13 + .85 * f)
        long = H * .49 * (np.sin(np.pi * min(1, f * 1.7 + .32)) if f < .11 else 1.02 - f) ** .85
        for side in (-1, 1):
            way = unit(np.array([.42 + .2 * f, side * 1.0]) + rng.normal(0, .035, 2))
            aged = brown * rng.uniform(.3, 1.7)
            tone = (green * (1 - min(aged, 1)) + old * min(aged, 1)) * rng.uniform(.8, 1.1)
            root = np.array([x, H / 2])
            m = max(4, int(long / (H * .0245)))
            for j in range(m):
                g = (j + .4) / m
                at = root + way * long * g
                size = H * .055 * (1.05 - g) ** .7 * (1.15 - f * .6)
                for s in (-1, 1):
                    turn = np.array([way[0] * .5 - s * way[1] * .87, way[1] * .5 + s * way[0] * .87])
                    leaf(at, turn, size, H * .021, tone * (1.0 + .12 * s) * rng.uniform(.9, 1.08))
            shape([root - [2 * k, 0], root + [2 * k, 0], root + way * long], tone * .75)
    shape([[0, H / 2 - 3.4 * k], [0, H / 2 + 3.4 * k], [W * .97, H / 2]], (green * .5 + old * .6) * .9)
    c = np.asarray(colour.resize((w, h), Image.BOX), np.float32) / 255
    v = np.asarray(cover.resize((w, h), Image.BOX), np.float32) / 255
    return (c ** 2.0) * 1.0, v


def fern(name, n):
    m = Mesh()
    rng = np.random.default_rng(n + 2)
    count = 8
    for i in range(count):
        a = 2 * np.pi * (i + rng.uniform(-.25, .25)) / count
        out = np.array([np.cos(a), 0, np.sin(a)])
        long, wide, high = rng.uniform(.6, .85), rng.uniform(.34, .44), rng.uniform(.24, .36)
        side = np.cross(UP, out)
        cell = (1024 + rng.integers(2) * 512 if n else 1024 + (0 if rng.random() < .8 else 512), 768)
        P, N, U, C = [], [], [], []
        for j in range(4):
            f = j / 3
            at = out * long * f * (1 - .12 * f) + UP * high * np.sin(f * 2.35) * 1.25
            for s in (-.5, .5):
                P.append(at + side * wide * s * (1 if j else .8) - UP * abs(s) * .05)
                N.append(unit(UP + out * (f - .3)))
                U.append([(cell[0] + f * 504) / SHEET, (cell[1] + (s + .5) * 248) / 1024])
                C.append([.5 + .5 * f, f * .6, f])
        I = [[2 * j, 2 * j + 1, 2 * j + 2, 2 * j + 1, 2 * j + 3, 2 * j + 2] for j in range(3)]
        m.add(P, N, U, C, I)
    write(name, m)


def litter(rng):
    """Nothing yet: room on the sheet for fallen leaves."""
    return np.zeros((8, 8, 3), np.float32), np.zeros((8, 8), np.float32)


def bark():
    for part, theirs in (("colour", "diff"), ("normal", "nor_gl")):
        path = os.path.join(KEEP, f"pine_bark_{part}.jpg")
        if not os.path.exists(path):
            open(path, "wb").write(get(f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/pine_bark/pine_bark_{theirs}_1k.jpg"))
        jpg(Image.open(path).convert("RGB"), f"bark_{part}", 1024 if part == "colour" else 512)


if __name__ == "__main__":
    os.makedirs(MODELS, exist_ok=True)
    os.makedirs(PICTURES, exist_ok=True)
    for kind in sys.argv[1:] or ["bark", "fir", "pine", "rowan", "thorn", "bush", "low"]:
        globals()[kind]()
