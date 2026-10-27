"""Monster pack sprite generator: 20 enemies, 320x320 sheets (80x80 frames).

Rows: 0 idle(4f) / 1 walk(4f) / 2 attack(4f) / 3 special(3f). Facing right.
Also writes SpriteFrames .tres, item defs, loot tables and a preview grid.
Usage: python tools/generate_monster_pack.py [names...]
"""

import math
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from monster_pack_paint_lib import (
    COLS, ROWS, BLOOD, BLOOD_DARK, BONE, BONE_DARK, FIRE, FIRE_BRIGHT, FIRE_DARK, FIRE_HOT,
    FRAME, ICE, ICE_BRIGHT, ICE_DARK, LEAF, LEAF_DARK, MUD, MUD_BRIGHT, MUD_DARK,
    OUTLINE, SAND, SAND_BRIGHT, SAND_DARK, SHADE, SHADE_BRIGHT, SHADE_DARK,
    SHADOW, SKY, SPARK, SPARK_BRIGHT, SPARK_DARK, STEEL, STEEL_BRIGHT, STEEL_DARK,
    STONE, STONE_BRIGHT, STONE_DARK, TOAD, TOAD_BELLY, TOAD_DARK, VENOM,
    VENOM_BRIGHT, VENOM_DARK, WOOD, WOOD_DARK, WHITE, E, L, T, blit, duotone_body,
    eye, frame_draw, finish_sheet, glow_dots, mouth, new_sheet, shadow, spike_row,
    write_frames_tres,
)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMG_DIR = os.path.join(ROOT, "images", "sprites", "monsters", "pack")
TRES_DIR = IMG_DIR
ITEM_DIR = os.path.join(ROOT, "data", "items", "monster")
LOOT_DIR = os.path.join(ROOT, "data", "loot_tables")


def base_pair(name):
    return (
        os.path.join(IMG_DIR, name + ".png"),
        os.path.join(TRES_DIR, name + "_frames.tres"),
    )


def sheet_path_res(name):
    return "res://images/sprites/monsters/pack/%s.png" % name


# ---------------------------------------------------------------- thornhound

def paint_thornhound(sheet):
    fur = (92, 62, 44, 255)
    fur_dark = (58, 38, 28, 255)
    thorn = (226, 216, 190, 255)

    def body(d, i, dx=0, dy=0, lunge=0.0, crouch=0.0, leg_phase=None):
        shadow(d, 40 + dx, 71, rx=20)
        bob = [0, 1, 0, 1][i]
        cy = 46 + dy + bob + crouch * 6
        cx = 36 + dx + lunge * 7
        # tail
        L(d, [(cx - 15, cy - 4), (cx - 22, cy - 10 + 2 * (i % 2)), (cx - 26, cy - 16 + 2 * (i % 2))], 4, fur)
        # back legs
        lp = leg_phase if leg_phase is not None else i
        back_dx = [-3, 3, -3, 3][lp % 4]
        L(d, [(cx - 9, cy + 8), (cx - 10 + back_dx, 68)], 4, fur_dark)
        L(d, [(cx + 7, cy + 8), (cx + 8 - back_dx, 68)], 4, fur_dark)
        # torso
        duotone_body(d, cx, cy, 16, 11, fur, fur_dark)
        # thorn crest
        spike_row(d, cy - 9, cx - 12, cx + 6, 4, 7, thorn)
        # neck + head
        hx = cx + 15 + lunge * 6
        hy = cy - 7 - lunge * 2
        L(d, [(cx + 10, cy - 4), (hx, hy)], 7, fur)
        duotone_body(d, hx, hy, 8, 7, fur, fur_dark)
        # snout + jaw
        snout = hx + 8 + lunge * 2
        L(d, [(hx + 3, hy + 2), (snout, hy + 3)], 4, fur)
        if lunge > 0.5:
            mouth(d, snout + 1, hy + 6, 5, 3)
            T(d, [(hx + 6, hy + 4), (hx + 10, hy + 3), (hx + 8, hy + 8)], WHITE, outline=False)
        else:
            d.line([(hx + 6, hy + 5), (snout, hy + 5)], fill=OUTLINE, width=1)
        # ear
        T(d, [(hx - 4, hy - 5), (hx + 1, hy - 6), (hx - 3, hy - 12 + (i % 2))], fur_dark)
        # front legs
        front_dx = [3, -3, 3, -3][lp % 4]
        L(d, [(hx - 3, cy + 9), (hx - 3 + front_dx + lunge * 4, 68)], 4, fur)
        eye(d, hx + 3, hy - 1, 2, (255, 176, 64, 255))

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, dx=[0, 2, 0, -2][i], leg_phase=i)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, lunge=[0.4, 1.0, 1.0, 0.6][i], leg_phase=1)
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, crouch=1.0, leg_phase=0)
        glow_dots(d, [(28 + i * 3, 62), (52 + i * 2, 66)], (255, 140, 40, 200))
        blit(sheet, img, 3, i)


# ----------------------------------------------------------------- snapvine

def paint_snapvine(sheet):
    bulb = VENOM
    bulb_dark = VENOM_DARK

    def body(d, i, reach=0.0, tongue=0.0, sway=0):
        shadow(d, 34, 71, rx=16)
        hx = 46 + reach * 14 + sway
        hy = 38 - reach * 2 + [0, 1, 0, -1][i]
        # roots mound
        duotone_body(d, 30, 66, 13, 5, MUD_BRIGHT, MUD_DARK)
        # stem
        stem_mid_x = (30 + hx) / 2 + sway * 0.5
        L(d, [(30, 64), (stem_mid_x, (64 + hy) / 2), (hx - 8, hy + 4)], 5, LEAF_DARK)
        # bulb head with jaw
        duotone_body(d, hx, hy, 9, 8, bulb, bulb_dark)
        open_jaw = max(reach, tongue)
        jaw = open_jaw * 4
        T(d, [(hx + 2, hy - 4), (hx + 12 + reach * 3, hy - 5 - jaw * 0.4), (hx + 3, hy - 1)], LEAF)
        T(d, [(hx + 2, hy + 3), (hx + 12 + reach * 3, hy + 4 + jaw * 0.4), (hx + 3, hy)], LEAF_DARK)
        for t in range(3):
            ty = hy - 3 + t * 3
            T(d, [(hx + 8 + reach * 2, ty), (hx + 12 + reach * 2, ty + 1), (hx + 8 + reach * 2, ty + 2)], WHITE, outline=False)
        # tendrils
        for k in (-1, 1):
            L(d, [(hx - 6, hy + 2 * k), (hx - 13, hy + 6 * k + 2 * (i % 2))], 2, LEAF)
        eye(d, hx + 1, hy - 3, 2, VENOM_BRIGHT)
        if tongue > 0:
            L(d, [(hx + 10, hy + 1), (hx + 22 + tongue * 8, hy + 2)], 3, (232, 120, 150, 255))

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i, sway=[0, 1, 0, -1][i])
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, sway=[-2, 0, 2, 0][i])
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, reach=[0.3, 0.8, 1.0, 0.7][i], tongue=0.3)
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, tongue=[0.6, 1.0, 0.8][i], reach=0.2)
        blit(sheet, img, 3, i)


# ----------------------------------------------------------------- pufftoad

