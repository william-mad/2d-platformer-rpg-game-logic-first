# Player sword attacks

Editable native Aseprite animations for the PC player's wooden training sword.
The face/hair pixels come directly from the existing `player_idle.png`; the
shirt, shorts, limbs and feet use the existing player palette and pixel scale.
The new wooden blade adds a warm midtone and pale grain highlight. No original
player sprite sheet is resized or overwritten.

Motion reference: [Medieval Warrior Pack by LuizMelo](https://luizmelo.itch.io/medieval-warrior-pack),
whose author explicitly licenses the pack CC0. Its side-view attack silhouettes
inspired the windup/contact/follow-through separation, not the character design.
No downloaded warrior character pixels are included in the game sheet. The
existing project's provenance continues to apply to the retained player pixels.
The public preview GIF is retained as `reference_medieval_warrior_cc0.gif` for
traceability. `reference_motion_preview.png` shows six sampled attack poses from
its 16 frames; `inspect_reference.lua` reproduces this reference-only preview.
These reference files are not used by the runtime or the player-art build.

## Files and layout

- `player_sword_attacks.aseprite`: 18 animation frames with named tags and separate
  body, sword/grip, and optional motion-accent layers.
- `build_sword_attacks.lua`: reproducible, integer-pixel Aseprite drawing source.
- `validate_sword_attacks.lua`: native/export consistency, timings, tags, bounds,
  baseline and weapon-tip validation.
- `contact_sheet.png`: all 18 poses on a dark checkerboard.
- `contact_preview.png`: the three contact poses at nearest-neighbor 2x for QA.
- Game export: `images/sprites/characters/player/player_sword_attacks.png`.

The transparent game sheet is **1152 x 432**, six columns by three rows. Each cell
is **192 x 144**. The player's feet remain at row **143**; the player body is not
upscaled. The player's original 100 x 100 coordinate system is translated by
`(46, 44)`, placing the same origin at `(96, 144)`. A centered game sprite uses
position `(0, -72)`. The wider canvas accommodates the sword, not a larger body.

| Tag | Frames (zero-based) | Pose durations (ms) | Contact window | Contact blade-tip reach |
| --- | --- | --- | --- | --- |
| sword_slash | 0-5 | 90, 80, 50, 50, 120, 170 | 170-270 ms | +63 px |
| sword_overhead | 6-11 | 130, 110, 70, 50, 150, 210 | 240-360 ms | +78 px |
| sword_thrust | 12-17 | 110, 90, 60, 50, 170, 220 | 200-310 ms | +92 px |

These slower base timings deliberately give the sword weight. The contact poses
stay crisp; anticipation and recovery carry most of the extra duration. Sword
mastery speeds the same clock up, without affecting hand-to-hand or spell timing.

Frames 2 and 3 within each group are contact/follow-through. The cuts show a
rotating one-handed slash and a raised, two-handed downward chop; the thrust
uses a wider planted stance and long, straight extension. The blade, grip and
arms change direction, rather than putting a longer weapon on existing punches.
All feet are planted at the original baseline. The rightmost blade tip is three
pixels inside the cell edge. Windups can extend above or behind the damage box;
only contact frames should deal damage.

## Rebuild

Run from the repository root. The user's supplied Aseprite was verified as
1.3.14-beta1; no executable or third-party editor was downloaded for this work.

```powershell
& 'C:\Users\USUARIO\Downloads\D\Aseprite-SteamRIP.com\Aseprite\Aseprite.exe' --batch --script art/player_sword_attacks/build_sword_attacks.lua
```

The script overwrites only the new native source, its generated previews, and
the sword sheet. To preserve manual native edits, export the native animation
instead of rebuilding from Lua:

```powershell
& 'C:\Users\USUARIO\Downloads\D\Aseprite-SteamRIP.com\Aseprite\Aseprite.exe' --batch art/player_sword_attacks/player_sword_attacks.aseprite --sheet-type rows --sheet-columns 6 --sheet images/sprites/characters/player/player_sword_attacks.png
```

Validate the native/export pair from the project root:

```powershell
& 'C:\Users\USUARIO\Downloads\D\Aseprite-SteamRIP.com\Aseprite\Aseprite.exe' --batch --script art/player_sword_attacks/validate_sword_attacks.lua
```

When editing timings, also update the matching `AttackDefinition` and animation
frame keys: the gameplay attack clock controls poses and hitbox activation.
Do not resize these cells or move the feet without updating the sprite layout.
