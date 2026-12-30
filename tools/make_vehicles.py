"""Makes the vehicles of Closing Ground in models/vehicles/ from two downloaded models (see CREDITS.md):
jeep: "Willys Jeep US Army" by SpatialNeglect, slimmed down, without its machine gun, its many pictures packed into two,
and cut into the parts that a crash can bend or tear off.
transport: "Blackhawk helicopter" by Tankboi2468, both doors slid open, and painted here, as it comes without pictures.
Each part is a mesh with its own origin; lengths are metres, pointing along -z. Where things are on them is printed.
Run: NODE_MODULES=<folder with meshoptimizer> python3 tools/make_vehicles.py <jeep.glb> [helicopter.glb]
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


def thin(jobs):
    """Fewer triangles: [(part, how many)] to parts."""
    with tempfile.TemporaryDirectory() as d:
        rows = []
        for i, (p, goal) in enumerate(jobs):
            f = os.path.join(d, "%d.bin" % i)
            with open(f, "wb") as o:
                o.write(np.hstack(p[:3]).astype(np.float32).tobytes() + p[3].astype(np.uint32).tobytes())
            rows.append({"file": f, "vertices": len(p[0]), "triangles": len(p[3]), "goal": goal})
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


# --- The jeep -----------------------------------------------------------------

SCALE = .8  # of theirs. The real one is about .70, but soldiers in full gear need the room.
TYRE = 1.30  # theirs: how far below the middle the ground is
MIDDLE = .0575


def jeep(path):
    g = Glb(path)
    rows = {}
    for name, m, P, N, U, I in g.parts():
        if m in (1, 7, 8, 6, 11):  # spent cases, the machine gun and its post, and a mirror's face
            continue
        # Theirs points along +x.
        P = np.stack([P[:, 2], P[:, 1] + TYRE, -(P[:, 0] - MIDDLE)], 1) * SCALE
        N = np.stack([N[:, 2], N[:, 1], -N[:, 0]], 1)
        rows.setdefault(m, []).append((name, [P, N, U, I]))
    # The wheels are all the same one.
    wheels = [p for _, p in rows.pop(2)]
    mids = [(p[0].min(0) + p[0].max(0)) / 2 for p in wheels]
    front = min(range(5), key=lambda i: (mids[i][2] if mids[i][0] < -.3 and mids[i][1] < .6 else 9))
    spare = max(range(5), key=lambda i: mids[i][1])
    wheel = [wheels[front][0] - mids[front]] + wheels[front][1:]
    for i in range(5):
        print("  wheel" if i != spare else "  spare", mids[i].round(3))
    things = joined([p for _, p in rows[12]])
    piece = pieces(things[0], things[3])
    is_steer = np.zeros(len(piece), bool)
    for k in np.unique(piece):
        v = things[0][things[3][piece == k]].reshape(-1, 3)
        if (piece == k).sum() == 1280:
            is_steer = piece == k
            hub = (v.min(0) + v.max(0)) / 2
            axis = np.linalg.svd(v - v.mean(0), full_matrices=False)[2][2]
            print("  steering wheel at", hub.round(3), "turning round", (axis * np.sign(axis[1])).round(3))
    steer = only(things, is_steer)
    steer[0] = steer[0] - hub
    rows[12] = [("", only(things, ~is_steer))]
    # Everything but the body and the wheels shares one picture.
    size = 1024
    colour, arm = Image.new("RGB", (size, size), (90, 90, 80)), Image.new("RGB", (size, size), (255, 150, 0))
    cells = {12: (0, 0, 512), 13: (512, 0, 512), 15: (0, 512, 256), 9: (256, 512, 256), 0: (512, 512, 256), 10: (768, 512, 128), 3: (896, 512, 128), 5: (768, 640, 128), 16: (896, 640, 128)}
    rough = {9: 170, 13: 150, 15: 200, 0: 235, 10: 60, 3: 80, 5: 80, 16: 130}
    mats = g.g["materials"]

    def packed(m, p):
        x, y, w = cells[m]
        inset = 2
        q = list(p)
        q[2] = (np.clip(p[2], 0, 1) * (w - 2 * inset) + [x + inset, y + inset]) / size
        return q

    for m, (x, y, w) in cells.items():
        pbr = mats[m]["pbrMetallicRoughness"]
        if "baseColorTexture" in pbr:
            im = g.image(pbr["baseColorTexture"]["index"]).resize((w, w), Image.LANCZOS)
        else:
            im = Image.new("RGB", (w, w), tuple(int(255 * c ** (1 / 2.2)) for c in pbr["baseColorFactor"][:3]))
        if m == 12:  # their cushions are nearly white: canvas instead
            a = np.asarray(im, float)
            pale = np.clip((a.min(2, keepdims=True) - 95) / 60, 0, 1)
            im = Image.fromarray((a * (1 - pale + pale * np.array([.50, .46, .34]))).astype(np.uint8))
        colour.paste(im, (x, y))
        if "metallicRoughnessTexture" in pbr:
            arm.paste(arms(g.image(pbr["metallicRoughnessTexture"]["index"]).resize((w, w), Image.LANCZOS)), (x, y))
        else:
            arm.paste((255, rough[m], 0), (x, y, x + w, y + w))
    picture(colour, "jeep_things", "colour")
    picture(arm, "jeep_things", "arm")
    for m, name, across in [(14, "jeep_body", 2048), (2, "jeep_wheel", 1024)]:
        pbr = mats[m]["pbrMetallicRoughness"]
        picture(g.image(pbr["baseColorTexture"]["index"]).resize((across, across), Image.LANCZOS), name, "colour")
        picture(arms(g.image(pbr["metallicRoughnessTexture"]["index"]).resize((across // 2, across // 2), Image.LANCZOS)), name, "arm")
    def of(*ms):
        return joined([packed(m, p) for m in ms for _, p in rows[m]])

    # Cut into what can come off. In a crash each keeps its place on the jeep, so all are in the jeep's own space.
    shell = joined([p for _, p in rows[14]])
    x, y, z = shell[0][shell[3]].mean(1).T
    cut = np.full(len(x), "body", object)
    cut[(z < -1.60) & (y < .75)] = "bumper"
    cut[(z > -1.485) & (z < -.52) & (y > 1.03)] = "hood"
    wing = (z < -.70) & (z > -1.60) & (y < .93) & (np.abs(x) > .545)
    cut[wing & (x < 0)] = "fender_l"
    cut[wing & (x > 0)] = "fender_r"
    goals = {"body": 6400, "bumper": 260, "hood": 700, "fender_l": 800, "fender_r": 800}
    lamps = of(10, 3)
    lx, _, lz = lamps[0][lamps[3]].mean(1).T
    lights = of(5, 3)
    rz = lights[0][lights[3]].mean(1)[:, 2]
    jobs = [(only(shell, cut == n), goal) for n, goal in goals.items()]
    jobs += [(packed(12, rows[12][0][1]), 3200), (packed(13, rows[13][0][1]), 600), (of(15, 16), 700), (of(9), 300), (wheel, 2600), (packed(12, steer), 420), (of(0), 300)]
    jobs += [(only(lamps, (lx < 0) & (lz < 0)), 160), (only(lamps, (lx > 0) & (lz < 0)), 160)]
    done = thin(jobs)
    skin = {n: fine(p, {"body": .24, "hood": .14}.get(n, .18)) for n, p in zip(goals, done)}
    seats, screen, tools, under, wheel, steer, winch, lamp_l, lamp_r = done[len(goals):]
    turn = np.array([[0, 0, 1], [0, 1, 0], [-1, 0, 0]], float)  # the spare lies against the back
    last = [wheel[0] @ turn.T + mids[spare], wheel[1] @ turn.T, wheel[2], wheel[3]]
    # The panes, with a picture of cracks to come: one unit is a metre.
    pane = fine(joined([p for _, p in rows[4]]), .12)
    pane[2] = np.stack([pane[0][:, 0], pane[0][:, 2]], 1)
    out = {"body": {"jeep_body": skin["body"], "jeep_things": joined([seats, under, only(lights, rz > 0)])},
        "hood": {"jeep_body": skin["hood"]}, "bumper": {"jeep_body": skin["bumper"], "jeep_things": winch},
        "fender_l": {"jeep_body": skin["fender_l"]}, "fender_r": {"jeep_body": skin["fender_r"]},
        "screen": {"jeep_things": fine(screen, .34)}, "glass": {"jeep_glass": pane}, "lamp_l": {"jeep_things": lamp_l}, "lamp_r": {"jeep_things": lamp_r},
        "tools": {"jeep_things": tools}, "spare": {"jeep_wheel": last}, "wheel": {"jeep_wheel": wheel}, "steer": {"jeep_things": steer}}
    for n, by in out.items():
        v = np.vstack([q[0] for q in by.values()])
        print("  %-9s" % n, v.min(0).round(2), v.max(0).round(2))
    write(os.path.join(OUT, "jeep.glb"), out)


def arms(im):
    """glTF keeps roughness in green and metal in blue, as we do; red is shade, which they leave out."""
    _, rough, metal = im.split()
    return Image.merge("RGB", (Image.new("L", im.size, 255), rough, metal))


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
    jeep(sys.argv[1])
    if len(sys.argv) > 2:
        hawk(sys.argv[2])
