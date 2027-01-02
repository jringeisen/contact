"""Turns a Blender version of one of Jon's soldiers into a game model.

    python3.13 tools/make_baked_soldier.py spetsnaz <his spetsnaz.glb>      (needs bpy 5.3, numpy, scipy and Pillow)

His file is one skinned mesh of about 70,000 triangles with 4096-pixel pictures: too heavy for twelve
soldiers in a match. This makes a copy with a third of the triangles, lays its surface out afresh and
bakes his model's colors and shape onto it, so that the detail stays in the pictures. It writes
models/<name>.glb, <name>_color.png and <name>_normal.png, on the bones that make_soldiers.py uses.
The spetsnaz wears a flag: run tools/plain_patch.gd afterwards, which paints it over.
"""
import json, pathlib, struct, sys
import bpy
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from make_soldiers import BONES, OUT, joint, smoothstep

SIZE = 2048  # pixels, of each picture
KEEP = 3.2  # triangles left of a part with n: KEEP * n ** .75, so small parts keep more of theirs
SMALL = 400  # parts up to this many triangles, such as the patches, keep them all
SHARP = np.radians(66)
HEAD_DETAIL = 1.5  # how much larger the head is drawn in the pictures than the rest
ANKLE = .09, .19  # metres up: a boot follows the foot below this, the shin above it
APART = 3.0  # metres between parts while baking, so that none is baked onto its neighbour

# His bones, and what share of which game bones each one becomes. The game has its own hands.
TO_GAME = {"Hips": {"pelvis": 1}, "Spine": {"torso": 1}, "Chest": {"torso": 1}, "UpperChest": {"torso": 1}, "Neck": {"torso": .5, "head": .5}, "Head": {"head": 1}}
for his, game in (("Left", "_l"), ("Right", "_r")):
    TO_GAME |= {his + "Shoulder": {"torso": 1}, his + "UpperArm": {"upper_arm" + game: 1}, his + "LowerArm": {"forearm" + game: 1}, his + "Hand": {"forearm" + game: 1},
                his + "UpperLeg": {"thigh" + game: 1}, his + "LowerLeg": {"shin" + game: 1}, his + "Foot": {"foot" + game: 1}, his + "Toes": {"foot" + game: 1}}


