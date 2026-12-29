"""Makes the burned-out vehicles in models/props/ (wreck_van, wreck_jeep) from two free models on OpenGameArt:
the wrecked version of "UAZ-452 Utility Van Lowpoly" by Mehozavr and "soviet military off-road vehicle" by
artie31, both CC0. It takes off glass, lamps and tyres, dents the metal, puts in what is left of the seats,
and paints rust, soot and ash from photographed metal (Poly Haven, CC0).
Run: python3 tools/make_wrecks.py [van jeep]   (needs Blender's `bpy`, numpy and pillow)
Then: godot --headless --import. Levels draw them with `Level._wreck`."""
import json
import math
import os
import sys
import urllib.request
import zipfile

import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "models", "props")
KEEP = os.environ.get("KEEP", "/tmp/wrecks")
LIKE = os.path.join(HERE, "..", "textures", "scanned", "brick_%s.jpg.import")
ACROSS = 1024
RIM = .25  # radius of a wheel without its tyre
VEHICLES = {
    "van": {"zip": "uaz-452.zip", "file": "uaz_destroyed.fbx", "long": 4.36, "drop": [], "floor": .03, "tris": 5200,
            "wheels": [(.72, 1.17), (.72, -1.17)], "seats": [(.42, -1.25), (-.42, -1.25), (-.5, .55)], "seat_y": .5},
    "jeep": {"zip": "soviet_military_off-road_vehicle_0.zip", "file": "soviet military off-road vehicle.fbx", "long": 4.05,
             "drop": ["glow", "glass", "mirror", "rubber"], "turn": True, "floor": .04, "tris": 5200,
             "wheels": [], "seats": [(.36, -.05), (-.36, -.05), (0, .8)], "seat_y": .5},
}


def get(url, path):
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        data = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 make-wrecks"}), timeout=90).read()
        open(path, "wb").write(data)
    return path


def scan(name, part):
    files = get(f"https://api.polyhaven.com/files/{name}", os.path.join(KEEP, name + ".json"))
    about = json.load(open(files))
    return get(about[part]["1k"]["jpg"]["url"], os.path.join(KEEP, f"{name}_{part}.jpg"))


def load(kind):
    about = VEHICLES[kind]
    folder = os.path.join(KEEP, kind)
    path = os.path.join(folder, about["file"])
    if not os.path.exists(path):
        z = get("https://opengameart.org/sites/default/files/" + about["zip"], os.path.join(KEEP, about["zip"]))
        os.makedirs(folder, exist_ok=True)
        with zipfile.ZipFile(z) as f:
            open(path, "wb").write(f.read(next(n for n in f.namelist() if n.endswith(about["file"]))))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path)
    # One mesh, in metres, long along y without the parts a fire takes.
    verts, faces = [], []
    hubs = sorted({round((sum((o.matrix_world @ v.co for v in o.data.vertices), Vector()) / len(o.data.vertices)).y, 2)
                   for o in bpy.data.objects if o.type == "MESH" and "wheel" in o.name.lower()})
    for o in [o for o in bpy.data.objects if o.type == "MESH" and "wheel" not in o.name.lower()]:
        names = [m.name.lower() if m else "" for m in o.data.materials]
        base = len(verts)
        verts += [o.matrix_world @ v.co for v in o.data.vertices]
        for p in o.data.polygons:
            if not any(d in names[p.material_index] for d in about["drop"]):
                faces.append([base + i for i in p.vertices])
    used = sorted({i for f in faces for i in f})
    a = np.array([verts[i] for i in used])
    lo, hi = a.min(0), a.max(0)
    by = about["long"] / (hi[1] - lo[1])
    way = -1 if about.get("turn") else 1  # the front goes towards -z in the game
    a = (a - [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]]) * by * [way, way, 1] + [0, 0, about["floor"]]
    about["wheels"] = about["wheels"] or [(.66, float(y - (lo[1] + hi[1]) / 2) * by * way) for y in hubs]
    new = {old: k for k, old in enumerate(used)}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return shape("body", a.tolist(), [[new[i] for i in f] for f in faces])


def shape(name, verts, faces):
    m = bpy.data.meshes.new(name)
    m.from_pydata(verts, [], faces)
    m.validate()
    m.update()
    o = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(o)
    return o


