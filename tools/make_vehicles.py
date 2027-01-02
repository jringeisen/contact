"""Makes the vehicles of Closing Ground in models/vehicles/ from two downloaded models (see CREDITS.md):
tiger: "Tiger Russian Military Vehicle" by Gerhald, slimmed down, its roof hatch open,
and cut into the parts that a crash can bend or tear off.
transport: "Blackhawk helicopter" by Tankboi2468, both doors slid open, and painted here, as it comes without pictures.
Each part is a mesh with its own origin; lengths are metres, pointing along -z. Where things are on them is printed.
Run: NODE_MODULES=<folder with meshoptimizer> python3 tools/make_vehicles.py <tiger.glb> [helicopter.glb]
(needs numpy, scipy and Pillow), then: godot --headless --import"""
import io
import json
import os
import struct
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import distance_transform_edt, uniform_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

C={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}; W={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
class Glb:
    def __init__(s,f):
        d=open(f,'rb').read(); n=struct.unpack('<I',d[12:16])[0]; s.g=json.loads(d[20:20+n]); s.b=d[28+n:]
    def acc(s,i):
        a=s.g['accessors'][i]; v=s.g['bufferViews'][a['bufferView']]; w=W[a['type']]; t=np.dtype(C[a['componentType']])
        o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride') or t.itemsize*w
        return np.lib.stride_tricks.as_strided(np.frombuffer(s.b,t,offset=o,count=(st*(a['count']-1))//t.itemsize+w),(a['count'],w),(st,t.itemsize)).copy()
    def image(s,tex):
        i=s.g['images'][s.g['textures'][tex]['source']]; v=s.g['bufferViews'][i['bufferView']]; o=v.get('byteOffset',0)
        return Image.open(io.BytesIO(s.b[o:o+v['byteLength']])).convert('RGB')
    def parts(s):
        out=[]
        def mat(nd):
            if 'matrix' in nd: return np.array(nd['matrix']).reshape(4,4).T
            M=np.eye(4)
            if 'rotation' in nd:
                x,y,z,w=nd['rotation']; M[:3,:3]=[[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]
            if 'scale' in nd: M[:3,:3]=M[:3,:3]@np.diag(nd['scale'])
            if 'translation' in nd: M[:3,3]=nd['translation']
            return M
        def walk(i,M):
            nd=s.g['nodes'][i]; M=M@mat(nd)
            if 'mesh' in nd:
                for p in s.g['meshes'][nd['mesh']]['primitives']:
                    a=p['attributes']; P=s.acc(a['POSITION'])@M[:3,:3].T+M[:3,3]; N=s.acc(a['NORMAL'])@np.linalg.inv(M[:3,:3]); N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9)
                    U=s.acc(a['TEXCOORD_0']) if 'TEXCOORD_0' in a else np.zeros((len(P),2)); I=s.acc(p['indices']).reshape(-1,3).astype(np.int64)
                    if np.linalg.det(M[:3,:3])<0: I=I[:,::-1]
                    out.append([nd.get('name'),p['material'],P,N,U,I])
            for c in nd.get('children',[]): walk(c,M)
        for r in s.g['scenes'][0]['nodes']: walk(r,np.eye(4))
        return out
def pieces(P,I):
    """The connected piece each triangle belongs to, joined where corners meet."""
    _,w=np.unique(np.round(P,4),axis=0,return_inverse=True); w=w.ravel(); J=w[I]
    n=w.max()+1; r=np.r_[J[:,0],J[:,1]]; c=np.r_[J[:,1],J[:,2]]
    k,l=connected_components(coo_matrix((np.ones(len(r)),(r,c)),(n,n)),False); return l[J[:,0]]


HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "models", "vehicles")
LIKE = os.path.join(HERE, "..", "textures", "scanned", "brick_%s.jpg.import")  # how pictures are packed


def joined(rows):
    """[vertices, normals, uvs, triangles] of several in one."""
    n, I = 0, []
    for r in rows:
        I.append(r[3] + n)
        n += len(r[0])
    return [np.concatenate([r[k] for r in rows]) for k in range(3)] + [np.concatenate(I)]


def only(part, keep):
    """The part with only some of its triangles."""
    u, J = np.unique(part[3][keep], return_inverse=True)
    return [part[0][u], part[1][u], part[2][u], J.reshape(-1, 3)]


def thin(jobs, rough={}):
    """Fewer triangles: [(part, how many)] to parts. Jobs in `rough` are for what is hardly seen: if the careful way leaves
    too many, they are thinned again, without regard to seams, and may be off by that share of their size."""
    with tempfile.TemporaryDirectory() as d:
        rows = []
        for i, (p, goal) in enumerate(jobs):
            f = os.path.join(d, "%d.bin" % i)
            with open(f, "wb") as o:
                o.write(np.hstack(p[:3]).astype(np.float32).tobytes() + p[3].astype(np.uint32).tobytes())
            rows.append({"file": f, "vertices": len(p[0]), "triangles": len(p[3]), "goal": goal, **({"rough": rough[i]} if i in rough else {})})
        with open(os.path.join(d, "jobs.json"), "w") as o:
            json.dump(rows, o)
        said = subprocess.run(["node", os.path.join(HERE, "make_vehicles.mjs"), os.path.join(d, "jobs.json")], check=True, stdout=subprocess.PIPE, text=True).stdout
        out = []
        for (p, goal), r, line in zip(jobs, rows, said.splitlines()):
            I = np.fromfile(r["file"], np.uint32).reshape(-1, 3).astype(np.int64)
            print("  %6d to %5d triangles, off by %.4f" % (len(p[3]), len(I), json.loads(line)["off"]))
            out.append(only([p[0], p[1], p[2], I], np.arange(len(I))))
        return out


def fine(p, most):
    """Cuts every edge longer than `most` in two until none is left, so that a dent has corners to move."""
    P, N, U, I = p
    while True:
        E = np.sort(np.stack([I, np.roll(I, -1, 1)], 2).reshape(-1, 2), 1)
        E, at = np.unique(E, axis=0, return_inverse=True)
        long = np.linalg.norm(P[E[:, 0]] - P[E[:, 1]], axis=1) > most
        if not long.any():
            return [P, N, U, I]
        mid = np.where(long, len(P) + np.cumsum(long) - 1, -1)[at.ravel()].reshape(-1, 3)
        a, b = E[long].T
        n = N[a] + N[b]
        P, N, U = np.vstack([P, (P[a] + P[b]) / 2]), np.vstack([N, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)]), np.vstack([U, (U[a] + U[b]) / 2])
        out = []
        for t, m in zip(I.tolist(), mid.tolist()):
            cut = [k for k in range(3) if m[k] >= 0]
            if len(cut) == 0:
                out.append(t)
            elif len(cut) == 3:
                out += [[t[0], m[0], m[2]], [m[0], t[1], m[1]], [m[2], m[1], t[2]], m]
            else:  # turned so that the edges cut are the first, or the first and second
                k = cut[0] if len(cut) == 1 or cut == [0, 1] or cut == [1, 2] else 2
                t, m = t[k:] + t[:k], m[k:] + m[:k]
                out += [[t[0], m[0], t[2]], [m[0], t[1], t[2]]] if len(cut) == 1 else [[m[0], t[1], m[1]], [t[0], m[0], m[1]], [t[0], m[1], t[2]]]
        I = np.array(out, np.int64)


def write(path, meshes):
    """meshes: {name: {material: part}}"""
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [], "materials": [], "accessors": [], "bufferViews": [], "buffers": []}
    blob = b""
    mats = []

    def put(a, kind, target):
        nonlocal blob
        g["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target})
        acc = {"bufferView": len(g["bufferViews"]) - 1, "componentType": 5126 if a.dtype == np.float32 else 5125, "count": len(a), "type": kind}
        if kind == "VEC3":
            acc["min"], acc["max"] = a.min(0).tolist(), a.max(0).tolist()
        g["accessors"].append(acc)
        blob += a.tobytes()
        return len(g["accessors"]) - 1

    for name, by in meshes.items():
        prims = []
        for mat, (P, N, U, I) in by.items():
            if mat not in mats:
                mats.append(mat)
                g["materials"].append({"name": mat, "doubleSided": True})
            prims.append({"attributes": {"POSITION": put(P.astype(np.float32), "VEC3", 34962), "NORMAL": put(N.astype(np.float32), "VEC3", 34962), "TEXCOORD_0": put(U.astype(np.float32), "VEC2", 34962)},
                "indices": put(I.astype(np.uint32).ravel(), "SCALAR", 34963), "material": mats.index(mat)})
        g["scenes"][0]["nodes"].append(len(g["nodes"]))
        g["nodes"].append({"name": name, "mesh": len(g["meshes"])})
        g["meshes"].append({"name": name, "primitives": prims})
    g["buffers"].append({"byteLength": len(blob)})
    head = json.dumps(g).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as o:
        o.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(blob)) + struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + blob)
    print(os.path.basename(path), len(open(path, "rb").read()) // 1024, "kB", {n: {m: len(p[3]) for m, p in by.items()} for n, by in meshes.items()})


def picture(im, name, part):
    path = os.path.join(OUT, "%s_%s.jpg" % (name, part))
    im.convert("RGB").save(path, quality=90, subsampling=0)
    if not os.path.exists(path + ".import"):  # the settings only; Godot fills in the rest
        like = open(LIKE % part).read()
        with open(path + ".import", "w") as o:
            o.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + like[like.index("[params]"):])


