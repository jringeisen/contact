"""Gives steel, coated metal and plastic on the guns a shine of their own, all in the same black.

    python3 tools/shine_guns.py [gun ...]     # needs numpy, scipy, Pillow

Works on the finished files in models/guns, and make_guns.py runs it on every gun it builds. Running it again
changes next to nothing. Wood, green paint, brass, cloth and lenses are left alone, and so is the Desert Eagle.
Pieces are picked as "node.piece", or "node/material.piece" on guns with several pictures, numbered the way
pieces() finds them in the .glb; "node.*" is all of a node.
"""
import json
import struct
import sys
from fnmatch import fnmatchcase

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter

# How light, how rough and how much of a metal, out of 255. Metal shows less of its own color, so steel is
# painted lighter to come out just as black.
STEEL = (76, 112, 185)
COATED = (50, 138, 90)  # anodized receivers, rails and scopes
PLASTIC = (40, 172, 0)
DULL = (34, 215, 0)  # for a face that catches the light like a mirror

# The rest of each gun is steel. A function takes the middles of a piece's triangles (x, y, z) for pieces made of two things.
GUNS = {
    "m4": dict(plastic=["body.19", "stock.*"], steel=["body.30"], coated=["body.*", "sight.*", "magazine.*"]),
    "m16": dict(plastic=["body.19", "stock.*"], steel=["body.26"], coated=["body.*", "sight.*", "magazine.*"]),
    "scar": dict(plastic=["body.5", "body.6", "body.7", "body.12", "body.20", "body.21", "body.22", "body.23"], steel=["body.31", "body.32", "body.40"], coated=["body.*", "sight.*"]),
    "famas": dict(steel=["body/0.7", "body/0.11", "body/0.13", "body/0.14", "body/1.0"], plastic=["body*"]),
    "ak47": dict(),
    "mp5": dict(plastic=["body.1", "body.3", "body.21", "stock.0"], coated=["rail.*", "body.*"]),
    "scorpion": dict(coated=["body.*"]),
    "m249": dict(plastic=["body.26", "body.37", "magazine.0"], left=["magazine.1"], coated=["body.*", "sight.*"]),
    "shotgun": dict(plastic=["bolt.0", ("body.0", lambda c: c[:, 2] > .048 + (c[:, 1] + .011) * .41)]),
    "m1014": dict(plastic=["body/0.1", "body/0.2", "body/1.2", "body/1.3", "body/1.15", ("body/1.0", lambda c: c[:, 1] < -.0295 + (c[:, 2] - .087) * .745)],
                  coated=["body/1.0", "body/1.6", "body/1.7", "body/1.8"], left=["loader*"]),
    "m82": dict(plastic=["body.10", "body.14"], coated=["body.*", "scope.*"]),
    "svd": dict(plastic=["body.5"], coated=["body.0", "body.4", "bolt.*"]),
    "m24": dict(plastic=["body/0.*"], coated=["*/1.*"]),  # many parts share one patch of its pictures
    "glock": dict(plastic=["body.*", "magazine.*"]),
    "glock18": dict(plastic=["body.*", "magazine.*"]),
    "rpg7": dict(left=["magazine*"], coated=["body.*"]),
}
KINDS = dict(steel=STEEL, coated=COATED, plastic=PLASTIC, dull=DULL)


