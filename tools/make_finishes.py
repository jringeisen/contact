"""Draws the patterns that money buys (original): camouflage for guns and helmet covers, and the
prints of masks and shoulder patches. Run: python3 tools/make_finishes.py, then import."""
import os
import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "textures", "finishes")
os.makedirs(OUT, exist_ok=True)
N = 512


def noise(seed, wide, tall=None, n=N):
    """Smooth noise that repeats, with blobs about `wide` by `tall` pixels, spread evenly over 0..1."""
    rng = np.random.default_rng(seed)
    fy, fx = np.meshgrid(np.fft.fftfreq(n), np.fft.fftfreq(n), indexing="ij")
    keep = np.exp(-((fx * wide) ** 2 + (fy * (tall or wide)) ** 2) * 6)
    x = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * keep).real
    rank = np.empty(n * n)
    rank[x.ravel().argsort()] = np.linspace(0, 1, n * n)
    return rank.reshape(n, n)


def layers(base, *over):
    out = np.empty((*over[0][0].shape, 3), np.uint8)
    out[:] = base
    for where, color in over:
        out[where] = color
    return Image.fromarray(out)


def save(name, image):
    image.save(os.path.join(OUT, name + ".png"))
    print(name)


rough = lambda s: noise(s, 14) * .10  # ragged edges
save("woodland", layers((86, 88, 52), (noise(1, 120, 80) + rough(11) > .66, (44, 60, 36)), (noise(2, 100, 60) + rough(12) > .74, (84, 62, 42)), (noise(3, 70, 34) + rough(13) > .86, (22, 23, 20))))
small = [noise(s, w, h, 64) + noise(s + 9, 2.5, None, 64) * .30 for s, w, h in ((4, 14, 9), (5, 11, 7), (6, 8, 5))]
save("digital", layers((112, 116, 117), (small[0] > .74, (80, 85, 88)), (small[1] > .88, (50, 54, 58)), (small[2] > 1.05, (30, 33, 36))).resize((N, N), Image.NEAREST))
save("tiger", layers((104, 102, 62), (noise(7, 170, 44) + rough(17) > .70, (92, 72, 46)), (noise(8, 190, 34) + rough(18) > .62, (24, 25, 21))))

S = 1024  # drawn large and made smaller, for smooth edges


def drawn(back):
    im = Image.new("RGB", (S, S), back)
    return im, ImageDraw.Draw(im)


def finish(name, im):
    save(name, im.resize((256, 256), Image.LANCZOS))


BONE, DARK = (160, 154, 138), (23, 24, 26)
im, d = drawn(DARK)  # the lower half of a skull: cheekbones, nose, two rows of teeth and a jaw
d.polygon([(120, 60), (400, 150), (430, 330), (250, 400), (110, 260)], fill=BONE)
d.polygon([(904, 60), (624, 150), (594, 330), (774, 400), (914, 260)], fill=BONE)
d.polygon([(512, 60), (455, 235), (500, 215), (512, 160), (524, 215), (569, 235)], fill=BONE)
for row, (y, h) in enumerate(((430, 150), (600, 140))):
    for i in range(-4, 5):
        w = 66 - abs(i) * 5
        x = 512 + i * 74
        lift = abs(i) ** 2 * 3 * (-1 if row == 0 else -1.6)
        d.rounded_rectangle([x - w / 2, y + lift, x + w / 2, y + h + lift - abs(i) * 8], 22, fill=BONE)
d.polygon([(200, 720), (330, 800), (694, 800), (824, 720), (740, 930), (512, 990), (284, 930)], fill=BONE)
finish("teeth", im)


def patch(ground):
    im, d = drawn((30, 31, 28))
    d.rounded_rectangle([44, 44, 980, 980], 60, fill=ground)
    return im, d


im, d = patch((58, 66, 44))
d.polygon([(512 + r * np.sin(a), 530 - r * np.cos(a)) for i in range(10) for a, r in [(i * np.pi / 5, 390 if i % 2 == 0 else 155)]], fill=(214, 190, 116))
finish("star", im)
im, d = patch((36, 48, 74))
d.polygon([(610, 110), (300, 560), (490, 560), (400, 920), (740, 430), (540, 430)], fill=(232, 196, 70))
finish("bolt", im)
im, d = patch((22, 23, 25))
d.ellipse([230, 130, 794, 680], fill=BONE)
d.rounded_rectangle([340, 560, 684, 860], 60, fill=BONE)
for x in (390, 634):
    d.ellipse([x - 88, 350, x + 88, 530], fill=(22, 23, 25))
d.polygon([(512, 530), (468, 630), (556, 630)], fill=(22, 23, 25))
for x in (426, 512, 598):
    d.rectangle([x - 8, 710, x + 8, 860], fill=(22, 23, 25))
finish("skull", im)
