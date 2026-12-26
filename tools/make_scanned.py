"""Fetches the photographed surfaces (Poly Haven, CC0) and turns them into textures/scanned/.
Run: python3 tools/make_scanned.py [folder to keep the downloads in]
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
        "brick": ("red_brick", 2048, 2048), "wood": ("old_planks_02", 2048, 1024)}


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


def paint():
    """Old paint for any colour, 2 m wide: a painted plate made grey so that it takes a tint, with
    rust from another plate coming through in patches. The shader tells the two apart by colour."""
    def tiled(name, part, times):
        a = np.asarray(fetch(name, part).resize((1024 // times,) * 2, Image.LANCZOS), np.float32) / 255
        return np.tile(a, (times, times, 1))

    coat, rust = tiled("green_metal_rust", "colour", 2), tiled("rusty_metal_04", "colour", 1)
    grey = coat @ np.array([.3, .55, .15], np.float32)
    grey = np.clip(grey / np.median(grey), .55, 1.35) * .70  # sRGB .70 is linear .45, which the shader takes as the plain tint
    patches = noise(121, 2.2, 2, 300) * .6 + noise(122, 2.0, 2, 200, .15) * .4
    t = smooth(patches, .665, .685)[..., None]
    edge = (smooth(patches, .652, .668)[..., None]) * (1 - t)  # bare primer round the rust
    rust = np.clip(rust * [1.0, .72, .52], 0, 1)
    colour = np.repeat(grey[..., None], 3, 2) * (1 - .35 * edge) * (1 - t) + rust * t
    normal = tiled("green_metal_rust", "normal", 2) * (1 - t) + tiled("rusty_metal_04", "normal", 1) * t
    arm = tiled("green_metal_rust", "arm", 2) * (1 - t) + tiled("rusty_metal_04", "arm", 1) * t
    arm[..., 2] = 0  # paint and rust are not bare metal
    for part, a in (("colour", colour), ("normal", normal), ("arm", arm)):
        save("paint", part, Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)), 1024)


def wear():
    """Laid over all of them at a larger scale: blotches, streaks that run down, damp patches."""
    a = np.dstack([noise(111, 2.4, 1, 512), noise(112, 2.0, 1, 200, .12), noise(113, 2.8, 1, 60)])
    Image.fromarray((a * 255).astype(np.uint8)).resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "wear.png"))


if __name__ == "__main__":
    os.makedirs(KEEP, exist_ok=True)
    for ours, (theirs, colour, normal) in SETS.items():
        save(ours, "colour", fetch(theirs, "colour"), colour)
        save(ours, "normal", fetch(theirs, "normal"), normal)
        save(ours, "arm", fetch(theirs, "arm"), 1024)
    paint()
    wear()
