"""Works out the light that reaches the scanned part of a level by bouncing off the ground and
walls, and how much sky each place sees. Run it again after moving anything there, or
changing the sun, the sky or a surface. Needs a screen, numpy and embreex.
Run: python3 tools/bake_light.py kestrel kestrel_corner   -> writes data/light/kestrel_corner.res"""
import json
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
GODOT = os.environ.get("GODOT", "godot")
CELL = .5  # metres
RAYS = 256
BOUNCES = 4
FACES = np.array([[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]], np.float32)


def godot(level, *args):
    subprocess.run([GODOT, "--path", ROOT, "--rendering-method", "forward_plus", "--resolution", "64x64",
                    "res://tools/bake_light.tscn", "--", *args], check=True, env={**os.environ, "LEVEL": level})


def sphere(n):
    """n directions spread evenly."""
    k = np.arange(n) + .5
    y = 1 - 2 * k / n
    a = k * np.pi * (1 + 5 ** .5)
    r = np.sqrt(1 - y * y)
    return np.stack([r * np.cos(a), y, r * np.sin(a)], 1).astype(np.float32)


def bake(folder):
    about = json.load(open(folder + "/level.json"))
    tris = np.fromfile(folder + "/points.bin", np.float32).reshape(-1, 3, 3)
    colours = np.fromfile(folder + "/colours.bin", np.float32).reshape(-1, 4)[:, :3]
    across = about["sky"]
    sky = np.fromfile(folder + "/sky.bin", np.float32).reshape(6, across, across, 3) * about["sky_energy"]
    normals = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    normals /= np.linalg.norm(normals, axis=1, keepdims=True) + 1e-12
    normals = -normals  # Godot winds the front clockwise
    scene = rtcore_scene.EmbreeScene()
    TriangleMesh(scene, tris)
    start, size = np.array(about["from"], np.float32), np.array(about["size"], np.float32)
    n = np.round(size / CELL).astype(int)
    grid = np.stack(np.meshgrid(*[np.arange(k) for k in n], indexing="ij"), -1).reshape(-1, 3)
    probes = (start + (grid + .5) * size / n).astype(np.float32)
    dirs = sphere(RAYS)
    to_sun, sun = np.array(about["to_sun"], np.float32), np.array(about["sun"], np.float32)
    weight = np.clip(dirs @ FACES.T, 0, None)
    weight /= weight.sum(0)

    # Each ray either sees the sky or lands somewhere; only the light there changes per bounce.
    face = (dirs @ FACES.T).argmax(1)
    up = np.where(np.abs(FACES[face, 1:2]) > 0, [[0, 0, 1]], [[0, 1, 0]])
    right = np.cross(FACES[face], up)
    ahead = (dirs * FACES[face]).sum(1)
    u = ((dirs * right).sum(1) / ahead * .5 + .5) * across
    v = (.5 - (dirs * up).sum(1) / ahead * .5) * across
    sky_seen = sky[face, np.clip(v, 0, across - 1).astype(int), np.clip(u, 0, across - 1).astype(int)]

    def trace(part):
        o = np.repeat(probes[part], RAYS, 0)
        d = np.tile(dirs, (len(part), 1))
        hit = scene.run(o, d, output=True)
        tri, far = hit["primID"].astype(np.int32), hit["tfar"].astype(np.float32)
        found = tri >= 0
        normal = normals[np.where(found, tri, 0)]
        inside = found & ((normal * d).sum(1) > 0)
        at = o + d * np.where(found, far, 0)[:, None] + normal * .01
        lit = np.zeros(len(o), bool)
        ask = np.flatnonzero(found & ~inside & (normal @ to_sun > 0))
        if len(ask):
            lit[ask] = scene.run(at[ask], np.tile(to_sun, (len(ask), 1))) < 0
        direct = np.where(lit, normal @ to_sun, 0).astype(np.float16)
        cell = np.clip((at + normal * CELL * .55 - start) / size * n, 0, n - 1).astype(np.int32)
        side = np.abs(normal).argmax(1)
        face = side * 2 + (np.take_along_axis(normal, side[:, None], 1)[:, 0] < 0)
        flat = ((cell[:, 0] * n[1] + cell[:, 1]) * n[2] + cell[:, 2]) * 6 + face
        return found, tri, direct, flat.astype(np.int32), inside.reshape(-1, RAYS).mean(1)

    parts = np.array_split(np.arange(len(probes)), max(1, len(probes) // 500))
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        traced = list(pool.map(trace, parts))
        solid = np.concatenate([t[4] for t in traced]) > .25
        print(f"{len(tris)} triangles, {len(probes)} places, {solid.mean():.0%} inside something")
        light = np.zeros((len(probes), 6, 3), np.float32)
        for bounce in range(BOUNCES):
            last = light.reshape(-1, 3)

            def gather(t):
                found, tri, direct, flat, _ = t
                seen = np.tile(sky_seen, (len(found) // RAYS, 1))
                f = np.flatnonzero(found)
                seen[f] = colours[tri[f]] * (direct[f, None] * sun + last[flat[f]])
                return np.einsum("prc,rf->pfc", seen.reshape(-1, RAYS, 3), weight, optimize=True)

            light = spread(np.concatenate(list(pool.map(gather, traced))), solid, n)
            print(f"bounce {bounce}: average {light[~solid].mean():.3f}")
        open_sky = np.concatenate([np.einsum("pr,rf->pf", ~t[0].reshape(-1, RAYS), weight) for t in traced])
        above = weight * (dirs[:, 1:2] > 0)
        open_sky = spread((open_sky / np.maximum(above.sum(0), .2)).clip(0, 1)[:, :, None].astype(np.float32), solid, n)
    out = np.concatenate([light, open_sky], 2).reshape(*n, 6, 4)
    out = out.transpose(2, 1, 3, 0, 4).reshape(n[2], n[1], 6 * n[0], 4)
    out.astype(np.float16).tofile(folder + "/baked.bin")
    json.dump({"width": int(6 * n[0]), "height": int(n[1]), "depth": int(n[2])}, open(folder + "/baked.json", "w"))


def spread(values, solid, n):
    """Fills places inside solid things from their neighbours, so that nothing dark leaks out."""
    v = values.reshape(*n, -1).copy()
    known = ~solid.reshape(n)
    v[~known] = 0
    for _ in range(4):
        total, count = np.zeros_like(v), np.zeros(n, np.float32)
        p, k = np.pad(v, [(1, 1)] * 3 + [(0, 0)]), np.pad(known.astype(np.float32), 1)
        for axis in range(3):
            for step in (-1, 1):
                total += np.roll(p, step, axis)[1:-1, 1:-1, 1:-1]
                count += np.roll(k, step, axis)[1:-1, 1:-1, 1:-1]
        new = ~known & (count > 0)
        v[new] = total[new] / count[new][:, None]
        known |= new
    return v.reshape(values.shape)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        godot(sys.argv[1], "dump", folder)
        bake(folder)
        godot(sys.argv[1], "pack", folder, f"res://data/light/{sys.argv[2]}.res")