# --- The truck ------------------------------------------------------------------

SCALE = .9  # of the real one: what the narrowest tracks and parking places of the island have room for
TYRE = .529  # radius of a wheel
GROUND = 1.3077  # theirs: how far below the middle the ground is
# What becomes of their meshes, by how the names begin. What is not listed belongs to the body.
AXLE = np.array([-.862, TYRE, -1.628])  # the middle of the front left wheel
GONE = ("Cylinder.320", "Cylinder.324", "Cube.239", "Cube.240", "Cube.241", "Plane.131",  # the lid of the hatch
    "Cube.236", "Cube.237")  # the wires of the grille; what is behind them is as dark
TYRES = ("Cylinder.291", "Cylinder.292", "Cylinder.293", "Cylinder.294", "Cylinder.306")  # all the same one
HUBS = ("Cylinder.300", "Cylinder.301", "Cylinder.303", "Cylinder.342")  # in one piece with the axles
PARTS = {
    "hood": ("Plane.113",),
    "bumper": ("Cylinder.290", "Cube.197", "Cube.206", "Cube.207", "Cube.208", "Cube.21", "Cylinder.287", "Cylinder.288", "Cylinder.299", "Cylinder.330", "Cylinder.316", "Cylinder.317", "Cylinder.318",
        "Cylinder.319", "Cylinder.341", "NurbsPath.013", "Plane.144", "Cone.002", "Plane.151"),
    "lamp": ("Sphere.024", "Sphere.025"),
    "mirror": ("Cube.205", "Cylinder.011", "Cylinder.014", "Cylinder.029"),
    "tools": ("Cube.243", "Cube.244", "Cube.245", "Cylinder.325", "Cylinder.326", "Cylinder.327", "Plane.134", "Plane.137", "Plane.138", "Plane.139"),
    "fender": ("Plane.114", "Cube.198"),
}
NOT_BUMPER = ("Cube.215", "Cube.216", "Cube.217", "Cube.218", "Cube.219")
# Of the body: [meshes, triangles to keep]. Each is thinned by itself, as one fine grille would otherwise use up everything.
SHARES = [(("Plane.117",), 5200), (("Plane.116", "A_A37_1.001", "Sphere.026", "Sphere.027"), 1000), (("Cube.238",), 190), (("Cube.199",), 420), (("Plane.118", "Plane.119", "Plane.120"), 900),
    (("Plane.121", "Plane.122"), 1100), (("Cylinder.328", "Cylinder.329"), 1100), (HUBS, 900), (("Plane.123",), 700), (("NurbsPath",), 700), (("Plane.149", "Plane.150", "Cube.255", "Cube.256"), 500)]

