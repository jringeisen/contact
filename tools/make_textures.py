"""Generates every surface texture in the game (tileable, original).
Run: python3 tools/make_textures.py   -> writes textures/<name>_{albedo,normal,rough}.png"""
import os
import numpy as np
from PIL import Image

N = 1024
OUT = os.path.join(os.path.dirname(__file__), "..", "textures")
fy = np.fft.fftfreq(N)[:, None] * N
fx = np.fft.rfftfreq(N)[None, :] * N


def noise(seed, beta=2.0, lo=1, hi=512, sx=1.0, sy=1.0):
    """Tileable 1/f^beta noise in 0..1. lo/hi are the band in cycles per tile."""
    rng = np.random.default_rng(seed)
    f = np.sqrt((fx * sx) ** 2 + (fy * sy) ** 2)
    f[0, 0] = 1
    amp = np.where((f >= lo) & (f <= hi), f ** (-beta / 2 - 0.5), 0)
    amp[0, 0] = 0
    spec = np.fft.rfft2(rng.standard_normal((N, N))) * amp
    n = np.fft.irfft2(spec, s=(N, N))
    n = (n - n.mean()) / n.std()
    return np.clip(n * 0.2 + 0.5, 0, 1)


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t


def flat(c):
    return np.ones((N, N, 3)) * np.array(c, float)


def cracks(seed, width=0.012, lo=2, hi=60):
    n = noise(seed, 2.2, lo, hi)
    return 1 - smooth(np.abs(n - 0.5), 0, width)


