"""Turns Jon's 3D Builds soldiers into game models: models/paratrooper.glb and models/spetsnaz.glb.

Sources, each saved beside this script as <name>.mesh.txt (project/preview.mesh.txt in the artifact):
    paratrooper  "82nd Airborne paratrooper"  https://claude.ai/artifact/UVgfRsqfQCVj3fd56W8HC9
    spetsnaz     "Spetsnaz soldier"           https://claude.ai/artifact/7AviQNetuRgfKdcNatUGKw
Each is a 1:10 figure in parts, about 20,000 triangles, and both have the same joints.
This gives them real size, smooth shading, texture coordinates, bones, and drawn sleeve patches.

    python3 tools/make_soldiers.py      (needs numpy, scipy and Pillow)
"""
import base64, gzip, json, pathlib, struct
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.spatial import cKDTree

HERE = pathlib.Path(__file__).parent
OUT = HERE.parent / "models"

# Joints in the model's own millimetres: x to the figure's left, y back, z up.
JOINTS = {
    "pelvis": (0, 0, 97), "torso": (0, 0, 105), "head": (0, 2, 152),
    "thigh": (9.5, 1, 92), "shin": (12, -1.5, 50), "foot": (13, 2, 14),
    "upper_arm": (19.5, 1, 144), "forearm": (27, 3, 114), "hand": (31.5, -4, 90),
}
BONES = ["pelvis", "torso", "head"] + [f"{b}_{s}" for b in ("thigh", "shin", "foot", "upper_arm", "forearm", "hand") for s in "lr"]


def span(*runs):
    return {i for a, b in runs for i in range(a, b + 1)}


# What each numbered piece in a file is, in the order the file has them:
#   bones    last piece of each run, and its bone; "*" is replaced by the side the piece is on
#   bends    cloth that follows both bones at a joint
#   joined   other camouflaged pieces to shade as one surface with the rest of their run
#   smooth   skin, eyes and goggles, which have no weave
#   redrawn  patch artwork, replaced by a picture
#   wires    the piece with the radio's cable and aerial. They are too thin to survive in the light
#            mesh, so what is left of them (inside the "loose" boxes, in mm) is dropped and
#            "redrawn_wires" are drawn as tubes: points in mm, then the radius at each end
#   centre   the point between the feet, in the file's units of 0.025 mm
MODELS = {
    "paratrooper": {
        "bones": [(4, "torso"), (8, "thigh_*"), (12, "thigh_*"), (15, "torso"), (18, "torso"), (22, "upper_arm_*"), (26, "upper_arm_*"), (30, "pelvis"),
                  (31, "pelvis"), (35, "shin_*"), (39, "shin_*"), (42, "head"), (44, "foot_*"), (47, "head"), (48, "head"), (49, "torso"),
                  (53, "forearm_*"), (57, "forearm_*"), (58, "head"), (60, "foot_*"), (62, "shin_*"), (64, "head"), (66, "hand_*"), (67, "head"),
                  (74, "upper_arm_*"), (78, "head")],
        "bends": span((0, 3), (5, 12), (19, 30), (32, 39), (50, 57)), "joined": span((13, 18), (45, 47)),
        "smooth": span((40, 42), (58, 58), (63, 63), (67, 67), (75, 78)), "redrawn": {69, 70, 71, 73, 74}, "centre": [1438, 761, 0],
        "wires": 4, "loose": [((-12, -17, 141.4), (-6, 5, 160)), ((-20, 8, 134.4), (-15, 14, 165))],
        "redrawn_wires": [([(-8.8, -14.4, 141), (-10, -13.2, 145), (-9, -10.8, 149), (-7.4, -7.4, 151.8), (-8.4, -3, 154.2), (-9, .6, 155.4), (-8.5, 3, 157)], .36, .36),
                          ([(-17.4, 10, 133.6), (-17.4, 10.3, 138), (-17.5, 11, 150), (-17.7, 12.2, 162)], .5, .25)],
    },
    "spetsnaz": {
        "bones": [(1, "torso"), (5, "torso"), (9, "thigh_*"), (13, "thigh_*"), (15, "torso"), (19, "upper_arm_*"), (23, "upper_arm_*"), (27, "pelvis"),
                  (28, "pelvis"), (30, "head"), (31, "head"), (33, "foot_*"), (37, "shin_*"), (41, "shin_*"), (42, "head"), (46, "forearm_*"), (50, "forearm_*"),
                  (52, "foot_*"), (54, "shin_*"), (55, "head"), (57, "hand_*"), (59, "head"), (66, "upper_arm_*"), (70, "head")],
        "bends": span((2, 13), (16, 27), (34, 41), (43, 50)), "joined": {29, 30},
        "smooth": {58, 59, 67, 68, 69, 70}, "redrawn": {60, 62, 63, 65, 66}, "centre": [1422, 846, 0],
        "wires": 0, "loose": [((6, -17, 139.9), (11, 5, 160)), ((10.4, -17, 125), (13, -15, 132)), ((-21, 8, 138.4), (-16, 14, 170))],
        "redrawn_wires": [([(8.6, -16, 139.4), (7.2, -15.8, 143), (8.8, -13.6, 147), (7.4, -10.8, 150.4), (8.6, -6, 153.2), (9.6, -1, 155.2), (8.6, 2.4, 157)], .37, .37),
                          ([(9.4, -16.2, 135.6), (11.6, -16, 132), (13.6, -14.6, 128), (15.6, -12.8, 125)], .35, .35),
                          ([(-18.6, 10.2, 137.6), (-18.6, 10.5, 141), (-18.7, 11.4, 155), (-18.8, 12.6, 168)], .5, .25)],
    },
}
WEAVE = .45  # metres one repeat of the fabric texture covers


