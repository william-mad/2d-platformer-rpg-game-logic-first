"""Build the RealTest2 NPC sprite sheets and portraits.

The sheets are assembled from the supplied sprite references. Human villagers
share the small MP character pack so their scale and pixel style stay coherent;
creature villagers use the matching slime, minotaur, bat, shadow, and plant art.
Every frame is trimmed and aligned to the same ground baseline before export.
"""
import os
from PIL import Image, ImageDraw

SRC = r"C:\Users\USUARIO\Downloads\D\RPG-Maker-MZ-SteamRIP.com\Project1 - Copia\img\resources random"
ROOT = r"C:\Users\USUARIO\Documents\2d-platformer-rpg-game-logic-first"
DST = os.path.join(ROOT, "images", "sprites", "characters", "realtest2_npcs")
PREVIEW = os.path.join(ROOT, "tmp", "gif_frames")
PACK = os.path.join(ROOT, "images", "sprites", "monsters", "pack")
MP = os.path.join(
    SRC,
    "mp_character_animation_asset_pack_v1.0",
    "mp_character_animation_asset_pack_v1.0",
    "Exported PNGs",
)
os.makedirs(DST, exist_ok=True)
os.makedirs(PREVIEW, exist_ok=True)


def alpha_trim(frame):
    frame = frame.convert("RGBA")
    bbox = frame.getchannel("A").getbbox()
    return frame.crop(bbox) if bbox else frame


def gif_frames(name):
    im = Image.open(os.path.join(SRC, name))
    out = []
    i = 0
    while True:
        try:
            im.seek(i)
        except EOFError:
            break
        out.append(alpha_trim(im.convert("RGBA")))
        i += 1
    return out


def sheet_cell(name, cx, cy, cw, ch):
    im = Image.open(os.path.join(SRC, name)).convert("RGBA")
    return alpha_trim(im.crop((cx, cy, cx + cw, cy + ch)))


def mp_frames(gender, character, outfit, action, count):
    letter = "F" if gender == "female" else "M"
    folder_gender = "Female" if gender == "female" else "Male"
    folder = os.path.join(MP, folder_gender, "Character %d" % character, "Clothes %d" % outfit)
    prefix = "Character%d%s_%d_%s_" % (character, letter, outfit, action)
    return [Image.open(os.path.join(folder, prefix + "%d.png" % i)).convert("RGBA") for i in range(count)]


def decorate_human(frames, prop):
    """Add one tiny, readable job cue to the existing pixel animation."""
    out = []
    for original in frames:
        frame = original.copy()
        draw = ImageDraw.Draw(frame)
        if prop == "notebook":
            draw.rectangle((41, 23, 49, 33), fill=(48, 31, 29, 255))
            draw.rectangle((42, 24, 48, 32), fill=(237, 220, 165, 255))
            draw.line((44, 26, 47, 26), fill=(117, 82, 48, 255))
            draw.line((44, 28, 47, 28), fill=(117, 82, 48, 255))
        elif prop in ("witch_hat", "wizard_hat"):
            color = (93, 54, 133, 255) if prop == "witch_hat" else (35, 73, 137, 255)
            highlight = (176, 131, 214, 255) if prop == "witch_hat" else (110, 171, 232, 255)
            draw.polygon(((28, 19), (31, 12), (36, 12), (40, 19)), fill=color)
            draw.rectangle((24, 18, 42, 20), fill=color)
            draw.line((25, 18, 40, 18), fill=highlight)
            draw.point((32, 17), fill=(255, 221, 111, 255))
            if prop == "wizard_hat":
                draw.line((47, 21, 47, 34), fill=(90, 54, 165, 255), width=2)
                draw.point((47, 20), fill=(255, 226, 117, 255))
        elif prop == "flower":
            draw.point((29, 20), fill=(244, 89, 119, 255))
            draw.point((31, 19), fill=(255, 221, 92, 255))
            draw.point((33, 20), fill=(244, 89, 119, 255))
            draw.point((31, 21), fill=(244, 89, 119, 255))
            draw.point((31, 22), fill=(69, 133, 56, 255))
        elif prop == "thief_cowl":
            draw.polygon(((24, 25), (25, 21), (29, 18), (37, 18), (41, 22), (39, 27), (36, 23), (29, 23)), fill=(41, 38, 58, 255))
            draw.rectangle((29, 22, 36, 26), fill=(125, 92, 70, 255))
            draw.polygon(((24, 29), (40, 29), (41, 35), (36, 34), (30, 36), (23, 33)), fill=(55, 48, 71, 255))
            draw.line((25, 28, 39, 28), fill=(94, 69, 108, 255))
        elif prop == "healer_satchel":
            draw.rectangle((40, 28, 48, 35), fill=(105, 70, 45, 255))
            draw.rectangle((41, 29, 47, 34), fill=(226, 222, 184, 255))
            draw.rectangle((43, 30, 45, 33), fill=(181, 58, 63, 255))
            draw.rectangle((42, 31, 46, 32), fill=(181, 58, 63, 255))
        elif prop == "star_cap":
            draw.polygon(((25, 21), (29, 17), (37, 17), (41, 21)), fill=(39, 56, 104, 255))
            draw.line((24, 21, 42, 21), fill=(122, 148, 204, 255))
            draw.point((45, 22), fill=(255, 226, 117, 255))
            draw.point((47, 25), fill=(226, 237, 255, 255))
        elif prop == "sword":
            draw.line((40, 29, 51, 15), fill=(218, 229, 237, 255), width=2)
            draw.line((38, 31, 43, 34), fill=(116, 73, 48, 255), width=2)
            draw.point((51, 14), fill=(255, 255, 237, 255))
        elif prop == "scout_hat":
            draw.polygon(((26, 19), (29, 15), (36, 15), (40, 19)), fill=(83, 92, 48, 255))
            draw.line((24, 19, 42, 19), fill=(123, 105, 59, 255))
            draw.rectangle((17, 23, 22, 34), fill=(115, 77, 46, 255))
        out.append(frame)
    return out