def paint_pufftoad(sheet):
    def body(d, i, inflate=0.0, tongue=0.0, squat=0.0):
        shadow(d, 38, 71, rx=16 + inflate * 6)
        rx = 15 + inflate * 7
        ry = 12 + inflate * 8
        cy = 52 + squat * 4 - inflate * 4
        cx = 36
        duotone_body(d, cx, cy, rx, ry, TOAD, TOAD_DARK)
        # belly
        E(d, cx + 2, cy + 4, rx * 0.7, ry * 0.55, TOAD_BELLY, outline=False)
        # warts
        glow_dots(d, [(cx - 8, cy - 6), (cx - 3, cy - 9), (cx - 12, cy - 1)], TOAD_DARK, 1)
        # eye bumps
        for ex, k in ((cx + 6, 1), (cx - 2, -1)):
            E(d, ex, cy - ry - 2, 5, 5, TOAD)
            eye(d, ex + 1, cy - ry - 2, 2, (30, 30, 30, 255), (250, 250, 240, 255))
        # mouth
        d.line([(cx - rx * 0.5, cy + 1), (cx + rx * 0.8, cy + 1)], fill=OUTLINE, width=2)
        # legs
        L(d, [(cx - 10, cy + ry - 2), (cx - 14, 68)], 5, TOAD_DARK)
        L(d, [(cx + 8, cy + ry - 2), (cx + 12, 68)], 5, TOAD_DARK)
        if tongue > 0:
            L(d, [(cx + rx * 0.7, cy + 2), (cx + rx * 0.7 + 14 + tongue * 16, cy + 2)], 3, (232, 120, 150, 255))
            E(d, cx + rx * 0.7 + 15 + tongue * 16, cy + 2, 3, 3, (232, 120, 150, 255))

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i, inflate=[0, 0.06, 0, 0.06][i])
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, squat=[0.4, 0.8, 0.4, 0][i])
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, tongue=[0.4, 0.8, 1.0, 0.6][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, inflate=[0.7, 1.0, 0.85][i])
        glow_dots(d, [(30, 40), (48, 36), (40, 62)], (255, 255, 220, 170))
        blit(sheet, img, 3, i)


# --------------------------------------------------------------- venomsprig

def paint_venomsprig(sheet):
    cloak = (70, 118, 52, 255)
    cloak_dark = (44, 82, 34, 255)

    def body(d, i, draw_bow=0.0, kneel=0.0, dx=0):
        shadow(d, 38, 71, rx=12)
        cy = 48 + kneel * 8
        cx = 38 + dx
        # legs (root-like)
        spread = 5 + kneel * 5
        L(d, [(cx - 2, cy + 8), (cx - spread, 68)], 3, WOOD_DARK)
        L(d, [(cx + 2, cy + 8), (cx + spread, 68)], 3, WOOD_DARK)
        # trunk body
        duotone_body(d, cx, cy, 6, 11, cloak, cloak_dark)
        # leaf cloak collar
        T(d, [(cx - 9, cy - 6), (cx + 9, cy - 6), (cx, cy - 13)], cloak)
        T(d, [(cx - 7, cy - 2), (cx + 7, cy - 2), (cx, cy - 9)], cloak_dark)
        # head
        duotone_body(d, cx, cy - 14, 5, 5, cloak, cloak_dark)
        eye(d, cx + 2, cy - 14, 2, VENOM_BRIGHT)
        # bow arm + bow
        bow_x = cx + 11
        L(d, [(cx + 4, cy - 4), (bow_x - 3, cy - 6 + draw_bow * 2)], 2, WOOD)
        bow_top = (bow_x, cy - 12)
        bow_bot = (bow_x, cy + 4)
        d.arc([bow_x - 8, cy - 12, bow_x + 8, cy + 4], start=-90, end=90, fill=OUTLINE, width=3)
        d.arc([bow_x - 8, cy - 12, bow_x + 8, cy + 4], start=-90, end=90, fill=WOOD, width=1)
        # string + arrow drawn back
        pull = draw_bow * 5
        L(d, [(bow_x, cy - 12), (bow_x - pull, cy - 4), (bow_x, cy + 4)], 1, WHITE, outline=False)
        if draw_bow > 0.2:
            L(d, [(bow_x - pull - 2, cy - 4), (bow_x + 9, cy - 4)], 1, (220, 210, 150, 255), outline=False)
            T(d, [(bow_x + 9, cy - 6), (bow_x + 13, cy - 4), (bow_x + 9, cy - 2)], VENOM_BRIGHT, outline=False)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i, dx=[0, 1, 0, -1][i])
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, dx=[-2, 0, 2, 0][i])
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, draw_bow=[0.4, 0.8, 1.0, 0.7][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, kneel=1.0, draw_bow=0.9)
        blit(sheet, img, 3, i)


# ----------------------------------------------------------------- mudspawn

def paint_mudspawn(sheet):
    def body(d, i, lunge=0.0, split=0.0):
        shadow(d, 36, 71, rx=10)
        dx = lunge * 8
        cy = 58 - [0, 1, 0, 1][i]
        cx = 34 + dx
        if split > 0:
            for k in (-1, 1):
                duotone_body(d, cx + k * (6 + split * 8), cy, 6 - split, 7 - split * 2, MUD_BRIGHT, MUD_DARK)
                eye(d, cx + k * (8 + split * 8) - 2, cy - 2, 1, (255, 200, 60, 255))
            return
        duotone_body(d, cx, cy, 11, 9, MUD_BRIGHT, MUD_DARK)
        glow_dots(d, [(cx - 6, cy + 4), (cx + 2, cy + 6), (cx + 7, cy + 2)], MUD_DARK, 1)
        if lunge > 0.5:
            mouth(d, cx + 8, cy + 1, 5, 4)
            T(d, [(cx + 5, cy - 2), (cx + 9, cy - 1), (cx + 6, cy + 1)], WHITE, outline=False)
            T(d, [(cx + 5, cy + 4), (cx + 9, cy + 3), (cx + 6, cy + 5)], WHITE, outline=False)
        else:
            d.line([(cx + 4, cy + 2), (cx + 10, cy + 2)], fill=OUTLINE, width=1)
        eye(d, cx + 3, cy - 3, 2, (255, 200, 60, 255))
        eye(d, cx - 3, cy - 4, 2, (255, 200, 60, 255))
        # drippy feet
        L(d, [(cx - 6, cy + 8), (cx - 7, 69)], 2, MUD_DARK)
        L(d, [(cx + 5, cy + 8), (cx + 6, 69)], 2, MUD_DARK)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i)
        img = img.resize((84 if i % 2 else 76, 84 if i % 2 else 76)).crop((2, 2, 82, 82))
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, lunge=[0.4, 0.8, 1.0, 0.6][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, split=[0.3, 0.7, 1.0][i])
        blit(sheet, img, 3, i)


# ---------------------------------------------------------------- mosstitan

