"""Works out the light in a level that comes from the sky, or bounces off the ground and walls,
sunlight and lamplight included. Run it again after moving anything, or changing a light, the
sky or a surface. Needs a screen, numpy and embreex. Takes about a minute for each level.
Run: python3 tools/bake_light.py kestrel [crash crane nightjar]   -> writes data/light/<level>.res"""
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
BOUNCES = 3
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
    turn = np.array(about.get("turn", np.eye(3)), np.float32)  # a house's own axes, as rows, in those of the sky
    ours, dirs = dirs, dirs @ turn
    face = (dirs @ FACES.T).argmax(1)
    up = np.where(np.abs(FACES[face, 1:2]) > 0, [[0, 0, 1]], [[0, 1, 0]])
    right = np.cross(FACES[face], up)
    ahead = (dirs * FACES[face]).sum(1)
    u = ((dirs * right).sum(1) / ahead * .5 + .5) * across
    v = (.5 - (dirs * up).sum(1) / ahead * .5) * across
    sky_seen = sky[face, np.clip(v, 0, across - 1).astype(int), np.clip(u, 0, across - 1).astype(int)]
    dirs = ours

    lamps = about["lamps"]
    parts = np.array_split(np.arange(len(probes)), max(1, len(probes) // 2000))

    def trace(part):
        o = np.repeat(probes[part], RAYS, 0)
        d = np.tile(dirs, (len(part), 1))
        hit = scene.run(o, d, output=True)
        tri = hit["primID"].astype(np.int32)
        f = np.flatnonzero(tri >= 0)
        tri, d = tri[f], d[f]
        normal = normals[tri]
        behind = (normal * d).sum(1) > 0
        at = o[f] + d * hit["tfar"][f, None].astype(np.float32) + normal * .01
        direct = np.maximum(normal @ to_sun, 0)
        ask = np.flatnonzero(~behind & (direct > 0))
        direct[behind] = 0
        direct[ask[scene.run(at[ask], np.tile(to_sun, (len(ask), 1))) >= 0]] = 0
        direct = direct[:, None] * sun
        for lamp in lamps:
            direct += lamplight(lamp, at, normal)
        seen = np.tile(sky_seen, (len(part), 1))
        seen[f] = colours[tri] * direct
        cell = np.clip((at + normal * CELL * .55 - start) / size * n, 0, n - 1).astype(np.int32)
        side = np.abs(normal).argmax(1)
        face = side * 2 + (np.take_along_axis(normal, side[:, None], 1)[:, 0] < 0)
        flat = ((cell[:, 0] * n[1] + cell[:, 1]) * n[2] + cell[:, 2]) * 6 + face
        inside = np.bincount(f[behind] // RAYS, minlength=len(part)) / RAYS
        return gathered(seen), f.astype(np.int32), tri, flat.astype(np.int32), inside

    def lamplight(lamp, at, normal):
        """As Godot does it, with a shadow."""
        out = np.zeros((len(at), 3), np.float32)
        to = np.array(lamp["at"], np.float32) - at
        far = np.linalg.norm(to, axis=1)
        near = np.flatnonzero(far < lamp["range"])
        to, far = to[near] / far[near, None], far[near]
        facing = np.maximum((normal[near] * to).sum(1), 0)
        power = np.maximum(1 - (far / lamp["range"]) ** 4, 0) ** 2 / np.maximum(far, .1) * facing
        if lamp["angle"]:
            edge = np.cos(lamp["angle"])
            power *= 1 - (1 - np.maximum(-to @ np.array(lamp["ahead"], np.float32), edge)) / (1 - edge)
        lit = np.flatnonzero(power > .001)
        if len(lit):
            ray = scene.run(at[near[lit]], to[lit], output=True)
            # What is near the lamp is its own fitting.
            clear = (ray["primID"] < 0) | (ray["tfar"] > far[lit] - .5)
            lit = lit[clear]
            out[near[lit]] = power[lit, None] * np.array(lamp["colour"], np.float32)
        return out

    def gathered(seen):
        return np.einsum("prc,rf->pfc", seen.reshape(-1, RAYS, 3), weight, optimize=True)

    def shone_on(part):
        """The light straight from the lamps that the game itself does not draw."""
        return np.stack([sum((lamplight(lamp, probes[part], np.tile(face, (len(part), 1))) for lamp in lamps if lamp.get("direct")),
                             np.zeros((len(part), 3), np.float32)) for face in FACES], 1)

    with ThreadPoolExecutor(os.cpu_count()) as pool:
        traced = list(pool.map(trace, parts))
        solid = np.concatenate([t[4] for t in traced]) > .25
        print(f"{len(tris)} triangles, {len(probes)} places, {solid.mean():.0%} inside something, {len(lamps)} lamps")
        first = np.concatenate([t[0] for t in traced])
        own = spread(np.concatenate(list(pool.map(shone_on, parts))), solid, n)
        # Lamps that are not drawn as lights: what they shine straight at a place counts too.
        for lamp in (l for l in lamps if l.get("whole")):
            near = np.flatnonzero(np.linalg.norm(probes - np.array(lamp["at"], np.float32), axis=1) < lamp["range"])
            for face in range(6):
                first[near, face] += np.minimum(lamplight(lamp, probes[near], np.tile(FACES[face], (len(near), 1))), 3.0)
        light = spread(first, solid, n)
        for bounce in range(1, BOUNCES):
            last = light.reshape(-1, 3)

            def gather(t):
                seen = np.zeros((len(t[4]) * RAYS, 3), np.float32)
                seen[t[1]] = colours[t[2]] * last[t[3]]
                return gathered(seen)

            light = spread(first + np.concatenate(list(pool.map(gather, traced))), solid, n)
            print(f"bounce {bounce}: average {light[~solid].mean():.3f}")
    light = (light + own) * about.get("gain", 1.0)  # an eye gets used to a dim room beside a bright day; the game's does not
    fill = about["fill"]  # what the darkest corner gets, so that nobody has to play in the black
    light = light + fill * np.exp(-light.mean(2, keepdims=True) / fill)
    out = light.reshape(*n, 6, 3).transpose(2, 1, 3, 0, 4).reshape(n[2], n[1], 6 * n[0], 3)
    out.astype(np.float32).tofile(folder + "/baked.bin")
    json.dump({"width": int(6 * n[0]), "height": int(n[1]), "depth": int(n[2])}, open(folder + "/baked.json", "w"))


def spread(values, solid, n):
    """Fills places inside solid things from their neighbours, so that nothing dark leaks out.
    What a surface shows comes from in front of it: a wall is lit from its own side, not from both."""
    v = values.reshape(*n, 6, 3).copy()
    known = ~solid.reshape(n)
    ahead = np.zeros((*n, 6), bool)
    for face in range(6):
        axis, step = face // 2, -1 if face % 2 == 0 else 1
        ok = np.roll(known, step, axis) & ~known
        edge = [slice(None)] * 3
        edge[axis] = -1 if step < 0 else 0
        ok[tuple(edge)] = False
        v[ok, face] = np.roll(v[..., face, :], step, axis)[ok]
        ahead[..., face] = ok
    kept = v.copy()
    v = v.reshape(*n, -1)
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
    v = v.reshape(kept.shape)
    v[ahead] = kept[ahead]
    return v.reshape(values.shape)


if __name__ == "__main__":
    for level in sys.argv[1:] or ["kestrel"]:
        with tempfile.TemporaryDirectory() as folder:
            if level == "island":  # a volume for each house, see scripts/level/room_light.gd
                godot(level, "dump_rooms", folder)
                houses = sorted(os.listdir(folder), key=int)
                for house in houses:
                    bake(os.path.join(folder, house))
                godot(level, "pack_rooms", folder, str(len(houses)), "res://data/light/island_rooms.res")
                continue
            godot(level, "dump", folder)
            bake(folder)
            godot(level, "pack", folder, f"res://data/light/{level}.res")
