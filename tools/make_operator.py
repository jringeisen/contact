"""Turns a rigged soldier with Mixamo's bones into a game model, as tools/make_baked_soldier.py does with Jon's.

    python3.13 tools/make_operator.py operator_us <swat_operator_4k.glb>      (needs bpy 5.3, numpy, scipy and Pillow)
    python3.13 tools/make_operator.py operator_russia <fsb_operator.glb>

Both are by SpatialNeglect (CC BY 4.0, see CREDITS.md). They stand with their arms out, and are not
built quite like the game's soldiers, so each limb is first turned and stretched onto the game's joints.
Guns, hands and eyelashes are left out: the game has its own guns and hands.
"""
import io, json, pathlib, struct, sys, tempfile
import bpy
import numpy as np
from PIL import Image, ImageDraw
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import make_baked_soldier as baked
from make_baked_soldier import BONES, OUT, SIZE, joint, make, select, smoothstep

TOP = 1.82  # metres from the ground to the top of the helmet
SOLDIERS = {
    # drop: materials left out. keep: how many triangles stay of a part with n, keep * n ** .75.
    # goggles: pieces further forward than the first number, and between the next two in height, are his
    # night-vision goggles; they are swung up out of the way of his sights, about a hinge at the last two.
    # whole: materials whose parts keep every triangle: the edge of his mask shows on his face. mask: the same, for the part of that many.
    # bright: how much brighter his cloth is made, or he is a dark shape at any distance.
    # rigid: things hung on a bone, by material. tan: turns the black vest to coyote brown.
    "operator_us": {"drop": ("KSVR", "Eyelashes"), "keep": 1.6, "small": 200, "mask": 973, "tan": True, "bright": 1.35, "goggles": (.105, 1.735, 1.66, 1.755, .18)},
    "operator_russia": {"drop": ("Krinkov", "Null"), "keep": 1.6, "bright": 1.2, "whole": ("mask", "face"), "small": 200, "rigid": {"pouch": "Spine1", "Magazine": "Spine1", "fsb_patch": None}, "loaded": "Object_33", "goggles": (.17, 1.745, 1.66, 1.75, .23)},
}
LIFT = np.array([0, .012, .02])  # and moved this much, up and back
CLOTH = 200, 600  # triangles: the jacket and trousers are of so few that elbows and knees come out square
COYOTE = np.array([1.62, 1.36, .98])  # against the grey of the vest

TO_GAME = {"Hips": {"pelvis": 1}, "Spine": {"torso": 1}, "Spine1": {"torso": 1}, "Spine2": {"torso": 1}, "Neck": {"torso": .5, "head": .5}, "Head": {"head": 1}, "HeadTop_End": {"head": 1}}
for his, game in (("Left", "_l"), ("Right", "_r")):
    TO_GAME |= {his + "Shoulder": {"torso": 1}, his + "Arm": {"upper_arm" + game: 1}, his + "ForeArm": {"forearm" + game: 1}, his + "Hand": {"forearm" + game: 1},
                his + "UpLeg": {"thigh" + game: 1}, his + "Leg": {"shin" + game: 1}, his + "Foot": {"foot" + game: 1}, his + "ToeBase": {"foot" + game: 1}, his + "Toe_End": {"foot" + game: 1}}


class File:
    def __init__(self, path):
        b = pathlib.Path(path).read_bytes()
        n = struct.unpack("<I", b[12:16])[0]
        self.doc, self.bytes, self.start = json.loads(b[20:20 + n]), b, 28 + n

    def view(self, i):
        v = self.doc["bufferViews"][i]
        return self.bytes[self.start + v.get("byteOffset", 0):][:v["byteLength"]]

    def array(self, i):
        a = self.doc["accessors"][i]
        kind = np.dtype({5126: "f4", 5123: "u2", 5121: "u1", 5125: "u4"}[a["componentType"]])
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        v = self.doc["bufferViews"][a["bufferView"]]
        step = v.get("byteStride", kind.itemsize * wide)
        return np.ndarray((a["count"], wide), kind, self.view(a["bufferView"]), a.get("byteOffset", 0), (step, kind.itemsize)).copy()

    def picture(self, i):
        return self.view(self.doc["images"][self.doc["textures"][i]["source"]]["bufferView"])

    def places(self):
        """Every node's place in the scene."""
        nodes, out = self.doc["nodes"], {}
        def go(i, over):
            m = nodes[i]
            here = np.array(m["matrix"], float).reshape(4, 4).T if "matrix" in m else np.eye(4)
            if "matrix" not in m:
                x, y, z, w = m.get("rotation", (0, 0, 0, 1))
                turn = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
                here[:3, :3] = turn * m.get("scale", (1, 1, 1))
                here[:3, 3] = m.get("translation", (0, 0, 0))
            out[i] = over @ here
            for c in m.get("children", []):
                go(c, out[i])
        for i in self.doc["scenes"][self.doc.get("scene", 0)]["nodes"]:
            go(i, np.eye(4))
        return out


