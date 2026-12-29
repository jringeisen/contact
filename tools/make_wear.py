"""Cuts cracks, stains and road damage out of photographs (Poly Haven, CC0) for textures/wear/wear.png.
Run: python3 tools/make_wear.py [folder to keep the downloads in]    (needs numpy, scipy, pillow)
Wear is multiplied over what is there: a colour of 128 changes nothing, less darkens and more brightens,
and alpha says how much of it shows. data/wear.json says which parts of each piece are not empty, so that only
those are drawn. CELLS here and in scripts/level/wear.gd must agree."""
import os
import subprocess
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

from make_scanned import noise, smooth

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "textures", "wear")
KEEP = sys.argv[1] if len(sys.argv) > 1 else "/tmp/scans"
URL = "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/{0}/{0}_diff_2k.jpg"
CELLS = {  # x, y, width, height in the picture
    "net": (0, 0, 1024, 1024), "road_a": (1024, 0, 256, 1024), "road_b": (1280, 0, 256, 1024), "crack": (1536, 0, 512, 1024),
    "leak_a": (0, 1024, 256, 1024), "leak_b": (256, 1024, 256, 1024), "leak_rust": (512, 1024, 256, 1024), "tyres": (768, 1024, 256, 1024),
    "oil": (1024, 1024, 512, 512), "mould": (1536, 1024, 512, 512), "hole": (1024, 1536, 512, 512), "patch": (1536, 1536, 512, 512)}


def photo(name):
    """In linear light, against how light it is round there: 1 is as light as its surroundings."""
    os.makedirs(KEEP, exist_ok=True)
    path = os.path.join(KEEP, name + "_diff_2k.jpg")
    if not os.path.exists(path):
        subprocess.run(["curl", "-sSfL", "--retry", "3", "-A", "contact-game", "-o", path, URL.format(name)], check=True)
    return (np.asarray(Image.open(path).convert("RGB"), np.float32) / 255) ** 2.2


def relative(a, wide):
    base = nd.gaussian_filter(a, (wide, wide, 0), mode="wrap")
    return a / (base + 1e-3)


def part(a, x, y, w, h, cell):
    """A piece given in 0..1 of the photograph, wrapping round, at the size of a cell."""
    n = a.shape[0]
    rows, cols = (np.arange(int(y * n), int((y + h) * n)) % n), (np.arange(int(x * n), int((x + w) * n)) % n)
    piece = a[rows][:, cols]
    _, _, cw, ch = CELLS[cell]
    planes = [np.asarray(Image.fromarray(piece[..., i]).resize((cw, ch), Image.LANCZOS)) for i in range(3)]
    return np.dstack(planes).clip(0)


def grid(cell):
    _, _, w, h = CELLS[cell]
    y, x = np.mgrid[0:h, 0:w]
    return (x + .5) / w, (y + .5) / h


def rough(seed, cell, lo=2, hi=60, beta=2.4, sx=1.0):
    _, _, w, h = CELLS[cell]
    return noise(seed, beta, lo, hi, sx)[:h, :w]


def blob(cell, seed, inner=.55, outer=.95, ragged=.5):
    """1 in the middle, 0 at the edge, with a ragged outline."""
    x, y = grid(cell)
    r = np.hypot(x * 2 - 1, y * 2 - 1) + (rough(seed, cell) - .5) * ragged
    square = np.maximum(abs(x * 2 - 1), abs(y * 2 - 1))
    return (1 - smooth(r, inner, outer)) * (1 - smooth(square, .88, .97))


def cracks(name, cell, box, dark, seed, wide=40, window=None, near=5.0, soft=2.2, least=500):
    """Only what is much darker than its surroundings, and the broken edges right beside it."""
    a = part(relative(photo(name), wide), *box, cell)
    grey = nd.gaussian_filter(a.mean(2), soft)
    core = smooth(1 - grey, dark, dark + .16)
    big = nd.label(core > .15, np.ones((3, 3)))[0]  # the grain of the surface is dark too, but only in specks
    sizes = np.bincount(big.ravel())
    keep = sizes > least
    keep[0] = False
    core = core * nd.gaussian_filter(nd.binary_dilation(keep[big], iterations=3).astype(np.float32), 1.2)
    beside = np.clip(nd.gaussian_filter(core, near) * 1.8, 0, 1)
    alpha = np.maximum(core, beside * .75) * (blob(cell, seed) if window is None else window)
    deep = 1 - .35 * core[..., None]  # photographs were taken in soft light; in the sun a crack is darker
    return np.clip(a * deep, .05, 1.7), alpha


def ends(cell, seed):
    """For long things: fades at both ends and at the sides."""
    x, y = grid(cell)
    off = (rough(seed, cell) - .5) * .12
    return smooth(y + off, .02, .16) * (1 - smooth(y + off, .84, .98)) * smooth(np.minimum(x, 1 - x), .01, .08)


def leak(cell, seed, colour, strong):
    """Streaks from the upper edge: many begin, few get far. No photograph of one came alone, so the
    streaks are worked out, and get the blotches of a photographed stained wall."""
    x, y = grid(cell)
    rng = np.random.default_rng(seed)
    alpha = np.zeros_like(x)
    for i in range(22):
        at, wide, far = rng.normal(.5, .15), rng.uniform(.008, .05), rng.uniform(.12, .95) ** 1.3
        bend = (np.interp(y[:, :1], np.linspace(0, 1, 9), rng.normal(0, .008, 9).cumsum()))
        across = np.exp(-(((x - at - bend) / (wide * (1 + .5 * y))) ** 2))
        alpha = 1 - (1 - alpha) * (1 - across * (1 - smooth(y / far, .25, 1.0)) * rng.uniform(.25, .75))
    alpha *= .55 + .9 * rough(seed + 1, cell, 3, 300, 1.6, .10)
    stained = relative(photo("concrete_wall_006"), 90).mean(2)
    alpha *= np.clip(part(np.repeat(stained[..., None], 3, 2), .1, .1, .25, 1.0, cell)[..., 0] .clip(.3) ** -.8, .5, 1.4)
    alpha *= smooth(np.minimum(x, 1 - x), .01, .12) * (1 - smooth(y, .9, .99))
    return np.ones(x.shape + (3,)) * colour, np.clip(alpha * strong, 0, 1)


