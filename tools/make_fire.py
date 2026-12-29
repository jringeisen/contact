"""Simulates explosions, fire and smoke, and draws them into the sheets in textures/fire/.

    python tools/make_fire.py [blast dust flame puff] [--draft] [--out FOLDER]

Needs numpy, scipy, numba and Pillow. Each one is a small 3D gas simulation (heat rises, burning
gas swells, soot stays) seen from the side. No picture from anywhere else goes in.

A sheet is 8 x 8 moments, left to right and top to bottom. In each pixel:
red = how much light from straight above reaches the smoke there, green = the same for light
from the right, blue = square root of how brightly it glows, alpha = how much it hides.
scripts/view/fire.gdshaderinc turns that into colours, lit by the level.
"""
import argparse
import os
import sys
import time

import numpy as np
from numba import njit, prange
from PIL import Image
from scipy import fft
from scipy.ndimage import gaussian_filter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CELLS = 8  # moments along each side of a sheet


@njit(parallel=True, fastmath=True, cache=True)
def carry(f, u, v, w, dt, out):
    """Moves a field along with the gas (x to the right, y up, z towards the viewer)."""
    nx, ny, nz = f.shape
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                x = min(max(i - dt * u[i, j, k], 0.0), nx - 1.001)
                y = min(max(j - dt * v[i, j, k], 0.0), ny - 1.001)
                z = min(max(k - dt * w[i, j, k], 0.0), nz - 1.001)
                a, b, c = int(x), int(y), int(z)
                p, q, r = x - a, y - b, z - c
                out[i, j, k] = (
                    (1 - p) * ((1 - q) * ((1 - r) * f[a, b, c] + r * f[a, b, c + 1]) + q * ((1 - r) * f[a, b + 1, c] + r * f[a, b + 1, c + 1]))
                    + p * ((1 - q) * ((1 - r) * f[a + 1, b, c] + r * f[a + 1, b, c + 1]) + q * ((1 - r) * f[a + 1, b + 1, c] + r * f[a + 1, b + 1, c + 1])))


@njit(parallel=True, fastmath=True, cache=True)
def sharpen(f, there, back, u, v, w, dt, out):
    """MacCormack's correction: takes back half of what carrying blurred, within the old values."""
    nx, ny, nz = f.shape
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                a = min(max(int(i - dt * u[i, j, k]), 0), nx - 2)
                b = min(max(int(j - dt * v[i, j, k]), 0), ny - 2)
                c = min(max(int(k - dt * w[i, j, k]), 0), nz - 2)
                lo = hi = f[a, b, c]
                for p in range(2):
                    for q in range(2):
                        for r in range(2):
                            e = f[a + p, b + q, c + r]
                            lo = min(lo, e)
                            hi = max(hi, e)
                out[i, j, k] = min(max(there[i, j, k] + 0.5 * (f[i, j, k] - back[i, j, k]), lo), hi)


@njit(parallel=True, fastmath=True, cache=True)
def swirl(u, v, w, much, dt):
    """Vorticity confinement: gives small eddies back the strength the grid takes from them."""
    nx, ny, nz = u.shape
    cx, cy, cz, m = np.zeros_like(u), np.zeros_like(u), np.zeros_like(u), np.zeros_like(u)
    for i in prange(1, nx - 1):
        for j in range(1, ny - 1):
            for k in range(1, nz - 1):
                cx[i, j, k] = (w[i, j + 1, k] - w[i, j - 1, k] - v[i, j, k + 1] + v[i, j, k - 1]) * 0.5
                cy[i, j, k] = (u[i, j, k + 1] - u[i, j, k - 1] - w[i + 1, j, k] + w[i - 1, j, k]) * 0.5
                cz[i, j, k] = (v[i + 1, j, k] - v[i - 1, j, k] - u[i, j + 1, k] + u[i, j - 1, k]) * 0.5
                m[i, j, k] = np.sqrt(cx[i, j, k] ** 2 + cy[i, j, k] ** 2 + cz[i, j, k] ** 2)
    for i in prange(2, nx - 2):
        for j in range(2, ny - 2):
            for k in range(2, nz - 2):
                a = m[i + 1, j, k] - m[i - 1, j, k]
                b = m[i, j + 1, k] - m[i, j - 1, k]
                c = m[i, j, k + 1] - m[i, j, k - 1]
                n = much * dt / (np.sqrt(a * a + b * b + c * c) + 1e-4)
                u[i, j, k] += n * (b * cz[i, j, k] - c * cy[i, j, k])
                v[i, j, k] += n * (c * cx[i, j, k] - a * cz[i, j, k])
                w[i, j, k] += n * (a * cy[i, j, k] - b * cx[i, j, k])