def paint_mosstitan(sheet):
    rock = STONE
    rock_dark = STONE_DARK

    def body(d, i, sweep=0.0, stomp=0.0, dx=0):
        shadow(d, 40, 72, rx=24)
        cy = 40
        cx = 38 + dx
        # legs
        leg_dx = [0, 2, 0, -2][i % 4]
        L(d, [(cx - 9, cy + 12), (cx - 11 + leg_dx, 68)], 9, rock_dark)
        L(d, [(cx + 9, cy + 12), (cx + 11 - leg_dx, 68)], 9, rock)
        # torso
        duotone_body(d, cx, cy, 17, 15, rock, rock_dark)
        # moss patches
        E(d, cx - 8, cy - 10, 6, 4, LEAF_DARK, outline=False)
        E(d, cx + 6, cy - 12, 5, 3, LEAF, outline=False)
        # head
        duotone_body(d, cx, cy - 18, 8, 7, rock, rock_dark)
        eye(d, cx + 3, cy - 18, 2, (255, 200, 60, 255))
        eye(d, cx - 3, cy - 18, 2, (255, 200, 60, 255))
        # rune
        glow_dots(d, [(cx, cy + 2), (cx - 3, cy + 5), (cx + 3, cy + 5)], VENOM, 1)
        # arms
        if stomp > 0:
            L(d, [(cx - 14, cy - 6), (cx - 20, cy - 18)], 7, rock_dark)
            L(d, [(cx + 14, cy - 6), (cx + 20, cy - 18)], 7, rock)
        elif sweep > 0:
            sx = cx + 14 + sweep * 8
            L(d, [(cx + 12, cy - 4), (sx, cy + sweep * 4)], 8, rock)
            E(d, sx + 4, cy + sweep * 5, 6, 6, rock_dark)
            L(d, [(cx - 12, cy - 4), (cx - 18, cy + 4)], 7, rock_dark)
        else:
            L(d, [(cx - 14, cy - 4), (cx - 17, cy + 8)], 7, rock_dark)
            L(d, [(cx + 14, cy - 4), (cx + 17, cy + 8)], 7, rock)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i, dx=[0, 1, 0, -1][i])
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, dx=[-3, 0, 3, 0][i])
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, sweep=[0.3, 0.7, 1.0, 0.6][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, stomp=[0.4, 0.8, 1.0][i])
        glow_dots(d, [(18 + i * 4, 70), (60 - i * 4, 71)], SAND_BRIGHT, 1)
        blit(sheet, img, 3, i)


# --------------------------------------------------------------- gloomshade

def paint_gloomshade(sheet):
    cloak = SHADE
    cloak_dark = SHADE_DARK

    def body(d, i, slash=0.0, dissolve=0.0, dy=0):
        if dissolve < 1.0:
            shadow(d, 38, 71, rx=12, alpha=(0, 0, 0, int(55 * (1 - dissolve))))
        cy = 42 + dy + [0, 1, 0, 1][i]
        cx = 38
        # wisp tail
        for k in (-1, 0, 1):
            L(d, [(cx + k * 5, cy + 16), (cx + k * 7 - dissolve * 6, cy + 26 - dissolve * 6)], 3, cloak_dark if k else cloak, outline=False)
        # cloak
        T(d, [(cx - 11, cy + 18), (cx + 11, cy + 18), (cx + 4, cy - 14), (cx - 4, cy - 14)], cloak)
        T(d, [(cx - 7, cy + 18), (cx + 7, cy + 18), (cx + 3, cy - 10), (cx - 3, cy - 10)], cloak_dark)
        # hood + face void
        E(d, cx, cy - 12, 8, 9, cloak)
        E(d, cx + 1, cy - 11, 5, 6, (16, 10, 24, 255), outline=False)
        eye(d, cx + 2, cy - 12, 2, SHADE_BRIGHT, (255, 255, 255, 255))
        eye(d, cx - 3, cy - 12, 2, SHADE_BRIGHT, (255, 255, 255, 255))
        # dagger arm
        if slash > 0:
            ax = cx + 10 + slash * 4
            L(d, [(cx + 6, cy - 2), (ax, cy + slash * 4)], 3, cloak_dark)
            L(d, [(ax - 2, cy + slash * 4 - 6), (ax + 10 + slash * 4, cy + slash * 4 - 8)], 3, SHADE_BRIGHT)
        else:
            L(d, [(cx + 7, cy), (cx + 10, cy + 8)], 3, cloak_dark)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i, dy=[0, 2, 0, 2][i])
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, dy=[0, 2, 1, 3][i], dissolve=0.2)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, slash=[0.4, 0.9, 1.0, 0.5][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, dissolve=[0.4, 0.75, 1.0][i])
        blit(sheet, img, 3, i)


# -------------------------------------------------------------- duneskimmer

def paint_duneskimmer(sheet):
    fin = FIRE

    def body(d, i, lunge=0.0, flat=0.0):
        shadow(d, 40, 71, rx=22)
        phase = i * math.pi / 2
        amp = 6 - flat * 4
        pts = []
        for k in range(9):
            t = k / 8.0
            x = 16 + t * (40 + lunge * 10)
            y = (56 - flat * 8) - math.sin(t * math.pi * 1.5 + phase) * amp * (1 - t * 0.4) - t * 8 + flat * 4
            pts.append((x, y))
        L(d, pts, 8, SAND_DARK)
        L(d, [(pts[0][0] + 1, pts[0][1] - 1)] + [(x, y - 2) for x, y in pts[1:-1]] + [(pts[-1][0] - 2, pts[-1][1] - 1)], 5, SAND)
        hx, hy = pts[-1]
        hx += 4 + lunge * 6
        # head wedge
        T(d, [(hx - 4, hy - 6), (hx + 12 + lunge * 4, hy + 1), (hx - 2, hy + 6)], SAND)
        if lunge > 0.5:
            T(d, [(hx + 2, hy - 4), (hx + 14 + lunge * 4, hy - 6), (hx + 4, hy - 1)], SAND_DARK)
            T(d, [(hx + 2, hy + 4), (hx + 14 + lunge * 4, hy + 6), (hx + 4, hy + 1)], SAND_DARK)
        # fin crest
        for k in range(3):
            bx = pts[3 + k * 2][0]
            by = pts[3 + k * 2][1] - 6
            T(d, [(bx - 3, by + 3), (bx + 3, by + 3), (bx, by - 4)], fin)
        eye(d, hx + 3, hy - 1, 2, (255, 200, 60, 255))

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, flat=[0.2, 0.5, 0.2, 0.5][i])
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, lunge=[0.4, 0.8, 1.0, 0.6][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, flat=1.0)
        glow_dots(d, [(24 + i * 6, 64), (44 + i * 4, 66)], SAND_BRIGHT, 1)
        blit(sheet, img, 3, i)


# ------------------------------------------------------------- stormrooster

