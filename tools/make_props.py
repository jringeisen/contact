"""Fetches photographed objects (Poly Haven, CC0), makes light copies of them and puts them in models/props/.
Each gets <name>.glb and, for each of its surfaces, <name>_colour, _normal and _arm (shade, roughness, metal).
Run: NODE_MODULES=<folder with @gltf-transform/core and meshoptimizer> python3 tools/make_props.py [name ...]
Then: godot --headless --import. How levels use them: scripts/level/props.gd."""
import json
import os
import subprocess
import sys
import tempfile
import urllib.request

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "models", "props")
KEEP = os.environ.get("KEEP", "/tmp/props")
LIKE = os.path.join(HERE, "..", "textures", "scanned", "brick_%s.jpg.import")  # how pictures are packed
# our name: theirs, triangles, pixels across the colour picture, and which parts of it if not all
PROPS = {
    "drum": ("Barrel_02", 700, 1024), "drum_red": ("Barrel_01", 700, 1024), "drum_blue": ("barrel_03", 700, 1024),
    "barrier": ("concrete_road_barrier", 900, 1024), "barrier_striped": ("concrete_road_barrier_02", 900, 1024),
    "crate": ("wooden_crate_02", 420, 1024), "crate_small": ("wooden_crate_01", 420, 1024),
    "crate_military": ("wooden_military_crate", 900, 1024),
    "crate_green": ("old_military_crate", 1000, 1024, "_b$"), "crate_green_open": ("old_military_crate", 1000, 1024, "_a$"),
    "generator": ("portable_generator", 3500, 1024), "aircon": ("exterior_aircon_unit", 1500, 1024, "rusted"),
    "cabinet": ("utility_box_02", 900, 1024), "fuse_box": ("power_box_01", 900, 512),
    "tyre": ("old_tyre", 700, 1024), "car": ("covered_car", 4500, 1024),
    "rubbish": ("trashbag", 700, 512), "cement": ("cement_bag", 400, 512), "carton": ("cardboard_box_01", 400, 512),
    "jerrycan": ("metal_jerrycan_green", 1000, 512), "gas": ("propane_tank", 900, 512),
    "hand_truck": ("hand_truck", 1500, 512), "desk": ("metal_office_desk", 900, 1024),
    "chair": ("plastic_monobloc_chair_01", 900, 512), "tool_chest": ("metal_tool_chest", 1500, 512),
}


def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "contact-make-props"}), timeout=90).read()


def fetch(theirs):
    folder = os.path.join(KEEP, theirs)
    main = os.path.join(folder, theirs + ".gltf")
    if not os.path.exists(main):
        f = json.loads(get("https://api.polyhaven.com/files/" + theirs))["gltf"]["1k"]["gltf"]
        for name, part in f["include"].items():
            path = os.path.normpath(os.path.join(folder, name))
            assert path.startswith(folder + os.sep)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            open(path, "wb").write(get(part["url"]))
        open(main, "wb").write(get(f["url"]))
    return main


def picture(source, name, part, across):
    path = os.path.join(OUT, f"{name}_{part}.jpg")
    im = Image.open(source).convert("RGB")
    im.resize((min(across, im.width),) * 2, Image.LANCZOS).save(path, quality=90, subsampling=0)
    if not os.path.exists(path + ".import"):  # the settings only; Godot fills in the rest
        like = open(LIKE % part).read()
        open(path + ".import", "w").write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + like[like.index("[params]"):])


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    jobs = []
    for name in sys.argv[1:] or PROPS:
        theirs, triangles, _, *parts = PROPS[name]
        jobs.append({"name": name, "from": fetch(theirs), "to": os.path.join(OUT, name + ".glb"), "triangles": triangles, "parts": parts[0] if parts else ""})
    with tempfile.NamedTemporaryFile("w", suffix=".json") as f:
        json.dump(jobs, f)
        f.flush()
        done = subprocess.run(["node", os.path.join(HERE, "make_props.mjs"), f.name], check=True, stdout=subprocess.PIPE, text=True).stdout
    for line in done.splitlines():
        about = json.loads(line)
        name = about["name"]
        across = PROPS[name][2]
        for i, uris in enumerate(about["pictures"]):
            for part, uri in zip(["colour", "normal", "arm"], uris):
                if uri:
                    picture(os.path.join(KEEP, PROPS[name][0], uri), name + (f"_{i + 1}" if i else ""), part, across if part == "colour" else across // 2)
        print(f"{name}: {about['before']} to {about['after']} triangles, {about['size']} m, off by {about['error']:.1%}")