def save(name, albedo, height, rough, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(dx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    put = lambda s, a: Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(
        os.path.join(OUT, f"{name}_{s}.png"))
    put("albedo", albedo)
    put("normal", n * 0.5 + 0.5)
    put("rough", rough)
    print(name)


yy, xx = np.mgrid[0:N, 0:N] / N

# Concrete
big, fine, stain = noise(1, 2.4), noise(2, 0.6, 30), noise(3, 2.6, 1, 40, 0.25, 1.0)
cr = cracks(4) * smooth(noise(5, 2.5, 1, 8), 0.5, 0.65)
pores = smooth(noise(6, 0.2, 60, 260), 0.74, 0.86)
c = mix(flat([.43, .42, .40]), [.57, .56, .53], big) * (0.86 + 0.28 * fine[..., None])
c = mix(c, [.27, .25, .22], smooth(stain, .55, .85) * .55)
c = mix(c, [.13, .12, .11], np.clip(cr * .8 + pores * .5, 0, 1))
save("concrete", c, big * .3 + fine * .12 - cr * .3 - pores * .25, .82 + .14 * fine - .1 * stain, 5)

# Asphalt
agg, big = noise(11, 0.0, 90, 330), noise(12, 2.4)
cr = cracks(13, .010) * smooth(noise(14, 2.5, 1, 8), .48, .6)
patch = smooth(noise(15, 2.6, 1, 60), .5, .7)
c = mix(flat([.115, .115, .12]), [.21, .205, .20], agg) * (0.75 + .5 * big[..., None])
c = mix(c, [.075, .075, .08], patch * .55)
c = mix(c, [.03, .03, .03], cr)
save("asphalt", c, agg * .4 - cr * .7, .84 + .12 * agg - .16 * patch, 4)

# Gravel
g = noise(21, .3, 28, 120)
g2 = noise(22, .2, 60, 200)
tone = noise(23, .2, 24, 90)
h = np.maximum(np.abs(g - .5), np.abs(g2 - .5) * .8) * 2
c = mix(flat([.25, .235, .215]), [.50, .47, .43], tone) * (0.35 + 1.1 * np.clip(h, 0, 1))[..., None]
save("gravel", c, h, .93 + .05 * tone, 5)

# Rock
strata = noise(31, 2.0, 1, 200, 1.0, .35)
big, fine = noise(32, 2.2), noise(33, 1.0, 20)
cr = cracks(34, .02, 2, 90)
c = mix(flat([.27, .24, .21]), [.50, .45, .39], strata) * (.7 + .6 * fine[..., None])
c = mix(c, [.33, .27, .19], smooth(big, .5, .8) * .5)
c = mix(c, [.10, .09, .08], cr * .7)
save("rock", c, strata * .8 + big * .7 + fine * .25 - cr * .4, .9 + .08 * fine, 9)

# Brick: 8 courses x 4 bricks per tile
rows, cols = 16, 8
r = np.floor(yy * rows).astype(int)
u = xx * cols + (r % 2) * .5
ci = np.floor(u).astype(int) % cols
wob = (noise(41, 1.4, 6, 80) - .5) * .05
ex = np.minimum(u % 1, 1 - u % 1) / cols + wob * .1
ey = np.minimum((yy * rows) % 1, 1 - (yy * rows) % 1) / rows + wob * .1
mask = smooth(np.minimum(ex, ey), .0025, .006)
tint = np.random.default_rng(42).random((rows, cols))[r, ci]
fine, stain = noise(43, .8, 20), noise(44, 2.6, 1, 30)
b = mix(flat([.30, .13, .09]), [.47, .24, .17], tint) * (.75 + .5 * fine[..., None])
c = mix(flat([.40, .38, .35]) * (.8 + .4 * fine[..., None]), b, mask)
c = mix(c, [.12, .10, .09], smooth(stain, .5, .9) * .28)
save("brick", c, mask * .8 + fine * .2, .86 + .1 * fine, 5)

# Painted metal: near-white paint so a material colour can tint it. Rust shows through.
big, fine = noise(51, 2.3), noise(52, .8, 20)
streak = noise(53, 2.0, 1, 200, .12, 1.0)
rust = smooth(big * .55 + streak * .45 + (fine - .5) * .25, .68, .74)
c = flat([.80, .80, .80]) * (.82 + .3 * big[..., None]) * (.93 + .14 * fine[..., None])
c = mix(c, [.45, .40, .35], smooth(streak, .5, .8) * .35)
c = mix(c, mix(flat([.20, .10, .06]), [.42, .22, .11], fine), rust)
save("paint", c, fine * .12 - rust * .2 + rust * fine * .4, .50 + .4 * rust + .15 * (fine - .5), 4)

# Bare worked metal (gun, rails)
fine, scr = noise(61, .3, 80), noise(62, .8, 10, 512, .06, 1)
c = flat([.62, .62, .63]) * (.8 + .25 * scr[..., None] + .1 * fine[..., None])
save("metal", c, fine * .1 + scr * .06, .42 + .2 * scr, 2)

# Wood planks: 6 boards per tile, grain along x
boards = 6
bi = np.floor(yy * boards).astype(int)
edge = np.minimum((yy * boards) % 1, 1 - (yy * boards) % 1) / boards
gap = 1 - smooth(edge, .002, .006)
grain, fine = noise(71, 1.6, 4, 400, 1.0 * 6, .7), noise(72, .5, 50)
t = np.random.default_rng(73).random(boards)[bi]
c = mix(flat([.30, .21, .13]), [.56, .43, .28], np.clip(grain * .8 + t * .35 - .1, 0, 1)) * (.85 + .3 * fine[..., None])
c = mix(c, [.05, .04, .03], gap)
save("wood", c, grain * .35 - gap, .8 + .12 * fine, 4)

# Fabric: neutral weave, tinted per uniform, with blotch camouflage in value only
weave = .5 + .25 * np.sin(xx * 2 * np.pi * 128) + .25 * np.sin(yy * 2 * np.pi * 128)
blot, blot2, fold = noise(81, 2.6, 3, 40), noise(82, 2.6, 4, 50), noise(83, 2.6, 2, 20)
c = flat([.62, .62, .60])
c = mix(c, [.40, .40, .37], smooth(blot, .52, .55))
c = mix(c, [.80, .78, .72], smooth(blot2, .6, .63))
c = c * (.75 + .3 * weave[..., None])
save("fabric", c, weave * .15 + fold * 1.2, .92 + .05 * weave, 4)

# Plaster: hand-laid, washed out below, with patches fallen off down to mud brick
big, fine, hand = noise(91, 2.4), noise(92, .9, 30), noise(93, 1.8, 4, 60, 1.0, .5)
stain = noise(94, 2.4, 1, 40, .2, 1.0)
gone = smooth(noise(95, 2.6, 1, 110), .735, .75)
cr = cracks(96, .007, 2, 80) * smooth(noise(97, 2.5, 1, 8), .5, .62)
bond = np.minimum((yy * 14) % 1, 1 - (yy * 14) % 1) < .07
c = flat([.74, .70, .63]) * (.80 + .22 * big[..., None] + .16 * hand[..., None])
c = mix(c, [.46, .39, .30], smooth(stain, .55, .9) * .45)
c = mix(c, [.24, .20, .16], cr * .75)
c = mix(c, mix(flat([.52, .43, .33]), [.38, .31, .24], bond * 1.0) * (.75 + .5 * fine[..., None]), gone)
save("plaster", c, hand * .22 + fine * .08 - gone * .30 - gone * bond * .15 - cr * .2, .88 + .08 * fine, 5)

# Sand: packed earth with small stones and tyre-worn smooth patches
big, fine, lump = noise(101, 2.4), noise(102, .5, 60), noise(103, 1.6, 6, 90)
stone = smooth(noise(104, .2, 40, 130), .80, .86)
worn = smooth(noise(105, 2.5, 1, 30), .52, .72)
c = mix(flat([.42, .335, .24]), [.60, .50, .375], big) * (.82 + .30 * fine[..., None] + .10 * lump[..., None])
c = mix(c, [.62, .54, .43], worn * .35)
c = mix(c, [.47, .43, .37], stone)
save("sand", c, lump * .45 * (1 - worn * .6) + fine * .12 + stone * .35, .93 + .05 * fine, 5)
