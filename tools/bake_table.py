"""Bakes 666-godot/art/table/table_lit.jpg from the table texture and the lamp light.

The game used to draw the table as two layers every frame (the wood darkened by a
modulate, plus an additive lamp light). One pre-baked image looks the same and costs a
single opaque draw, which matters on weak integrated GPUs in the browser.

Run from the repository root:  python3 tools/bake_table.py   (needs Pillow)
"""
from PIL import Image, ImageChops

ART = "666-godot/art"
SCALE = 1.5                      # bake at 1920x1080 so fullscreen stays sharp
W, H = int(1280 * SCALE), int(720 * SCALE)
TINT = (0.42, 0.34, 0.34)         # the old TextureRect.modulate of the table
LAMP_RECT = (90, -330, 1100)      # x, y, size of the old lamp in 1280x720 coordinates
LAMP_TINT = (1.0, 0.5, 0.36)
LAMP_ALPHA = 0.30

wood = Image.open(f"{ART}/table/table.jpg").convert("RGB").crop((0, 0, 1280, 720)).resize((W, H), Image.LANCZOS)
wood = Image.merge("RGB", [ch.point(lambda v, k=k: v * k) for ch, k in zip(wood.split(), TINT)])

x, y, size = LAMP_RECT
light = Image.open(f"{ART}/fx/spot.png").convert("RGBA").resize((int(size * SCALE),) * 2, Image.LANCZOS).split()[3]
mask = Image.new("L", (W, H), 0)
mask.paste(light, (int(x * SCALE), int(y * SCALE)))
lamp = Image.merge("RGB", [mask.point(lambda v, k=k: v * k * LAMP_ALPHA) for k in LAMP_TINT])

ImageChops.add(wood, lamp).save(f"{ART}/table/table_lit.jpg", quality=88)
print("saved", f"{ART}/table/table_lit.jpg")