def paint_stormrooster(sheet):
    body_c = (178, 84, 52, 255)
    body_dark = (122, 52, 34, 255)

    def body(d, i, peck=0.0, crow=0.0, dx=0, leg_phase=None):
        shadow(d, 38, 71, rx=13)
        cx = 36 + dx
        cy = 48 - crow * 3
        # tail plumes
        for k in range(3):
            L(d, [(cx - 8, cy - 2), (cx - 20 - k * 3, cy - 12 - k * 4 + (i % 2))], 3,
              [body_dark, body_c, (232, 196, 120, 255)][k])
        # legs
        lp = leg_phase if leg_phase is not None else i
        step = [-3, 3, -3, 3][lp % 4]
        L(d, [(cx - 2, cy + 9), (cx - 2 + step, 68)], 2, (232, 176, 64, 255))
        L(d, [(cx + 4, cy + 9), (cx + 4 - step, 68)], 2, (232, 176, 64, 255))
        # body
        duotone_body(d, cx, cy, 12, 10, body_c, body_dark)
        E(d, cx + 2, cy + 3, 6, 5, (222, 168, 110, 255), outline=False)
        # wing
        wy = cy - 2 - (crow * 4) - (6 if peck > 0.7 else 0)
        T(d, [(cx - 2, wy), (cx - 10, wy + 8), (cx + 2, wy + 4)], body_dark)
        # neck + head
        hx = cx + 8 + peck * 8
        hy = cy - 10 - crow * 6 + peck * 6
        L(d, [(cx + 6, cy - 4), (hx, hy)], 4, body_c)
        duotone_body(d, hx, hy, 5, 5, body_c, body_dark)
        # comb + wattle
        for k in range(2):
            T(d, [(hx - 3 + k * 3, hy - 5), (hx - 1 + k * 3, hy - 9), (hx + 1 + k * 3, hy - 5)], BLOOD, outline=False)
        T(d, [(hx + 1, hy + 4), (hx + 3, hy + 7), (hx + 4, hy + 4)], BLOOD, outline=False)
        # beak
        T(d, [(hx + 4, hy - 1), (hx + 10 + peck * 3, hy + 1), (hx + 4, hy + 2)], (240, 176, 48, 255))
        eye(d, hx + 2, hy - 1, 2, (40, 30, 26, 255), WHITE)
        if crow > 0:
            for k in range(2):
                glow_dots(d, [(hx + 14 + k * 6, hy - 10 - k * 5)], SPARK_BRIGHT, 2)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i, peck=[0.1, 0.3, 0.1, 0][i])
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, dx=[-2, 0, 2, 0][i], leg_phase=i)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, peck=[0.5, 0.9, 1.0, 0.7][i], leg_phase=1)
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, crow=[0.5, 0.9, 0.7][i])
        blit(sheet, img, 3, i)


# ---------------------------------------------------------------- emberimp

def paint_emberimp(sheet):
    skin = (146, 52, 44, 255)
    skin_dark = (96, 32, 30, 255)

    def body(d, i, cast=0.0, blink=0.0):
        shadow(d, 38, 71, rx=9, alpha=(0, 0, 0, int(40 * (1 - blink))))
        cy = 44 + [0, 2, 0, 2][i] + [0, 1, 0, 1][i % 2]
        cx = 38
        alpha = int(255 * (1 - blink * 0.85))
        # wings
        for k in (-1, 1):
            wy = cy - 6 - 2 * (i % 2)
            T(d, [(cx + k * 6, wy), (cx + k * 14, wy - 8 + 4 * (i % 2)), (cx + k * 6, wy + 6)], skin_dark, outline=False)
        # body
        duotone_body(d, cx, cy, 9, 11, skin, skin_dark)
        # horns
        for k in (-1, 1):
            T(d, [(cx + k * 4, cy - 10), (cx + k * 7, cy - 16), (cx + k * 2, cy - 11)], (60, 26, 24, 255))
        # tail flame
        L(d, [(cx - 8, cy + 6), (cx - 14, cy + 10)], 3, skin_dark)
        T(d, [(cx - 16, cy + 6), (cx - 22, cy + 10 + 2 * (i % 2)), (cx - 15, cy + 14)], FIRE, outline=False)
        # face
        eye(d, cx + 3, cy - 4, 2, SPARK, WHITE)
        eye(d, cx - 3, cy - 4, 2, SPARK, WHITE)
        mouth(d, cx, cy + 2, 3, 2)
        # claws + fireball
        if cast > 0:
            for k in (-1, 0):
                L(d, [(cx + 6, cy + 2 + k * 3), (cx + 12 + cast * 3, cy + k * 4)], 2, skin_dark)
            fx = cx + 18 + cast * 6
            fy = cy - 1
            E(d, fx, fy, 5 + cast * 2, 5 + cast * 2, FIRE_BRIGHT if cast > 0.7 else FIRE)
            glow_dots(d, [(fx - 2, fy - 2), (fx + 3, fy + 3)], FIRE_HOT, 1)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, cast=0.2)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, cast=[0.3, 0.6, 1.0, 0.7][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, blink=[0.4, 0.7, 1.0][i])
        blit(sheet, img, 3, i)


# ----------------------------------------------------------------- duskbat

def paint_duskbat(sheet):
    fur = (72, 56, 96, 255)
    fur_dark = (44, 34, 62, 255)
    wing = (96, 78, 128, 255)

    def body(d, i, dive=0.0, roost=0.0):
        if not dive and not roost:
            shadow(d, 38, 71, rx=8, alpha=(0, 0, 0, 30))
        dy = [0, 3, 0, 3][i] + (roost * -10)
        cy = 42 + dy + dive * 6
        cx = 38 + dive * 4
        flap = [0, 1, 0, -1][i] * (1 - roost)
        # wings
        for k in (-1, 1):
            tip_y = cy - 14 - 6 * flap * k if k < 0 else cy - 14 + 6 * flap
            if dive > 0.5:
                pts = [(cx + k * 5, cy - 2), (cx + k * 13, cy + 4), (cx + k * 16, cy + 10), (cx + k * 6, cy + 6)]
            elif roost > 0:
                pts = [(cx + k * 5, cy - 2), (cx + k * 7, cy + 10), (cx + k * 4, cy + 16)]
            else:
                pts = [(cx + k * 5, cy - 4), (cx + k * 15, tip_y - 4), (cx + k * 10, cy + 4), (cx + k * 5, cy + 6)]
            T(d, pts, wing)
            d.line(pts + [pts[0]], fill=OUTLINE, width=1)
        # body
        duotone_body(d, cx, cy, 7, 9, fur, fur_dark)
        # ears
        for k in (-1, 1):
            T(d, [(cx + k * 2, cy - 8), (cx + k * 5, cy - 15), (cx + k * 5, cy - 7)], fur)
        # face
        eye(d, cx + 3, cy - 2, 2, (255, 120, 60, 255))
        eye(d, cx - 2, cy - 2, 2, (255, 120, 60, 255))
        if dive > 0.5:
            mouth(d, cx + 2, cy + 4, 3, 3)
            T(d, [(cx, cy + 2), (cx + 2, cy + 5), (cx + 3, cy + 2)], WHITE, outline=False)
            T(d, [(cx + 4, cy + 2), (cx + 5, cy + 5), (cx + 6, cy + 2)], WHITE, outline=False)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, dive=[0.4, 0.8, 1.0, 0.7][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, roost=[0.4, 0.8, 1.0][i])
        blit(sheet, img, 3, i)


# ------------------------------------------------------------- frostsprite

