"""Draws the marks that bullets and blasts leave (original, no photographs).
Run: python3 tools/make_hit_marks.py, then import. It needs numpy and Pillow.

Writes textures/hit_marks_colour.png (colour, and how much it covers) and hit_marks_shape.png
(red and green: the slope, as in a normal map; blue: bare metal or glass, which shines).
Eight rows of 256 pixels. Each of the first six has four versions of a hole in one kind of
surface; the last two together hold two scorches. `HitMarks` (scripts/view/hit_marks.gd) names them.
Stone and dirt are in greys, which the game gives the colour of what was hit."""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "textures")
CELL = 256
FINE = 2  # drawn this many times larger, then made smaller


def noise(rng, n, wide):
    """Smooth noise about 0, with blobs of about `wide` of the width."""
    f = np.fft.fftfreq(n) * n
    keep = np.exp(-(f[:, None] ** 2 + f[None, :] ** 2) * (wide * 1.6) ** 2)
    x = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * keep).real
    return x / x.std()


def around(rng, angle, *waves):
    """A wobble that goes with the angle: pairs of how many waves and how strong."""
    out = np.zeros_like(angle)
    for count, strength in waves:
        for k in range(max(1, count - 2), count + 3):
            out += strength * rng.normal() * np.sin(k * angle + rng.uniform(0, 2 * np.pi)) / 2.2
    return out


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a * (1 - t) + b * t


def facets(rng, n, count, spread):
    """Broken faces: the nearest of some points gives each place a tilt of its own."""
    y, x = np.mgrid[0:n, 0:n] / n * 2 - 1
    at = rng.normal(0, spread, (count, 2))
    tilt = rng.normal(0, 1, (count, 2))
    d = (x[..., None] - at[:, 0]) ** 2 + (y[..., None] - at[:, 1]) ** 2
    k = d.argmin(-1)
    return (x - at[k, 0]) * tilt[k, 0] + (y - at[k, 1]) * tilt[k, 1], rng.uniform(0, 1, count)[k]