def read(path):
    """Every surface of a .glb: (node, material, corners, texture corners)."""
    raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    g, data = json.loads(raw[20:20 + n]), raw[28 + n:]

    def get(i, width):
        a = g["accessors"][i]
        kind = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
        return np.frombuffer(data, kind, a["count"] * width, g["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, width)

    for node in g["nodes"]:
        for p in g["meshes"][node["mesh"]]["primitives"]:
            yield (node["name"], g["materials"][p["material"]]["name"], get(p["attributes"]["POSITION"], 3).astype(float) + node.get("translation", [0, 0, 0]),
                   get(p["attributes"]["TEXCOORD_0"], 2).astype(float), get(p["indices"], 1).reshape(-1, 3).astype(int))


def kind_of(name, spec, middles):
    """What each triangle of a piece is made of."""
    out = np.full(len(middles), "steel", object)
    open_ = np.ones(len(middles), bool)
    for kind in spec:  # the first that fits
        for pick in spec[kind]:
            pick, where = pick if isinstance(pick, tuple) else (pick, None)
            if fnmatchcase(name, pick):
                hit = open_ & (where(middles) if where else True)
                out[hit] = kind
                open_ &= ~hit
    return out


def shine(gun, folder):
    from make_guns import pieces
    if gun not in GUNS:
        return
    found = list(read(f"{folder}/{gun}.glb"))
    several = {n for n, m, *_ in found if len({k for _, k, *_ in found}) > 1}
    for sheet in sorted({m for _, m, *_ in found}):
        files = [f"{folder}/{gun}_{sheet}_{k}.jpg" for k in ("base", "orm")]
        base, orm = [Image.open(f).convert("RGB") for f in files]
        side = base.width
        which = Image.new("I", (side, side), 0)
        draw = ImageDraw.Draw(which)
        kinds = ["left"]
        for node, m, P, U, I in found:
            if m != sheet:
                continue
            piece, middles = pieces(P, I), P[I].mean(1)
            across = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])
            uv = U[I]
            uv = (uv - np.floor(uv.min(1, keepdims=True) + 1e-4)).clip(0, 1) * (side - 1)
            for k in range(piece.max() + 1):
                mine = np.flatnonzero(piece == k)
                made = kind_of(f"{node}/{m}.{k}" if node in several else f"{node}.{k}", GUNS[gun], middles[mine])
                if gun == "ak47" and node == "body":  # the sloping back of the receiver
                    made[(np.abs(across[mine, 2]) > .5 * np.linalg.norm(across[mine], axis=1)) & (middles[mine, 2] > .075) & (middles[mine, 1] > -.03)] = "dull"
                for kind in set(made):
                    kinds.append(kind)
                    for t in uv[mine[made == kind]]:
                        draw.polygon([tuple(c) for c in t], fill=len(kinds) - 1, outline=len(kinds) - 1)
        which = np.asarray(which)
        drawn = which > 0
        near = distance_transform_edt(which == 0, return_distances=False, return_indices=True)
        which = which[near[0], near[1]]  # the margins too, for when it is drawn small
        color = np.asarray(base).astype(np.float32)
        gloss = np.asarray(orm.resize((side, side), Image.LANCZOS)).astype(np.float32)
        soft = gaussian_filter(color, (side / 700, side / 700, 0))
        left = ((np.ptp(soft, axis=2) > .27 * soft.max(2)) & (soft.max(2) > 22)) | (gloss[..., 1] < 6)  # wood, paint, brass, lenses
        light = color @ np.array([.3, .59, .11], np.float32)
        new, shiny = color.copy(), gloss.copy()
        for k, kind in enumerate(kinds):
            if kind == "left":
                continue
            all_of = which == k
            on = all_of & ~left
            if on.sum() < 1 or on.sum() < .3 * all_of.sum():
                continue
            tone, rough, metal = KINDS[kind]
            usual = on & drawn if (on & drawn).any() else on
            new[on] = (light[on] * tone / max(np.median(light[usual]), 4)).clip(0, tone * 2.6)[:, None]
            shiny[on, 1] = (gloss[on, 1] + rough - np.median(gloss[usual, 1])).clip(50, 235)
            shiny[on, 2] = metal
        Image.fromarray(new.round().clip(0, 255).astype(np.uint8)).save(files[0], quality=93)
        Image.fromarray(shiny.round().clip(0, 255).astype(np.uint8)).resize(orm.size, Image.LANCZOS).save(files[1], quality=93)


if __name__ == "__main__":
    import os
    for gun in sys.argv[1:] or GUNS:
        shine(gun, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "models", "guns"))