def read(path):
    """The mesh, welded where the pictures' seams split it: points, triangles, picture points, normals, bone shares."""
    b = pathlib.Path(path).read_bytes()
    n = struct.unpack("<I", b[12:16])[0]
    doc, start = json.loads(b[20:20 + n]), 28 + n
    def view(i):
        v = doc["bufferViews"][i]
        return b[start + v.get("byteOffset", 0):][:v["byteLength"]]
    def array(i):
        a = doc["accessors"][i]
        kind = {5126: "f4", 5123: "u2", 5121: "u1", 5125: "u4"}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        return np.frombuffer(view(a["bufferView"]), kind, a["count"] * wide, a.get("byteOffset", 0)).reshape(-1, wide)
    prim = doc["meshes"][0]["primitives"][0]
    at = {k: array(v) for k, v in prim["attributes"].items()}
    names = [doc["nodes"][j]["name"] for j in doc["skins"][0]["joints"]]
    rest = np.linalg.inv(array(doc["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1))[:, :3, 3]
    for his, game in (("LeftUpperArm", "upper_arm_l"), ("RightLowerArm", "forearm_r"), ("LeftUpperLeg", "thigh_l"), ("RightLowerLeg", "shin_r")):
        assert np.allclose(rest[names.index(his)] * [-1, 1, -1], joint(game), atol=.002), f"{his} has moved: the game's poses rely on its place"
    share = np.zeros((len(at["POSITION"]), len(BONES)))
    hand = np.zeros(len(share), bool)
    rows = np.arange(len(share))
    top = at["JOINTS_0"][rows, at["WEIGHTS_0"].argmax(1)]
    for k, his in enumerate(names):
        w = (at["WEIGHTS_0"] * (at["JOINTS_0"] == k)).sum(1)
        for bone, part in TO_GAME[his].items():
            share[:, BONES.index(bone)] += w * part
        if his.endswith("Hand"):
            hand |= top == k
    p = at["POSITION"] * np.array([-1, 1, -1.0])  # the game's soldiers face -z
    for side in "lr":  # his boots are stiff up to the calf, so they would come off the leg when he kneels: bend them at the ankle
        foot, shin = BONES.index("foot_" + side), BONES.index("shin_" + side)
        calf = share[:, foot] * smoothstep(*ANKLE, p[:, 1])
        share[:, foot] -= calf
        share[:, shin] += calf
    spots, first, same = np.unique(p.round(5), axis=0, return_index=True, return_inverse=True)
    f = array(prim["indices"]).reshape(-1, 3).astype(int)
    tri = same.ravel()[f]
    m = len(spots)
    _, part = connected_components(coo_matrix((np.ones(len(tri) * 2), (tri[:, :2].ravel(), tri[:, 1:].ravel())), (m, m)), False)
    part = part[tri[:, 0]]
    gloves = [k for k in range(part.max() + 1) if hand[f[part == k]].mean() > .9]
    assert len(gloves) == 2, "expected each hand to be a part of its own"
    keep = ~np.isin(part, gloves)
    f, tri, part = f[keep], tri[keep], np.unique(part[keep], return_inverse=True)[1].ravel()
    images = [view(doc["images"][doc["textures"][t["index"]]["source"]]["bufferView"]) for t in
              (doc["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"], doc["materials"][0]["normalTexture"])]
    return spots, tri, part, at["TEXCOORD_0"][f], at["NORMAL"][f] * [-1, 1, -1], share[first], images


def make(name, p, tri, uv=None, normals=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(p.tolist(), [], tri.tolist())
    if uv is not None:
        mesh.uv_layers.new(name="UV").data.foreach_set("uv", np.stack([uv[..., 0], 1 - uv[..., 1]], -1).ravel())
    if normals is not None:
        mesh.normals_split_custom_set(normals.reshape(-1, 3).tolist())
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(thing)
    return thing


def select(*things):
    bpy.ops.object.select_all(action="DESELECT")
    for t in things:
        t.select_set(True)
    bpy.context.view_layer.objects.active = things[-1]


def lighter(spots, tri, part, share, whole=()):
    """The same parts with fewer triangles, but for the `whole` ones."""
    out, start = [], 0
    for k in range(part.max() + 1):
        t = tri[part == k]
        used, t = np.unique(t, return_inverse=True)
        thing = make("part", spots[used], t.reshape(-1, 3))
        for i, bone in enumerate(BONES):
            g = thing.vertex_groups.new(name=bone)
            for v in np.nonzero(share[used, i] > .001)[0]:
                g.add([int(v)], float(share[used[v], i]), "REPLACE")
        cut = thing.modifiers.new("cut", "DECIMATE")
        n = t.size // 3
        cut.ratio = 1 if n <= SMALL or k in whole else min(1, KEEP * n ** -.25)
        cut.use_collapse_triangulate = True
        select(thing)
        bpy.ops.object.modifier_apply(modifier="cut")
        m = thing.data
        q = np.empty(len(m.vertices) * 3)
        m.vertices.foreach_get("co", q)
        f = np.empty(len(m.polygons) * 3, int)
        m.loops.foreach_get("vertex_index", f)
        w = np.zeros((len(m.vertices), len(BONES)))
        for v in m.vertices:
            for g in v.groups:
                w[v.index, g.group] = g.weight
        out.append((q.reshape(-1, 3), f.reshape(-1, 3) + start, np.full(len(m.polygons), k), w))
        start += len(q) // 3
        bpy.data.objects.remove(thing)
    return tuple(np.concatenate(c) for c in zip(*out))


def lay_out(low, on_head):
    """Gives the light mesh its own place in the pictures."""
    mesh = low.data
    mesh.uv_layers.new(name="UV")
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=SHARP)
    select(low)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=SHARP, island_margin=0, area_weight=.5)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(mesh.loops) * 2)
    mesh.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    uv[on_head] *= HEAD_DETAIL
    mesh.uv_layers[0].data.foreach_set("uv", uv.ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=3 / SIZE, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def material(images, folder):
    """His colors and bumps, shown as plain light so that the bake copies them exactly."""
    m = bpy.data.materials.new("his")
    m.use_nodes = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    n.clear()
    pictures = []
    for kind, data in zip(("color", "normal"), images):
        path = pathlib.Path(folder) / f"his_{kind}.png"
        path.write_bytes(data)
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(str(path))
        if kind == "normal":
            t.image.colorspace_settings.name = "Non-Color"
        pictures.append(t)
    out, glow, skin, bump = (n.new("ShaderNode" + k) for k in ("OutputMaterial", "Emission", "BsdfDiffuse", "NormalMap"))
    link(pictures[0].outputs[0], glow.inputs[0])
    link(pictures[1].outputs[0], bump.inputs["Color"])
    link(bump.outputs[0], skin.inputs["Normal"])
    return m, lambda kind: link((glow if kind == "EMIT" else skin).outputs[0], out.inputs[0])


def bake(high, low, images, name, folder):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    his, show = material(images, folder)
    high.data.materials.append(his)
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
        show(kind)
        select(high, low)
        bpy.ops.object.bake(type=kind)
        image.filepath_raw = str(pathlib.Path(folder) / "baked.png")
        image.file_format = "PNG"
        image.save()
        Image.open(image.filepath_raw).convert("RGB").save(OUT / f"{name}_{suffix}.png")


def write(name, p, tri, share, low):
    mesh = low.data
    mesh.calc_tangents(uvmap="UV")
    n = len(mesh.loops)
    def loops(what, wide, source=mesh.loops):
        a = np.empty(n * wide)
        source.foreach_get(what, a)
        return a.reshape(n, wide)
    nor, tan, turn, uv = loops("normal", 3), loops("tangent", 3), loops("bitangent_sign", 1), loops("uv", 2, mesh.uv_layers[0].data)
    uv[:, 1] = 1 - uv[:, 1]
    corner = tri.ravel()
    order = np.argsort(-share, 1)[:, :4]
    w = np.take_along_axis(share, order, 1)
    w[w < .01] = 0
    w /= w.sum(1)[:, None]
    order[w == 0] = 0
    key = np.concatenate([corner[:, None], np.round(nor, 3), np.round(tan, 2), turn, np.round(uv, 5)], 1) + 0.0
    _, keep, index = np.unique(key, axis=0, return_index=True, return_inverse=True)
    at = corner[keep]
    rest = np.array([joint(b) for b in BONES])
    inverse = np.tile(np.eye(4, dtype=np.float32), (len(BONES), 1, 1))
    inverse[:, 3, :3] = -rest
    blob, views, accessors = bytearray(), [], []
    def put(a, kind, comp, target):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes} | ({"target": target} if target else {}))
        blob.extend(a.tobytes())
        accessors.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind} | ({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if kind == "VEC3" else {}))
        return len(accessors) - 1
    f4 = np.float32
    prim = {"material": 0, "indices": put(index.ravel().astype(np.uint16 if len(keep) < 65535 else np.uint32), "SCALAR", 5123 if len(keep) < 65535 else 5125, 34963), "attributes": {
        "POSITION": put(p[at].astype(f4), "VEC3", 5126, 34962), "NORMAL": put(nor[keep].astype(f4), "VEC3", 5126, 34962),
        "TANGENT": put(np.hstack([tan, turn])[keep].astype(f4), "VEC4", 5126, 34962), "TEXCOORD_0": put(uv[keep].astype(f4), "VEC2", 5126, 34962),
        "JOINTS_0": put(order[at].astype(np.uint8), "VEC4", 5121, 34962), "WEIGHTS_0": put(w[at].astype(f4), "VEC4", 5126, 34962)}}
    k = len(BONES)
    doc = {"asset": {"version": "2.0", "generator": "make_baked_soldier.py"}, "scene": 0, "scenes": [{"nodes": [k, k + 1]}],
           "nodes": [{"name": b, "translation": r.tolist()} for b, r in zip(BONES, rest)] + [{"name": "Rig", "children": list(range(k))}, {"name": "Body", "mesh": 0, "skin": 0}],
           "skins": [{"joints": list(range(k)), "skeleton": k, "inverseBindMatrices": put(inverse, "MAT4", 5126, None)}],
           "meshes": [{"name": "Soldier", "primitives": [prim]}], "materials": [{"name": "baked"}],
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    with open(OUT / f"{name}.glb", "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)))
        f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + blob)
    print(f"{name}: {len(tri)} triangles, {len(keep)} vertices")


def main(name, path):
    import tempfile
    bpy.ops.wm.read_factory_settings(use_empty=True)
    spots, tri, part, uv, normals, share, images = read(path)
    p, light, light_part, light_share = lighter(spots, tri, part, share)
    low = make("low", p, light)
    lay_out(low, light_share[light, BONES.index("head")].min(1) > .9)
    # Each part is moved aside with its own copy, baked, and moved back.
    aside = lambda points, faces, parts: np.stack([np.bincount(faces.ravel(), np.repeat(parts, 3), len(points)) / np.maximum(np.bincount(faces.ravel(), minlength=len(points)), 1) * APART, *np.zeros((2, len(points)))], 1)
    high = make("high", spots + aside(spots, tri, part), tri, uv, normals)
    low.data.vertices.foreach_set("co", (p + aside(p, light, light_part)).ravel())
    low.data.update()
    with tempfile.TemporaryDirectory() as folder:
        bake(high, low, images, name, folder)
    low.data.vertices.foreach_set("co", p.ravel())
    low.data.update()
    write(name, p, light, light_share, low)


if __name__ == "__main__":
    main(*sys.argv[1:])