def lumps(shape, rng, size):
    """Smooth random numbers around 0, about 1 in spread, with lumps `size` cells across."""
    n = fft.rfftn(rng.standard_normal(shape, dtype=np.float32), workers=-1)
    kx, ky, kz = np.meshgrid(fft.fftfreq(shape[0]), fft.fftfreq(shape[1]), fft.rfftfreq(shape[2]), indexing="ij", sparse=True)
    k = np.sqrt(kx ** 2 + ky ** 2 + kz ** 2) * size
    n *= np.exp(-k * 1.6) * (k > 0)
    out = fft.irfftn(n, shape, workers=-1).astype(np.float32)
    return out / out.std()


class Gas:
    def __init__(self, shape, seed):
        self.shape = shape
        self.rng = np.random.default_rng(seed)
        self.u, self.v, self.w, self.heat, self.soot, self.fuel = (np.zeros(shape, np.float32) for _ in range(6))
        kx, ky, kz = np.meshgrid(fft.fftfreq(shape[0]) * 2 * np.pi, fft.fftfreq(shape[1]) * 2 * np.pi, fft.rfftfreq(shape[2]) * 2 * np.pi, indexing="ij", sparse=True)
        self.k = [np.sin(a).astype(np.float32) for a in (kx, ky, kz)]
        kk = self.k[0] ** 2 + self.k[1] ** 2 + self.k[2] ** 2
        kk[kk < 1e-9] = np.inf
        self.over = (1 / kk).astype(np.float32)
        x, y, z = np.ogrid[:shape[0], :shape[1], :shape[2]]
        self.x, self.y, self.z = x - (shape[0] - 1) / 2, y, z - (shape[2] - 1) / 2
        # Dies away towards the edges, where the simulation would otherwise come back in on the far side.
        edge = np.minimum(np.minimum(x, shape[0] - 1 - x), np.minimum(z, shape[2] - 1 - z))
        self.rim = np.clip(np.minimum(edge, shape[1] - 1 - y) / 6.0, 0, 1).astype(np.float32)

    def stir(self, much, sizes, where):
        """Pushes the gas about at random, in lumps of a few sizes: the churning too fine to come out of the big flow."""
        if not hasattr(self, "churn"):
            self.churn = [[lumps(self.shape, self.rng, a) for _ in range(3)] for a in sizes]
        for level, (one, a) in enumerate(zip(self.churn, sizes)):
            hop = [int(h) for h in self.rng.integers(0, self.shape[0], 3)]  # the same lumps, elsewhere each time
            for f, push in zip((self.u, self.v, self.w), one):
                f += np.roll(push, hop, (0, 1, 2)) * where * (much * (a / sizes[0]) ** .5)

    def settle(self, swell):
        """Makes the flow swell by just `swell` everywhere, and not go into the ground."""
        a, b, c = (fft.rfftn(f, workers=-1) for f in (self.u, self.v, self.w))
        s = fft.rfftn(swell, workers=-1)
        kx, ky, kz = self.k
        p = (kx * a + ky * b + kz * c + 1j * s) * self.over
        self.u = fft.irfftn(a - kx * p, self.shape, workers=-1).astype(np.float32)
        self.v = fft.irfftn(b - ky * p, self.shape, workers=-1).astype(np.float32)
        self.w = fft.irfftn(c - kz * p, self.shape, workers=-1).astype(np.float32)

    def step(self, dt, rise=0.0, sink=0.0, burn=0.0, swell=0.0, soot=0.0, cool=0.0, cool4=0.0, thin=0.0, eddies=0.0, slow=0.0, ground=0):
        new = []
        for f, sharp in ((self.u, 0), (self.v, 0), (self.w, 0), (self.heat, 1), (self.soot, 1), (self.fuel, 1)):
            there = np.empty_like(f)
            carry(f, self.u, self.v, self.w, dt, there)
            if sharp and f.any():
                back, out = np.empty_like(f), np.empty_like(f)
                carry(there, self.u, self.v, self.w, -dt, back)
                sharpen(f, there, back, self.u, self.v, self.w, dt, out)
                there = out
            new.append(there)
        self.u, self.v, self.w, self.heat, self.soot, self.fuel = new
        burnt = np.minimum(self.fuel, burn * dt * np.clip(self.heat * 3, 0, 1) * (0.15 + self.fuel))
        self.fuel -= burnt
        self.heat += burnt * 3.0
        self.soot += burnt * soot
        self.heat /= (1 + 3 * cool4 * dt * self.heat ** 3) ** (1 / 3)  # radiates with the fourth power
        self.heat *= np.exp(-cool * dt)
        self.soot *= np.exp(-thin * dt)
        self.v += dt * (rise * self.heat - sink * self.soot)
        if eddies:
            swirl(self.u, self.v, self.w, eddies, dt)
        keep = self.rim * np.exp(-slow * dt)
        for f in (self.u, self.v, self.w, self.heat, self.soot, self.fuel):
            f *= keep if f is self.u or f is self.v or f is self.w else self.rim
        for _ in range(2 if ground else 1):
            if ground:
                self.v[:, :ground] = np.maximum(self.v[:, :ground], 0)
            self.settle(burnt / dt * swell)

    def look(self, thick, bright, size, glow_at=0.25):
        """The picture from +z: light from above, light from the right, glow, and how much it hides."""
        s = np.maximum(self.soot, 0) * thick
        # The flame itself hides a little of what is behind it.
        hot = np.clip((self.heat - glow_at) / (1 - glow_at), 0, 1.6)
        s = s + hot * thick * 0.10
        above = np.exp(-(np.cumsum(s[:, ::-1], axis=1)[:, ::-1] - s * 0.5) * 0.35)
        right = np.exp(-(np.cumsum(s[::-1], axis=0)[::-1] - s * 0.5) * 0.35)
        deep = np.cumsum(s[:, :, ::-1], axis=2)[:, :, ::-1]
        reach = np.exp(-(deep - s))
        share = reach * (1 - np.exp(-s))
        a = share.sum(2)
        red, green = (share * above).sum(2), (share * right).sum(2)
        glow = (reach * hot ** 3).sum(2) * bright
        out = []
        for f in (red, green, glow, a):
            im = Image.fromarray(f.T[::-1].astype(np.float32))
            out.append(np.asarray(im.resize(size, Image.BICUBIC)).clip(0, None))
        return out