def paint_frostsprite(sheet):
    crystal = ICE
    crystal_dark = ICE_DARK

    def body(d, i, cast=0.0, puff=0.0):
        shadow(d, 38, 71, rx=7, alpha=(0, 0, 0, 30))
        cy = 44 + [0, 2, 0, 2][i]
        cx = 38
        # wings
        for k in (-1, 1):
            T(d, [(cx + k * 4, cy - 2), (cx + k * 12, cy - 10 + 3 * (i % 2)), (cx + k * 5, cy + 6)], ICE_BRIGHT, outline=False)
        # body crystal (diamond)
        T(d, [(cx, cy - 12), (cx + 7, cy), (cx, cy + 12), (cx - 7, cy)], crystal)
        d.line([(cx, cy - 12), (cx + 7, cy), (cx, cy + 12), (cx - 7, cy), (cx, cy - 12)], fill=OUTLINE, width=1)
        T(d, [(cx, cy - 8), (cx + 4, cy), (cx, cy + 8), (cx - 4, cy)], ICE_BRIGHT, outline=False)
        # head glow
        eye(d, cx + 1, cy - 4, 2, (40, 90, 140, 255), WHITE)
        # arms + icicles
        if cast > 0:
            for k in (-1, 0):
                L(d, [(cx + 4, cy + k * 4), (cx + 12 + cast * 2, cy - 2 + k * 5)], 2, crystal_dark)
            for k in range(3):
                ix = cx + 16 + cast * 6 + k * 5
                T(d, [(ix, cy - 4 - k * 3), (ix + 5, cy - 1 - k * 3), (ix, cy + 10 - k * 2)], ICE, outline=False)
        if puff > 0:
            for k in range(6):
                ang = k * math.pi / 3 + i
                px = cx + math.cos(ang) * (10 + puff * 8)
                py = cy + math.sin(ang) * (10 + puff * 8)
                glow_dots(d, [(px, py)], ICE_BRIGHT, 2)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, cast=0.15)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, cast=[0.3, 0.6, 1.0, 0.7][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, puff=[0.4, 0.8, 1.0][i])
        blit(sheet, img, 3, i)


# ------------------------------------------------------------- staticwisp

def paint_staticwisp(sheet):
    def body(d, i, cast=0.0, overload=0.0):
        shadow(d, 38, 71, rx=7, alpha=(0, 0, 0, 30))
        cx, cy = 38, 44 + [0, 2, 0, 2][i]
        r = 9 + overload * 3 + [0, 1, 0, 1][i % 2]
        duotone_body(d, cx, cy, r, r, SPARK, SPARK_DARK)
        E(d, cx, cy, r * 0.5, r * 0.5, SPARK_BRIGHT, outline=False)
        eye(d, cx + 2, cy - 1, 2, SPARK_DARK, WHITE)
        # arcs
        arcs = 2 + int(cast * 2) + int(overload * 3)
        for k in range(arcs):
            ang = k * TAU2 / arcs + i * 0.7
            ax = cx + math.cos(ang) * (r + 3)
            ay = cy + math.sin(ang) * (r + 3)
            pts = [(ax, ay)]
            for s in range(1, 4):
                jx = math.cos(ang) * (r + 3 + s * 4 + cast * 6) + ((-1) ** s) * 2
                jy = math.sin(ang) * (r + 3 + s * 4 + cast * 6) + (s % 2) * 2 - 1
                pts.append((jx, jy))
            L(d, pts, 2, SPARK_BRIGHT if (k + i) % 2 else SPARK, outline=False)

    TAU2 = math.pi * 2
    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, cast=0.2)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, cast=[0.4, 0.7, 1.0, 0.7][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, overload=[0.4, 0.8, 1.0][i])
        blit(sheet, img, 3, i)


# ----------------------------------------------------------- hollowsquire

def paint_hollowsquire(sheet):
    armor = STEEL
    armor_dark = STEEL_DARK
    cloth = (96, 60, 52, 255)

    def body(d, i, swing=0.0, wall=0.0, dx=0):
        shadow(d, 38, 71, rx=12)
        cy = 46
        cx = 38 + dx
        # legs
        step = [0, 2, 0, -2][i % 4] * (1 - wall)
        L(d, [(cx - 3, cy + 10), (cx - 4 + step, 68)], 5, armor_dark)
        L(d, [(cx + 3, cy + 10), (cx + 4 - step, 68)], 5, armor)
        # torso
        duotone_body(d, cx, cy, 8, 11, armor, armor_dark)
        E(d, cx, cy, 4, 6, cloth, outline=False)
        # head + helm
        E(d, cx, cy - 14, 6, 6, armor)
        d.line([(cx - 4, cy - 14), (cx + 5, cy - 14)], fill=OUTLINE, width=2)
        T(d, [(cx - 6, cy - 18), (cx + 6, cy - 18), (cx + 4, cy - 22), (cx - 4, cy - 22)], armor_dark)
        # shield arm (front)
        if wall > 0:
            T(d, [(cx + 8, cy - 12), (cx + 8, cy + 12), (cx + 2, cy + 12), (cx + 2, cy - 12)], armor)
            d.line([(cx + 8, cy - 12), (cx + 8, cy + 12)], fill=OUTLINE, width=1)
            E(d, cx + 5, cy, 2, 3, STEEL_BRIGHT, outline=False)
        else:
            T(d, [(cx + 9, cy - 10), (cx + 16, cy - 8), (cx + 16, cy + 10), (cx + 9, cy + 12), (cx + 7, cy)], armor)
            d.line([(cx + 9, cy - 10), (cx + 16, cy - 8), (cx + 16, cy + 10), (cx + 9, cy + 12), (cx + 7, cy), (cx + 9, cy - 10)], fill=OUTLINE, width=1)
        # sword arm
        if swing > 0:
            ax = cx + 6
            sy = cy - 6 - swing * 8
            L(d, [(ax, cy + 4), (ax + 8, sy)], 3, armor_dark)
            L(d, [(ax + 7, sy + 2), (ax + 18 + swing * 4, sy - 4)], 3, STEEL_BRIGHT)
        else:
            L(d, [(cx + 6, cy + 6), (cx + 8, cy + 12)], 3, armor_dark)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i, dx=[0, 1, 0, -1][i])
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, dx=[-2, 0, 2, 0][i])
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, swing=[0.4, 0.8, 1.0, 0.6][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, wall=1.0)
        glow_dots(d, [(cx_glow(i), 30)], SPARK, 1)
        blit(sheet, img, 3, i)


def cx_glow(i):
    return 48 + i * 3


# -------------------------------------------------------------- boglurker

def paint_boglurker(sheet):
    hide = (96, 110, 74, 255)
    hide_dark = (62, 74, 48, 255)

    def body(d, i, swipe=0.0, sink=0.0):
        if sink < 1.0:
            shadow(d, 38, 71, rx=15, alpha=(0, 0, 0, int(55 * (1 - sink))))
        cy = 44 + [0, 1, 0, 1][i] + sink * 22
        cx = 38
        clip_bottom = 70 + sink * 26
        # legs (drawn first, mostly hidden when sunk)
        L(d, [(cx - 8, cy + 12), (cx - 10, min(68, clip_bottom))], 6, hide_dark)
        L(d, [(cx + 8, cy + 12), (cx + 10, min(68, clip_bottom))], 6, hide)
        # hunched torso
        duotone_body(d, cx, cy, 14, 12, hide, hide_dark)
        # moss back
        E(d, cx - 6, cy - 9, 7, 4, LEAF_DARK, outline=False)
        spike_row(d, cy - 11, cx - 10, cx + 2, 3, 5, hide_dark)
        # head low forward
        duotone_body(d, cx + 12, cy - 4, 7, 6, hide, hide_dark)
        eye(d, cx + 15, cy - 5, 2, (255, 170, 60, 255))
        # arms + claws
        if swipe > 0:
            ax = cx + 16 + swipe * 6
            ay = cy + 4 + swipe * 6
            L(d, [(cx + 10, cy), (ax, ay)], 6, hide)
            for k in range(3):
                T(d, [(ax + 2 + k * 2, ay - 1), (ax + 8 + k * 2, ay + 2 + k), (ax + 2 + k * 2, ay + 4)], BONE, outline=False)
        else:
            L(d, [(cx + 10, cy + 2), (cx + 14, cy + 12)], 6, hide)
            L(d, [(cx - 12, cy + 2), (cx - 16, cy + 12)], 5, hide_dark)
        if sink > 0:
            for k in range(3):
                E(d, cx - 8 + k * 8, 70, 3, 2, MUD_BRIGHT, outline=False)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, sink=0.1)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, swipe=[0.4, 0.8, 1.0, 0.6][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, sink=[0.35, 0.7, 1.0][i])
        blit(sheet, img, 3, i)


