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
    # A town.
    "table": ("painted_wooden_table", 600, 1024), "bench": ("painted_wooden_bench", 630, 512),
    "cupboard": ("painted_wooden_cabinet_02", 966, 1024), "shelves": ("wooden_display_shelves_01", 1200, 1024),
    "stool": ("painted_wooden_stool", 676, 512), "bed": ("vintage_day_bed", 1600, 1024),
    "basket": ("wicker_basket_02", 700, 512),
    "pot": ("planter_pot_clay", 500, 512), "jar": ("antique_ceramic_vase_01", 700, 512), "pan": ("brass_pot_01", 500, 512),
    "bucket": ("wooden_bucket_01", 700, 512), "boulder": ("namaqualand_boulder_05", 700, 1024),
    # A building site.
    "bin": ("metal_trash_can", 1500, 512), "welder": ("portable_welding_cart", 3000, 1024),
    "compressor": ("old_military_compressor", 4500, 1024), "cart": ("industrial_storage_cart", 5000, 1024),
    "ladder": ("wooden_ladder_02", 900, 512), "metal_rack": ("worn_metal_rack", 1200, 1024),
    # An island's woods, and its kitchens and bedrooms.
    "stump": ("tree_stump_01", 700, 1024), "stump_mossy": ("tree_stump_02", 700, 1024),
    "log": ("dead_tree_trunk_02", 900, 1024), "log_split": ("dead_tree_trunk", 500, 1024),
    "stick": ("dry_branches_medium_01", 260, 512, "_a$"), "stick_thick": ("dry_branches_medium_01", 200, 512, "_c$"),
    "roots": ("pine_roots", 700, 1024, "_a$"),
    "rock_long": ("rock_moss_set_01", 420, 1024, "rock01$"), "rock_flat": ("rock_moss_set_01", 320, 1024, "rock03$"), "rock_tall": ("rock_moss_set_01", 420, 1024, "rock04$"),
    "stove": ("electric_stove", 1100, 1024), "sofa": ("sofa_02", 900, 1024), "nightstand": ("painted_wooden_nightstand", 300, 512),
    "drawers": ("vintage_wooden_drawer_01", 900, 512), "bookshelf": ("wooden_bookshelf_worn", 1200, 1024),
    "dining_chair": ("painted_wooden_chair_01", 500, 512), "suitcase": ("vintage_suitcase", 900, 512),
    "boots": ("rubber_boots", 900, 512), "television": ("Television_01", 700, 512), "lamp": ("vintage_oil_lamp", 700, 512),
    "watering_can": ("watering_can_metal_01", 800, 512), "picture": ("hanging_picture_frame_01", 300, 512),
    # What the people of the island worked and lived with.
    "kitchen_cabinet": ("painted_wooden_cabinet", 900, 512), "dining_table": ("WoodenTable_01", 500, 512), "bed_iron": ("old_bed_frame", 1400, 512),
    "tea": ("tea_set_01", 1400, 512), "kettle": ("vintage_electric_kettle", 700, 256), "clock": ("mantel_clock_01", 600, 256), "wall_clock": ("wall_clock", 400, 256),
    "broom": ("wooden_broom", 400, 256), "iron_stove": ("barrel_stove", 1000, 512), "books": ("book_encyclopedia_set_01", 400, 512),
    "till": ("CashRegister_01", 1400, 512), "radio": ("vintage_radio_transceiver", 1200, 512),
    "drill": ("drill_press_01", 1400, 512), "vice": ("bench_vice_01", 600, 256), "toolbox": ("metal_toolbox", 600, 512), "rocking_chair": ("Rockingchair_01", 1000, 512),
    "barrels": ("wooden_barrels_01", 1200, 512), "fish_crate": ("plastic_crate_01", 900, 512), "spade": ("rusted_spade_01", 400, 256),
    "street_lamp": ("street_lamp_01", 900, 512), "picnic": ("wooden_picnic_table", 500, 512), "lifebuoy": ("lifebuoy", 700, 256),
    "buoy": ("ocean_buoy", 1600, 512), "chalkboard": ("standing_chalkboard_01", 300, 512), "wheel_rim": ("rusted_wheel_rim_01", 700, 256),
    "saw": ("handsaw_wood", 200, 256), "axe": ("wooden_axe", 250, 256), "dartboard": ("dartboard", 300, 256), "life_jacket": ("life_jacket", 800, 512),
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
    if name.startswith("rock_") and part == "colour":  # brown there, grey as the walls here
        im = Image.blend(im, Image.merge("RGB", [im.convert("L").point(lambda v, k=k: min(255, int(v * k))) for k in (1.32, 1.30, 1.22)]), .78)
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