def turned(a, b):
    """The smallest turn that takes direction a to direction b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def fit(rest, top):
    """For each game bone, what takes his standing body to the game's: 3 x 3 and an offset. `rest`: his joints."""
    out = {}
    def limb(bone, a, b, to, before=np.eye(3)):
        here = before @ (rest[b] - rest[a])
        goal = joint(to) - joint(bone)
        turn = turned(here, goal) @ before
        d = goal / np.linalg.norm(goal)
        long = np.eye(3) + (np.linalg.norm(goal) / np.linalg.norm(here) - 1) * np.outer(d, d)
        print(f"  {bone}: {np.linalg.norm(goal) / np.linalg.norm(here):.2f} times as long")
        out[bone] = long @ turn, joint(bone) - long @ turn @ rest[a]
        return turn
    arms = (rest["LeftArm"] + rest["RightArm"]) / 2
    goal = (joint("upper_arm_l") + joint("upper_arm_r")) / 2
    tall = (goal[1] - joint("pelvis")[1]) / (arms[1] - rest["Hips"][1])
    trunk = np.diag([1, tall, 1]), goal - np.diag([1, tall, 1]) @ arms
    out["torso"] = out["pelvis"] = trunk
    out["head"] = np.eye(3), np.array([0, TOP - top, trunk[1][2]]) - [rest["Head"][0], 0, 0]
    for his, side in (("Left", "_l"), ("Right", "_r")):
        turn = limb("upper_arm" + side, his + "Arm", his + "ForeArm", "forearm" + side)
        limb("forearm" + side, his + "ForeArm", his + "Hand", "hand" + side, turn)
        turn = limb("thigh" + side, his + "UpLeg", his + "Leg", "shin" + side)
        limb("shin" + side, his + "Leg", his + "Foot", "foot" + side, turn)
        out["foot" + side] = np.eye(3), np.array([(joint("foot" + side) - rest[his + "Foot"])[0], 0, (joint("foot" + side) - rest[his + "Foot"])[2]])
    return out


def weld(p, f):
    """The points without the pictures' seams, and which of the separate pieces each triangle is in."""
    spots, first, same = np.unique(p.round(5), axis=0, return_index=True, return_inverse=True)
    tri = same.ravel()[f]
    _, part = connected_components(coo_matrix((np.ones(len(tri) * 2), (tri[:, :2].ravel(), tri[:, 1:].ravel())), (len(spots),) * 2), False)
    return spots, tri, first, part[tri[:, 0]]


