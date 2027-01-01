"""Works out how a hand holds each gun: data/grips.json.

    python3 tools/pose_hands.py [gun ...]      (needs numpy and scipy)

Each hold starts from a rough placing of the wrist. The solver then moves the wrist and bends every
finger joint until the glove rests on the gun's surface without sinking into it, keeping the
fingers in shapes a real hand can make. Left hands are solved as right hands on a mirrored gun.

A hold is 27 numbers: the wrist's place (3) and turn (3, as a rotation vector) in the gun's space,
then the joints in radians in the order of JOINTS. See scripts/view/hand_model.gd.
"""
import base64, json, pathlib, struct, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy.optimize import least_squares
from scipy.spatial import ConvexHull, cKDTree
from scipy.spatial.transform import Rotation as R

ROOT = pathlib.Path(__file__).parent.parent
SIZE = .95  # the hand model against a real gloved hand
FINGERS = ["Index", "Middle", "Ring", "Little"]
JOINTS = [f"{f}_{j}" for f in FINGERS for j in ("spread", "Proximal", "Intermediate", "Distal")] + ["Thumb_x", "Thumb_y", "Thumb_z", "Thumb_Proximal", "Thumb_Distal"]
LOW = np.array([-.35, -.25, -.45, -.30] * 4 + [-.7, -.9, -.5, -.4, -.4])
HIGH = np.array([.35, 1.55, 1.55, 1.0] * 4 + [.6, .9, .9, .8, 1.1])
CLOSED = [0, .75, .8, .4] * 4 + [0, 0, .25, .3, .3]


