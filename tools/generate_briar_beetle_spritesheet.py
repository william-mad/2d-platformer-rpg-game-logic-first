"""
Briar Beetle Sprite Sheet Generator
Generates a crisp 80x80 pixel-art animated sprite sheet for the Thornshell/Briar Beetle enemy.
Compatible with Godot 4 AnimatedSprite2D / SpriteFrames.
"""

import math
from PIL import Image, ImageDraw

FRAME_W = 80
FRAME_H = 80
COLS = 4
ROWS = 4
TOTAL_W = FRAME_W * COLS
TOTAL_H = FRAME_H * ROWS

# Color Palette
OUTLINE = (18, 14, 12, 255)
SHELL_DARK = (45, 34, 26, 255)
SHELL_MID = (78, 59, 44, 255)
SHELL_LIGHT = (115, 89, 66, 255)
BELLY_DARK = (36, 28, 22, 255)
BELLY_MID = (61, 49, 39, 255)
HORN_BASE = (130, 110, 85, 255)
HORN_TIP = (205, 185, 150, 255)
GLOW_DARK = (18, 90, 45, 255)
GLOW_MID = (40, 180, 85, 255)
GLOW_BRIGHT = (110, 245, 150, 255)
GLOW_HOT = (210, 255, 225, 255)
EYE_GLOW = (255, 190, 40, 255)
EYE_HOT = (255, 240, 150, 255)
SHADOW = (0, 0, 0, 60)

def create_frame():
    return Image.new("RGBA", (FRAME_W, FRAME_H), (0, 0, 0, 0))

def draw_shadow(draw, cx=40, cy=68, rx=24, ry=7):
    draw.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=SHADOW)