# ------------------------------------------------------------ cinderhopper

def paint_cinderhopper(sheet):
    fur = (172, 92, 48, 255)
    fur_dark = (120, 58, 32, 255)

    def body(d, i, kick=0.0, spin=0.0):
        shadow(d, 38, 71, rx=12)
        dy = [0, -4, 0, -4][i % 4] if spin <= 0 else -6
        cy = 48 + dy
        cx = 36
        # flame tail
        L(d, [(cx - 9, cy + 2), (cx - 15, cy - 2)], 4, fur_dark)
        T(d, [(cx - 17, cy - 8), (cx - 25, cy - 2 + 2 * (i % 2)), (cx - 16, cy + 3)], FIRE, outline=False)
        glow_dots(d, [(cx - 20, cy - 3)], FIRE_HOT, 1)
        # ears
        for k in (-1, 1):
            T(d, [(cx + k * 2 - 1, cy - 12), (cx + k * 4 - 1, cy - 22), (cx + k * 5 - 1, cy - 11)], fur)
        # body
        duotone_body(d, cx, cy, 10, 12, fur, fur_dark)
        E(d, cx + 2, cy + 4, 5, 6, (240, 196, 140, 255), outline=False)
        # head
        duotone_body(d, cx + 5, cy - 12, 6, 5, fur, fur_dark)
        eye(d, cx + 7, cy - 13, 2, (40, 30, 26, 255), WHITE)
        # legs
        if kick > 0:
            L(d, [(cx + 6, cy + 6), (cx + 18 + kick * 6, cy + 2)], 5, fur)
            T(d, [(cx + 20 + kick * 6, cy - 2), (cx + 26 + kick * 6, cy + 2), (cx + 20 + kick * 6, cy + 6)], FIRE_BRIGHT, outline=False)
            L(d, [(cx - 6, cy + 12), (cx - 8, 66)], 5, fur_dark)
        else:
            L(d, [(cx - 6, cy + 12), (cx - 8, 66 + dy)], 5, fur_dark)
            L(d, [(cx + 6, cy + 12), (cx + 9, 66 + dy)], 5, fur)
        if spin > 0:
            glow_dots(d, [(cx - 12, cy), (cx + 14, cy - 4), (cx + 2, cy - 18)], FIRE_BRIGHT, 2)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, kick=[0.4, 0.8, 1.0, 0.6][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, spin=[0.4, 0.8, 1.0][i])
        blit(sheet, img, 3, i)


# ----------------------------------------------------------- stonesentinel

def paint_stonesentinel(sheet):
    def body(d, i, throw=0.0, harden=0.0):
        shadow(d, 38, 72, rx=14)
        cy = 46
        cx = 38
        tint = STONE_BRIGHT if harden > 0.5 else STONE
        tint_dark = STONE if harden > 0.5 else STONE_DARK
        # legs (blocky)
        d.rectangle([cx - 10, cy + 10, cx - 3, 68], fill=tint_dark, outline=OUTLINE)
        d.rectangle([cx + 3, cy + 10, cx + 10, 68], fill=tint, outline=OUTLINE)
        step = [0, 2, 0, -2][i % 4]
        if step:
            d.rectangle([cx - 10 + step, cy + 10, cx - 3 + step, 68], fill=tint_dark, outline=OUTLINE)
        # torso block
        d.rectangle([cx - 12, cy - 8, cx + 12, cy + 10], fill=tint, outline=OUTLINE)
        d.rectangle([cx - 12, cy + 2, cx + 12, cy + 4], fill=tint_dark)
        # head block
        d.rectangle([cx - 7, cy - 22, cx + 7, cy - 9], fill=tint, outline=OUTLINE)
        eye(d, cx + 3, cy - 16, 2, (120, 200, 255, 255), ICE_BRIGHT)
        eye(d, cx - 3, cy - 16, 2, (120, 200, 255, 255), ICE_BRIGHT)
        # runes
        glow_dots(d, [(cx, cy - 4), (cx - 5, cy - 1), (cx + 5, cy - 1)], ICE if harden <= 0.5 else SPARK, 1)
        # arms
        if throw > 0:
            hx = cx + 14 + throw * 6
            hy = cy - 10 - throw * 8
            L(d, [(cx + 10, cy - 4), (hx, hy)], 7, tint)
            rx = hx + 6 + throw * 5
            E(d, rx, hy, 6, 6, STONE_BRIGHT)
            L(d, [(cx - 10, cy - 4), (cx - 14, cy + 6)], 7, tint_dark)
        elif harden > 0:
            L(d, [(cx + 10, cy - 4), (cx + 4, cy + 6)], 7, tint)
            L(d, [(cx - 10, cy - 4), (cx - 4, cy + 6)], 7, tint_dark)
        else:
            L(d, [(cx + 10, cy - 4), (cx + 13, cy + 8)], 7, tint)
            L(d, [(cx - 10, cy - 4), (cx - 13, cy + 8)], 7, tint_dark)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, throw=[0.3, 0.6, 1.0, 0.7][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, harden=1.0)
        glow_dots(d, [(24 + i * 4, 30), (52 - i * 4, 32)], SPARK, 1)
        blit(sheet, img, 3, i)


# ---------------------------------------------------------- rattlingbones