def to_game(v):  # millimetres at 1:10 to metres, facing -z with y up
    v = np.asarray(v, float)
    return np.stack([-v[..., 0], v[..., 2], v[..., 1]], -1) / 100


def joint(bone):
    name, _, side = bone.rpartition("_") if bone[-2:] in ("_l", "_r") else (bone, "", "l")
    x, y, z = JOINTS[name]
    return to_game([x if side == "l" else -x, y, z])


def without_wires(p, f, model):
    """Drops the broken remains of thin wires from the radio piece."""
    middle = (p[f].mean(1) - model["centre"]) * .025
    lost = np.zeros(len(f), bool)
    for low, high in model["loose"]:
        lost |= ((middle > low) & (middle < high)).all(1)
    return f[~lost]


def wire(points, r0, r1, sides=5):
    """A closed tube through the points. Returns triangles and normals, in mm."""
    c = np.array(points, float)
    along = np.gradient(c, axis=0)
    along /= np.linalg.norm(along, axis=1)[:, None]
    a = np.cross(along, [1, 0, 0])
    a /= np.linalg.norm(a, axis=1)[:, None]
    b = np.cross(along, a)
    turn = np.arange(sides) * 2 * np.pi / sides
    n = a[:, None] * np.cos(turn)[None, :, None] + b[:, None] * np.sin(turn)[None, :, None]
    p = c[:, None] + n * np.linspace(r0, r1, len(c))[:, None, None]
    tri, nor = [], []
    for i in range(len(c) - 1):
        for k in range(sides):
            m = (k + 1) % sides
            for q in ((i, k), (i, m), (i + 1, m), (i, k), (i + 1, m), (i + 1, k)):
                tri.append(p[q])
                nor.append(n[q])
    for k in range(1, sides - 1):  # the far end
        for q in (0, k, k + 1):
            tri.append(p[-1, q])
            nor.append(along[-1])
    tri, nor = np.array(tri), np.array(nor)
    t = tri.reshape(-1, 3, 3)
    inward = (np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]) * nor[::3]).sum(1) < 0
    t[inward] = t[inward][:, ::-1]
    nor.reshape(-1, 3, 3)[inward] = nor.reshape(-1, 3, 3)[inward][:, ::-1]
    return tri, nor