def draw_beetle(
    draw,
    cx=40,
    cy=50,
    body_squash=0,      # Vertical squash/stretch (+/- pixels)
    body_rot_deg=0,     # Body tilt
    leg_phase=0.0,      # Leg walking phase (0.0 to 1.0)
    mandible_open=0,    # Mandible spread in pixels
    glow_pulse=1.0,     # Glow brightness factor (0.5 to 1.5)
    curled=False,       # Curled into ball mode
    horn_thrust=0       # Horn forward thrust in pixels
):
    # Base ground contact at cy ~ 55
    # Curled state
    if curled:
        # Grounded round shell ball
        cy_curled = cy + 4
        # Shadow
        draw.ellipse([cx - 20, cy_curled + 12, cx + 20, cy_curled + 18], fill=SHADOW)
        
        # Shell outline (almost circular)
        draw.ellipse([cx - 22, cy_curled - 18, cx + 22, cy_curled + 14], fill=OUTLINE)
        # Shell base
        draw.ellipse([cx - 20, cy_curled - 16, cx + 20, cy_curled + 12], fill=SHELL_DARK)
        draw.ellipse([cx - 18, cy_curled - 15, cx + 18, cy_curled + 8], fill=SHELL_MID)
        draw.ellipse([cx - 15, cy_curled - 14, cx + 15, cy_curled + 2], fill=SHELL_LIGHT)
        
        # Spikes extending from curled shell
        spikes = [
            (cx - 22, cy_curled - 6, cx - 30, cy_curled - 10),
            (cx - 16, cy_curled - 16, cx - 22, cy_curled - 24),
            (cx - 2, cy_curled - 18, cx - 3, cy_curled - 28),
            (cx + 14, cy_curled - 16, cx + 20, cy_curled - 24),
            (cx + 21, cy_curled - 6, cx + 29, cy_curled - 10),
        ]
        for sx1, sy1, sx2, sy2 in spikes:
            draw.line([sx1, sy1, sx2, sy2], fill=OUTLINE, width=3)
            draw.line([sx1, sy1, sx2, sy2], fill=HORN_TIP, width=2)
            
        # Glowing curled rune lines
        pulse_color = GLOW_BRIGHT if glow_pulse > 0.8 else GLOW_MID
        draw.arc([cx - 12, cy_curled - 10, cx + 12, cy_curled + 4], start=30, end=150, fill=pulse_color, width=2)
        draw.arc([cx - 8, cy_curled - 4, cx + 8, cy_curled + 8], start=200, end=340, fill=GLOW_HOT, width=1)
        return

    # Normal Uncurled State
    # Shadow under beetle
    draw_shadow(draw, cx=cx + horn_thrust // 2, cy=68, rx=22, ry=6)

    # 1. Back Legs (behind body)
    # 3 pairs of legs: rear, mid, front
    # Offsets modulated by leg_phase
    l1_off = math.sin(leg_phase * 2 * math.pi) * 4
    l2_off = math.sin((leg_phase + 0.33) * 2 * math.pi) * 4
    l3_off = math.sin((leg_phase + 0.66) * 2 * math.pi) * 4

    back_legs = [
        # Rear back leg
        [(cx - 16, cy + 2), (cx - 26, cy + 8 + l1_off), (cx - 28, cy + 18)],
        # Mid back leg
        [(cx - 4, cy + 4), (cx - 8, cy + 10 + l2_off), (cx - 10, cy + 18)],
        # Front back leg
        [(cx + 10, cy + 4), (cx + 16, cy + 9 + l3_off), (cx + 20, cy + 18)],
    ]
    for pts in back_legs:
        draw.line(pts, fill=OUTLINE, width=3)
        draw.line(pts, fill=BELLY_DARK, width=2)

    # 2. Underbelly / Thorax base
    belly_top = cy - 4 + body_squash
    belly_bot = cy + 10
    draw.ellipse([cx - 22, belly_top, cx + 18, belly_bot], fill=OUTLINE)
    draw.ellipse([cx - 20, belly_top + 1, cx + 16, belly_bot - 1], fill=BELLY_MID)

    # 3. Main Dorsal Carapace (Carapace Shell)
    # The shell is domed, heavily plated, slightly overlapping to the rear
    shell_l = cx - 24
    shell_r = cx + 12
    shell_t = cy - 20 + body_squash
    shell_b = cy + 6 + body_squash

    # Carapace outline
    draw.chord([shell_l, shell_t, shell_r, shell_b], start=160, end=380, fill=OUTLINE)
    # Dark shadow band
    draw.chord([shell_l + 2, shell_t + 2, shell_r - 2, shell_b], start=160, end=380, fill=SHELL_DARK)
    # Mid shell tone
    draw.chord([shell_l + 3, shell_t + 3, shell_r - 4, shell_b - 3], start=165, end=375, fill=SHELL_MID)
    # Top highlight ridge
    draw.chord([shell_l + 6, shell_t + 4, shell_r - 8, shell_b - 8], start=175, end=365, fill=SHELL_LIGHT)

    # Carapace Segment Grooves
    draw.arc([shell_l + 10, shell_t + 4, shell_l + 26, shell_b - 2], start=220, end=330, fill=OUTLINE, width=1)
    draw.arc([shell_l + 20, shell_t + 4, shell_l + 36, shell_b - 2], start=220, end=330, fill=OUTLINE, width=1)

    # 4. Carapace Spines / Briar Thorns
    thorns = [
        # (base_x, base_y, tip_x, tip_y)
        (cx - 18, shell_t + 6, cx - 26, shell_t - 4),
        (cx - 8, shell_t + 3, cx - 12, shell_t - 8),
        (cx + 2, shell_t + 5, cx + 4, shell_t - 6),
    ]
    for bx, by, tx, ty in thorns:
        draw.polygon([(bx - 2, by), (tx, ty), (bx + 2, by)], fill=OUTLINE)
        draw.polygon([(bx - 1, by), (tx, ty), (bx + 1, by)], fill=HORN_BASE)
        draw.point((tx, ty), fill=HORN_TIP)

    # 5. Bioluminescent Runes / Spots on shell
    glow_col = GLOW_HOT if glow_pulse > 1.2 else (GLOW_BRIGHT if glow_pulse > 0.8 else GLOW_MID)
    halo_col = GLOW_DARK
    spots = [
        (cx - 14, shell_t + 11, 3),
        (cx - 4, shell_t + 9, 4),
        (cx + 5, shell_t + 12, 3),
        (cx - 8, shell_t + 16, 2),
    ]
    for sx, sy, r in spots:
        draw.ellipse([sx - r - 1, sy - r - 1, sx + r + 1, sy + r + 1], fill=halo_col)
        draw.ellipse([sx - r, sy - r, sx + r, sy - r + (r * 2)], fill=glow_col)
        draw.point((sx, sy), fill=GLOW_HOT)

    # 6. Head & Mandibles
    hx = cx + 16 + horn_thrust
    hy = cy + 2 + body_squash
    # Head dome
    draw.ellipse([hx - 4, hy - 8, hx + 10, hy + 6], fill=OUTLINE)
    draw.ellipse([hx - 2, hy - 6, hx + 8, hy + 4], fill=SHELL_DARK)
    draw.ellipse([hx, hy - 5, hx + 7, hy + 2], fill=SHELL_MID)

    # Glowing Eye
    draw.rectangle([hx + 4, hy - 3, hx + 7, hy - 1], fill=OUTLINE)
    draw.rectangle([hx + 4, hy - 3, hx + 6, hy - 1], fill=EYE_GLOW)
    draw.point((hx + 5, hy - 2), fill=EYE_HOT)

    # Great Horn / Stabbing Mandible
    horn_pts = [
        (hx + 6, hy - 5),
        (hx + 18 + horn_thrust // 2, hy - 10),
        (hx + 22 + horn_thrust, hy - 4),
        (hx + 12, hy - 1)
    ]
    draw.polygon(horn_pts, fill=OUTLINE)
    draw.polygon([(p[0] - 1, p[1]) for p in horn_pts], fill=HORN_BASE)
    draw.point((hx + 21 + horn_thrust, hy - 4), fill=HORN_TIP)

    # Lower Mandible / Jaw
    mand_y = hy + 3 + mandible_open
    draw.polygon([
        (hx + 4, hy + 2),
        (hx + 14 + horn_thrust // 2, mand_y + 2),
        (hx + 8, hy + 6)
    ], fill=OUTLINE)
    draw.polygon([
        (hx + 5, hy + 3),
        (hx + 13 + horn_thrust // 2, mand_y + 2),
        (hx + 8, hy + 5)
    ], fill=HORN_BASE)

    # 7. Front Legs (in front of body, foreground)
    # Animated opposite of back legs for insect tripod walk
    f1_off = -l1_off
    f2_off = -l2_off
    f3_off = -l3_off

    fore_legs = [
        # Rear fore leg
        [(cx - 14, cy + 5), (cx - 22, cy + 12 + f1_off), (cx - 24, cy + 20)],
        # Mid fore leg
        [(cx - 2, cy + 7), (cx - 4, cy + 14 + f2_off), (cx - 6, cy + 20)],
        # Front fore leg
        [(cx + 12, cy + 7), (cx + 18, cy + 13 + f3_off), (cx + 22, cy + 20)],
    ]
    for pts in fore_legs:
        draw.line(pts, fill=OUTLINE, width=3)
        draw.line(pts, fill=SHELL_LIGHT, width=2)
        # Joint highlight
        draw.point(pts[1], fill=HORN_BASE)
        # Claw tip
        draw.point(pts[2], fill=HORN_TIP)

def generate_all():
    sheet = Image.new("RGBA", (TOTAL_W, TOTAL_H), (0, 0, 0, 0))

    # Row 0: Idle (4 frames)
    # Gentle breathing/bobbing, glowing rune pulse, mandible twitch
    idle_configs = [
        {"squash": 0, "leg_phase": 0.0, "mandible": 0, "glow": 0.9, "thrust": 0},
        {"squash": 1, "leg_phase": 0.05, "mandible": 1, "glow": 1.2, "thrust": 0},
        {"squash": 2, "leg_phase": 0.08, "mandible": 2, "glow": 1.4, "thrust": 1},
        {"squash": 1, "leg_phase": 0.03, "mandible": 1, "glow": 1.1, "thrust": 0},
    ]
    for col, cfg in enumerate(idle_configs):
        frame = create_frame()
        draw = ImageDraw.Draw(frame)
        draw_beetle(
            draw,
            body_squash=cfg["squash"],
            leg_phase=cfg["leg_phase"],
            mandible_open=cfg["mandible"],
            glow_pulse=cfg["glow"],
            horn_thrust=cfg["thrust"]
        )
        sheet.paste(frame, (col * FRAME_W, 0 * FRAME_H))

    # Row 1: Walk (4 frames)
    # Tripod gait, legs stepping, body bobbing
    walk_configs = [
        {"squash": 0, "leg_phase": 0.00, "mandible": 0, "glow": 1.0, "thrust": 0},
        {"squash": -1, "leg_phase": 0.25, "mandible": 1, "glow": 1.1, "thrust": 1},
        {"squash": 0, "leg_phase": 0.50, "mandible": 0, "glow": 1.0, "thrust": 0},
        {"squash": -1, "leg_phase": 0.75, "mandible": 1, "glow": 1.1, "thrust": 1},
    ]
    for col, cfg in enumerate(walk_configs):
        frame = create_frame()
        draw = ImageDraw.Draw(frame)
        draw_beetle(
            draw,
            body_squash=cfg["squash"],
            leg_phase=cfg["leg_phase"],
            mandible_open=cfg["mandible"],
            glow_pulse=cfg["glow"],
            horn_thrust=cfg["thrust"]
        )
        sheet.paste(frame, (col * FRAME_W, 1 * FRAME_H))

    # Row 2: Charge / Attack (4 frames)
    # 0: Anticipation (pull back, crouch)
    # 1: Thrust Forward (lunge, horns extend, mandibles wide open)
    # 2: Impact / Snap (clamp mandibles, sparks)
    # 3: Recovery
    attack_configs = [
        {"squash": 3, "leg_phase": 0.1, "mandible": 0, "glow": 0.7, "thrust": -4},
        {"squash": -2, "leg_phase": 0.4, "mandible": 3, "glow": 1.5, "thrust": 8},
        {"squash": -1, "leg_phase": 0.6, "mandible": 0, "glow": 1.3, "thrust": 6},
        {"squash": 1, "leg_phase": 0.2, "mandible": 1, "glow": 1.0, "thrust": 2},
    ]
    for col, cfg in enumerate(attack_configs):
        frame = create_frame()
        draw = ImageDraw.Draw(frame)
        draw_beetle(
            draw,
            body_squash=cfg["squash"],
            leg_phase=cfg["leg_phase"],
            mandible_open=cfg["mandible"],
            glow_pulse=cfg["glow"],
            horn_thrust=cfg["thrust"]
        )
        sheet.paste(frame, (col * FRAME_W, 2 * FRAME_H))

    # Row 3: Defend / Curl (4 frames)
    # 0: Flinch / Shell drop
    # 1: Fully curled armored ball (glowing thorns flared)
    # 2: Curled pulse / vibration
    # 3: Uncurling
    for col in range(4):
        frame = create_frame()
        draw = ImageDraw.Draw(frame)
        if col == 0:
            # Drop low into defense
            draw_beetle(draw, body_squash=4, leg_phase=0, mandible_open=0, glow_pulse=0.9, horn_thrust=-2)
        elif col == 1:
            # Curled
            draw_beetle(draw, curled=True, glow_pulse=1.0)
        elif col == 2:
            # Curled high pulse
            draw_beetle(draw, curled=True, glow_pulse=1.4)
        elif col == 3:
            # Uncurling
            draw_beetle(draw, body_squash=3, leg_phase=0.1, mandible_open=1, glow_pulse=1.1, horn_thrust=0)
        sheet.paste(frame, (col * FRAME_W, 3 * FRAME_H))

    return sheet

if __name__ == "__main__":
    sheet = generate_all()
    output_path = "images/sprites/monsters/briar_beetle.png"
    sheet.save(output_path, "PNG")
    print(f"Saved sprite sheet to {output_path} ({sheet.size[0]}x{sheet.size[1]})")

    # Also generate animated GIFs for each animation state for easy previewing
    animations = {
        "idle": [sheet.crop((c * FRAME_W, 0, (c + 1) * FRAME_W, FRAME_H)) for c in range(COLS)],
        "walk": [sheet.crop((c * FRAME_W, FRAME_H, (c + 1) * FRAME_W, FRAME_H * 2)) for c in range(COLS)],
        "attack": [sheet.crop((c * FRAME_W, FRAME_H * 2, (c + 1) * FRAME_W, FRAME_H * 3)) for c in range(COLS)],
        "defend": [sheet.crop((c * FRAME_W, FRAME_H * 3, (c + 1) * FRAME_W, FRAME_H * 4)) for c in range(COLS)],
    }

    # Combined animated preview
    # Scale x3 for clear pixel-art presentation in previews
    scale = 3
    for name, frames in animations.items():
        scaled_frames = [f.resize((FRAME_W * scale, FRAME_H * scale), Image.NEAREST) for f in frames]
        scaled_frames[0].save(
            f"images/sprites/monsters/briar_beetle_{name}_preview.gif",
            save_all=True,
            append_images=scaled_frames[1:],
            duration=160,
            loop=0,
            disposal=2
        )
    print("Saved preview GIFs.")