def paint_rattlingbones(sheet):
    def bone_limb(d, pts, width=3):
        L(d, pts, width, BONE)

    def body(d, i, swing=0.0, collapse=0.0):
        shadow(d, 38, 71, rx=11)
        jx = [0, 1, 0, -1][i % 4]
        cy = 46 - collapse * 10
        cx = 38 + jx
        if collapse > 0.6:
            # bone pile
            E(d, 38, 62, 13, 7, BONE)
            E(d, 30, 60, 4, 4, BONE_DARK, outline=False)
            E(d, 46, 61, 4, 4, BONE_DARK, outline=False)
            skull = Image.new("RGBA", (20, 16), (0, 0, 0, 0))
            ds = ImageDraw.Draw(skull)
            E(ds, 10, 8, 8, 7, BONE)
            E(ds, 7, 7, 2, 2, (20, 16, 14, 255), outline=False)
            E(ds, 13, 7, 2, 2, (20, 16, 14, 255), outline=False)
            sw, sh = int(20 + collapse * 6), int(16 + collapse * 6)
            skull_big = skull.resize((sw, sh))
            sheet.paste(skull_big, (int(38 - sw / 2), int(52 - sh / 2)), skull_big)
            return
        # legs
        step = [0, 2, 0, -2][i % 4]
        bone_limb(d, [(cx - 3, cy + 10), (cx - 5 + step, 68)], 3)
        bone_limb(d, [(cx + 3, cy + 10), (cx + 5 - step, 68)], 3)
        # pelvis + spine
        E(d, cx, cy + 8, 5, 3, BONE)
        L(d, [(cx, cy + 6), (cx, cy - 4)], 3, BONE)
        # ribs
        for k in range(3):
            ry = cy - 2 + k * 3
            d.arc([cx - 6, ry - 2, cx + 6, ry + 3], start=0, end=180, fill=BONE, width=2)
            d.arc([cx - 6, ry - 2, cx + 6, ry + 3], start=0, end=180, fill=BONE, width=2)
        # arms
        if swing > 0:
            ax = cx + 8
            sy = cy - 4 - swing * 8
            bone_limb(d, [(cx + 4, cy), (ax, sy)], 3)
            L(d, [(ax + 2, sy), (ax + 14 + swing * 4, sy - 3)], 3, BONE_BRIGHT if (BONE_BRIGHT := (246, 240, 224, 255)) else BONE)
            bone_limb(d, [(cx - 4, cy + 2), (cx - 8, cy + 8)], 3)
        else:
            bone_limb(d, [(cx + 4, cy), (cx + 7, cy + 8)], 3)
            bone_limb(d, [(cx - 4, cy), (cx - 7, cy + 8)], 3)
        # skull
        E(d, cx, cy - 12, 7, 7, BONE)
        E(d, cx + 1, cy - 9, 4, 3, BONE, outline=False)
        E(d, cx + 3, cy - 13, 2, 2, (20, 16, 14, 255), outline=False)
        E(d, cx - 1, cy - 13, 2, 2, (20, 16, 14, 255), outline=False)
        d.line([(cx - 3, cy - 7), (cx + 3, cy - 7)], fill=OUTLINE, width=1)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i)
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i)
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, swing=[0.4, 0.8, 1.0, 0.6][i])
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, collapse=[0.3, 0.6, 0.9][i])
        blit(sheet, img, 3, i)


# -------------------------------------------------------------- bombshroom

def paint_bombshroom(sheet):
    cap = (56, 52, 58, 255)
    cap_dark = (36, 34, 40, 255)
    cap_light = (88, 84, 94, 255)

    def body(d, i, fuse_lit=0.0, swell=0.0):
        shadow(d, 38, 71, rx=11)
        cy = 52 - swell * 4
        cx = 38
        r = 12 + swell * 7
        # stem feet
        L(d, [(cx - 5, cy + r - 2), (cx - 6, 69)], 4, (222, 214, 190, 255))
        L(d, [(cx + 5, cy + r - 2), (cx + 6, 69)], 4, (200, 192, 168, 255))
        # cap bomb
        duotone_body(d, cx, cy, r, r * 0.9, cap, cap_dark)
        E(d, cx - r * 0.3, cy - r * 0.4, r * 0.4, r * 0.3, cap_light, outline=False)
        # angry eyes
        eye(d, cx + 4, cy - 1, 2, (255, 120, 50, 255))
        eye(d, cx - 4, cy - 1, 2, (255, 120, 50, 255))
        d.line([(cx + 1, cy - 6), (cx + 7, cy - 4)], fill=OUTLINE, width=2)
        d.line([(cx - 1, cy - 6), (cx - 7, cy - 4)], fill=OUTLINE, width=2)
        mouth(d, cx, cy + 5, 4, 2)
        # fuse
        fx = cx + 2
        fy = cy - r * 0.9
        L(d, [(fx, fy), (fx + 3, fy - 5), (fx + 6, fy - 3)], 2, (120, 90, 60, 255))
        if fuse_lit > 0:
            glow_dots(d, [(fx + 6, fy - 3), (fx + 7, fy - 2)], FIRE_HOT if fuse_lit > 0.5 else FIRE_BRIGHT, 2)

    for i in range(4):
        img, d = frame_draw(sheet, 0, i)
        body(d, i, fuse_lit=[0.2, 0, 0.2, 0][i])
        blit(sheet, img, 0, i)
    for i in range(4):
        img, d = frame_draw(sheet, 1, i)
        body(d, i, fuse_lit=0.3)
        img = img.resize((86 if i % 2 else 74, 86 if i % 2 else 74)).crop((3, 3, 83, 83))
        blit(sheet, img, 1, i)
    for i in range(4):
        img, d = frame_draw(sheet, 2, i)
        body(d, i, swell=[0.3, 0.6, 0.9, 1.0][i], fuse_lit=1.0)
        blit(sheet, img, 2, i)
    for i in range(3):
        img, d = frame_draw(sheet, 3, i)
        body(d, i, swell=1.0, fuse_lit=1.0)
        glow_dots(d, [(30, 44), (48, 40), (40, 62)], FIRE_HOT, 2)
        blit(sheet, img, 3, i)


# ------------------------------------------------------------------- main

PAINTERS = {
    "thornhound": paint_thornhound,
    "snapvine": paint_snapvine,
    "pufftoad": paint_pufftoad,
    "venomsprig": paint_venomsprig,
    "mudspawn": paint_mudspawn,
    "mosstitan": paint_mosstitan,
    "gloomshade": paint_gloomshade,
    "duneskimmer": paint_duneskimmer,
    "stormrooster": paint_stormrooster,
    "emberimp": paint_emberimp,
    "duskbat": paint_duskbat,
    "frostsprite": paint_frostsprite,
    "staticwisp": paint_staticwisp,
    "hollowsquire": paint_hollowsquire,
    "boglurker": paint_boglurker,
    "cinderhopper": paint_cinderhopper,
    "stonesentinel": paint_stonesentinel,
    "rattlingbones": paint_rattlingbones,
    "bombshroom": paint_bombshroom,
}


def write_loot_and_items(names_by_drop):
    os.makedirs(ITEM_DIR, exist_ok=True)
    os.makedirs(LOOT_DIR, exist_ok=True)
    item_tpl = """[gd_resource type="Resource" script_class="ItemDefinition" load_steps=3 format=3]

[ext_resource type="Script" path="res://scripts/resources/economy/item_definition.gd" id="1_item"]
[ext_resource type="Texture2D" path="{icon_path}" id="2_icon"]

[resource]
script = ExtResource("1_item")
id = &"{item_id}"
display_name = "{display}"
description = "{desc}"
category = &"material"
tags = Array[StringName]([&"monster_drop", &"material", &"pack"])
maximum_stack = 99
base_value = {value}
unit_weight = 0.1
icon = ExtResource("2_icon")
trade_group = &"material"
"""
    loot_tpl = """[gd_resource type="Resource" script_class="LootTableDefinition" load_steps={load_steps} format=3]

[ext_resource type="Script" path="res://scripts/resources/economy/loot_table_definition.gd" id="1_table"]
[ext_resource type="Script" path="res://scripts/resources/economy/loot_table_entry.gd" id="2_entry"]

{entries}
[resource]
script = ExtResource("1_table")
entries = Array[ExtResource("2_entry")]([{refs}])
"""
    for monster, (item_id, display, desc, value) in names_by_drop.items():
        icon_name = ITEM_ICON_BY_ID.get(item_id, "gem")
        icon_rel = "res://images/sprites/assets/gpticons/%s.png" % icon_name
        with open(os.path.join(ITEM_DIR, item_id + ".tres"), "w", newline="\n") as f:
            f.write(item_tpl.format(icon_path=icon_rel, item_id=item_id, display=display, desc=desc, value=value))
        # Each beast yields its own signature salvage instead of unrelated slime gel.
        entry_tpl = "[sub_resource type=\"Resource\" id=\"Loot_%d\"]\nscript = ExtResource(\"2_entry\")\nitem_id = &\"%s\"\ndrop_chance = %.2f\nminimum_quantity = %d\nmaximum_quantity = %d\n"
        chance, minimum_quantity, maximum_quantity = LOOT_PROFILES.get(item_id, (0.80, 1, 2))
        entries = [entry_tpl % (0, item_id, chance, minimum_quantity, maximum_quantity)]
        refs = ", ".join("SubResource(\"Loot_%d\")" % i for i in range(len(entries)))
        with open(os.path.join(LOOT_DIR, monster + "_loot_table.tres"), "w", newline="\n") as f:
            f.write(loot_tpl.format(load_steps=2 + len(entries), entries="\n".join(entries) + "\n\n", refs=refs))


