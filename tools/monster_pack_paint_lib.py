"""Shared painting helpers for the monster pack sprite sheets.

Every pack monster ships a 320x320 sheet: 80x80 frames in a 4x4 grid.
Row 0 = idle (4f), row 1 = walk (4f), row 2 = attack (4f), row 3 = special (3f).
All creatures face RIGHT (AnimatedSprite2D flip_h mirrors for left).
Style matches the existing briar_beetle sheet: dark outlines, shaded fills,
glow accents, soft ground shadow.
"""

from PIL import Image, ImageDraw

FRAME = 80
COLS = 4
ROWS = 4

OUTLINE = (16, 13, 11, 255)
OUTLINE_SOFT = (16, 13, 11, 200)
SHADOW = (0, 0, 0, 55)
WHITE = (240, 238, 230, 255)

# Status palette used across the roster for readability.
FIRE = (232, 96, 40, 255)
FIRE_BRIGHT = (255, 176, 64, 255)
FIRE_HOT = (255, 236, 160, 255)
FIRE_DARK = (120, 34, 24, 255)
VENOM = (122, 196, 58, 255)
VENOM_BRIGHT = (190, 240, 110, 255)
VENOM_DARK = (58, 108, 34, 255)
ICE = (150, 214, 245, 255)
ICE_BRIGHT = (226, 248, 255, 255)
ICE_DARK = (86, 138, 190, 255)
SPARK = (255, 230, 120, 255)
SPARK_BRIGHT = (255, 255, 220, 255)
SPARK_DARK = (150, 120, 30, 255)
SHADE = (110, 80, 150, 255)
SHADE_BRIGHT = (190, 160, 235, 255)
SHADE_DARK = (55, 38, 78, 255)
BONE = (226, 219, 196, 255)
BONE_DARK = (168, 158, 136, 255)
STEEL = (168, 176, 188, 255)
STEEL_DARK = (108, 114, 126, 255)
STEEL_BRIGHT = (222, 228, 238, 255)
WOOD = (122, 84, 48, 255)
WOOD_DARK = (74, 50, 28, 255)
LEAF = (96, 160, 66, 255)
LEAF_DARK = (52, 100, 38, 255)
MUD = (118, 92, 62, 255)
MUD_DARK = (78, 58, 38, 255)
MUD_BRIGHT = (158, 128, 92, 255)
STONE = (138, 136, 130, 255)
STONE_DARK = (92, 90, 86, 255)
STONE_BRIGHT = (186, 184, 176, 255)
SAND = (216, 186, 128, 255)
SAND_DARK = (158, 126, 78, 255)
SAND_BRIGHT = (244, 222, 168, 255)
BLOOD = (196, 60, 52, 255)
BLOOD_DARK = (120, 32, 30, 255)
SKY = (120, 168, 220, 255)
TOAD = (150, 190, 110, 255)
TOAD_DARK = (96, 130, 66, 255)
TOAD_BELLY = (222, 226, 168, 255)


def new_sheet():
    return Image.new("RGBA", (FRAME * COLS, FRAME * ROWS), (0, 0, 0, 0))


def frame_draw(sheet, row, col):
    img = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    return img, d


def blit(sheet, img, row, col):
    sheet.paste(img, (col * FRAME, row * FRAME))


def shadow(d, cx, cy=70, rx=18, ry=5, alpha=SHADOW):
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=alpha)


def E(d, cx, cy, rx, ry, fill, outline=True, width=2):
    if rx <= 0 or ry <= 0:
        return
    box = [cx - rx, cy - ry, cx + rx, cy + ry]
    if outline:
        d.ellipse([box[0] - 1, box[1] - 1, box[2] + 1, box[3] + 1], fill=OUTLINE)
    d.ellipse(box, fill=fill)


def L(d, pts, width, color, outline=True):
    """Thick polyline with a 1px dark outline; pts = [(x, y), ...]."""
    if len(pts) < 2:
        return
    if outline:
        d.line(pts, fill=OUTLINE, width=width + 2, joint="curve")
        for x, y in (pts[0], pts[-1]):
            d.ellipse([x - width / 2 - 1, y - width / 2 - 1, x + width / 2 + 1, y + width / 2 + 1], fill=OUTLINE)
    d.line(pts, fill=color, width=width, joint="curve")
    for x, y in (pts[0], pts[-1]):
        d.ellipse([x - width / 2, y - width / 2, x + width / 2, y + width / 2], fill=color)


def T(d, pts, fill, outline=True):
    if outline:
        d.polygon(pts, outline=OUTLINE)
    d.polygon(pts, fill=fill)
    if outline:
        d.line(pts + [pts[0]], fill=OUTLINE, width=1)


def eye(d, cx, cy, r=3, color=(255, 200, 60, 255), hot=(255, 245, 200, 255)):
    d.ellipse([cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1], fill=OUTLINE)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=color)
    d.ellipse([cx - 1, cy - r + 1, cx + 1, cy], fill=hot)


def mouth(d, cx, cy, rx, ry, inner=(70, 26, 26, 255)):
    E(d, cx, cy, rx, ry, inner)


def glow_dots(d, pts, color, r=1):
    for x, y in pts:
        d.ellipse([x - r, y - r, x + r, y + r], fill=color)


def duotone_body(d, cx, cy, rx, ry, light, dark, outline=True, highlight=None):
    """Ellipse with a darker lower half and optional top-left highlight."""
    E(d, cx, cy, rx, ry, dark, outline=outline)
    E(d, cx, cy - ry * 0.28, rx * 0.86, ry * 0.66, light, outline=False)
    if highlight:
        d.ellipse([cx - rx * 0.5, cy - ry * 0.72, cx - rx * 0.1, cy - ry * 0.34], fill=highlight)


def spike_row(d, base_y, x0, x1, count, h, color, lean=0):
    """Row of thorn triangles between x0..x1 pointing up (or leaning)."""
    if count < 2:
        return
    step = (x1 - x0) / (count - 1)
    for i in range(count):
        x = x0 + i * step
        T(d, [(x - 3, base_y), (x + 3, base_y), (x + lean, base_y - h)], color)


def write_frames_tres(path, sheet_path, rows):
    """rows: dict animation -> (frame_count, row_index). Emits a Godot4 SpriteFrames .tres."""
    subs = []
    entries = []
    for anim, (count, row) in rows.items():
        atlas_ids = []
        for i in range(count):
            sid = "Atlas_%s_%d" % (anim, i)
            x = i * FRAME
            y = row * FRAME
            subs.append("[sub_resource type=\"AtlasTexture\" id=\"%s\"]\natlas = ExtResource(\"1_sheet\")\nregion = Rect2(%d, %d, %d, %d)\n" % (sid, x, y, FRAME, FRAME))
            atlas_ids.append(sid)
        entry = "{\n\"frames\": [" + ", ".join("SubResource(\"%s\")" % sid for sid in atlas_ids) + "],\n\"loop\": true,\n\"name\": &\"%s\",\n\"speed\": 8.0\n}" % anim
        entries.append(entry)
    load_steps = 1 + len(subs) + 1
    out = ["[gd_resource type=\"SpriteFrames\" load_steps=%d format=3]" % load_steps, "",
           "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1_sheet\"]" % sheet_path, ""]
    out.extend(subs)
    out.append("[resource]")
    out.append("animations = [" + ", ".join(entries) + "]")
    with open(path, "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def finish_sheet(sheet, out_png, out_tres, sheet_res_path):
    sheet.save(out_png)
    write_frames_tres(out_tres, sheet_res_path, {
        "idle": (4, 0), "walk": (4, 1), "attack": (4, 2), "special": (3, 3),
    })