ROUGH = {"body/7": .2}
TREAD = .498  # radius from which on a wheel shows its tread rather than its side


def turned_wheel(rows, colour, arm):
    """A wheel of few triangles, turned on a lathe, with what the real one looks like from outside and round its tread
    painted on it. `rows` are its parts about its own middle, with its outside towards -x. Writes its pictures."""
    at, paint, gloss = [], [], []
    rng = np.random.default_rng(3)
    a, b = np.asarray(colour), np.asarray(arm)
    for P, N, U, I in rows:
        p, u = P[I], U[I]
        size = np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1) / 2
        many = np.repeat(np.arange(len(I)), np.ceil(size * 1.6e6).astype(int) + 2)
        w = rng.random((len(many), 2))
        w = np.where(w.sum(1, keepdims=True) > 1, 1 - w, w)
        w = np.hstack([1 - w.sum(1, keepdims=True), w])[:, :, None]
        uv = (u[many] * w).sum(1) % 1
        at.append((p[many] * w).sum(1))
        paint.append(a[(uv[:, 1] * a.shape[0]).astype(int), (uv[:, 0] * a.shape[1]).astype(int)])
        gloss.append(b[(uv[:, 1] * b.shape[0]).astype(int), (uv[:, 0] * b.shape[1]).astype(int)])
    at, paint, gloss = np.vstack(at), np.vstack(paint), np.vstack(gloss)
    r, turn = np.hypot(at[:, 1], at[:, 2]), np.arctan2(at[:, 2], at[:, 1]) / (2 * np.pi) + .5
    wide = np.abs(at[r > .45][:, 0]).max()
    full, side = 1024, 768  # the side fills a square, the tread the strip below it
    looks = [np.zeros((full, full, 3), np.uint8), np.zeros((full, full, 3), np.uint8)]
    deep = np.zeros((full, full))

    def splat(keep, x, y, high, box):
        """The outermost of what falls on each pixel, its gaps filled from beside them."""
        x0, y0, w, h = box
        cell = np.clip(y[keep], 0, h - 1).astype(int) * w + np.clip(x[keep], 0, w - 1).astype(int)
        order = np.argsort(high[keep], kind="stable")
        last = np.full(w * h, -1)
        last[cell[order]] = np.nonzero(keep)[0][order]
        near = distance_transform_edt((last < 0).reshape(h, w), return_distances=False, return_indices=True)
        last = last.reshape(h, w)[tuple(near)]
        for look, of in zip(looks, (paint, gloss)):
            look[y0:y0 + h, x0:x0 + w] = of[last]
        deep[y0:y0 + h, x0:x0 + w] = high[last]

    splat((at[:, 0] < 0) & (r < TYRE), (at[:, 2] / TYRE * .5 + .5) * side, (.5 - at[:, 1] / TYRE * .5) * side, -at[:, 0], (0, 0, side, side))
    splat(r > TREAD - .03, turn * full, (at[:, 0] / wide * .5 + .5) * (full - side), r, (0, side, full, full - side))
    # Grooves are darker, as no light gets into them: the lathe has none.
    dark = np.ones((full, full))
    dark[side:] = np.clip(1 - (TYRE - deep[side:]) * 22, .35, 1)
    around = deep[:side, :side] - uniform_filter(deep[:side, :side], 41)
    dark[:side, :side] = np.clip(1 + around * 12, .4, 1.1)
    picture(Image.fromarray(np.clip(looks[0] * dark[..., None], 0, 255).astype(np.uint8)), "tiger_wheel", "colour")
    picture(Image.fromarray(looks[1]).resize((full // 2, full // 2), Image.LANCZOS), "tiger_wheel", "arm")
    # Its outline: how far out the side is at each distance from the middle, then over the tread and down the inside.
    outline = []
    for far in (0, .07, .12, .18, .235, .27, .30, .36, .43, .475, TREAD):
        ring = (at[:, 0] < 0) & (np.abs(r - far) < .012)
        outline.append((float(np.percentile(at[ring][:, 0], 12)) if ring.any() else outline[-1][0] if outline else -.05, far, "side"))
    for x in (-.97, -.72, 0, .72, .97):
        outline.append((x * wide, TYRE if abs(x) < .9 else TREAD + .012, "tread"))
    outline += [(.9 * wide, .43, "side"), (.72 * wide, .28, "side"), (-.02, .24, "side"), (-.02, 0, "side")]
    steps = 40
    P, U, I = [], [], []
    for i in range(len(outline) - 1):
        kind = "tread" if "tread" in (outline[i][2], outline[i + 1][2]) else "side"
        ends = outline[i:i + 2]
        for k in range(steps + 1):
            t = (k / steps - .5) * 2 * np.pi
            for x, far, _ in ends:
                P.append([x, np.cos(t) * far, np.sin(t) * far])
                U.append([(np.sin(t) * far / TYRE * .5 + .5) * side / full, (.5 - np.cos(t) * far / TYRE * .5) * side / full] if kind == "side" else
                    [np.clip(k / steps, .001, .999), (side + 2 + (x / wide * .5 + .5) * (full - side - 4)) / full])
        n = len(P) - 2 * (steps + 1)
        for k in range(steps):
            q = n + 2 * k
            I += [[q, q + 1, q + 3], [q, q + 3, q + 2]]
    P, U, I = np.array(P), np.array(U), np.array(I)
    flat = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])
    I = I[np.linalg.norm(flat, axis=1) > 1e-9]
    flat = flat[np.linalg.norm(flat, axis=1) > 1e-9]
    _, same = np.unique(P.round(4), axis=0, return_inverse=True)  # smooth across the seams of the picture
    N = np.zeros((same.max() + 1, 3))
    np.add.at(N, same.ravel()[I].ravel(), np.repeat(flat, 3, 0))
    N = N[same.ravel()]
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    if N[P[:, 1].argmax(), 1] < 0:
        N, I = -N, I[:, ::-1]
    return [P, N, U, I]


def tiger(path):
    g = Glb(path)
    mats = {0: "tiger_gear", 1: "tiger_hull"}
    pictures = {m: g.image(g.g["materials"][m]["pbrMetallicRoughness"]["baseColorTexture"]["index"]) for m in mats}
    for m, name in mats.items():
        picture(pictures[m].resize((2048, 2048), Image.LANCZOS), name, "colour")
        # Theirs has shade in red, where we want it too.
        picture(g.image(g.g["materials"][m]["pbrMetallicRoughness"]["metallicRoughnessTexture"]["index"]).resize((1024, 1024), Image.LANCZOS), name, "arm")
    parts = {}
    mids = []
    wheel = []

    def put(name, m, p):
        parts.setdefault((name, mats[m]), []).append(p)

    for name, m, P, N, U, I in g.parts():
        # Theirs points along +z.
        p = [np.stack([-P[:, 0], P[:, 1] + GROUND, -P[:, 2]], 1) * SCALE, N * [-1, 1, -1], U, I]
        if name.startswith(TYRES + HUBS + ("Bolt.",)):
            x, y, z = p[0][I].mean(1).T
            if name.startswith(TYRES) and len(I) > 20000:
                mids.append((p[0].min(0) + p[0].max(0)) / 2)
            near = (x < -.66) & (z < 0) & (np.hypot(y - AXLE[1], z - AXLE[2]) < TYRE + .02)
            if near.any():
                q = only(p, near)
                wheel.append([q[0] - AXLE] + q[1:])
            if name.startswith(HUBS):
                put("body/7", m, only(p, np.abs(x) < .76))
            continue
        if name.startswith(GONE):
            continue
        x, y, z = p[0][I].mean(1).T
        to = next((k for k, v in PARTS.items() if name.startswith(v) and not name.startswith(NOT_BUMPER)), "body")
        if to == "fender":  # one sheet with the cowl and the snorkel, which stay
            stay = (z > -.95) | (y > 1.72) | (np.abs(x) < .45)
            if stay.any() and name.startswith("Plane"):
                put("body/cowl", m, only(p, stay))
                p = only(p, ~stay)
                x = p[0][p[3]].mean(1)[:, 0]
        if to in ("fender", "lamp", "mirror"):
            put(to + "_l", m, only(p, x < 0))
            put(to + "_r", m, only(p, x > 0))
        elif to == "body":
            share = next((i for i, (names, _) in enumerate(SHARES) if name.startswith(names)), "rest")
            if name.startswith("Cube.199"):  # the windshield's panes are told by their colour
                a = np.asarray(pictures[m]).astype(int)
                c = p[2][I].mean(1) % 1
                c = a[(c[:, 1] * len(a)).astype(int), (c[:, 0] * len(a)).astype(int)]
                pane = (np.ptp(c, axis=1) < 24) & (c.mean(1) > 85) & (c.mean(1) < 135)
                parts[("glass", "tiger_glass")] = [only(p, pane)]
                p = only(p, ~pane)
            put("body/%s" % share, m, p)
        else:
            put(to, m, p)
    parts = {k: joined(v) for k, v in parts.items()}
    for at in mids:
        print("  wheel", at.round(3))
    wheel = turned_wheel(wheel, pictures[0], g.image(g.g["materials"][0]["pbrMetallicRoughness"]["metallicRoughnessTexture"]["index"]))
    last = max(mids, key=lambda at: at[2])
    turn = np.array([[0, 0, 1], [0, 1, 0], [-1, 0, 0]], float)  # the spare lies against the back, its outside out
    last = [wheel[0] @ turn.T + last, wheel[1] @ turn.T, wheel[2], wheel[3]]
    goals = {"hood": 900, "fender_l": 1000, "fender_r": 1000, "bumper": 1700, "lamp_l": 220, "lamp_r": 220, "mirror_l": 320, "mirror_r": 320, "tools": 700, "body/cowl": 700, "body/rest": 2400}
    goals.update({"body/%d" % i: n for i, (_, n) in enumerate(SHARES)})
    keys = [k for k in parts if k[0] != "glass"]
    whole = {}
    for k in keys:
        whole[k[0]] = whole.get(k[0], 0) + len(parts[k][3])
    print("  " + "  ".join("%s/%s" % k for k in keys))
    done = dict(zip(keys, thin([(parts[k], max(40, int(goals[k[0]] * len(parts[k][3]) / whole[k[0]]))) for k in keys], {i: ROUGH[k[0]] for i, k in enumerate(keys) if k[0] in ROUGH})))
    out = {}
    for (name, mat), p in done.items():
        out.setdefault(name.split("/")[0], {}).setdefault(mat, []).append(p)
    out = {n: {m: joined(ps) for m, ps in by.items()} for n, by in out.items()}
    out["wheel"], out["spare"] = {"tiger_wheel": wheel}, {"tiger_wheel": last}
    for n in out:
        if n in ("body", "hood", "fender_l", "fender_r"):
            out[n] = {m: fine(p, .55 if n == "body" else .22) for m, p in out[n].items()}
    # The panes, with a picture of cracks to come: one unit is a metre.
    pane = fine(parts[("glass", "tiger_glass")], .15)
    pane[2] = pane[0][:, :2].copy()
    out["glass"] = {"tiger_glass": pane}
    for n, by in out.items():
        v = np.vstack([q[0] for q in by.values()])
        print("  %-9s" % n, v.min(0).round(2), v.max(0).round(2), sum(len(q[3]) for q in by.values()))
    write(os.path.join(OUT, "tiger.glb"), out)


# --- The helicopter -------------------------------------------------------------

METRES = .1088  # of theirs in a metre: its rotor is 16.36 m across, as on the real one
AT = np.array([.053, 1.34, 2.95])  # theirs: what becomes the middle
LONG = 2048
PX = LONG / 16.6  # pixels a metre
BACK = 11.95  # metres from the middle to the end of the tail
BANDS = {"right": 0, "left": 640, "top": 1280}  # rows of the picture
LOW = -1.0  # what the lowest row of the sides shows


def hawk(path):
    by = {}
    for name, m, P, N, U, I in Glb(path).parts():
        P = P * METRES
        if m == 4 or m == 0:  # the left door and its windows go back as far as the right one has
            k = pieces(P, I)
            for one in np.unique(k):
                t = np.unique(I[k == one])
                lo, hi = P[t].min(0), P[t].max(0)
                if hi[0] < -.9 and lo[2] > 2.2 and hi[2] < 4.1:
                    P[t] += [-.155, 0, -1.65]
        P = (P - AT) * [-1, 1, -1]
        N = N * [-1, 1, -1]
        by.setdefault(m, []).append([P, N, U, I])
    by = {m: joined(p) for m, p in by.items()}
    # The tail rotor is part of the rest.
    rest = by[9]
    k = pieces(rest[0], rest[3])
    mid = rest[0][rest[3]].mean(1)
    high = np.zeros(len(k), bool)
    for one in np.unique(k):
        v = rest[0][rest[3][k == one]].reshape(-1, 3)
        if v[:, 2].min() > 8.6 and v[:, 1].min() > .75 and v[:, 0].min() > .10:
            high |= k == one
    skin = np.isin(np.bincount(k)[k], (112, 270))  # the tail plane and the gunners' windows are painted like the hull
    tail = only(rest, high)
    by[9] = only(rest, ~high & ~skin)
    by[10] = joined([by[10], only(rest, skin)])
    main = joined([by[11], by[12]])
    hub = (by[11][0].min(0) + by[11][0].max(0)) / 2
    spin = (tail[0].min(0) + tail[0].max(0)) / 2
    print("  rotor at", hub.round(3), " tail rotor at", spin.round(3), tail[0].min(0).round(2), tail[0].max(0).round(2), len(tail[3]))
    main[0] = main[0] - hub
    tail[0] = tail[0] - spin
    seats = thin([(by[3], 2600)])[0]
    hull = joined([painted(by[m]) for m in (4, 5, 6, 10, 13)])
    fittings = joined([by[m] for m in (9, 14, 2, 1, 7, 8)])
    write(os.path.join(OUT, "transport.glb"), {"body": {"hull": hull, "dark": fittings, "seats": seats, "glass": by[0]}, "rotor": {"dark": main}, "tail_rotor": {"dark": tail}})
    paint()


def painted(p):
    """Lays the picture on from the sides and from above, whichever a triangle faces more."""
    P, N, _, I = p
    a, b, c = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
    flat = np.cross(b - a, c - a)
    top = np.abs(flat[:, 1]) > 1.2 * np.abs(flat[:, 0])
    # A triangle's own normals tell its outside, whichever way it is wound.
    right = N[I].sum(1)[:, 0] > 0
    out = []
    for keep, band in [(top, "top"), (~top & right, "right"), (~top & ~right, "left")]:
        q = only(p, keep)
        along = (BACK + .2 - q[0][:, 2]) * PX if band != "left" else LONG - (BACK + .2 - q[0][:, 2]) * PX
        down = 640 - (q[0][:, 1] - LOW) * PX if band != "top" else 320 + q[0][:, 0] * PX
        q[2] = np.stack([along / LONG, (BANDS[band] + np.clip(down, 1, 638)) / 2048], 1)
        out.append(q)
    return joined(out)


def paint():
    rng = np.random.default_rng(5)

    def cloud(*sizes):
        out = np.zeros((2048, LONG))
        for n, much in sizes:
            small = Image.fromarray((rng.random((n, n)) * 255).astype(np.uint8)).resize((LONG, 2048), Image.BICUBIC)
            out += (np.asarray(small) / 255.0 - .5) * much
        return out

    shade = 1 + cloud((9, .16), (40, .10), (220, .07), (1024, .05))
    rough = 150 + cloud((14, 40), (90, 30), (700, 18))
    lines = Image.new("L", (LONG, 2048), 0)
    d = ImageDraw.Draw(lines)
    marks = Image.new("L", (LONG, 2048), 0)
    t = ImageDraw.Draw(marks)
    grime = Image.new("L", (LONG, 2048), 0)
    s = ImageDraw.Draw(grime)

    def x_of(band, z):
        x = (BACK + .2 - z) * PX
        return LONG - x if band == "left" else x

    def seam(x0, y0, x1, y1):
        d.line([x0, y0, x1, y1], fill=150, width=2)
        n = int(max(abs(x1 - x0), abs(y1 - y0)) / 8)
        for i in range(n):  # rivets on both sides of it
            px, py = x0 + (x1 - x0) * (i + .5) / n, y0 + (y1 - y0) * (i + .5) / n
            for o in (-5, 5):
                qx, qy = (px + o, py) if x0 == x1 else (px, py + o)
                d.ellipse([qx - .9, qy - .9, qx + .9, qy + .9], fill=95)

    for band, y0 in BANDS.items():
        for z in [-3.9, -3.0, -1.9, -1.25, .75, 2.4, 3.3, 4.2, 5.3, 6.4, 7.5, 8.6, 9.6, 10.6]:
            seam(x_of(band, z), y0 + 4, x_of(band, z), y0 + 636)
        for h in ([-.62, .10, 1.02, 1.55] if band != "top" else [-.95, -.4, .4, .95]):
            y = y0 + (640 - (h - LOW) * PX if band != "top" else 320 + h * PX)
            seam(4, y, LONG - 4, y)
        for _ in range(26):  # small covers
            x, y, w, h = rng.integers(40, LONG - 100), y0 + rng.integers(60, 560), rng.integers(22, 60), rng.integers(18, 44)
            d.rectangle([x, y, x + w, y + h], outline=120)
        if band == "top":
            continue
        # Soot from the engines, over the start of the tail, and dirt low down.
        for i in range(260):
            z = 2.6 + rng.random() ** 1.6 * 4.6
            y = y0 + 640 - (1.10 + rng.normal() * .26 - (z - 2.6) * .05 - LOW) * PX
            r = 10 + rng.random() * 26
            s.ellipse([x_of(band, z) - r * 2.4, y - r * .6, x_of(band, z) + r * 2.4, y + r * .6], fill=int(200 * (1 - (z - 2.6) / 5.2)))
        for i in range(200):
            x, y = rng.integers(0, LONG), y0 + 640 - (rng.random() ** 2 * .7 - .8 - LOW) * PX
            s.ellipse([x - 24, y - 6, x + 24, y + 6], fill=90)
        font = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
        big, mid, tiny = (ImageFont.truetype(font, n) for n in (30, 22, 10))
        t.text((x_of(band, 6.3), y0 + 640 - (.62 - LOW) * PX), "UNITED STATES ARMY", font=big, fill=235, anchor="mm")
        t.text((x_of(band, 9.7), y0 + 640 - (1.35 - LOW) * PX), "20417", font=mid, fill=235, anchor="mm")
        for z, h, words in [(-2.1, -.25, "RESCUE"), (1.3, -.35, "NO STEP"), (3.0, .35, "FUEL"), (-3.4, -.1, "DANGER")]:
            t.text((x_of(band, z), y0 + 640 - (h - LOW) * PX), words, font=tiny, fill=200, anchor="mm")
    base = np.array([62, 65, 51], float)
    l, k, g = (np.asarray(im.filter(ImageFilter.GaussianBlur(b)), float) / 255 for im, b in ((lines, .5), (marks, .4), (grime, 9)))
    rgb = base * shade[..., None]
    rgb *= (1 - .55 * l * (1 + cloud((60, .8))))[..., None]
    edge = np.asarray(lines.filter(ImageFilter.GaussianBlur(5)), float) / 255  # dirt gathers along the seams
    rgb *= (1 - .35 * edge)[..., None]
    rgb = rgb * (1 - .62 * g[..., None]) + np.array([24, 23, 21]) * .62 * g[..., None]
    rgb = rgb * (1 - .85 * k[..., None]) + np.array([18, 19, 18]) * .85 * k[..., None]
    picture(Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)), "transport", "colour")
    r = np.clip(rough + 60 * g + 30 * l, 60, 250).astype(np.uint8)
    picture(Image.merge("RGB", [Image.fromarray(np.clip(255 - 120 * l, 0, 255).astype(np.uint8)), Image.fromarray(r), Image.new("L", (LONG, 2048), 0)]).resize((1024, 1024), Image.LANCZOS), "transport", "arm")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    tiger(sys.argv[1])
    if len(sys.argv) > 2:
        hawk(sys.argv[2])