def rounder(p, n, uv, share, f, mat, those):
    """Cuts each of those triangles in four, and pushes the new corners out to where a round shape has them."""
    spots, tri, first, _ = weld(p, f)
    same = np.zeros(len(p), int)
    same[f] = tri
    round_n = np.stack([np.bincount(same, n[:, k], len(spots)) for k in range(3)], 1)[same]
    round_n /= np.maximum(np.linalg.norm(round_n, axis=1, keepdims=True), 1e-9)
    t = f[those]
    edges, back = np.unique(np.sort(t[:, [[0, 1], [1, 2], [2, 0]]].reshape(-1, 2), 1), axis=0, return_inverse=True)
    mid = back.reshape(-1, 3) + len(p)
    a, b = edges.T
    middle = (p[a] + p[b]) / 2
    flat = lambda k: middle - ((middle - p[k]) * round_n[k]).sum(1, keepdims=True) * round_n[k]
    new = [np.concatenate([x, y]) for x, y in ((p, middle * .25 + (flat(a) + flat(b)) / 2 * .75), (n, n[a] + n[b]), (uv, (uv[a] + uv[b]) / 2), (share, (share[a] + share[b]) / 2))]
    new[1] /= np.maximum(np.linalg.norm(new[1], axis=1, keepdims=True), 1e-9)
    four = np.stack([np.stack(x, 1) for x in ((t[:, 0], mid[:, 0], mid[:, 2]), (mid[:, 0], t[:, 1], mid[:, 1]), (mid[:, 2], mid[:, 1], t[:, 2]), mid.T)], 1).reshape(-1, 3)
    f, mat = np.concatenate([f[~those], four]), np.concatenate([mat[~those], np.repeat(mat[those], 4)])
    # Bend over a longer stretch: each new point takes some of its neighbours' shares.
    spots, tri, first, _ = weld(new[0], f)
    same = np.zeros(len(new[0]), int)
    same[f] = tri
    mine = tri[(~those).sum():]
    one = coo_matrix((np.ones(mine.size * 2), (np.r_[mine.ravel(), mine.ravel()], np.r_[mine[:, [1, 2, 0]].ravel(), mine[:, [2, 0, 1]].ravel()])), (len(spots),) * 2).tocsr()
    at = new[3][first]
    many = np.asarray(one.sum(1))
    for _ in range(2):
        at = np.where(many > 0, at * .5 + one @ at / np.maximum(many, 1) * .5, at)
    new[3] = at[same]
    return *new, f, mat