def write_xp_reward():
    os.makedirs(os.path.join(ROOT, "data", "progression", "xp_rewards"), exist_ok=True)
    path = os.path.join(ROOT, "data", "progression", "xp_rewards", "pack_monster_kill.tres")
    tpl = """[gd_resource type="Resource" script_class="XPRewardDefinition" load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/resources/progression/xp_reward_definition.gd" id="1_reward"]

[resource]
script = ExtResource("1_reward")
id = &"enemy_kill.pack"
display_name = "Pack Monster Kill"
description = "Default reward for defeating a monster-pack beast."
source_type = &"enemy_kill"
tags = Array[StringName]([&"enemy", &"pack", &"combat"])
global_xp_amount = 3
skill_xp_amounts = {
"combat": 5
}
tagged_skill_xp_amounts = {}
"""
    with open(path, "w", newline="\n") as f:
        f.write(tpl)


def main():
    os.makedirs(IMG_DIR, exist_ok=True)
    names = sys.argv[1:] or list(PAINTERS.keys())
    for name in names:
        painter = PAINTERS.get(name)
        if painter is None:
            print("unknown painter:", name)
            continue
        sheet = new_sheet()
        painter(sheet)
        png, tres = base_pair(name)
        finish_sheet(sheet, png, tres, sheet_path_res(name))
        print("painted", name)
    write_loot_and_items(ITEM_DEFS)
    write_xp_reward()
    # preview grid
    preview = Image.new("RGBA", (FRAME * COLS * len(names), FRAME * ROWS), (24, 26, 32, 255))
    for idx, name in enumerate(names):
        png, _ = base_pair(name)
        if os.path.exists(png):
            preview.paste(Image.open(png), (idx * FRAME * COLS, 0))
    preview.save(os.path.join(ROOT, "tmp", "preview_pack.png"))
    print("preview: tmp/preview_pack.png")


ITEM_DEFS = {
    "thornhound": ("thorn_fang", "Thorn Fang", "A cracked thorn fang from a thornhound.", 2),
    "snapvine": ("vine_fiber", "Vine Fiber", "Tough woven fibers cut from a snapvine.", 1),
    "pufftoad": ("toad_bubble", "Toad Bubble", "A wobbly bubble sac from a puff toad.", 1),
    "venomsprig": ("sprig_nectar", "Sprig Nectar", "Venom-rich nectar tapped from a venom sprig.", 2),
    "mudspawn": ("mud_core", "Mud Core", "A dense pebble core spat out by a mudspawn.", 1),
    "mosstitan": ("titan_moss", "Titan Moss", "Ancient moss shed by a moss titan.", 4),
    "gloomshade": ("shade_tear", "Shade Tear", "A cold droplet left behind by a gloom shade.", 3),
    "duneskimmer": ("skimmer_scale", "Skimmer Scale", "A smooth scale from a dune skimmer.", 2),
    "stormrooster": ("storm_feather", "Storm Feather", "A charged feather from a storm rooster.", 2),
    "emberimp": ("ember_ash", "Ember Ash", "Warm ash that once was an ember imp's spark.", 2),
    "duskbat": ("dusk_wing", "Dusk Wing", "A leathery wing membrane from a dusk bat.", 2),
    "frostsprite": ("frost_shard", "Frost Shard", "A shard of never-melting ice.", 2),
    "staticwisp": ("static_core", "Static Core", "A crackling core from a static wisp.", 3),
    "hollowsquire": ("squire_scrap", "Squire Scrap", "Bent armor scraps from a hollow squire.", 3),
    "boglurker": ("bog_claw", "Bog Claw", "A worn claw from a bog lurker.", 2),
    "cinderhopper": ("cinder_pelt", "Cinder Pelt", "Singed fur from a cinder hopper.", 2),
    "stonesentinel": ("stone_core", "Stone Core", "A rune-etched core from a stone sentinel.", 4),
    "rattlingbones": ("bone_scrap", "Bone Scrap", "Old rattling bones, still faintly moving.", 1),
    "briar_beetle": ("beetle_shell", "Beetle Shell", "A hardened shell plate from a briar beetle.", 2),
    "bombshroom": ("blast_spore", "Blast Spore", "An unstable spore from a bombshroom.", 2),
}


ITEM_ICON_BY_ID = {
    "beetle_shell": "shield",
    "blast_spore": "bomb",
    "bog_claw": "wooden_sword",
    "bone_scrap": "bone",
    "cinder_pelt": "meat",
    "dusk_wing": "feather",
    "ember_ash": "torch",
    "frost_shard": "gem",
    "mud_core": "bucket",
    "shade_tear": "blue_potion",
    "skimmer_scale": "shield",
    "sprig_nectar": "apple",
    "squire_scrap": "helmet",
    "static_core": "gem",
    "stone_core": "pickaxe",
    "storm_feather": "feather",
    "thorn_fang": "wooden_sword",
    "titan_moss": "mushroom",
    "toad_bubble": "blue_potion",
    "vine_fiber": "wooden_wand",
}


LOOT_PROFILES = {
    "thorn_fang": (0.80, 1, 2),
    "vine_fiber": (0.80, 1, 2),
    "toad_bubble": (0.75, 1, 2),
    "sprig_nectar": (0.70, 1, 2),
    "mud_core": (0.80, 1, 2),
    "titan_moss": (0.55, 1, 1),
    "shade_tear": (0.60, 1, 1),
    "skimmer_scale": (0.75, 1, 2),
    "storm_feather": (0.75, 1, 2),
    "ember_ash": (0.65, 1, 1),
    "dusk_wing": (0.70, 1, 2),
    "frost_shard": (0.60, 1, 1),
    "static_core": (0.60, 1, 1),
    "squire_scrap": (0.65, 1, 1),
    "bog_claw": (0.75, 1, 2),
    "cinder_pelt": (0.70, 1, 2),
    "stone_core": (0.55, 1, 1),
    "bone_scrap": (0.75, 1, 2),
    "beetle_shell": (0.75, 1, 2),
    "blast_spore": (0.65, 1, 1),
}


if __name__ == "__main__":
    main()
