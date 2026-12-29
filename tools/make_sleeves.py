"""Cuts the cloth of a player's own sleeves from the soldiers' uniforms: textures/sleeve_us.png and sleeve_russia.png.

    python3.13 tools/make_sleeves.py <swat_operator_4k.glb> <fsb_operator.glb>      (needs what make_operator.py needs)
"""
import io, pathlib, sys
import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from make_operator import File, OUT, SOLDIERS

# The part of each picture that is nothing but cloth, in thousandths: left, top and size.
CUTS = {"us": ("Body", 160, 690, 225), "russia": ("uniform", 749, 75, 113)}
SIZE, BLEND = 512, 64  # pixels, and how many of them fade into the other side so that it repeats

for (side, (name, x, y, wide)), path in zip(CUTS.items(), sys.argv[1:]):
    f = File(path)
    look = next(m for m in f.doc["materials"] if m["name"].startswith(name))
    im = Image.open(io.BytesIO(f.picture(look["pbrMetallicRoughness"]["baseColorTexture"]["index"]))).convert("RGB")
    k = im.width / 1000
    all_ = SIZE + BLEND
    a = np.asarray(im.crop([int(v * k) for v in (x, y, x + wide, y + wide)]).resize((all_, all_), Image.LANCZOS)).astype(float)
    for _ in range(2):
        t = np.linspace(0, 1, BLEND)[:, None, None]
        a[:BLEND] = a[:BLEND] * t + a[SIZE:] * (1 - t)
        a = a[:SIZE].transpose(1, 0, 2)
    a = np.minimum(a * SOLDIERS[f"operator_{side}"].get("bright", 1), 255)
    Image.fromarray(a.astype(np.uint8)).save(OUT.parent / "textures" / f"sleeve_{side}.png", optimize=True)