def accessor(doc, blob, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    kind = {5120: "i1", 5121: "u1", 5123: "u2", 5125: "u4", 5126: "f4"}[a["componentType"]]
    return np.frombuffer(blob, kind, a["count"] * n, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n)


class Hand:
    """The right hand model, bent by the joint angles."""
    def __init__(self):
        doc = json.loads((ROOT / "models/hands/hand_low_r.gltf").read_text())
        blob = base64.b64decode(doc["buffers"][0]["uri"].split(",", 1)[1])
        prim = doc["meshes"][0]["primitives"][0]["attributes"]
        self.p, self.n = accessor(doc, blob, prim["POSITION"]).astype(float), accessor(doc, blob, prim["NORMAL"]).astype(float)
        self.faces = accessor(doc, blob, doc["meshes"][0]["primitives"][0]["indices"]).ravel().reshape(-1, 3)
        self.j, w = accessor(doc, blob, prim["JOINTS_0"]).astype(int), accessor(doc, blob, prim["WEIGHTS_0"]).astype(float)
        self.w = w / w.sum(1)[:, None]
        skin = doc["skins"][0]
        nodes = doc["nodes"]
        ids = skin["joints"]
        inverse = accessor(doc, blob, skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
        self.inverse = {nodes[i]["name"][:-2]: inverse[k] for k, i in enumerate(ids)}
        self.names = [nodes[i]["name"][:-2] for i in ids]
        parent = {c: i for i in ids for c in nodes[i].get("children", [])}
        self.order, self.parent, self.rest = [], {}, {}
        def visit(i):
            name = nodes[i]["name"][:-2]
            self.order.append(name)
            self.parent[name] = nodes[parent[i]]["name"][:-2] if i in parent else None
            self.rest[name] = (R.from_quat(nodes[i].get("rotation", [0, 0, 0, 1])).as_matrix(), np.array(nodes[i].get("translation", [0, 0, 0]), float))
            for c in nodes[i].get("children", []):
                visit(c)
        visit(next(i for i in ids if i not in parent))
        self.owner = [self.names[k] for k in self.j[np.arange(len(self.j)), self.w.argmax(1)]]
        at, turn, _ = self.bones(np.zeros(21))
        inner = np.array([-(self.n[i] @ turn[b][:, 0]) for i, b in enumerate(self.owner)])
        # Skin on the palm side of each bone, which is what should touch.
        self.pads = {b: np.array([i for i, o in enumerate(self.owner) if o == b and inner[i] > .45], int) for b in self.names}
        self.pads["Palm"] = np.array([i for i, o in enumerate(self.owner) if ("Metacarpal" in o and "Thumb" not in o) and inner[i] > .6], int)
        for f in FINGERS + ["Thumb"]:  # the last joint's skin runs to the fingertip; the pad is its outer half
            d = self.pads[f + "_Distal"]
            along = (self.p[d] - at[f + "_Distal"]) @ turn[f + "_Distal"][:, 1]
            self.pads[f + "_Tip"] = d[along > along.max() * .45]
        self.web = int(np.argmin(np.linalg.norm(self.p - [-.004, .037, -.056], axis=1)))

    def bones(self, joints):
        a = dict(zip(JOINTS, joints))
        at, turn, move = {}, {}, {}
        for b in self.order:
            r, t = self.rest[b]
            finger, _, part = b.partition("_")
            if b == "Thumb_Metacarpal":
                r = r @ R.from_euler("XYZ", [a["Thumb_x"], a["Thumb_y"], a["Thumb_z"]]).as_matrix()
            elif b in a:
                r = r @ R.from_euler("XYZ", [a[finger + "_spread"] if part == "Proximal" and finger != "Thumb" else 0, 0, a[b]]).as_matrix()
            up = self.parent[b]
            turn[b] = turn[up] @ r if up else r
            at[b] = turn[up] @ t + at[up] if up else t
            m = self.inverse[b]
            move[b] = (turn[b] @ m[:3, :3], turn[b] @ m[:3, 3] + at[b])
        return at, turn, move

    def skin(self, x):
        _, _, move = self.bones(x[6:])
        rot = np.array([move[b][0] for b in self.names])
        off = np.array([move[b][1] for b in self.names])
        p = np.einsum("vk,vkij,vj->vi", self.w, rot[self.j], self.p) + np.einsum("vk,vki->vi", self.w, off[self.j])
        return p * SIZE @ R.from_rotvec(x[3:6]).as_matrix().T + x[:3]


HAND = Hand()


def triangles(gun, leave=()):
    b = (ROOT / f"models/guns/{gun}.glb").read_bytes()
    n = struct.unpack("<I", b[12:16])[0]
    doc, blob = json.loads(b[20:20 + n]), b[28 + n:]
    out = {}
    for node in doc["nodes"]:
        if "mesh" in node and node["name"] not in leave:
            for p in doc["meshes"][node["mesh"]]["primitives"]:
                tri = accessor(doc, blob, p["attributes"]["POSITION"])[accessor(doc, blob, p["indices"]).ravel()]
                out.setdefault(node["name"], []).append(tri.reshape(-1, 3, 3) + np.array(node.get("translation", [0, 0, 0])))
    return {k: np.concatenate(v).astype(float) for k, v in out.items()}


def surface(tri, step=.0013):
    """Points spread over triangles, with the way each faces."""
    rng = np.random.default_rng(1)
    cross = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(cross, axis=1) / 2
    tri, cross, area = tri[area > 1e-10], cross[area > 1e-10], area[area > 1e-10]
    count = np.ceil(area / step ** 2).astype(int)
    k = np.repeat(np.arange(len(tri)), count)
    a, b = rng.random((2, len(k)))
    flip = a + b > 1
    a[flip], b[flip] = 1 - a[flip], 1 - b[flip]
    return tri[k, 0] + a[:, None] * (tri[k, 1] - tri[k, 0]) + b[:, None] * (tri[k, 2] - tri[k, 0]), (cross / area[:, None] / 2)[k]


def post(r, x, z, top, bottom):
    """An upright cylinder: a foregrip."""
    a = np.linspace(0, 2 * np.pi, 90, False)
    h = np.arange(bottom, top, .0013)
    a, h = (g.ravel() for g in np.meshgrid(a, h))
    n = np.stack([np.cos(a), 0 * a, np.sin(a)], 1)
    return n * r + np.stack([0 * h + x, h, 0 * h + z], 1), n


def ball(at, r, squash=1.0):
    k = np.arange(6000)
    y = 1 - 2 * (k + .5) / 6000
    a = k * np.pi * (3 - 5 ** .5)
    n = np.stack([np.sqrt(1 - y * y) * np.cos(a), y, np.sqrt(1 - y * y) * np.sin(a)], 1)
    return n * [r, r * squash, r] + at, n


def join(*parts):
    return np.concatenate([p[0] for p in parts]), np.concatenate([p[1] for p in parts])


def mirrored(solid):
    return solid[0] * [-1, 1, 1], solid[1] * [-1, 1, 1]


def turned(fingers, palm):
    """The turn that points the fingers one way and the palm another."""
    z = -np.array(fingers, float) / np.linalg.norm(fingers)
    x = -np.array(palm, float)
    x -= z * (x @ z)
    x /= np.linalg.norm(x)
    return R.from_matrix(np.stack([x, np.cross(z, x), z], 1)).as_rotvec()


EASY = np.radians([15, 40])  # how far a wrist bends without looking forced: sideways, and back or in


def bends(x, elbows):
    """How far the wrist is bent sideways, towards the little finger, and in, with a forearm from each elbow. In radians."""
    turn = R.from_rotvec(x[3:6])
    out = []
    for elbow in elbows:
        arm = turn.inv().apply(np.array(elbow) - x[:3] - turn.apply([0, 0, .0247]))
        out.append((np.arctan2(-arm[1], arm[2]), np.arctan2(arm[0], arm[2])))
    return out


def turned_from(x, arms):
    """How far the wrist is bent altogether, for each way a forearm goes from it. In radians."""
    back = R.from_rotvec(x[3:6]).apply([0, 0, 1])
    arms = np.array(arms, float)
    return np.arccos(np.clip(arms @ back / np.linalg.norm(arms, axis=1), -1, 1))


def solve(solid, web, fingers, palm, shape=CLOSED, touch=("Middle", "Ring", "Little", "Thumb"), tips={}, must=("Index_Tip",), firm=1.0, web_firm=1.0, rounds=3, together=0.0, elbows=(), arms=()):
    """Closes the hand on a solid.
    web: where the fork of thumb and forefinger goes. fingers, palm: which way they point.
    shape: joints to start from and lean towards. touch: what should rest on the solid.
    tips: bone -> a point its pad should be near, or on for those in must. firm: how closely the turn is kept.
    together: how much the fingers keep side by side and bend as one.
    elbows: where the elbow can be, so that the wrist is not bent further than a real one goes.
    arms: the same as ways the forearm goes from the wrist, where the gun is carried by that hand and the elbow moves with it."""
    x0 = np.concatenate([np.zeros(3), turned(fingers, palm), shape])
    x0[:3] = np.array(web) - HAND.skin(x0)[HAND.web]
    near = np.linalg.norm(solid[0] - np.array(web), axis=1) < .24
    pts, facing = solid[0][near], solid[1][near]
    tree = cKDTree(pts)
    pads = [HAND.pads[b] for f in touch for b in ([f] if f == "Palm" else [f + "_Proximal", f + "_Intermediate", f + "_Distal", f + "_Tip"]) if len(HAND.pads.get(b, []))]
    turn0 = R.from_rotvec(x0[3:6])
    first = 0 if "Index" in touch else 1  # a finger on the trigger goes its own way
    def misses(x, hard):
        v = HAND.skin(x)
        d, i = tree.query(v)
        inside = ((v - pts[i]) * facing[i]).sum(1) < 0
        gap = np.where(inside & (d < .03), -d, d)
        out = [np.minimum(gap - .0004, 0) * 260 * hard]
        out.append([np.clip(np.sort(gap[p])[:max(3, len(p) // 3)].mean(), -.001, .03) * 90 for p in pads])
        for bone, at in tips.items():
            out.append((v[HAND.pads[bone]].mean(0) - at) * (700 if bone in must else 120))
        out.append((v[HAND.web] - web) * 120 * web_firm)
        out.append((R.from_rotvec(x[3:6]) * turn0.inv()).as_rotvec() * 2.5 * firm)
        lean = (x[6:] - shape) * .28
        out.append(lean)
        for f in range(4):  # the end joint follows the middle one, as tendons make it
            out.append([(x[6 + f * 4 + 3] - .55 * x[6 + f * 4 + 2]) * .5])
        for side, back in bends(x, elbows):
            out.append([max(0, abs(side) - EASY[0]) * 5, max(0, abs(back) - EASY[1]) * 5])
        if len(arms):
            out.append(np.maximum(0, turned_from(x, arms) - EASY[1]) * 5)
        curls = x[6:22].reshape(4, 4)
        out.append(((curls[1:, 1:] - curls[:-1, 1:])[1:] * .35).ravel())  # neighbours bend alike
        out.append((curls[first + 1:, 1:] - curls[first:-1, 1:]).ravel() * together)
        out.append(curls[first:, 0] * together * 2)
        return np.concatenate(out)
    low = np.concatenate([np.full(6, -np.inf), LOW])
    high = np.concatenate([np.full(6, np.inf), HIGH])
    x = np.clip(x0, low + 1e-6, high - 1e-6)
    for k in range(rounds):
        x = least_squares(misses, x, bounds=(low, high), args=([.25, 1, 2.5][k],), diff_step=1e-4, max_nfev=30, x_scale=np.concatenate([np.full(3, .01), np.full(24, .2)])).x
    v = HAND.skin(x)
    d, i = tree.query(v)
    inside = ((v - pts[i]) * facing[i]).sum(1) < 0
    deep = np.where(inside & (d < .03), d, 0)
    miss = max([np.linalg.norm(v[HAND.pads[b]].mean(0) - at) for b, at in tips.items() if b in must], default=0)
    print(f"  deepest {deep.max() * 1000:.1f} mm at {HAND.owner[deep.argmax()]}, {np.sum(deep > .002)} points over 2 mm, tip off by {miss * 1000:.1f} mm")
    return x


def faults(solid, x, elbows=(), arms=()):
    """How bad a hold is: millimetres sunk in and left open, and a tenth of the degrees the wrist is bent at worst."""
    tree = cKDTree(solid[0])
    v = HAND.skin(x)
    d, i = tree.query(v)
    inside = ((v - solid[0][i]) * solid[1][i]).sum(1) < 0
    gaps = [np.sort(d[p])[:max(3, len(p) // 3)].mean() for b, p in HAND.pads.items() if len(p) and not inside[p].any()]
    bend = np.degrees(turned_from(x, arms if len(arms) else [np.array(e) - x[:3] for e in elbows])).max()
    return np.where(inside & (d < .03), d, 0).max() * 1000 + np.mean(gaps or [0]) * 1000 + bend * .1


PISTOLS = ("glock", "deagle", "glock18")
BY_SHELL = ("shotgun", "m1014")  # no magazine to hold

# Trigger: its front face. web: top of the back of the grip. rake: how far the grip leans, degrees.
RIGHT = {
    "m4": {"trigger": (.017, -.062), "web": (.080, -.056), "rake": 33}, "m16": {"trigger": (.013, -.066), "web": (.086, -.048), "rake": 30},
    "ak47": {"trigger": (.015, -.046), "web": (.092, -.042), "rake": 14}, "mp5": {"trigger": (.013, -.086), "web": (.079, -.071), "rake": 30},
    "shotgun": {"trigger": (.013, -.060)}, "m82": {"trigger": (.015, -.086), "web": (.086, -.080), "rake": 30},
    "glock": {"trigger": (.009, -.042), "web": (.084, -.026), "rake": 20}, "deagle": {"trigger": (.014, -.042), "web": (.090, -.032), "rake": 12},
    "glock18": {"trigger": (.009, -.042), "web": (.084, -.026), "rake": 20}, "scorpion": {"trigger": (.013, -.054), "web": (.084, -.050), "rake": 10},
    "famas": {"trigger": (.014, -.052), "web": (.076, -.050), "rake": 18}, "scar": {"trigger": (.015, -.072), "web": (.074, -.062), "rake": 33},
    "m249": {"trigger": (.015, -.100), "web": (.092, -.090), "rake": 28}, "m1014": {"trigger": (.013, -.051), "web": (.080, -.062), "rake": 24},
    "svd": {"trigger": (.016, -.052), "web": (.094, -.038), "rake": 20}, "m24": {"trigger": (.016, -.074)},
    "rpg7": {"trigger": (.013, -.055), "web": (.072, -.080), "rake": 4},
}


# What the right hand starts from, found by trying several for each gun and keeping the one that holds closest without sinking in or bending the wrist:
# the web moved up and back, how far the fingers point across, how much they keep together, and how far they are bent.
START = {
    "glock": (0, .006, .2, .3, 1), "deagle": (0, 0, .2, .3, 1), "glock18": (0, 0, 0, .3, 1), "rpg7": (-.008, 0, 0, .3, 1),
}
# The same for rifles, whose hand comes in from the side: the web up and back, degrees across, how much further down than the grip leans (radians), together, and bent.
RIFLE_START = {
    "m4": (-.008, 0, 20, .26, .3, 1), "m16": (0, 0, 40, 0, .3, 1), "ak47": (-.008, -.006, 55, -.2, 1, 1.2), "mp5": (0, -.01, 40, 0, 1, 1),
    "m82": (0, -.01, 40, 0, .3, 1), "scorpion": (0, -.01, 40, 0, .3, 1), "famas": (-.008, 0, 20, .26, .3, 1), "scar": (0, 0, 40, 0, .3, 1),
    "m249": (-.008, 0, 20, 0, 1, 1), "m1014": (0, 0, 40, 0, 1, 1), "svd": (-.008, 0, 40, .26, .3, 1),
}


# Which way a soldier's right forearm goes from the wrist with a rifle: standing, running, sprinting, crouching, aiming, lying down and aiming there.
# Aimed, the gun is so close that the elbow is out beside it. One hold has to do for all of these.
RIFLE_ARMS = [(.10, .07, .23), (.16, -.02, .20), (-.05, -.07, .24), (.18, .00, .18), (.24, -.09, -.01), (.23, -.11, -.01), (.17, -.18, -.04)]
# Where the right elbow is taken to be on the launcher: a guess, not measured.
LAUNCHER_RIGHT_ELBOWS = [(.28, -.10, .26), (.27, -.03, .26)]
# The same with a pistol, then the player's own from the hip and aiming, which are in sight: PISTOL_RIGHT_ELBOW in first_person_view.gd.
PISTOL_RIGHT_ELBOWS = [(.106, -.145, .390), (.108, -.152, .387), (.155, -.215, .378), (.260, -.321, .463)]


def right_hand(gun, solid):
    at = RIGHT[gun]
    shape = [.05, .15, .55, .25] + [0, .85, .95, .5] * 3 + [-.25, 0, .25, .2, .2]
    if "web" not in at:  # no pistol grip: the hand comes from below and the thumb goes over the stock
        shape[16:] = [0, 0, .3, .3, .4]
        web, thumb = ((.022, -.032, .106), [-.010, -.014, .068]) if gun == "shotgun" else ((.020, -.052, .104), [-.012, -.024, .070])
        tips = {"Index_Tip": np.array([.001, at["trigger"][1], at["trigger"][0]]), "Thumb_Tip": np.array(thumb)}
        tries = [solve(solid, web, (-np.sin(across), up, -np.cos(across)), (-.78, .62, -.1), shape, together=1, tips=tips, arms=RIFLE_ARMS) for across in np.radians([20, 40]) for up in (0, .26)]
        return min(tries, key=lambda x: faults(solid, x, arms=RIFLE_ARMS))
    z, y = at["web"]
    a = np.radians(at["rake"] * .62) if gun not in PISTOLS else -.32  # pistols are aimed over the wrists
    thumb = [-.022, y - (.004 if gun in PISTOLS else .020), z - (.046 if gun == "m82" else .060)]
    tips = {"Index_Tip": np.array([.001, at["trigger"][1], at["trigger"][0]]), "Thumb_Tip": np.array(thumb)}
    if gun in START:
        up, back, side, together, curl = START[gun]
        fingers, palm = (-.28 - side, -np.sin(a), -np.cos(a)), (-1, 0, -.12)
        how = dict(elbows=PISTOL_RIGHT_ELBOWS if gun in PISTOLS else LAUNCHER_RIGHT_ELBOWS)
    else:
        up, back, across, more, together, curl = RIFLE_START[gun]
        across, a = np.radians(across), a + more
        fingers, palm = (-np.sin(across), -np.sin(a), -np.cos(across) * np.cos(a)), (-np.cos(across), 0, np.sin(across) - .12)
        how = dict(arms=RIFLE_ARMS)
    shape[4:16] = [c * curl for c in shape[4:16]]
    return solve(solid, (.004, y + up, z + back), fingers, palm, shape, together=together, tips=tips, **how)


# Left hand. FORE: how far along the fore-end it holds, as in rifle_model.gd. UNDER: where grips clamp on.
FORE = {"m4": -.225, "m16": -.235, "ak47": -.245, "mp5": -.205, "shotgun": -.330, "m82": -.290, "famas": -.150, "scar": -.225, "m249": -.215, "m1014": -.234, "svd": -.360, "m24": -.330}
UNDER = {"m4": -.0256, "m16": -.0290, "ak47": -.0190, "mp5": -.0250, "m82": -.0330, "famas": -.0331, "scar": -.0285, "m249": -.0686}
# Where the left elbow is on a mirrored gun: the player's own from the hip and aiming, then a soldier's the same two ways.
LEFT_ELBOWS = [(.375, -.31, .34), (.24, -.40, .24), (.22, -.11, .04), (.212, -.18, -.03)]
# The same for what is held otherwise: a soldier's with a pistol and then the player's own, and the player's own and then a soldier's with the rest.
PISTOL_LEFT_ELBOWS = [(.206, -.265, .222), (.185, -.293, .203), (.360, -.216, .378), (.240, -.321, .463)]
PISTOL_RACK_ELBOWS = [(.354, -.187, .350)]  # the player's own, with the gun tipped in to load it
SKORPION_LEFT_ELBOWS = [(.388, -.311, .327), (.240, -.427, .145), (.346, -.112, .079), (.220, -.280, .030)]
LAUNCHER_LEFT_ELBOWS = [(.405, -.321, .366), (.258, -.529, .255), (.286, -.263, .225)]
ALL = ["Palm"] + FINGERS + ["Thumb"]
WRAP = [0, .6, .8, .4] * 4 + [-.1, 0, .2, .2, .2]


def slab(outline, width, at):
    """A (z, y) outline given thickness in x, as triangles."""
    q = np.array([[0, y + at[1], z + at[2]] for z, y in outline])
    side = np.array([width / 2, 0, 0])
    n = len(q)
    tri = [[q[0] + s * side, q[i + 1] + s * side, q[i] + s * side][::int(s)] for s in (1, -1) for i in range(1, n - 1)]
    for i in range(n):
        a, b = q[i], q[(i + 1) % n]
        tri += [[a - side, b - side, b + side], [a - side, b + side, a + side]]
    tri = np.array(tri)
    middle = q.mean(0)
    out = (np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]) * (tri.mean(1) - middle)).sum(1) < 0
    tri[out] = tri[out][:, ::-1]
    return tri


def shell(parts, z, reach=.055):
    """The fore-end as a hand feels it: its outline from the front, without holes, slots or what is inside."""
    p = np.concatenate([v for k, v in parts.items() if k not in ("magazine", "sight", "scope", "stock")]).reshape(-1, 3)
    p = p[(np.abs(p[:, 2] - z) < reach) & (p[:, 1] < .031)][:, :2]
    q = p[ConvexHull(p).vertices]  # anticlockwise
    tri = []
    for a, b in zip(q, np.roll(q, -1, 0)):
        a0, a1, b0, b1 = [*a, z + .13], [*a, z - .13], [*b, z + .13], [*b, z - .13]
        tri += [[a0, b0, b1], [a0, b1, a1]]
    tri = np.array(tri)
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    out = (n * (tri.mean(1) - [*q.mean(0), z])).sum(1) < 0
    tri[out] = tri[out][:, ::-1]
    return surface(tri)


def left_hands(gun, parts, solid, right):
    """Everything the left hand does on one gun, on the mirrored gun."""
    out = {}
    if gun in FORE:
        z = FORE[gun]
        body = mirrored(shell(parts, z))
        low, high = body[0].min(0), body[0].max(0)
        # The fore-end lies in the palm, the fingers come up its far side and the thumb lies along the near one.
        web = np.array([high[0] - .005, min(low[1] + .018, (low[1] + high[1]) / 2 - .008), z + .010])
        cup = dict(fingers=(-.62, .10, -.78), palm=(-.10, .99, 0), shape=[0, .8, .6, .35] * 4 + [0, 0, .1, .1, .1], touch=ALL, together=1.5, elbows=LEFT_ELBOWS)
        out["hold"] = solve(body, web, **cup)
        if gun in UNDER:
            z += .035
            top = UNDER[gun]
            for name, end in ("vert", -.098), ("stub", -.060):
                stick = post(.0150, 0, z - .065, top - .004, top + .0205 + end)
                out[name] = solve(join(body, stick), (.006, top - .012, z - .038), (-.40, -.05, -.90), (-1, 0, -.2), shape=[0, .9, 1.0, .5] * 4 + WRAP[16:], touch=ALL, together=1.5, elbows=LEFT_ELBOWS)
            wedge = surface(slab([[-.352, -.0205], [-.236, -.0205], [-.234, -.0250], [-.306, -.0450], [-.330, -.0520], [-.349, -.0430], [-.354, -.0260]], .0225, (0, top + .0205, z + .262)))
            out["angled"] = solve(join(body, wedge), web + [0, -.008, .025], **cup)
        if gun not in BY_SHELL:
            m = parts["magazine"].reshape(-1, 3)
            low, high = m.min(0), m.max(0)
            y = low[1] * .62 + high[1] * .38
            back = m[np.abs(m[:, 1] - y) < .03][:, 2].max() if np.any(np.abs(m[:, 1] - y) < .03) else high[2]
            mag = mirrored(surface(parts["magazine"]))
            out["mag"] = solve(mag, (.014, y, back + .004), (-.30, .30, -.90), (-1, 0, -.1), shape=[0, .45, .7, .35] * 4 + WRAP[16:], touch=ALL)
    elif gun == "rpg7":  # the left hand has a grip of its own behind the trigger, and brings up the next rocket
        body = mirrored(solid)
        out["hold"] = solve(body, (.006, -.052, .222), (-.40, -.05, -.90), (-1, 0, -.2), shape=[0, .9, 1.0, .5] * 4 + WRAP[16:], touch=ALL, elbows=LAUNCHER_LEFT_ELBOWS)
        out["mag"] = solve(mirrored(surface(parts["magazine"])), (.046, -.020, -.250), (-.62, .12, -.78), (-.15, .98, .1), shape=WRAP, touch=ALL)
        return out
    else:  # the pistols, and the Skorpion, which has nothing ahead of the magazine to hold: round the other hand
        other = HAND.skin(np.array(right))
        glove = surface(other[HAND.faces])
        y, z = RIGHT[gun]["web"][1], RIGHT[gun]["web"][0]
        elbows = PISTOL_LEFT_ELBOWS if gun in PISTOLS else SKORPION_LEFT_ELBOWS
        # Two hands and a gun leave many ways to get stuck, so it starts from several and keeps the best.
        body = mirrored(join(solid, glove))
        tries = [solve(body, (.024, y - .016 - lower, z - .026), fingers, (-1, .1, -.25), shape=[0, .75, .8, .4] * 4 + [-.3, 0, .1, .1, .1], touch=ALL,
                tips={"Thumb_Tip": np.array([.020, y - .012, z - .085])}, elbows=elbows) for fingers in ((-.45, .10, -.88), (-.60, .10, -.78), (-.60, .30, -.74), (-.45, .35, -.82)) for lower in (0, .010)]
        out["hold"] = min(tries, key=lambda x: faults(body, x, elbows))
        m = parts["magazine"].reshape(-1, 3)
        low, high = m.min(0), m.max(0)
        mag = mirrored(surface(parts["magazine"]))
        if gun == "scorpion":
            out["mag"] = solve(mag, (.014, -.052, -.022), (-.30, .10, -.95), (-1, 0, -.1), shape=[0, .45, .7, .35] * 4 + WRAP[16:], touch=ALL)
        else:
            out["mag"] = solve(mag, (.012, low[1] + .012, high[2] + .002), (-.45, .35, -.80), (-.75, .65, 0), shape=[0, .5, .6, .3] * 4 + WRAP[16:], touch=ALL)
    # Working the action.
    body = mirrored(solid)
    over = dict(fingers=(-.72, -.28, -.55), palm=(-.35, -.93, .0), shape=[0, .6, .7, .4] * 4 + WRAP[16:], touch=FINGERS + ["Thumb"])
    if gun in PISTOLS:
        web = (.022, .040 if gun == "deagle" else .026, .066)
        tries = [solve(body, web, **(over | {"fingers": fingers, "elbows": PISTOL_RACK_ELBOWS})) for fingers in ((-.72, -.28, -.55), (-.85, -.15, -.50), (-.90, .05, -.40), (-.60, .05, -.80))]
        out["rack"] = min(tries, key=lambda x: faults(body, x, PISTOL_RACK_ELBOWS))
    elif gun == "ak47":
        out["rack"] = solve(body, (.024, .056, -.075), **over)
    elif gun == "m4":
        out["rack"] = solve(body, (.040, .030, .118), (-.45, -.05, -.90), (-1, -.2, -.3), shape=[0, .7, .8, .4] * 4 + WRAP[16:], touch=["Index", "Thumb"], tips={"Index_Tip": np.array([.016, .024, .055])})
    elif gun == "mp5":
        out["rack"] = solve(body, (.055, .034, -.170), (-.45, .0, -.90), (-1, -.2, -.3), shape=[0, .7, .8, .4] * 4 + WRAP[16:], touch=["Index", "Thumb"], tips={"Index_Tip": np.array([.024, .030, -.213])})
    elif gun == "famas":  # a finger on the handle under the carrying handle
        out["rack"] = solve(body, (.062, .046, -.030), (-.55, .10, -.83), (-1, -.2, -.3), shape=[0, .5, .6, .3] * 4 + WRAP[16:], touch=["Index"], tips={"Index_Tip": np.array([.004, .050, -.070])})
    elif gun == "m24":  # the right hand leaves the trigger for this one
        knob = np.array([.046, -.036, .001])
        out["work"] = solve(ball(knob, .010), knob + [.012, .012, .046], (-.25, -.12, -.96), (-.75, -.65, 0), shape=[0, .5, .6, .3] * 4 + [0, 0, .3, .4, .4], touch=["Index", "Middle", "Thumb"],
                tips={"Index_Tip": knob + [-.002, .008, -.010], "Thumb_Tip": knob + [-.008, -.006, .006]})
    elif gun in ("m16", "m82", "svd", "scar", "m249", "scorpion"):  # a slap on the bolt catch, on the left
        out["rack"] = solve(body, (.055, .020, .035), (-.25, -.05, -.96), (-1, 0, 0), shape=[0, .25, .3, .15] * 4 + WRAP[16:], touch=FINGERS)
    return out


def anywhere():
    """Holds on loose things, each about its own middle, and the grenade's with the forearm below it."""
    shell = surface(slab([[.028 * k, .010 * np.sin(a)] for k, a in ((1, -1.5), (1, 1.5), (-1, 1.5), (-1, -1.5))], .018, (0, 0, 0)))
    return {
        "shell": solve(shell, (.034, -.034, .040), (-.40, .45, -.80), (-.65, .75, .1), shape=[0, .5, .5, .3] * 4 + [0, 0, .3, .4, .4], touch=["Index", "Middle", "Thumb"],
                tips={"Index_Tip": np.array([-.010, -.004, -.014]), "Thumb_Tip": np.array([.010, .006, .000])}),
        "grenade": solve(ball(np.zeros(3), .031, 1.15), (.014, .020, .030), (-.15, .62, -.77), (-1, .1, -.2), touch=ALL),
    }


def holds_on(gun):
    if gun == "any":
        return anywhere()
    parts = triangles(gun)
    if gun == "m16":  # takes the M4's magazine, as in rifle_model.gd
        parts["magazine"] = triangles("m4")["magazine"] + [0, -.0085, 0]
    solid = surface(np.concatenate(list(parts.values())))
    right = right_hand(gun, solid)
    return {"right": right} | left_hands(gun, parts, solid, right)


if __name__ == "__main__":
    out = ROOT / "data/grips.json"
    holds = json.loads(out.read_text()) if out.exists() else {}
    guns = sys.argv[1:] or [*RIGHT, "any"]
    with ProcessPoolExecutor(6) as at_once:
        for gun, found in zip(guns, at_once.map(holds_on, guns)):
            holds[gun] = {k: [round(float(n), 4) for n in v] for k, v in found.items()}
    out.write_text("{\n" + ",\n".join(f'"{g}": {{\n' + ",\n".join(f'\t"{k}": {json.dumps(v)}' for k, v in h.items()) + "\n}" for g, h in holds.items()) + "\n}\n")
