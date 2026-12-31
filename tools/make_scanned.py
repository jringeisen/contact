"""Fetches the photographed surfaces (Poly Haven, CC0) and turns them into textures/scanned/.
Run: python3 tools/make_scanned.py [folder to keep the downloads in [surface ...]]
Each surface gets <name>_colour, _normal and _arm (shade, roughness, metal)."""
import os
import subprocess
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "textures", "scanned")
KEEP = sys.argv[1] if len(sys.argv) > 1 else "/tmp/scans"
URL = "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/{0}/{0}_{1}_2k.jpg"
PARTS = {"colour": "diff", "normal": "nor_gl", "arm": "arm"}
# our name: theirs, size of the colour picture, of the normals
SETS = {"asphalt": ("asphalt_04", 2048, 2048), "concrete": ("concrete_layers_02", 2048, 1024),
        "floor": ("concrete_floor_worn_001", 2048, 1024),
        "brick": ("red_brick", 2048, 2048), "wood": ("old_planks_02", 2048, 1024), "gravel": ("gravel_floor_02", 1024, 1024),
        "rock": ("rock_boulder_dry", 1024, 1024), "sand": ("sandy_gravel", 2048, 1024),
        "snow": ("snow_02", 1024, 1024), "slush": ("snow_03", 1024, 1024),
        "needles": ("forest_leaves_04", 1024, 1024), "mud": ("brown_mud_03", 1024, 1024), "slate": ("grey_roof_tiles_02", 1024, 1024),
        "boards": ("wood_planks_grey", 1024, 1024), "harl": ("worn_mossy_plasterwall", 1024, 1024), "stones": ("rock_wall_10", 1024, 1024),
        "tiles": ("floor_tiles_06", 1024, 512),
        "shingle": ("dry_river_pebbles", 1024, 512)}


def noise(seed, beta, lo, hi, sx=1.0, size=1024):
    """Tileable noise in 0..1, as in make_textures.py; a small sx draws it out downwards."""
    fy, fx = np.fft.fftfreq(size)[:, None] * size, np.fft.rfftfreq(size)[None, :] * size
    f = np.sqrt((fx * sx) ** 2 + fy ** 2)
    f[0, 0] = 1
    amp = np.where((f >= lo) & (f <= hi), f ** (-beta / 2 - .5), 0)
    amp[0, 0] = 0
    n = np.fft.irfft2(np.fft.rfft2(np.random.default_rng(seed).standard_normal((size, size))) * amp, s=(size, size))
    return np.clip(n / n.std() * .2 + .5, 0, 1)


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def fetch(name, part):
    path = os.path.join(KEEP, f"{name}_{part}.jpg")
    if not os.path.exists(path):
        subprocess.run(["curl", "-sSfL", "--retry", "3", "-o", path, URL.format(name, PARTS[part])], check=True)
    return Image.open(path).convert("RGB")


def save(name, part, image, size):
    image.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, f"{name}_{part}.jpg"), quality=92, subsampling=0)


def tiled(name, part, times):
    a = np.asarray(fetch(name, part).resize((1024 // times,) * 2, Image.LANCZOS), np.float32) / 255
    return np.tile(a, (times, times, 1))


def coated(ours, coat, under, times, patches, low, high, stain=(1.0, 1.0, 1.0)):
    """A coat that takes any colour, because it is made grey, with something else coming through where
    `patches` is high. The shader tells the two apart: what is under it is brown. `times` is how often
    the coat and what is under it repeat across the picture."""
    grey = tiled(coat, "colour", times[0]) @ np.array([.3, .55, .15], np.float32)
    grey = np.clip(grey / np.median(grey), .55, 1.35) * .70  # sRGB .70 is linear .45, which the shader takes as the plain tint
    if under is None:
        parts = {"colour": np.repeat(grey[..., None], 3, 2), "normal": tiled(coat, "normal", times[0]), "arm": tiled(coat, "arm", times[0])}
    else:
        t = smooth(patches, low, high)[..., None]
        edge = smooth(patches, low - .013, high - .017)[..., None] * (1 - t)  # bare and dull round the hole
        parts = {part: tiled(coat, part, times[0]) * (1 - t) + tiled(under, part, times[1]) * t for part in ("normal", "arm")}
        parts["colour"] = np.repeat(grey[..., None], 3, 2) * (1 - .35 * edge) * (1 - t) + np.clip(tiled(under, "colour", times[1]) * stain, 0, 1) * t
    parts["arm"][..., 2] = 0  # none of these is bare metal
    for part, a in parts.items():
        save(ours, part, Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)), 1024)


def wear():
    """Laid over all of them at a larger scale: blotches, streaks that run down, damp patches."""
    a = np.dstack([noise(111, 2.4, 1, 512), noise(112, 2.0, 1, 200, .12), noise(113, 2.8, 1, 60)])
    Image.fromarray((a * 255).astype(np.uint8)).resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "wear.png"))