def load(name):
    text = (HERE / f"{name}.mesh.txt").read_text()
    pieces = []
    model = MODELS[name]
    for m in json.loads(gzip.decompress(base64.b64decode(text.split(",", 1)[1]))):
        p = np.cumsum(np.array(m["points"]).reshape(-1, 3), 0) + np.array(m["copies"][0]["matrix"][12:15])
        c = m["copies"][0]["color"]
        f = np.cumsum(m["corners"]).reshape(-1, 3)
        f = f[np.linalg.norm(np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]), axis=1) > 0]  # slivers with no area
        if len(pieces) == model["wires"]:
            f = without_wires(p, f, model)
        pieces.append((to_game((p - model["centre"]) * .025), f, [(c >> s & 255) / 255 for s in (16, 8, 0)]))
    return pieces


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def weights(p, bone, bends):
    """Two bones and a share for each vertex. Cloth follows both bones near a joint."""
    n = len(p)
    ids = np.full((n, 2), BONES.index(bone))
    share = np.zeros(n)  # of the second bone
    if not bends:
        return ids, share
    name, side = (bone[:-2], bone[-2:]) if bone[-2:] in ("_l", "_r") else (bone, "")
    links = {"pelvis": [("torso", .05, 0)], "torso": [("pelvis", .05, 1)], "thigh": [("pelvis", .07, 1), ("shin", .06, 0)], "shin": [("thigh", .06, 1)],
             "upper_arm": [("torso", .06, 1), ("forearm", .05, 0)], "forearm": [("upper_arm", .05, 1)]}
    for other, reach, above in links.get(name, []):
        near = other + (side if other in ("thigh", "shin", "upper_arm", "forearm") else "")
        lower = bone if above else near  # the bone that starts at this joint
        at = joint("torso" if {bone, near} == {"pelvis", "torso"} else lower)
        t = p[:, 1] - at[1]
        s = smoothstep(-reach, reach, t if above else -t)
        if {bone, near} == {"pelvis", "torso"}:
            s = smoothstep(-reach, reach, -t if above else t)
        take = s > share
        ids[take, 1] = BONES.index(near)
        share[take] = s[take]
    return ids, share


# Where the patches sit on the left and right sleeves: a point, then the directions across and out.
SEATS = {
    "paratrooper": ((np.array([27.84, 1.21, 139.69]), np.array([0, .9995, .0317]), np.array([.9490, -.0100, .3150])),
                    (np.array([-27.5, 1.19, 140.11]), np.array([0, -.9984, -.0566]), np.array([-.9249, -.0215, .3795]))),
    "spetsnaz": ((np.array([27.54, 1.22, 139.59]), np.array([0, .9984, .0570]), np.array([.9592, -.0161, .2823])),
                 (np.array([-27.38, 1.19, 140.11]), np.array([0, -.9984, -.0570]), np.array([-.9592, -.0161, .2823]))),
}


def box(x, y):
    return [(-x, -y), (x, -y), (x, y), (-x, y)]


def patches(name):
    """Draws a soldier's sleeve patches as one picture. Returns, for each: bone, place,
    outline in mm, and how to turn a point on the patch into a point on the picture."""
    W, H = 1024, 512
    im = Image.new("RGB", (W, H), "#5f6546" if name == "paratrooper" else "#8c8860")
    d = ImageDraw.Draw(im)
    white = "#d8d5ca"

    def canvas(x0, k, cx, cy):
        at = lambda x, y: (x0 + (cx + x) * k, (cy - y) * k)
        return at, lambda l, b, r, t: [*at(l, t), *at(r, b)]

    if name == "paratrooper":
        blue, red = "#243b6b", "#972a30"
        k = H / 8.9
        at, rect = canvas(0, k, 3.3, 5.6)
        d.rounded_rectangle(rect(-3.05, -3.05, 3.05, 3.05), 14, red)
        d.ellipse(rect(-2.7, -2.7, 2.7, 2.7), blue)
        for cx in (-1.18, 1.18):  # AA with rounded tops, as on the real patch
            pts = [(-.85, -1.45), (-.85, .75), (-.6, 1.3), (0, 1.5), (.6, 1.3), (.85, .75), (.85, -1.45)]
            d.line([at(cx + x, y) for x, y in pts], white, round(.48 * k), "curve")
            d.rectangle(rect(cx - .85, -.32, cx + .85, .12), white)
        d.rounded_rectangle(rect(-3.15, 3.75, 3.15, 5.45), 14, blue)
        d.text(at(0, 4.6), "AIRBORNE", white, ImageFont.load_default(66), "mm", stroke_width=2, stroke_fill=white)
        unit = [(-3.3, -3.3), (3.3, -3.3), (3.3, 5.6), (-3.3, 5.6)]
        flag, frect = canvas(390, 630 / 8.2, 4.1, 2.45)
        d.rectangle([385, 0, W, H], white)
        for i in range(7):
            y = -2.1 + i * .7
            d.rectangle(frect(-3.9, y - .175, 3.9, y + .175), red)
        d.rectangle(frect(.6, -.175, 3.9, 2.275), "#2a3860")
        for row in range(9):
            for c in range(6 - row % 2):
                x, y = flag(.9 + c * .54 + row % 2 * .27, 2.05 - row * .25)
                d.ellipse([x - 5, y - 5, x + 5, y + 5], white)
        banner = box(4.1, 2.45)
    else:
        k = H / 7.8
        at, rect = canvas(0, k, 3.4, 3.6)
        d.polygon([at(*p) for p in [(-2.9, 3), (2.9, 3), (2.9, -.8), (0, -3.45), (-2.9, -.8)]], "#2f3a2a")
        d.polygon([at(*p) for p in [(-2.3, -.3), (-1.2, 1.2), (-.6, .5), (.4, 2.2), (2.3, -.3)]], "#a9a37c")
        d.polygon([at(*p) for p in [(-1.5, -.9), (1.5, -.9), (0, -2.3)]], "#a9a37c")
        unit = [(-3.3, -1), (0, -4), (3.3, -1), (3.3, 3.4), (-3.3, 3.4)]
        flag, frect = canvas(460, 560 / 8.2, 4.1, 2.8)
        d.rectangle([455, 0, W, H], "#3d422c")
        for y, color in ((1.65, white), (0, "#2b4479"), (-1.65, "#982c2c")):
            d.rectangle(frect(-3.8, y - .85, 3.8, y + .85), color)
        banner = box(4.1, 2.8)
    im.save(OUT / f"{name}_patches.png")
    size = np.array([W, H])
    left, right = SEATS[name]
    return [("upper_arm_l", left, unit, lambda x, y: at(x, y) / size), ("upper_arm_r", right, banner, lambda x, y: flag(x, y) / size)]


