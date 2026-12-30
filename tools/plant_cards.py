"""Draws parts of a detailed plant model straight from the side, for the flat cards that tools/make_plants.py
builds light plants from. Needs numpy, numba, pillow and OpenEXR."""
import json

import numba as nb
import numpy as np
from PIL import Image

KINDS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
_pictures = {}


def load(folder, name, alphas=None):
    """All parts of a glTF, in metres where they stand: a list of dicts with P, N, U, I, its node, and its picture.
    `alphas` gives, for a word in a material's name, the file that says where its picture is clear."""
    g = json.load(open(f"{folder}/{name}/{name}.gltf"))
    raw = [np.fromfile(f"{folder}/{name}/{b['uri']}", np.uint8) for b in g["buffers"]]

    def read(i):
        a = g["accessors"][i]
        v = g["bufferViews"][a["bufferView"]]
        t, n = KINDS[a["componentType"]], WIDE[a["type"]]
        assert v.get("byteStride", 0) in (0, np.dtype(t).itemsize * n)
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return raw[v["buffer"]][at:at + np.dtype(t).itemsize * n * a["count"]].copy().view(t).reshape(-1, n)

    out = []

    def walk(i, m):
        node = g["nodes"][i]
        if "matrix" in node:
            own = np.array(node["matrix"]).reshape(4, 4).T
        else:
            own = np.eye(4)
            x, y, z, w = node.get("rotation", [0, 0, 0, 1])
            turn = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                             [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                             [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
            own[:3, :3] = turn * np.array(node.get("scale", [1, 1, 1]))
            own[:3, 3] = node.get("translation", [0, 0, 0])
        m = m @ own
        for p in g["meshes"][node["mesh"]]["primitives"] if "mesh" in node else []:
            mat = g["materials"][p["material"]]
            uri = g["images"][g["textures"][mat["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]]["uri"]
            clear = next((f for word, f in (alphas or {}).items() if word in mat["name"]), None)
            out.append({"node": node.get("name", ""), "mat": mat["name"],
                        "P": (read(p["attributes"]["POSITION"]) @ m[:3, :3].T + m[:3, 3]).astype(np.float32),
                        "N": (read(p["attributes"]["NORMAL"]) @ np.linalg.inv(m[:3, :3])).astype(np.float32),
                        "U": (read(p["attributes"]["TEXCOORD_0"]) if "TEXCOORD_0" in p["attributes"] else np.zeros((g["accessors"][p["attributes"]["POSITION"]]["count"], 2))).astype(np.float32), "I": read(p["indices"]).ravel().astype(np.int64),
                        "picture": picture(f"{folder}/{name}/{uri}", clear and f"{folder}/{name}/textures/{clear}")})
        for c in node.get("children", []):
            walk(c, m)

    for r in g["scenes"][0]["nodes"]:
        walk(r, np.eye(4))
    return out


def picture(path, clear=None):
    """As linear light, with how much there is of it."""
    if (path, clear) not in _pictures:
        a = np.asarray(Image.open(path).convert("RGBA"), np.float32) / 255
        a = np.concatenate([a[..., :3] ** 2.2, a[..., 3:]], 2)
        if clear:
            if clear.endswith(".exr"):
                import OpenEXR
                k = np.asarray(next(iter(OpenEXR.File(clear).channels().values())).pixels, np.float32)
                k = k[..., 0] if k.ndim == 3 else k
            else:
                k = np.asarray(Image.open(clear).convert("L"), np.float32) / 255
            a[..., 3] = np.asarray(Image.fromarray(k).resize((a.shape[1], a.shape[0]), Image.BILINEAR))
        _pictures[path, clear] = a
    return _pictures[path, clear]


@nb.njit(cache=True)
def _fill(P, U, S, I, tex, w, h, deep, out):
    th, tw = tex.shape[:2]
    for t in range(0, len(I), 3):
        a, b, c = I[t], I[t + 1], I[t + 2]
        x0, y0, x1, y1, x2, y2 = P[a, 0], P[a, 1], P[b, 0], P[b, 1], P[c, 0], P[c, 1]
        d = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(d) < 1e-9:
            continue
        for y in range(max(0, int(min(y0, y1, y2) - .5)), min(h - 1, int(max(y0, y1, y2) + .5)) + 1):
            for x in range(max(0, int(min(x0, x1, x2) - .5)), min(w - 1, int(max(x0, x1, x2) + .5)) + 1):
                p, q = x + .5, y + .5
                k1 = ((p - x0) * (y2 - y0) - (x2 - x0) * (q - y0)) / d
                k2 = ((x1 - x0) * (q - y0) - (p - x0) * (y1 - y0)) / d
                k0 = 1 - k1 - k2
                if k0 < 0 or k1 < 0 or k2 < 0:
                    continue
                z = k0 * P[a, 2] + k1 * P[b, 2] + k2 * P[c, 2]
                if z <= deep[y, x]:
                    continue
                tx = int(((k0 * U[a, 0] + k1 * U[b, 0] + k2 * U[c, 0]) % 1.0) * tw) % tw
                ty = int(((k0 * U[a, 1] + k1 * U[b, 1] + k2 * U[c, 1]) % 1.0) * th) % th
                if tex[ty, tx, 3] < .4:
                    continue
                deep[y, x] = z
                s = k0 * S[a] + k1 * S[b] + k2 * S[c]
                for k in range(3):
                    out[y, x, k] = tex[ty, tx, k] * s


def draw(parts, axes, box, w, h, fine=4, shade=.5):
    """What one sees along -axes[2], with axes[0] to the right and axes[1] up, of the ground `box` (left, right, bottom,
    top). Returns colour times cover, and cover. Leaves deeper down are darker, by up to `shade`."""
    axes = np.asarray(axes, np.float32)
    deep = np.full((h * fine, w * fine), -1e9)
    out = np.zeros((h * fine, w * fine, 3), np.float32)
    seen = [p["P"] @ axes.T for p in parts]
    lo, hi = min(q[:, 2].min() for q in seen), max(q[:, 2].max() for q in seen)
    for p, q in zip(parts, seen):
        s = (1 - shade * (hi - q[:, 2]) / max(hi - lo, 1e-3)).astype(np.float32)
        if "S" in p:
            s = s * p["S"]
        n = np.abs((p["N"] @ axes.T)[:, 2])
        s = s * (.75 + .25 * n / np.maximum(np.linalg.norm(p["N"], axis=1), 1e-6))
        q = np.stack([(q[:, 0] - box[0]) / (box[1] - box[0]) * w * fine, (box[3] - q[:, 1]) / (box[3] - box[2]) * h * fine, q[:, 2]], 1).astype(np.float64)
        _fill(q, p["U"], s.astype(np.float32), p["I"], p["picture"], w * fine, h * fine, deep, out)
    small = lambda a: a.reshape(h, fine, w, fine, -1).mean((1, 3))
    return small(out), small((deep > -1e8).astype(np.float32)[..., None])[..., 0]


def only(parts, keep):
    """The triangles of some parts whose middles `keep` says yes to."""
    out = []
    for p in parts:
        t = p["I"].reshape(-1, 3)
        t = t[keep(p["P"][t].mean(1))]
        if len(t):
            out.append({**p, "I": t.ravel()})
    return out


def sheet(cells, size):
    """Pictures laid at their places on one sheet, with the colour of the edges carried on into the clear parts, so
    that no dark rims show. `cells` is a list of ((left, top), colour times cover, cover)."""
    colour, cover = np.zeros((size[1], size[0], 3), np.float32), np.zeros((size[1], size[0]), np.float32)
    for (x, y), c, a in cells:
        colour[y:y + c.shape[0], x:x + c.shape[1]] = c
        cover[y:y + c.shape[0], x:x + c.shape[1]] = a
    pyramid = [(colour, cover)]
    while min(pyramid[-1][1].shape) > 1:
        c, a = pyramid[-1]
        half = lambda q: q.reshape(q.shape[0] // 2, 2, q.shape[1] // 2, 2, -1).mean((1, 3))
        pyramid.append((half(c), half(a[..., None])[..., 0]))
    full = None
    for c, a in reversed(pyramid):
        own = c / np.maximum(a, 1e-4)[..., None]
        if full is None:
            full = own
        else:
            full = full.repeat(2, 0).repeat(2, 1)
            k = np.clip(a * 4, 0, 1)[..., None]
            full = own * k + full * (1 - k)
    rgb = np.clip(full, 0, 1) ** (1 / 2.2)
    return Image.fromarray((np.dstack([rgb, np.clip(cover, 0, 1)]) * 255 + .5).astype(np.uint8), "RGBA")