if __name__ == "__main__":
    os.makedirs(KEEP, exist_ok=True)
    only = sys.argv[2:]  # names, to make just those
    for ours, (theirs, colour, normal) in SETS.items():
        if only and ours not in only:
            continue
        save(ours, "colour", fetch(theirs, "colour"), colour)
        save(ours, "normal", fetch(theirs, "normal"), normal)
        save(ours, "arm", fetch(theirs, "arm"), 1024)
    # Trodden snow is mostly snow: what shows of the ground is toned down.
    if not only or "slush" in only:
        save("slush", "colour", Image.blend(fetch("snow_03", "colour").resize((1024, 1024)), fetch("snow_02", "colour").resize((1024, 1024)), .7), 1024)
    if not only or "harl" in only:  # rendered and lime-washed: the stains stay, but fainter
        a = np.asarray(fetch("worn_mossy_plasterwall", "colour").resize((1024, 1024), Image.LANCZOS), np.float32) / 255
        light = np.clip(a.mean(2, keepdims=True) * .26 + .66, 0, 1) * np.array([1.0, .985, .95], np.float32)
        stained = smooth(a.mean(2), .12, .42)[..., None] * .88
        save("harl", "colour", Image.fromarray((np.clip(a * (1 - stained) + light * stained, 0, 1) * 255).astype(np.uint8)), 1024)
    if not only or "stones" in only:  # brown there, grey as the island's rock here
        a = fetch("rock_wall_10", "colour")
        save("stones", "colour", Image.blend(a, a.convert("L").convert("RGB"), .72), 1024)
    if not only or "paper" in only:
        a = np.asarray(fetch("decrepit_wallpaper", "colour").resize((1024, 1024), Image.LANCZOS), np.float32) / 255
        grey = a @ np.array([.3, .55, .15], np.float32)
        grey = np.clip(1 + (grey / np.median(grey) - 1) * .8, .5, 1.3) * .70
        save("paper", "colour", Image.fromarray((np.repeat(grey[..., None], 3, 2) * 255).astype(np.uint8)), 1024)
        save("paper", "normal", fetch("decrepit_wallpaper", "normal"), 512)
        save("paper", "arm", fetch("decrepit_wallpaper", "arm"), 512)
    if not only or "peeling" in only:
        # Painted boards: the paint is made grey, so that it takes any colour, and the bare wood brown, which is how the shader tells them apart.
        a = np.asarray(fetch("green_rough_planks", "colour").resize((1024, 1024), Image.LANCZOS), np.float32) / 255
        painted = smooth(a[..., 1] - a[..., 0], .04, .12)[..., None]
        grey = a @ np.array([.3, .55, .15], np.float32)
        grey = np.clip(grey / np.median(grey[painted[..., 0] > .5]), .5, 1.35) * .70
        bare = a.mean(2, keepdims=True) * np.array([1.0, .80, .60], np.float32) * .8
        save("peeling", "colour", Image.fromarray((np.clip(grey[..., None] * painted + bare * (1 - painted), 0, 1) * 255).astype(np.uint8)), 1024)
        save("peeling", "normal", fetch("green_rough_planks", "normal"), 1024)
        save("peeling", "arm", fetch("green_rough_planks", "arm"), 512)
    if not only or "sheet" in only:  # corrugated iron, whose paint has gone in streaks
        coated("sheet", "corrugated_iron_02", "rusty_metal_04", (1, 1), noise(141, 2.3, 1, 200, .10) * .75 + noise(142, 2.0, 2, 300) * .25, .66, .74, (1.0, .72, .52))
        a = Image.open(os.path.join(OUT, "sheet_colour.jpg"))
        flat = a.resize((74, 1024), Image.BOX).resize((1024, 1024), Image.BICUBIC)  # ribs that are painted light and dark shimmer from afar
        save("sheet", "colour", Image.blend(a, flat, .6), 1024)
        save("sheet", "normal", fetch("corrugated_iron_02", "normal"), 1024)  # its ribs run on under the rust
    if not only or "siding" in only:  # boards laid over each other; the wood shows where the paint has gone
        coated("siding", "weathered_plank_siding", "weathered_plank_siding", (1, 1), noise(151, 1.8, 5, 300, 4.0) * .5 + noise(152, 2.0, 4, 400) * .5, .68, .74, (1.25, 1.02, .82))
    if only:
        sys.exit()
    # Old paint with rust, 2 m wide; plaster fallen off to the brick, 3 m wide; and sacking.
    coated("paint", "green_metal_rust", "rusty_metal_04", (2, 1), noise(121, 2.2, 2, 300) * .6 + noise(122, 2.0, 2, 200, .15) * .4, .665, .685, (1.0, .72, .52))
    coated("plaster", "painted_plaster_wall", "factory_brick", (1, 2), noise(131, 2.5, 1, 160), .72, .735, (1.0, .92, .80))
    coated("fabric", "hessian_230", None, (1, 1), None, 0, 0)
    wear()