def build(name):
    model = MODELS[name]
    pieces = load(name)
    surfaces = {"cloth": [], "smooth": [], "patches": []}
    groups = {}  # parts that share smooth shading: pieces of one cloth, or one piece
    first = 0
    for last, bone in model["bones"]:
        for i in range(first, last + 1):
            p = pieces[i][0]
            b = bone.replace("*", "l" if p[:, 0].mean() < 0 else "r")
            groups.setdefault((b, last if i in model["bends"] | model["joined"] else -i), []).append(i)
        first = last + 1
    for (bone, _), ids in groups.items():
        tri = np.vstack([pieces[i][0][pieces[i][1]] for i in ids])
        cross = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        flat = cross / (np.linalg.norm(cross, axis=1)[:, None] + 1e-12)
        spots, whose = tri.reshape(-1, 3), np.repeat(np.arange(len(tri)), 3)
        tree = cKDTree(spots)
        def blend(points, facing, radius, limit):
            out = np.empty_like(points)
            for k, near in enumerate(tree.query_ball_point(points, radius)):
                f = np.unique(whose[near])
                f = f[flat[f] @ facing[k] > limit]
                v = cross[f].sum(0)
                size = np.linalg.norm(v)
                out[k] = v / size if size > 1e-12 else facing[k]
            return out
        corner_n = blend(spots, np.repeat(flat, 3, 0), .0025, np.cos(np.radians(62)))
        broad = blend(tri.mean(1), flat, .03, 0)
        side = np.abs(broad).argmax(1)
        at = 0
        for i in ids:
            p, f, color = pieces[i]
            m = len(f)
            if i not in model["redrawn"] and not bone.startswith("hand"):  # the game has hands with fingers
                pos = p[f].reshape(-1, 3)
                u = np.where(side[at:at + m] == 0, 2, 0).repeat(3)
                v = np.where(side[at:at + m] == 1, 2, 1).repeat(3)
                r = np.arange(m * 3)
                uv = np.stack([pos[r, u], -pos[r, v]], 1) / WEAVE
                ids2, share = weights(pos, bone, i in model["bends"])
                surfaces["smooth" if i in model["smooth"] else "cloth"].append((pos, corner_n[at * 3:(at + m) * 3], uv, np.tile(color, (m * 3, 1)), ids2, share))
            at += m
    color = pieces[model["wires"]][2]
    for points, r0, r1 in model["redrawn_wires"]:
        tri, nor = wire(points, r0, r1)
        n = len(tri)
        ids = np.tile([BONES.index("torso"), BONES.index("head")], (n, 1))
        # A cable to the headset follows the head at its top end.
        share = smoothstep(150, 156, tri[:, 2]) if points[-1][2] == 157 else np.zeros(n)
        surfaces["smooth"].append((to_game(tri), to_game(nor) * 100, np.zeros((n, 2)), np.tile(color, (n, 1)), ids, share))
    for bone, (o, x, z), outline, picture in patches(name):
        y = np.cross(z, x)
        fan = [p for i in range(1, len(outline) - 1) for p in (outline[0], outline[i], outline[i + 1])]
        pos = to_game(np.array([o + x * a + y * b + z * 1.08 for a, b in fan]))
        n = len(fan)
        surfaces["patches"].append((pos, np.tile(to_game(z) * 100, (n, 1)), np.array([picture(*p) for p in fan]), np.ones((n, 3)), *weights(pos, bone, False)))
    return surfaces


