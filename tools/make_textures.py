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

# Fabric: neutral weave, tinted per uniform, with blotch camouflage in value only
weave = .5 + .25 * np.sin(xx * 2 * np.pi * 128) + .25 * np.sin(yy * 2 * np.pi * 128)
blot, blot2, fold = noise(81, 2.6, 3, 40), noise(82, 2.6, 4, 50), noise(83, 2.6, 2, 20)
c = flat([.62, .62, .60])
c = mix(c, [.40, .40, .37], smooth(blot, .52, .55))
c = mix(c, [.80, .78, .72], smooth(blot2, .6, .63))
c = c * (.75 + .3 * weave[..., None])
save("fabric", c, weave * .15 + fold * 1.2, .92 + .05 * weave, 4)
