"""Works out the small waves on flood water, a picture of slopes that repeats: textures/water_normal.png.
Run: python3 tools/make_water.py   (needs numpy and pillow)   Then: godot --headless --import"""
import os

import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(11)
f = np.fft.fftfreq(N) * N
fx, fy = np.meshgrid(f, f)
k = np.hypot(fx, fy)
k[0, 0] = 1
power = np.exp(-(k / 34) ** 2) * (1 - np.exp(-(k / 5) ** 2)) / k ** .9  # neither swell nor hiss
high = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * power).real
high /= high.std()
dx = np.roll(high, -1, 1) - np.roll(high, 1, 1)
dy = np.roll(high, -1, 0) - np.roll(high, 1, 0)
s = 1.0 / np.hypot(dx, dy).std() / 3.2
n = np.stack([-dx * s, -dy * s, np.ones_like(high)], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures", "water_normal.png")
Image.fromarray(((n * .5 + .5) * 255).round().astype(np.uint8)).save(out)
