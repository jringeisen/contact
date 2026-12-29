"""Fetches photographed skies (Poly Haven, CC0) and makes textures/skies/<level>.jpg: the half above the
horizon, all the way round, with the sun turned to the middle.
Run: python3 tools/make_skies.py [level ...]   Then: godot --headless --import, and tools/bake_light.py.
How they are drawn: scripts/view/sky.gdshader and `Level._photo_sky`."""
import os
import sys
import urllib.request

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures", "skies")
KEEP = os.environ.get("KEEP", "/tmp/skies")
ACROSS = 4096
SKIES = {
    "kestrel": "farm_field_puresky", "crash": "evening_road_01_puresky", "crane": "sunflowers_puresky",
    "market": "overcast_soil_puresky", "nightjar": "kloppenheim_02_puresky", "ship": "mud_road_puresky",
    "highline": "snow_field_puresky", "island": "kloofendal_48d_partly_cloudy_puresky",
}
DEPTH = {"kestrel": 1.35, "crash": 1.35, "crane": 1.2, "market": 1.25, "nightjar": 1.9, "ship": 2.2, "highline": 1.3, "island": 1.2}  # above 1, dark clouds are darker
MOONLIT = ["nightjar"]  # taken with the shutter open for long, so the glow round the moon is far too bright


def fetch(theirs):
    os.makedirs(KEEP, exist_ok=True)
    path = os.path.join(KEEP, theirs + ".hdr")
    if not os.path.exists(path):
        url = f"https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/{theirs}_4k.hdr"
        data = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "contact-make-skies"}), timeout=120).read()
        open(path, "wb").write(data)
    return path


def read(path):
    """A Radiance picture, linear."""
    with open(path, "rb") as f:
        while f.readline().strip():
            pass
        size = f.readline().split()
        high, wide = int(size[1]), int(size[3])
        data = f.read()
    out = np.zeros((high, 4, wide), np.uint8)
    p = 0
    for y in range(high):
        p += 4
        for c in range(4):
            row = bytearray()
            while len(row) < wide:
                n = data[p]
                if n > 128:
                    row += data[p + 1:p + 2] * (n - 128)
                    p += 2
                else:
                    row += data[p + 1:p + 1 + n]
                    p += n + 1
            out[y, c] = np.frombuffer(row, np.uint8)
    rgb, e = out[:, :3].transpose(0, 2, 1).astype(np.float32), out[:, 3].astype(np.float32)
    return rgb * np.exp2(e - 136)[..., None]


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for level in sys.argv[1:] or SKIES:
        name, _, theirs = level.partition("=")
        a = read(fetch(theirs or SKIES[level]))
        a = a[:len(a) // 2]
        bright = a @ np.array([.2, .7, .1], np.float32)
        # Where the sun is: the middle of the brightest part, as a cloud may hide the disc.
        y, x = np.unravel_index(np.where(bright > np.percentile(bright, 99.95), bright, 0).argmax(), bright.shape)
        a = np.roll(a, a.shape[1] // 2 - x, 1)
        if name in MOONLIT:
            glow = gaussian_filter(np.minimum(a @ np.array([.2, .7, .1], np.float32) / np.percentile(bright, 97), 8), 25, mode=("nearest", "wrap"))
            a = a / (.8 + 2.0 * glow[..., None])
        # Only the brightest thousandths are squeezed; a screen cannot show them anyway.
        a /= np.percentile(bright, 97)
        a = np.where(a < .7, a, .7 + .3 * (1 - np.exp(-(a - .7) / .3)))
        a = a ** DEPTH.get(name, 1.3)
        if name in MOONLIT:
            row, col = np.mgrid[:a.shape[0], :a.shape[1]]
            across = np.cos((1 - y / len(a)) * np.pi / 2)
            far = np.hypot((col - a.shape[1] / 2) * across, row - y) * 180 / a.shape[1] * 2
            a = np.maximum(a, (np.clip((.62 - far) / .1, 0, 1) + .45 * np.exp(-far / .9))[..., None] * np.array([.93, .97, 1.0]))
        srgb = np.where(a <= .0031308, a * 12.92, 1.055 * np.maximum(a, 1e-6) ** (1 / 2.4) - .055)
        im = Image.fromarray((srgb * 255 + np.random.default_rng(1).random(srgb.shape)).clip(0, 255).astype(np.uint8))
        im.resize((ACROSS, ACROSS // 4), Image.LANCZOS).save(os.path.join(OUT, name + ".jpg"), quality=93, subsampling=0)
        print(f"{name}: sun {90 - y / len(a) * 90:.0f} degrees up, average {a.mean((0, 1)).round(3)}")