def read(name, path):
    his, how = File(path), SOLDIERS[name]
    doc = his.doc
    skin = doc["skins"][0]
    names = [doc["nodes"][j]["name"].split(":")[-1].rsplit("_", 1)[0] for j in skin["joints"]]
    binds = his.array(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    flip = np.array([-1, 1, -1.0])  # the game's soldiers face -z
    rest = {n: np.linalg.inv(m)[:3, 3] * flip for n, m in zip(names, binds)}
    places = his.places()
    P, N, U, W, F, M, pictures = [], [], [], [], [], [], []
    start, materials = 0, []
    for i, node in enumerate(doc["nodes"]):
        if "mesh" not in node:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            look = doc["materials"][prim["material"]]
            if look["name"].startswith(how["drop"]) or doc["meshes"][node["mesh"]]["name"] == how.get("loaded"):
                continue
            at = {k: his.array(v) for k, v in prim["attributes"].items()}
            p, n = at["POSITION"].astype(float), at["NORMAL"].astype(float)
            share = np.zeros((len(p), len(BONES) + 1))  # the last one: the hands
            if "JOINTS_0" in at:
                for k, bone in enumerate(names):
                    w = (at["WEIGHTS_0"] * (at["JOINTS_0"] == k)).sum(1)
                    if "Hand" in bone:
                        share[:, -1] += w
                    if "Hand" in bone and bone not in TO_GAME:
                        bone = bone[:bone.index("Hand") + 4]
                    for b, part in TO_GAME.get(bone, {}).items():
                        share[:, BONES.index(b)] += w * part
            else:  # hung on a bone: back to where that bone was before he was posed
                p = p @ places[i][:3, :3].T + places[i][:3, 3]
                bone = next(b for k, b in how["rigid"].items() if look["name"].startswith(k))
                if bone is None:  # patches: the nearest of the back and the arms
                    near = {b: np.linalg.norm(places[skin["joints"][names.index(b)]][:3, 3] - p.mean(0)) for b in ("Spine2", "LeftArm", "RightArm")}
                    bone = "Spine2" if abs(p[:, 0].mean()) < .1 else min(("LeftArm", "RightArm"), key=near.get)
                k = names.index(bone)
                back = np.linalg.inv(places[skin["joints"][k]] @ binds[k])
                p = p @ back[:3, :3].T + back[:3, 3]
                n = n @ np.linalg.inv((back @ places[i])[:3, :3])
                for b, part in TO_GAME[bone].items():
                    share[:, BONES.index(b)] += part
            if look["name"] not in materials:
                materials.append(look["name"])
                pbr = look["pbrMetallicRoughness"]
                pictures.append([his.picture(pbr["baseColorTexture"]["index"]), his.picture(look["normalTexture"]["index"]) if "normalTexture" in look else None])
            f = his.array(prim["indices"]).reshape(-1, 3).astype(int)
            P.append(p * flip); N.append(n * flip); U.append(at["TEXCOORD_0"]); W.append(share); F.append(f + start)
            M.append(np.full(len(f), materials.index(look["name"])))
            start += len(p)
    p, n, uv, share, f, mat = (np.concatenate(x) for x in (P, N, U, W, F, M))
    hand = share[:, -1] / np.maximum(share[:, :-1].sum(1), 1e-6)
    share = share[:, :-1] / share[:, :-1].sum(1, keepdims=True)
    for side in "lr":  # a boot is stiff up to the calf: bend it at the ankle
        foot, shin = BONES.index("foot_" + side), BONES.index("shin_" + side)
        calf = share[:, foot] * smoothstep(*baked.ANKLE, p[:, 1] - p[:, 1].min())
        share[:, foot] -= calf
        share[:, shin] += calf
    _, tri, _, part = weld(p, f)
    glass = np.array([materials[m] == "eyes" for m in mat]) & (uv[f][..., 0].min(1) > .87) & (uv[f][..., 1].max(1) < .13)
    front, high, low, hinge_y, hinge_z = how["goggles"]
    for k in np.unique(part):
        mine = np.unique(f[part == k])
        q = p[mine]
        middle = (q.min(0) + q.max(0)) / 2
        if -middle[2] > front and q[:, 1].max() < high and q[:, 1].min() > low:
            up = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]])  # forwards (-z) becomes up
            p[mine] = (q - [0, hinge_y, -hinge_z]) @ up.T + [0, hinge_y, -hinge_z] + LIFT
            n[mine] = n[mine] @ up.T
    count = np.bincount(part)
    limbs = np.bincount(part, share[f].mean(1)[:, [BONES.index(b + s) for b in ("upper_arm", "forearm", "thigh", "shin") for s in ("_l", "_r")]].sum(1)) / np.maximum(count, 1)
    boots = np.array([materials[m] == "boots" for m in mat])
    those = ((limbs > .4) & (count >= CLOTH[0]) & (count <= CLOTH[1]))[part] & ~boots
    f, mat, those = f[~glass], mat[~glass], those[~glass]
    hand_in = np.column_stack([share, hand])
    p, n, uv, hand_in, f, mat = rounder(p, n, uv, hand_in, f, mat, those)
    share, hand = hand_in[:, :-1], hand_in[:, -1]
    share = share / share.sum(1, keepdims=True)
    print(f"  {those.sum()} triangles of cloth made rounder")
    moves = fit(rest, p[:, 1].max())
    turn = np.einsum("vb,bij->vij", share, np.array([moves.get(b, (np.eye(3), 0))[0] for b in BONES]))
    slide = share @ np.array([np.broadcast_to(moves.get(b, (0, np.zeros(3)))[1], 3) for b in BONES])
    p = np.einsum("vij,vj->vi", turn, p) + slide
    n = np.einsum("vij,vj->vi", np.linalg.inv(turn).transpose(0, 2, 1), n)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    # Weld, find the separate pieces, and take the gloves off.
    spots, tri, first, part = weld(p, f)
    good = (tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])
    f, tri, mat, part = f[good], tri[good], mat[good], part[good]
    count = np.bincount(part)
    gloves = np.bincount(part, hand[f].mean(1)) / np.maximum(count, 1) > .6
    gloves |= np.isin(np.arange(len(count)), part[np.isin(mat, [i for i, m in enumerate(materials) if m == "gloves"])])
    print(f"  {len(count)} pieces, {gloves.sum()} of them gloves; {len(tri)} triangles")
    keep = ~gloves[part]
    f, tri, mat, part = f[keep], tri[keep], mat[keep], np.unique(part[keep], return_inverse=True)[1].ravel()
    pictures = [[Image.open(io.BytesIO(x)).convert("RGB") if x else None for x in two] for two in pictures]
    for two in pictures:  # the coating of the goggles' lenses is a bright blue: darker
        a = np.asarray(two[0]).astype(int)
        two[0] = Image.fromarray(np.where((a[..., 2:] > a[..., :1] + 40), a // 4, a).astype(np.uint8))
    if how.get("tan"):
        pictures[0][0] = tan(pictures[0][0], uv[f], mat == 0, part, share[f].mean(1))
    pictures[0][0] = pictures[0][0].point(lambda v: min(255, int(v * how.get("bright", 1))))
    return spots, tri, part, uv[f], n[f], share[first], pictures, mat, [i for i, m in enumerate(materials) if m in how.get("whole", ())]


def tan(picture, uv, body, part, share):
    """The vest and pouches are the grey pieces on his trunk."""
    a = np.asarray(picture).astype(float)
    h, w = a.shape[:2]
    middle = uv.mean(1) % 1
    c = a[(middle[:, 1] * h).astype(int), (middle[:, 0] * w).astype(int)]
    mask = Image.new("L", (w, h))
    draw = ImageDraw.Draw(mask)
    trunk = share[:, [BONES.index("torso"), BONES.index("pelvis")]].sum(1)
    n = 0
    for k in np.unique(part[body]):
        t = (part == k) & body
        mean = c[t].mean(0)
        if trunk[t].mean() > .7 and mean.max() - mean.min() < 9 and (mean.max() < 60 or t.sum() < 200):  # small: the pale ends of his straps too
            n += 1
            for three in uv[t] % 1 * [w, h]:
                draw.polygon([tuple(q) for q in three], 255, 255)
    print(f"  {n} pieces of the vest turned tan")
    m = np.asarray(mask)[..., None] / 255
    grey = np.minimum(a.mean(2, keepdims=True), 90)
    return Image.fromarray((a * (1 - m) + np.clip((grey * 1.35 + 22) * COYOTE, 0, 255) * m).astype(np.uint8))


def bake(high, low, pictures, mat, name, folder):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    shows = []
    for i, (color, normal) in enumerate(pictures):
        for kind, x in (("color", color), ("normal", normal or Image.new("RGB", (8, 8), (128, 128, 255)))):
            x.save(f"{folder}/{i}_{kind}.png", compress_level=1)
        his, show = baked.material([pathlib.Path(folder, f"{i}_{k}.png").read_bytes() for k in ("color", "normal")], pathlib.Path(folder, str(i)).mkdir() or f"{folder}/{i}")
        high.data.materials.append(his)
        shows.append(show)
    high.data.polygons.foreach_set("material_index", mat.astype(np.int32))
    mine = bpy.data.materials.new("mine")
    mine.use_nodes = True
    low.data.materials.append(mine)
    target = mine.node_tree.nodes.new("ShaderNodeTexImage")
    mine.node_tree.nodes.active = target
    b = scene.render.bake
    b.use_selected_to_active, b.cage_extrusion, b.max_ray_distance, b.margin = True, .012, .03, 6
    for kind, suffix in (("EMIT", "color"), ("NORMAL", "normal")):
        image = bpy.data.images.new(suffix, SIZE, SIZE)
        if kind == "NORMAL":
            image.colorspace_settings.name = "Non-Color"
        target.image = image
        for show in shows:
            show(kind)
        select(high, low)
        bpy.ops.object.bake(type=kind)
        image.filepath_raw = f"{folder}/baked.png"
        image.file_format = "PNG"
        image.save()
        Image.open(image.filepath_raw).convert("RGB").save(OUT / f"{name}_{suffix}.png")


def main(name, path):
    print(name)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    baked.KEEP, baked.SMALL = SOLDIERS[name]["keep"], SOLDIERS[name]["small"]
    spots, tri, part, uv, normals, share, pictures, mat, whole = read(name, path)
    p, light, light_part, light_share = baked.lighter(spots, tri, part, share, set(part[np.isin(mat, whole)]) | set(np.nonzero(np.bincount(part) == SOLDIERS[name].get("mask"))[0]))
    print(f"  {len(tri)} to {len(light)} triangles")
    low = make("low", p, light)
    baked.lay_out(low, light_share[light, BONES.index("head")].min(1) > .9)
    aside = lambda points, faces, parts: np.stack([np.bincount(faces.ravel(), np.repeat(parts, 3), len(points)) / np.maximum(np.bincount(faces.ravel(), minlength=len(points)), 1) * baked.APART, *np.zeros((2, len(points)))], 1)
    high = make("high", spots + aside(spots, tri, part), tri, uv, normals)
    low.data.vertices.foreach_set("co", (p + aside(p, light, light_part)).ravel())
    low.data.update()
    with tempfile.TemporaryDirectory() as folder:
        bake(high, low, pictures, mat, name, folder)
    low.data.vertices.foreach_set("co", p.ravel())
    low.data.update()
    baked.write(name, p, light, light_share, low)


if __name__ == "__main__":
    main(*sys.argv[1:])