class Mark:
    """One picture in the making. `r` goes from 0 in the middle to 1 at the edge."""

    def __init__(self, seed, cell=CELL):
        self.rng = np.random.default_rng(seed)
        self.n = cell * FINE
        self.y, self.x = np.mgrid[0:self.n, 0:self.n] / self.n * 2 - 1
        self.r = np.hypot(self.x, self.y)
        self.a = np.arctan2(self.y, self.x)
        self.grain = noise(self.rng, self.n, .006)
        self.blobs = noise(self.rng, self.n, .06)
        self.ragged = lambda wide, strong: 1 + strong * noise(self.rng, self.n, wide)  # an edge torn by chance
        self.height = np.zeros((self.n, self.n))
        self.shine = np.zeros((self.n, self.n))

    def lines(self, count, long, thin, start=.1, bend=.10):
        """Cracks that run outwards: how much of one there is at each place."""
        out = np.zeros((self.n, self.n))
        for k in range(count):
            way = 2 * np.pi * (k + self.rng.uniform(-.3, .3)) / count
            reach = long * self.rng.uniform(.55, 1.0)
            sway = np.interp(self.r, np.linspace(0, 1, 14), np.cumsum(self.rng.normal(0, bend, 14)))
            off = np.angle(np.exp(1j * (self.a - way - sway)))
            wide = thin * (1 - smooth(self.r, start, reach) * .8)
            out = np.maximum(out, (1 - smooth(np.abs(off) * self.r, wide * .4, wide)) * (self.r < reach) * (np.abs(off) < 1.2) * smooth(self.r, start * .6, start))
        return out

    def finish(self, colour, cover, strength):
        cover = cover * (1 - smooth(np.maximum(np.abs(self.x), np.abs(self.y)), .90, .98))
        dx = (np.roll(self.height, -1, 1) - np.roll(self.height, 1, 1)) * self.n / 4 * strength
        dy = (np.roll(self.height, -1, 0) - np.roll(self.height, 1, 0)) * self.n / 4 * strength
        up = 1 / np.sqrt(dx ** 2 + dy ** 2 + 1)
        full = np.dstack([colour, cover, -dx * up * .5 + .5, dy * up * .5 + .5, self.shine])
        small = full.reshape(self.n // FINE, FINE, self.n // FINE, FINE, -1).mean((1, 3))
        return np.clip(small, 0, 1)


def grey(v):
    return np.repeat(v[..., None], 3, 2)


def paint(colour, over, how):
    return colour * (1 - how[..., None]) + np.array(over, float) * how[..., None]


def stone(seed):
    """A shallow bowl broken out of the wall, a deep hole in it, fine cracks and dust."""
    m = Mark(seed)
    edge = .40 * (1 + around(m.rng, m.a, (3, .13), (6, .05))) * m.ragged(.05, .09) * m.ragged(.02, .035)
    in_bowl = m.r / edge
    tilt, tone = facets(m.rng, m.n, 60, .28)
    bowl = 1 - smooth(in_bowl, .90, 1.0)
    pit = 1 - smooth(m.r, .07, .15 * (1 + around(m.rng, m.a, (4, .12))))
    m.height = -bowl * (.10 + .10 * (1 - np.clip(in_bowl, 0, 1))) + bowl * tilt * .16 - pit * .14 + bowl * m.grain * .004
    crack = m.lines(6, .80, .014, .34)
    m.height -= crack * .03
    dust = (1 - smooth(m.r * (1 + around(m.rng, m.a, (5, .16), (11, .10))), .30, .92)) * np.clip(.8 + .25 * m.blobs, 0, 1)
    v = .84 + .05 * m.grain
    v = mix(v, .78 + .20 * tone + .05 * m.grain, bowl)
    v *= 1 - .30 * bowl * smooth(in_bowl, .72, .97)  # shade under the broken edge
    v = mix(v, .10, pit * .93)
    v = mix(v, .16, crack * .8 * (1 - bowl))
    return m.finish(grey(v), np.maximum.reduce([bowl, crack * .75, dust * .40]), 1.0)


def metal(seed):
    """A round hole with bright, pushed-in metal at its rim, and paint flaked off round it."""
    m = Mark(seed)
    hole_edge = .145 * (1 + around(m.rng, m.a, (3, .05))) * m.ragged(.03, .03)
    flake_edge = .33 * (1 + around(m.rng, m.a, (3, .12))) * m.ragged(.08, .13) * m.ragged(.03, .08)
    hole = 1 - smooth(m.r, hole_edge * .92, hole_edge * 1.05)
    bare = 1 - smooth(m.r, flake_edge * .97, flake_edge * 1.02)
    m.height = -.26 * np.exp(-(m.r / .27) ** 2) + .05 * np.exp(-((m.r - .18) / .03) ** 2) - bare * .008 - hole * .1
    streak = around(m.rng, m.a, (24, .5), (41, .5)) * .5 + m.blobs * .6
    v = .50 + .07 * streak + .03 * m.grain
    v = mix(v, .80, np.exp(-((m.r - .18) / .03) ** 2) * .7)
    colour = grey(v) * np.array([1.0, .985, .96])
    # Burnt darker close to the hole, and a smear of lead round the bare part.
    colour = paint(colour, (.17, .155, .14), .45 * smooth(m.r, flake_edge * .62, flake_edge * .98) * bare)
    smear = (1 - smooth(m.r, .30, .70)) * np.clip(.7 + .4 * m.blobs, 0, 1)
    colour = paint(colour, (.13, .125, .12), 1 - bare)
    colour = paint(colour, (.008, .008, .009), hole)
    m.shine = bare * (1 - hole) * (.80 - .3 * smooth(m.r, .25, .42))
    return m.finish(colour, np.maximum(bare, smear * .42), 1.1)


def wood(seed):
    """A torn hole, with splinters lifted along the grain, which runs up and down in the picture."""
    m = Mark(seed)
    fibre = noise(m.rng, m.n, .004)
    f = np.fft.fft2(m.rng.standard_normal((m.n, m.n)))
    k = np.fft.fftfreq(m.n) * m.n
    fibre = np.fft.ifft2(f * np.exp(-(k[None, :] * .012) ** 2 - (k[:, None] * .20) ** 2)).real
    fibre /= fibre.std()
    column = np.interp(m.x[0], np.linspace(-1, 1, 64), m.rng.uniform(0, 1, 64))[None, :]
    other = np.interp(m.x[0], np.linspace(-1, 1, 64), m.rng.uniform(0, 1, 64))[None, :]
    long = np.where(m.y < 0, .30 + .55 * column, .30 + .55 * other)
    inside = np.hypot(m.x / .23, m.y / long)
    torn = 1 - smooth(inside, .86, 1.0)
    pit = 1 - smooth(np.hypot(m.x / .085, m.y / .13) * m.ragged(.03, .12) * m.ragged(.012, .06), .80, 1.05)
    m.height = -torn * (.09 - .05 * np.clip(inside, 0, 1)) + torn * fibre * .022 - pit * .14
    v = .80 + .10 * fibre + .03 * m.grain
    colour = grey(v) * np.array([1.0, .80, .56])
    colour = paint(colour, (.30, .20, .12), torn * smooth(inside, .70, .98) * .55)
    colour = paint(colour, (.025, .018, .012), pit)
    split = np.zeros_like(m.x)
    for s in (-1, 1):
        x0 = m.rng.uniform(-.05, .05)
        line = np.abs(m.x - x0 - .03 * np.sin(m.y * 5 + seed)) < .010 * (1 - np.abs(m.y) / .9)
        split = np.maximum(split, line * (m.y * s > .1))
    colour = paint(colour, (.05, .035, .025), split)
    return m.finish(colour, np.maximum(torn, split * .8), 1.0)


def dirt(seed):
    """A dent with a soft rim and loose clods thrown out of it."""
    m = Mark(seed)
    wobble = (1 + around(m.rng, m.a, (3, .10))) * m.ragged(.07, .10) * m.ragged(.025, .06)
    r = m.r * wobble
    dent = np.exp(-(r / .27) ** 2)
    rim = np.exp(-((r - .43) / .11) ** 2)
    lumps = np.clip(noise(m.rng, m.n, .018) - .5, 0, 2)
    m.height = -.22 * dent + .06 * rim + lumps * .02 * (rim + dent * .4) + m.grain * .004
    rays = np.clip(.5 + around(m.rng, m.a, (7, .3)) + .35 * noise(m.rng, m.n, .03), 0, 1)
    thrown = (1 - smooth(r, .40, .94)) * rays
    v = .74 + .06 * m.grain + .05 * m.blobs + .16 * rim
    v = mix(v, .40, np.clip(dent * 1.15, 0, 1))
    return m.finish(grey(v), np.clip(np.maximum(1 - smooth(r, .34, .60), thrown * .55), 0, 1), .9)


def glass(seed):
    """A small hole, white crushed glass round it, long cracks and rings across them."""
    m = Mark(seed)
    hole = 1 - smooth(m.r * (1 + around(m.rng, m.a, (5, .10))), .045, .06)
    crushed = (1 - smooth(m.r * (1 + around(m.rng, m.a, (9, .15), (21, .12))), .10, .19)) * np.clip(.75 + .25 * noise(m.rng, m.n, .010), 0, 1)
    long = np.maximum(m.lines(13, .98, .011, .07, .025), .7 * m.lines(21, .50, .008, .07, .03))
    rings = np.zeros_like(m.r)
    for at in (.20, .33, .52):
        bent = at * (1 + around(m.rng, m.a, (6, .05), (13, .05)))
        rings = np.maximum(rings, (1 - smooth(np.abs(m.r - bent), .003, .009)) * (np.sin(m.a * 5 + m.rng.uniform(0, 6)) > m.rng.uniform(-.6, .2)))
    crack = np.maximum(long, rings * .7)
    m.height = -crack * .02 + crushed * m.grain * .006
    colour = grey(.80 + .10 * m.grain) * np.array([.92, .98, 1.0])
    colour = paint(colour, (.01, .012, .014), hole)
    m.shine = crack * .3
    return m.finish(colour, np.clip(np.maximum.reduce([hole, crushed * .85, crack * .75]), 0, 1), 1.0)


def cloth(seed):
    """A small hole with frayed threads and a scorched edge."""
    m = Mark(seed)
    edge = .16 * (1 + around(m.rng, m.a, (3, .14))) * m.ragged(.03, .10) * m.ragged(.012, .08)
    hole = 1 - smooth(m.r, edge * .8, edge * 1.05)
    fray = np.clip((1 - smooth(m.r, .12, .36)) * (.6 + .5 * noise(m.rng, m.n, .012)), 0, 1)
    m.height = -.12 * np.exp(-(m.r / .22) ** 2) + fray * .015
    colour = paint(grey(np.full_like(m.r, .62)) * np.array([1, .92, .78]), (.10, .08, .06), 1 - smooth(m.r, .15, .30))
    colour = paint(colour, (.012, .010, .008), hole)
    return m.finish(colour, np.maximum(hole, fray * .7), 1.0)


def scorch(seed, dug):
    """Soot burnt into the ground in rays. `dug` is for soft ground, where the blast leaves a crater too."""
    m = Mark(seed, CELL * 2)
    # Rays come from noise that is laid round the middle and stretched away from it.
    ring = noise(m.rng, 1024, .012)
    turn = ((m.a / (2 * np.pi) + .5) * 1023).astype(int)
    deep = np.clip(np.log(m.r + .05) * 60 + 200, 0, 1023).astype(int)
    rays = ring[turn, deep] * smooth(m.r, .12, .45)  # in the middle they would all meet
    wobble = 1 + around(m.rng, m.a, (3, .10), (7, .07)) + .10 * rays + .08 * m.blobs
    r = m.r * wobble
    soot = (1 - smooth(r, .10, .88)) ** 1.25
    soot = soot * np.clip(.92 + .16 * rays + .12 * m.blobs, .3, 1.15)
    spots = np.clip(noise(m.rng, m.n, .005) - 2.0, 0, 1) * (1 - smooth(m.r, .4, .95))
    ash = np.exp(-(r / .17) ** 2) * np.clip(.55 + .35 * m.blobs, 0, 1)
    colour = np.array([.030, .027, .024]) * np.ones((m.n, m.n, 1)) * (1 + .25 * m.grain[..., None])
    colour = paint(colour, (.20, .185, .165) if not dug else (.16, .125, .09), np.clip(ash, 0, 1) * .8)
    pits = np.clip(noise(m.rng, m.n, .008) - 1.1, 0, 1.5) * np.exp(-(m.r / .35) ** 2)
    m.height = -pits * .012 + m.grain * .0012
    if dug:
        lumps = np.clip(noise(m.rng, m.n, .012), -.5, 2)
        m.height += -.085 * np.exp(-(r / .20) ** 2) + .028 * np.exp(-((r - .34) / .08) ** 2) + lumps * .008 * np.exp(-(r / .45) ** 2)
        colour = paint(colour, (.17, .135, .10), .55 * np.exp(-((r - .34) / .10) ** 2))
    return m.finish(colour, np.clip(np.maximum(soot * .93, spots * .7), 0, .95), 1.0)


sheet = np.zeros((CELL * 8, CELL * 4, 7))
for row, draw in enumerate((stone, metal, wood, dirt, glass, cloth)):
    for k in range(4):
        sheet[row * CELL:(row + 1) * CELL, k * CELL:(k + 1) * CELL] = draw(row * 10 + k + 1)
for k in range(2):
    sheet[6 * CELL:, k * 2 * CELL:(k + 1) * 2 * CELL] = scorch(90 + k, k == 1)
picture = lambda a: Image.fromarray((a * 255 + .5).astype(np.uint8))
picture(sheet[..., :4]).save(os.path.join(OUT, "hit_marks_colour.png"))
picture(sheet[..., 4:]).save(os.path.join(OUT, "hit_marks_shape.png"))
if __name__ == "__main__":
    print("textures/hit_marks_{colour,shape}.png")