def use(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def crumple(o, high):
    """Cuts the panels finer and pushes them about; the roof has sagged from the heat."""
    use(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=.002)
    bpy.ops.object.mode_set(mode="OBJECT")
    import bmesh
    b = bmesh.new()
    b.from_mesh(o.data)
    for _ in range(4):
        long = [e for e in b.edges if e.calc_length() > .42]
        if not long:
            break
        bmesh.ops.subdivide_edges(b, edges=long, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(b, faces=[f for f in b.faces if len(f.verts) > 4])
    b.normal_update()
    for v in b.verts:
        p = v.co.copy()
        push = noise.noise(p * 1.7) * .075 + noise.noise(p * 4.5 + Vector((7, 0, 0))) * .03
        v.co += Vector((v.normal.x, v.normal.y, v.normal.z)) * push * min(1, p.z / .6)
        if p.z > high * .82:  # the roof hangs in the middle
            side = max(0, 1 - (p.x / .75) ** 2)
            v.co.z -= .10 * side * (.6 + .6 * noise.noise(Vector((p.y * .9, 3, 0))))
    b.to_mesh(o.data)
    b.free()


def tube(p, q, r, sides=6):
    p, q = Vector(p), Vector(q)
    turn = (q - p).to_track_quat("Z", "Y").to_matrix()
    ring = [turn @ Vector((math.cos(a) * r, math.sin(a) * r, 0)) for a in [math.tau * i / sides for i in range(sides)]]
    verts = [p + v for v in ring] + [q + v for v in ring]
    return verts, [[i, (i + 1) % sides, sides + (i + 1) % sides, sides + i] for i in range(sides)] + [list(range(sides))[::-1], list(range(sides, 2 * sides))]


def fittings(about, high):
    """Rims on the ground, floor, and the bare frames of the seats."""
    verts, faces = [], []

    def add(part):
        base = len(verts)
        verts.extend(part[0])
        faces.extend([[base + i for i in f] for f in part[1]])

    for x, y in about["wheels"]:
        for s in (-1, 1):
            tilt = .05 * s
            add(tube((s * (x - .09), y, RIM - .02), (s * (x + .09), y, RIM - .02 + tilt), RIM, 14))
            add(tube((s * (x + .06), y, RIM - .02), (s * (x + .12), y, RIM - .02 + tilt), .07, 8))
        add(tube((-x, y, RIM), (x, y, RIM), .045))
    for x, y in about["seats"]:
        z, w = about["seat_y"], .22
        for dx in (-w, w):
            add(tube((x + dx, y - .22, z), (x + dx, y + .2, z), .018, 4))
            add(tube((x + dx, y + .2, z), (x + dx, y + .3, z + .5), .018, 4))
            add(tube((x + dx, y - .2, about["floor"] + .12), (x + dx, y - .2, z), .015, 4))
        for k in range(4):
            add(tube((x - w, y + .21 + k * .026, z + .04 + k * .14), (x + w, y + .21 + k * .026, z + .04 + k * .14), .012, 4))
            add(tube((x - w, y - .2 + k * .12, z), (x + w, y - .2 + k * .12, z), .012, 4))
    return shape("fittings", verts, faces)


def material(high):
    """Rust where the paint burned off, soot round the windows, pale ash on what faces up, black below."""
    m = bpy.data.materials.new("burnt")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    n = lambda kind, **k: _node(t, kind, k)
    link = t.links.new
    where = n("ShaderNodeNewGeometry")
    pos = n("ShaderNodeSeparateXYZ")
    link(where.outputs["Position"], pos.inputs[0])
    facing = n("ShaderNodeSeparateXYZ")
    link(where.outputs["Normal"], facing.inputs[0])

    def photo(name, part, tile, colour=True):
        size = n("ShaderNodeVectorMath", operation="SCALE")
        size.inputs["Scale"].default_value = 1 / tile
        link(where.outputs["Position"], size.inputs[0])
        im = n("ShaderNodeTexImage", projection="BOX", projection_blend=.3)
        im.image = bpy.data.images.load(scan(name, part), check_existing=True)
        im.image.colorspace_settings.name = "sRGB" if colour else "Non-Color"
        link(size.outputs[0], im.inputs[0])
        return im.outputs[0]

    def cloud(scale, low, top, detail=6):
        c = n("ShaderNodeTexNoise")
        c.inputs["Scale"].default_value = scale
        c.inputs["Detail"].default_value = detail
        c.inputs["Roughness"].default_value = .65
        link(where.outputs["Position"], c.inputs["Vector"])
        return span(c.outputs[0], low, top)

    def span(value, low, top):
        r = n("ShaderNodeMapRange", clamp=True)
        r.inputs[1].default_value, r.inputs[2].default_value = low, top
        link(value, r.inputs[0])
        return r.outputs[0]

    def math_(op, a, b):
        r = n("ShaderNodeMath", operation=op, use_clamp=True)
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                r.inputs[i].default_value = v
            else:
                link(v, r.inputs[i])
        return r.outputs[0]

    def mix(a, b, by, kind="MIX"):
        r = n("ShaderNodeMix", data_type="RGBA", blend_type=kind)
        for i, v in ((0, by), (6, a), (7, b)):
            if isinstance(v, (tuple, float, int)):
                r.inputs[i].default_value = v
            else:
                link(v, r.inputs[i])
        return r.outputs[2]

    coarse = photo("rust_coarse_01", "Diffuse", 1.1)
    old = photo("rusty_metal_02", "Diffuse", 1.4)
    rust = mix(mix(coarse, (.62, .50, .44, 1), .85, "MULTIPLY"), old, math_("MULTIPLY", cloud(1.6, .5, .62), .45))
    ash = mix(coarse, (.30, .28, .26, 1), .75)
    char = mix(coarse, (.018, .016, .015, 1), .86)
    up = math_("MULTIPLY", span(facing.outputs[2], .35, .8), cloud(3.0, .38, .6))
    colour = mix(rust, ash, math_("MULTIPLY", up, .8))
    colour = mix(colour, ash, math_("MULTIPLY", cloud(5.0, .56, .68), .5))
    # Soot in a band round the windows, and wherever little light gets in.
    band = math_("MULTIPLY", span(pos.outputs[2], high * .42, high * .62), span(pos.outputs[2], high * .98, high * .80))
    soot = math_("MULTIPLY", band, cloud(1.9, .36, .52))
    low = math_("MULTIPLY", span(pos.outputs[2], .55, .15), cloud(3.0, .3, .5))
    patches = cloud(1.1, .5, .6)
    shade = n("ShaderNodeAmbientOcclusion", samples=16)
    shade.inputs["Distance"].default_value = .7
    dark = span(shade.outputs["AO"], .55, .15)
    soot = math_("MAXIMUM", math_("MAXIMUM", math_("MAXIMUM", soot, low), patches), dark)
    soot = math_("MULTIPLY", soot, .93)
    colour = mix(colour, char, soot)
    grain = photo("rust_coarse_01", "Rough", 1.1, False)
    rough = math_("MAXIMUM", math_("ADD", grain, .15), .72)
    ao = span(shade.outputs["AO"], .0, .8)
    metal = math_("MULTIPLY", math_("SUBTRACT", 1.0, soot), .12)
    arm = n("ShaderNodeCombineColor")
    for i, v in enumerate((ao, rough, metal)):
        link(v, arm.inputs[i])
    bump = n("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .8
    bump.inputs["Distance"].default_value = .012
    link(photo("rust_coarse_01", "Displacement", 1.1, False), bump.inputs["Height"])
    emit, out = n("ShaderNodeEmission"), n("ShaderNodeOutputMaterial")
    plain = n("ShaderNodeBsdfPrincipled")
    link(bump.outputs[0], plain.inputs["Normal"])
    target = n("ShaderNodeTexImage")
    t.nodes.active = target
    return m, target, {
        "colour": lambda: (link(colour, emit.inputs[0]), link(emit.outputs[0], out.inputs[0])),
        "arm": lambda: (link(arm.outputs[0], emit.inputs[0]), link(emit.outputs[0], out.inputs[0])),
        "normal": lambda: link(plain.outputs[0], out.inputs[0])}


def _node(tree, kind, settings):
    x = tree.nodes.new(kind)
    for k, v in settings.items():
        setattr(x, k, v)
    return x


def make(kind):
    about = VEHICLES[kind]
    name = "wreck_" + kind
    body = load(kind)
    high = max(v.co.z for v in body.data.vertices)
    crumple(body, high)
    # Sheet metal has two sides.
    use(body)
    s = body.modifiers.new("s", "SOLIDIFY")
    s.thickness, s.offset, s.use_rim = .025, -1, True
    bpy.ops.object.modifier_apply(modifier="s")
    triangles = lambda: sum(len(p.vertices) - 2 for p in body.data.polygons)
    before = triangles()
    if before > about["tris"]:
        d = body.modifiers.new("d", "DECIMATE")
        d.ratio = about["tris"] / before
        bpy.ops.object.modifier_apply(modifier="d")
    other = fittings(about, high)
    use(body)
    other.select_set(True)
    bpy.ops.object.join()
    # It leans, as one side burned longer.
    body.data.transform(Matrix.Rotation(.022, 4, "Y") @ Matrix.Rotation(-.012, 4, "X"))
    foot = np.percentile([v.co.z for v in body.data.vertices], .3)
    body.data.transform(Matrix.Translation((0, 0, -foot)))
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.002)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32))
    mat, target, show = material(high)
    body.data.materials.clear()
    body.data.materials.append(mat)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    scene.render.bake.margin = 6
    os.makedirs(OUT, exist_ok=True)
    for part, connect in show.items():
        im = bpy.data.images.new(part, ACROSS, ACROSS, is_data=part != "colour")
        target.image = im
        connect()
        bpy.ops.object.bake(type="NORMAL" if part == "normal" else "EMIT")
        a = np.array(im.pixels[:], np.float32).reshape(ACROSS, ACROSS, 4)[::-1, :, :3]
        pic = Image.fromarray((a.clip(0, 1) * 255 + .5).astype(np.uint8))
        path = os.path.join(OUT, f"{name}_{part}.jpg")
        across = ACROSS if part == "colour" else ACROSS // 2
        pic.resize((across, across), Image.LANCZOS).save(path, quality=90, subsampling=0)
        if not os.path.exists(path + ".import"):  # the settings only; Godot fills in the rest
            like = open(LIKE % part).read()
            open(path + ".import", "w").write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + like[like.index("[params]"):])
    body.name = body.data.name = name
    use(body)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_materials="NONE", use_selection=True, export_yup=True)
    size = [max(v.co[i] for v in body.data.vertices) - min(v.co[i] for v in body.data.vertices) for i in range(3)]
    print(f"{name}: {before} to {triangles()} triangles, {[round(x, 2) for x in size]} m")
    if os.environ.get("SHOT"):
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(KEEP, name + ".blend"))


if __name__ == "__main__":
    for k in sys.argv[1:] or VEHICLES:
        make(k)