def human_actor(npc_id, gender, character, outfit, idle_n, walk_n, fight_n=0, prop=None):
    idle = mp_frames(gender, character, outfit, "idle", max(idle_n, 1))[:idle_n]
    walk = mp_frames(gender, character, outfit, "walk", walk_n)
    fight = mp_frames(gender, character, outfit, "punch", fight_n) if fight_n else None
    if prop:
        idle = decorate_human(idle, prop)
        walk = decorate_human(walk, prop)
        if fight:
            fight = decorate_human(fight, prop)
    return npc_id, idle, walk, fight


def pack_row(name, row):
    im = Image.open(os.path.join(PACK, name + ".png")).convert("RGBA")
    cell = 80
    return [im.crop((i * cell, row * cell, (i + 1) * cell, (row + 1) * cell)) for i in range(im.width // cell)]


def decorate_slime(frames, role):
    out = []
    for original in frames:
        frame = original.copy()
        draw = ImageDraw.Draw(frame)
        if role == "chef":
            draw.rectangle((12, 16, 19, 19), fill=(241, 239, 225, 255))
            draw.rectangle((14, 12, 17, 17), fill=(255, 253, 238, 255))
            draw.point((15, 13), fill=(255, 255, 255, 255))
        elif role == "key":
            draw.rectangle((14, 11, 20, 12), fill=(167, 119, 50, 255))
            draw.rectangle((14, 11, 15, 15), fill=(214, 180, 89, 255))
            draw.rectangle((19, 11, 20, 15), fill=(214, 180, 89, 255))
            draw.rectangle((16, 16, 18, 19), fill=(167, 119, 50, 255))
            draw.line((17, 18, 17, 21), fill=(214, 180, 89, 255))
        out.append(frame)
    return out


def minotaur_frames(y, count):
    """Read the large minotaur atlas as 32px character cells (3-cell stride)."""
    im = Image.open(os.path.join(SRC, "Minotaur - Sprite Sheet.png")).convert("RGBA")
    out = []
    for i in range(count):
        x = 32 + i * 96
        # The body occupies the first 32px tile; the adjacent tile is its axe.
        out.append(alpha_trim(im.crop((x, y, x + 32, y + 32))))
    return out


def _rect(x, y, width, height, color):
    return '<rect x="%d" y="%d" width="%d" height="%d" fill="%s"/>' % (
        x, y, width, height, color)


def cactus_frame(x, y, phase, walking=False):
    """A tiny stepped cactus cowboy, drawn as crisp vector pixels."""
    p = []
    p.append('<g transform="translate(%d,%d)">' % (x, y))
    p.append('<ellipse cx="48" cy="90" rx="23" ry="4" fill="#0c1216" opacity="0.72"/>')

    # Cactus arms sit behind the trunk and change pose during the walk row.
    arm_bob = (phase % 2) * 2
    p.extend([
        _rect(24, 44 + arm_bob, 15, 12, "#17442f"),
        _rect(24, 33 + arm_bob, 8, 15, "#17442f"),
        _rect(27, 36 + arm_bob, 6, 11, "#3c9851"),
        _rect(28, 46 + arm_bob, 11, 7, "#55b65b"),
        _rect(58, 48 - arm_bob, 15, 12, "#17442f"),
        _rect(66, 38 - arm_bob, 8, 15, "#17442f"),
        _rect(68, 41 - arm_bob, 5, 11, "#318c4b"),
        _rect(59, 50 - arm_bob, 11, 7, "#4daa56"),
    ])

    # Main trunk has a stepped silhouette and three green shades.
    p.extend([
        _rect(40, 21, 16, 5, "#163d2c"), _rect(35, 26, 26, 7, "#163d2c"),
        _rect(31, 33, 34, 32, "#163d2c"), _rect(35, 65, 26, 9, "#163d2c"),
        _rect(40, 74, 16, 5, "#163d2c"),
        _rect(42, 24, 12, 5, "#63c568"), _rect(38, 29, 20, 5, "#63c568"),
        _rect(35, 34, 26, 28, "#43a957"), _rect(38, 62, 20, 9, "#358b4d"),
        _rect(42, 71, 12, 5, "#287343"),
        _rect(39, 34, 4, 27, "#67c769"), _rect(44, 30, 3, 4, "#8ad66e"),
    ])

    # White spines, a stitched belt, and a face keep the silhouette readable.
    for sx, sy in [(34, 38), (32, 47), (34, 57), (61, 39), (63, 49), (60, 58), (40, 31), (55, 33)]:
        p.append(_rect(sx, sy, 2, 2, "#d6e7a0"))
    p.extend([
        _rect(46, 40, 3, 4, "#173221"), _rect(53, 40, 3, 4, "#173221"),
        _rect(48, 47, 7, 2, "#163d2c"), _rect(48, 65, 14, 4, "#64472d"),
        _rect(50, 65, 5, 4, "#d1a84d"), _rect(51, 66, 3, 2, "#f0d783"),
    ])

    # A straw hat and small pink bloom make him read as a desert local.
    p.extend([
        _rect(37, 13, 22, 7, "#674328"), _rect(41, 7, 14, 8, "#674328"),
        _rect(43, 9, 10, 5, "#d7ae62"), _rect(39, 15, 18, 4, "#e8c878"),
        _rect(29, 18, 39, 4, "#674328"), _rect(31, 18, 35, 2, "#e8c878"),
        _rect(60, 25, 3, 3, "#f08088"), _rect(63, 27, 3, 3, "#f4ce79"),
    ])

    left_step = -3 if walking and phase % 2 == 0 else 2 if walking else 0
    right_step = 3 if walking and phase % 2 == 0 else -2 if walking else 0
    left_lift = 3 if walking and phase % 2 == 0 else 0
    right_lift = 3 if walking and phase % 2 == 1 else 0
    p.extend([
        _rect(42 + left_step, 77 + left_lift, 5, 9, "#573e30"),
        _rect(39 + left_step, 83 + left_lift, 11, 5, "#392d2a"),
        _rect(52 + right_step, 77 + right_lift, 5, 9, "#573e30"),
        _rect(50 + right_step, 83 + right_lift, 11, 5, "#392d2a"),
    ])
    p.append("</g>")
    return "".join(p)


def write_cactus_pete():
    frames = []
    for row in range(2):
        for col in range(4):
            frames.append(cactus_frame(col * 96, row * 96, col, row == 1))
    sheet = '<svg xmlns="http://www.w3.org/2000/svg" width="384" height="192" viewBox="0 0 384 192" shape-rendering="crispEdges">%s</svg>' % "".join(frames)
    portrait = '<svg xmlns="http://www.w3.org/2000/svg" width="112" height="112" viewBox="0 0 112 112" shape-rendering="crispEdges"><rect width="112" height="112" fill="#17202a"/><circle cx="56" cy="56" r="49" fill="#849c42" stroke="#e2e6d5" stroke-width="2"/><circle cx="56" cy="56" r="43" fill="#1a2631"/>%s</svg>' % cactus_frame(8, 8, 0, False)
    with open(os.path.join(DST, "cactuspete.svg"), "w", encoding="utf8", newline="\n") as f:
        f.write(sheet + "\n")
    with open(os.path.join(DST, "cactuspete_portrait.svg"), "w", encoding="utf8", newline="\n") as f:
        f.write(portrait + "\n")
    with open(os.path.join(PREVIEW, "npc_cactuspete.svg"), "w", encoding="utf8", newline="\n") as f:
        f.write(sheet + "\n")


K = gif_frames("knight.gif")
YETI_IDLE = [sheet_cell("yeti.png", x, 0, 64, 64) for x in (64, 128)]
YETI_WALK = [sheet_cell("yeti.png", x, 64, 64, 64) for x in (64, 128, 192, 256, 320, 384)]
SKEL_IDLE = [sheet_cell("skeletonBase.png", x, 0, 64, 64) for x in (0, 64)]
SKEL_WALK = [sheet_cell("skeletonBase.png", x, 64, 64, 64) for x in (0, 64, 128, 192)]

def slime_row(name, row, indices):
    im = Image.open(os.path.join(SRC, "GandalfHardcore Character Asset Pack", "GandalfHardcore Slime Enemy", "Slime %s.png" % name)).convert("RGBA")
    return [im.crop((i * 32, row * 32, (i + 1) * 32, (row + 1) * 32)) for i in indices]


def recolor_armor(frames):
    result = []
    for frame in frames:
        frame = frame.copy().convert("RGBA")
        px = frame.load()
        for y in range(frame.height):
            for x in range(frame.width):
                r, g, b, a = px[x, y]
                if a == 0 or not (r > g * 1.20 and r > b * 1.18 and r - g > 28):
                    continue
                lum = int(0.30 * r + 0.59 * g + 0.11 * b)
                px[x, y] = (min(255, int(lum * 0.56 + 19)), min(255, int(lum * 0.68 + 30)), min(255, int(lum * 0.82 + 47)), a)
        result.append(frame)
    return result


HUMANS = {
    "rosa": human_actor("rosa", "female", 1, 3, 1, 5, prop="notebook"),
    "fenwick": human_actor("fenwick", "female", 2, 2, 1, 4, 3, "witch_hat"),
    "corvin": human_actor("corvin", "male", 1, 2, 1, 3, prop="scout_hat"),
    "poppy": human_actor("poppy", "female", 3, 2, 1, 6, prop="flower"),
    "lila": human_actor("lila", "female", 1, 3, 1, 3, prop="thief_cowl"),
    "mira": human_actor("mira", "female", 2, 3, 1, 4, 2, "wizard_hat"),
    "doe": human_actor("doe", "female", 2, 1, 1, 5, prop="healer_satchel"),
    "nyx": human_actor("nyx", "female", 3, 3, 1, 5, prop="star_cap"),
    "isolde": human_actor("isolde", "female", 1, 1, 1, 4, prop="sword"),
    "aldwin": human_actor("aldwin", "male", 3, 3, 1, 4, 4, "scout_hat"),
}

# Each entry is (id, idle frames, walk frames, optional fight frames, scale,
# cell width, cell height). Frame counts match the NPC scene specifications.
NPCS = [
    ("garrick", K[0:1], K[1:8], K[14:22], 1.0, 96, 83),
    ("yolanda", YETI_IDLE, YETI_WALK, None, 2.0, 106, 122),
    ("bumble", decorate_slime(slime_row("green", 0, [0, 1, 2, 3]), "chef"), decorate_slime(slime_row("green", 1, [0, 1, 2, 3]), "chef"), None, 3.0, 96, 96),
    ("grim", SKEL_IDLE, SKEL_WALK, None, 2.0, 122, 100),
    ("rosa", *HUMANS["rosa"][1:], 2.0, 128, 128),
    ("fenwick", *HUMANS["fenwick"][1:], 2.0, 128, 128),
    ("corvin", *HUMANS["corvin"][1:], 2.0, 128, 128),
    ("poppy", *HUMANS["poppy"][1:], 2.0, 128, 128),
    ("lila", *HUMANS["lila"][1:], 2.0, 128, 128),
    ("marlow", recolor_armor(K[0:1]), recolor_armor(K[1:3]), recolor_armor(K[14:16]), 1.5, 128, 128),
    ("wobbles", decorate_slime(slime_row("blue", 0, [0]), "key"), decorate_slime(slime_row("blue", 1, [0, 1, 2, 3]), "key"), None, 2.5, 80, 80),
    ("echo", pack_row("duskbat", 0), pack_row("duskbat", 1), None, 1.7, 136, 136),
    ("mira", *HUMANS["mira"][1:], 2.0, 128, 128),
    ("doe", *HUMANS["doe"][1:], 2.0, 128, 128),
    ("nyx", *HUMANS["nyx"][1:], 2.0, 128, 128),
    ("brunhild", minotaur_frames(32, 4), minotaur_frames(128, 6), None, 4.0, 136, 136),
    ("isolde", *HUMANS["isolde"][1:], 2.0, 128, 128),
    ("aldwin", *HUMANS["aldwin"][1:], 2.0, 128, 128),
    ("shade", pack_row("gloomshade", 0)[:1], pack_row("gloomshade", 1), None, 1.6, 128, 128),
]


def normalize(frames, cell_w, cell_h, scale):
    out = []
    for source in frames:
        frame = alpha_trim(source)
        fit_scale = min(scale, (cell_w - 6) / frame.width, (cell_h - 4) / frame.height)
        nw = max(1, round(frame.width * fit_scale))
        nh = max(1, round(frame.height * fit_scale))
        frame = frame.resize((nw, nh), Image.Resampling.NEAREST)
        canvas = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
        x = (cell_w - frame.width) // 2
        y = cell_h - frame.height - 1
        canvas.paste(frame, (x, y), frame)
        out.append(canvas)
    return out


def make_portrait(frame, color):
    canvas = Image.new("RGBA", (112, 112), (22, 27, 38, 255))
    draw = ImageDraw.Draw(canvas)
    draw.ellipse((7, 7, 105, 105), fill=(*color, 255), outline=(221, 226, 232, 255), width=2)
    draw.ellipse((13, 13, 99, 99), fill=(26, 31, 43, 255))
    frame = alpha_trim(frame)
    scale = min(84 / frame.width, 84 / frame.height)
    frame = frame.resize((max(1, round(frame.width * scale)), max(1, round(frame.height * scale))), Image.Resampling.NEAREST)
    canvas.paste(frame, ((112 - frame.width) // 2, 102 - frame.height), frame)
    return canvas


ACCENTS = {
    "garrick": (166, 89, 55), "yolanda": (119, 183, 239), "bumble": (107, 184, 77),
    "grim": (166, 166, 176), "rosa": (205, 92, 110), "fenwick": (132, 89, 184),
    "cactuspete": (132, 156, 66), "corvin": (129, 147, 88), "poppy": (224, 126, 129),
    "lila": (145, 110, 170), "marlow": (104, 128, 156), "wobbles": (83, 156, 215),
    "echo": (135, 104, 194), "mira": (104, 136, 214), "doe": (133, 174, 123),
    "nyx": (124, 137, 203), "brunhild": (187, 128, 83), "isolde": (175, 95, 95),
    "aldwin": (153, 126, 83), "shade": (103, 88, 159),
}


for npc_id, idle, walk, fight, scale, cell_w, cell_h in NPCS:
    rows = [idle, walk] + ([fight] if fight else [])
    normalized = [normalize(row, cell_w, cell_h, scale) for row in rows]
    cols = max(len(row) for row in normalized)
    sheet = Image.new("RGBA", (cols * cell_w, len(normalized) * cell_h), (0, 0, 0, 0))
    for row_index, row in enumerate(normalized):
        for col_index, frame in enumerate(row):
            sheet.paste(frame, (col_index * cell_w, row_index * cell_h), frame)
    sheet.save(os.path.join(DST, "%s.png" % npc_id))

    portrait = make_portrait(idle[0], ACCENTS[npc_id])
    portrait.save(os.path.join(DST, "%s_portrait.png" % npc_id))

    preview = Image.new("RGB", (sheet.width + 8, sheet.height + 24), (24, 26, 34))
    preview.paste(sheet, (4, 4), sheet)
    ImageDraw.Draw(preview).text((6, sheet.height + 8), "%s  cell=%dx%d idle=%d walk=%d" % (
        npc_id, cell_w, cell_h, len(idle), len(walk)), fill=(140, 255, 170))
    preview.save(os.path.join(PREVIEW, "npc_%s.png" % npc_id))
    print("%-10s cell=%3dx%-3d idle=%d walk=%d fight=%s scale=%.2f" % (
        npc_id, cell_w, cell_h, len(idle), len(walk), len(fight) if fight else 0, scale))

write_cactus_pete()
print("cactuspete cell= 96x96  idle=4 walk=4 fight=0 scale=1.00")
print("ALL_SHEETS_OK")
