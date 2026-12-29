"""Makes what only Gannet Island uses: textures/island/ (photographed grass from Poly Haven, CC0, and a drawn
spray of leaves for the trees). Run: python3 tools/make_island.py   Then: godot --headless --import"""
import io
import os
import urllib.request

import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures", "island")
URL = "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/{0}/{0}_{1}_2k.jpg"
AGENT = {"User-Agent": "contact-make-island"}


def grass():
    for ours, theirs in {"colour": "diff", "normal": "nor_gl"}.items():
        data = urllib.request.urlopen(urllib.request.Request(URL.format("leafy_grass", theirs), headers=AGENT), timeout=120).read()
        Image.open(io.BytesIO(data)).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, f"grass_{ours}.jpg"), quality=92, subsampling=0)


def leaves(size=512, twigs=26):
    """Twigs going out from the middle, each with leaves along it. Grey-green; the shader gives each tree its hue."""
    big = size * 3
    im = Image.new("RGBA", (big, big), (70, 92, 40, 0))
    draw = ImageDraw.Draw(im)
    rng = np.random.default_rng(5)
    for _ in range(twigs):
        turn = rng.uniform(0, 2 * np.pi)
        long = big * rng.uniform(.30, .46)
        at = np.array([big / 2, big / 2]) + rng.normal(0, big * .05, 2)
        for t in np.linspace(.12, 1, 13):
            p = at + long * t * np.array([np.cos(turn), np.sin(turn)])
            for side in (-1, 1):
                a = turn + side * rng.uniform(.5, 1.1)
                size_leaf = big * rng.uniform(.035, .055)
                along = np.array([np.cos(a), np.sin(a)]) * size_leaf
                across = np.array([-along[1], along[0]]) * .36
                shade = rng.uniform(.62, 1.15)
                draw.polygon([tuple(q) for q in (p, p + along * .5 + across, p + along * 1.25, p + along * .5 - across)],
                             fill=(int(82 * shade), int(108 * shade), int(46 * shade), 255))
    im.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "leaves.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    grass()
    leaves()