def blast(k, seed=3):
    """A charge going off on the ground: fire that rolls up and turns into dark smoke."""
    n = int(160 * k)
    g = Gas((n, n, n), seed)
    r = np.sqrt(g.x ** 2 + (g.y - n * .10) ** 2 + g.z ** 2)
    rough = lumps(g.shape, g.rng, n * .11) * n * .024 + lumps(g.shape, g.rng, n * .04) * n * .010
    ball = np.clip((n * .085 + rough - r) / 2, 0, 1) * (g.y > n * .03)
    g.fuel += ball * 1.5
    g.heat += ball * 1.2
    g.soot += ball * .25
    out = n * 2.6
    way = np.maximum(r, 1)
    jets = np.clip(1 + .75 * lumps(g.shape, g.rng, n * .09), 0, 3)
    push = np.exp(-(r / (n * .14)) ** 2) * jets * out
    g.u += push * g.x / way
    g.v += push * np.maximum((g.y - n * .05) / way, 0) * 1.25
    g.w += push * g.z / way
    for i in range(64):
        t = i / 63
        # Frames are close together at first, when everything happens.
        span = .010 + .040 * t
        steps = 2 if i < 24 else 1
        for _ in range(steps):
            body = np.clip((g.soot + g.fuel + g.heat) * 2, 0, 1)
            g.stir(n * (.55 * np.exp(-i / 9) + .035), (n * .10, n * .05, n * .025), body)
            g.step(span / steps, rise=n * 5.0 * np.exp(-i / 16), sink=n * .10, burn=16, swell=2.7, soot=1.5, cool=1.1, cool4=2.2, thin=.22, eddies=n * .12, slow=2.6 if i < 16 else 1.1, ground=int(n * .03))
        yield g, dict(thick=.22 * 1.0 / k, bright=.045 / k)


def dust(k, seed=8):
    """Earth and dust thrown up in a fan, which then hangs. No fire in it."""
    n = int(160 * k)
    g = Gas((n, n, n), seed)
    r = np.sqrt(g.x ** 2 + (g.y - n * .05) ** 2 + g.z ** 2)
    ball = np.clip((n * .085 + lumps(g.shape, g.rng, n * .05) * n * .022 - r) / 2, 0, 1) * (g.y > n * .03)
    g.soot += ball * 5.0
    way = np.maximum(r, 1)
    jets = np.clip(.8 + 1.1 * lumps(g.shape, g.rng, n * .06), 0, 4)
    push = np.exp(-(r / (n * .12)) ** 2) * jets * n * 16
    g.u += push * g.x / way * 1.1
    g.v += push * np.maximum(g.y / way, .15) * .9
    g.w += push * g.z / way * 1.1
    for i in range(64):
        span = .012 + .034 * i / 63
        flat = (g.x ** 2 + g.z ** 2) / (n * .17) ** 2 + (g.y / (n * .09)) ** 2
        swell = np.exp(-flat).astype(np.float32) * (130 * np.exp(-i / 3.5))
        g.stir(n * (2.4 * np.exp(-i / 6) + .06), (n * .10, n * .05, n * .025), np.clip(g.soot * 3, 0, 1))
        g.settle(swell)
        g.step(span, sink=n * .55, thin=.6, eddies=n * .12, slow=2.2, ground=int(n * .03))
        yield g, dict(thick=.30 / k, bright=0)


