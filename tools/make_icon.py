"""Draws the app icon. Run: python3 tools/make_icon.py"""
import os
from PIL import Image, ImageDraw
S = 2048
im = Image.new("RGBA", (S, S))
d = ImageDraw.Draw(im)
d.rounded_rectangle((200, 200, S - 200, S - 200), 370, fill=(28, 32, 34, 255))
c = S // 2
d.ellipse((c - 520, c - 520, c + 520, c + 520), outline=(236, 238, 234, 255), width=56)
for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
    a = [c + dx * 300, c + dy * 300, c + dx * 690, c + dy * 690]
    d.line(a, fill=(236, 238, 234, 255), width=56)
d.ellipse((c - 74, c - 74, c + 74, c + 74), fill=(226, 74, 40, 255))
im.resize((1024, 1024), Image.LANCZOS).save(os.path.join(os.path.dirname(__file__), "..", "icon.png"))