def write(name, surfaces):
    blob, views, accessors, prims, materials = bytearray(), [], [], [], []
    def put(a, kind, comp, norm=False, target=34962):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target} if target else {"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes})
        blob.extend(a.tobytes())
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind}
        if norm:
            acc["normalized"] = True
        if kind == "VEC3" and comp == 5126:
            acc |= {"min": a.min(0).tolist(), "max": a.max(0).tolist()}
        accessors.append(acc)
        return len(accessors) - 1
    for surface, parts in surfaces.items():
        pos, nor, uv, col, ids, share = (np.concatenate(c) for c in zip(*parts))
        nor = nor / np.linalg.norm(nor, axis=1)[:, None]
        lin = np.where(col <= .04045, col / 12.92, ((col + .055) / 1.055) ** 2.4)
        key = np.concatenate([np.round(pos, 5), np.round(nor, 2), np.round(uv, 4), np.round(col, 3), ids, np.round(share, 2)[:, None]], 1) + 0.0
        _, keep, index = np.unique(key, axis=0, return_index=True, return_inverse=True)
        index = index.ravel().astype(np.uint16 if len(keep) < 65535 else np.uint32)
        j = np.zeros((len(keep), 4), np.uint8)
        j[:, :2] = ids[keep]
        w = np.zeros((len(keep), 4), np.float32)
        w[:, 0], w[:, 1] = 1 - share[keep], share[keep]
        j[w == 0] = 0
        rgba = np.concatenate([lin, np.ones((len(lin), 1))], 1)
        prims.append({"material": len(materials), "indices": put(index, "SCALAR", 5123 if index.dtype == np.uint16 else 5125, target=34963), "attributes": {
            "POSITION": put(pos[keep].astype(np.float32), "VEC3", 5126), "NORMAL": put(nor[keep].astype(np.float32), "VEC3", 5126),
            "TEXCOORD_0": put(uv[keep].astype(np.float32), "VEC2", 5126), "COLOR_0": put((rgba[keep] * 65535).round().astype(np.uint16), "VEC4", 5123, True),
            "JOINTS_0": put(j, "VEC4", 5121), "WEIGHTS_0": put(w, "VEC4", 5126)}})
        materials.append({"name": surface})
        print(f"{name} {surface}: {len(index) // 3} triangles, {len(keep)} vertices")
    rest = np.array([joint(b) for b in BONES])
    inverse = np.tile(np.eye(4, dtype=np.float32), (len(BONES), 1, 1))
    inverse[:, 3, :3] = -rest
    n = len(BONES)
    doc = {"asset": {"version": "2.0", "generator": "make_soldiers.py"}, "scene": 0, "scenes": [{"nodes": [n, n + 1]}],
           "nodes": [{"name": b, "translation": r.tolist()} for b, r in zip(BONES, rest)] + [{"name": "Rig", "children": list(range(n))}, {"name": "Body", "mesh": 0, "skin": 0}],
           "skins": [{"joints": list(range(n)), "skeleton": n, "inverseBindMatrices": put(inverse, "MAT4", 5126, target=None)}],
           "meshes": [{"name": "Soldier", "primitives": prims}], "materials": materials,
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    with open(OUT / f"{name}.glb", "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)))
        f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + blob)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for name in MODELS:
        write(name, build(name))