def oil():
    a = blob("oil", 35, .35, .80, .8)
    drops = smooth(rough(32, "oil", 14, 60, 1.6), .84, .90) * blob("oil", 33, .6, .95, .4)
    grain = part(relative(photo("asphalt_02"), 30), .3, .3, .2, .2, "oil")
    return np.array([.30, .28, .27]) * np.clip(grain, .5, 1.5), np.clip(a * (.55 + .6 * rough(34, "oil")) + drops * .7, 0, 1) * .9


def mould():
    """The black growth on a pale wall."""
    p = photo("concrete_wall_003")
    a = part(np.clip(p / np.percentile(p, 80, axis=(0, 1)), .05, 1.1), .0, .08, .75, .75, "mould")
    dark = smooth(1 - nd.gaussian_filter(a.mean(2), 1.0), .42, .80)
    return np.clip(a.mean(2, keepdims=True) * np.array([1.0, .97, .88]) * 1.1, .12, 1), dark * blob("mould", 41, .5, .95, .6) * .8


def hole():
    """Where the top of the road has gone: the coarse stones under it, dark and with a sharp edge."""
    from_edge = blob("hole", 54, .5, .9, .9)
    inside = smooth(from_edge, .42, .50)
    stones = np.asarray(Image.open(os.path.join(OUT, "..", "scanned", "gravel_colour.jpg")).convert("L").resize((1024, 1024)), np.float32) / 255
    stones = stones[100:612, 200:712] ** 2.2
    stones = stones / np.median(stones)
    rim = np.exp(-((from_edge - .44) / .05) ** 2)
    x, y = grid("hole")
    lit = np.gradient(nd.gaussian_filter(inside, 3), axis=0) * 14  # one side of the edge is in the shade, the other catches light
    colour = np.clip((.50 * stones ** .6) * (1 - .55 * rim) + np.clip(lit, -.35, .5), .08, 1.7)
    loose = smooth(rough(52, "hole", 60, 256, .6), .70, .8) * blob("hole", 53, .5, .95, .4) * .7
    alpha = np.maximum(np.maximum(inside, rim * .9), loose)
    return np.repeat(colour[..., None], 3, 2) * np.array([1.04, 1.0, .93]), alpha * smooth(np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y)), .01, .04)


def patch():
    """A square of newer tarmac with a seam of tar round it."""
    x, y = grid("patch")
    wave = (rough(61, "patch", 1, 12) - .5) * .035
    edge = np.maximum(abs(x * 2 - 1), abs(y * 2 - 1)) + wave
    inside = 1 - smooth(edge, .895, .91)
    seam = np.exp(-((edge - .90) / .022) ** 2) * (.5 + rough(62, "patch", 2, 30))
    grain = part(relative(photo("asphalt_02"), 25), .28, .1, .26, .26, "patch").mean(2)
    grain = grain ** .5
    colour = np.clip(.62 * grain * (.85 + .3 * rough(63, "patch")), .1, 1.4) * (1 - .75 * np.clip(seam, 0, 1))
    return np.repeat(colour[..., None], 3, 2), np.clip(np.maximum(inside * .9, seam), 0, 1) * (1 - smooth(edge, .95, .99))


def tyres():
    x, y = grid("tyres")
    tread = .7 + .3 * (np.sin(x * 2 * np.pi * 22) > -.3)
    band = smooth(x, .12, .17) * (1 - smooth(x, .83, .88)) * tread
    alpha = band * (.25 + .9 * rough(71, "tyres", 2, 300, 1.5, .08)) * ends("tyres", 72) * .75
    return np.full(x.shape + (3,), .34), np.clip(alpha, 0, 1)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    sheet = np.zeros((2048, 2048, 4), np.float32)
    sheet[..., :3] = 1
    made = {
        "net": cracks("cracked_concrete", "net", (0, 0, 1, 1), .16, 11, 60, blob("net", 12, .75, 1.05, .8)),
        "road_a": cracks("asphalt_02", "road_a", (.0, .0, .25, 1), .32, 13, 40, ends("road_a", 14), soft=1.6),
        "road_b": cracks("asphalt_02", "road_b", (.66, .0, .25, 1), .20, 15, 40, ends("road_b", 16)),
        "crack": cracks("cracked_concrete_02", "crack", (.0, .0, .5, 1), .11, 17, 50, blob("crack", 18, .7, 1.0, .4), soft=3.0, least=900),
        "leak_a": leak("leak_a", 21, (.27, .24, .21), 1.0), "leak_b": leak("leak_b", 24, (.33, .29, .24), .95),
        "leak_rust": leak("leak_rust", 27, (.55, .25, .10), .9),
        "tyres": tyres(), "oil": oil(), "mould": mould(), "hole": hole(), "patch": patch()}
    for cell, (colour, alpha) in made.items():
        x, y, w, h = CELLS[cell]
        sheet[y:y + h, x:x + w, :3] = colour
        sheet[y:y + h, x:x + w, 3] = np.clip(alpha, 0, 1)
        print(cell, "covers %.0f%%" % (100 * alpha.mean()))
    sheet[..., :3] = np.clip(sheet[..., :3] / 2, 0, 1)
    Image.fromarray((sheet * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, "wear.png"), optimize=True)