def flame(k, seed=5):
    """A fire that burns on. The last quarter fades into the start, so that it repeats."""
    n = int(112 * k)
    g = Gas((n, n * 2, n), seed)
    r = np.sqrt(g.x ** 2 + g.z ** 2)
    bed = np.exp(-(r / (n * .15)) ** 4) * np.exp(-((g.y - n * .10) / (n * .035)) ** 2)
    way = lumps((n, n, 64), g.rng, 14)
    for i in range(40 + 80):
        for h in range(2):
            spots = np.clip(.75 + .9 * way[:, :, (i * 2 + h) % 64][:, None, :], 0, 2.2)
            g.fuel = np.maximum(g.fuel, (bed * spots).astype(np.float32) * .9)
            g.heat = np.maximum(g.heat, (bed * spots).astype(np.float32) * .7)
            g.step(.0125, rise=n * 11.0, burn=7, swell=1.2, soot=.05, cool=2.2, cool4=4.0, thin=2.5, eddies=n * .10, slow=.5)
        if i >= 40:
            yield g, dict(thick=.10 / k, bright=.045 / k, glow_at=.12)


def puff(k, seed=12):
    """One ball of smoke that rolls outwards, for trails, columns and muzzles."""
    n = int(144 * k)
    g = Gas((n, n, n), seed)
    r = np.sqrt(g.x ** 2 + (g.y - n * .42) ** 2 + g.z ** 2)
    ball = np.clip((n * .13 + lumps(g.shape, g.rng, n * .08) * n * .030 - r) / 3, 0, 1)
    g.soot += ball * 1.6
    g.heat += ball * .8
    stir = [lumps(g.shape, g.rng, n * .12) * np.exp(-(r / (n * .22)) ** 2) * n * .55 for _ in range(3)]
    g.u += stir[0]
    g.v += stir[1]
    g.w += stir[2]
    for i in range(64):
        swell = np.exp(-(r / (n * .16)) ** 2).astype(np.float32) * (10 * np.exp(-i / 7.0))
        g.settle(swell)
        g.step(.03, rise=n * .35, thin=.25, cool=1.5, eddies=n * .05, slow=.5)
        yield g, dict(thick=.20 / k, bright=0)


KINDS = {"blast": (blast, (256, 256)), "dust": (dust, (256, 256)), "flame": (flame, (128, 256)), "puff": (puff, (128, 128))}


def make(kind, k, out):
    run, size = KINDS[kind]
    began = time.time()
    shots = [g.look(size=size, **how) for g, how in run(k)]
    if kind == "flame":  # 80 moments become 64 that go round
        extra = len(shots) - 64
        for i in range(extra):
            m = (i + .5) / extra
            shots[i] = [a * m + b * (1 - m) for a, b in zip(shots[i], shots[64 + i])]
        shots = shots[:64]
    sheet = np.zeros((size[1] * CELLS, size[0] * CELLS, 4), np.float32)
    for i, (red, green, glow, a) in enumerate(shots):
        y, x = i // CELLS * size[1], i % CELLS * size[0]
        # Nothing may touch the edge of its square, or it shows in the next one.
        rows = np.minimum(np.arange(size[1]), np.arange(size[1])[::-1])
        cols = np.minimum(np.arange(size[0]), np.arange(size[0])[::-1])
        rim = np.clip(np.minimum(rows[:, None], cols[None]) / 8 - .25, 0, 1)
        bright = 1 - np.exp(-glow)  # evens out the brightest, so that shapes stay visible in the fire
        # The light carries on past the edge of the smoke. A jump there would show as steps once the sheet is compressed.
        light = []
        for f in (red, green):
            wide = (gaussian_filter(f, 6) + 8e-6) / (gaussian_filter(a, 6) + 1e-5)
            solid = np.clip(a * 4, 0, 1)
            light.append(f / np.maximum(a, 1e-3) * solid + wide * (1 - solid))
        cell = np.stack([*light, np.sqrt(bright * rim), np.clip(a, 0, 1) * rim], -1)
        sheet[y:y + size[1], x:x + size[0]] = cell
    os.makedirs(out, exist_ok=True)
    Image.fromarray((sheet.clip(0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(out, kind + ".png"), optimize=True)
    print(f"{kind}: {time.time() - began:.0f} s", flush=True)


if __name__ == "__main__":
    ask = argparse.ArgumentParser()
    ask.add_argument("kinds", nargs="*")
    ask.add_argument("--draft", action="store_true", help="half the detail each way, in seconds")
    ask.add_argument("--out", default=os.path.join(ROOT, "textures", "fire"))
    want = ask.parse_args()
    for kind in want.kinds or KINDS:
        if kind not in KINDS:
            sys.exit(f"no such kind: {kind}")
        make(kind, .5 if want.draft else 1.0, want.out)
