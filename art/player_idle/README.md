# Player idle

Drawn with LibreSprite 1.2's pixel API, using frame 2 of the existing
`images/sprites/characters/player/player_edit1.png` walking sheet as the reference.
The hair, face, shirt and hand come from that frame. The shorts hems, legs and feet
are redrawn into a standing pose using the same palette. No external art was added;
the reference asset's existing provenance still applies.

- `player_idle.aseprite`: editable six-frame animation, 100 × 100 pixels per frame.
- `build_idle.js`: reproducible pixel drawing instructions for LibreSprite.
- `preview.gif`: enlarged preview using nearest-neighbor scaling.
- Game texture: `images/sprites/characters/player/player_idle.png`, a transparent
  600 × 100 horizontal sheet with 12 opaque colors from the walking reference.

The loop lasts 3.4 seconds: rest (1100 ms), breathe in (700 ms), rest (800 ms),
half blink (60 ms), blink (80 ms), rest (660 ms). Breathing moves the head and
upper torso one pixel; the feet stay on row 99, matching the walking sheet.

Open the `.aseprite` file in LibreSprite to edit pixels or timing. From the project
root, export the game texture with:

```sh
libresprite --batch art/player_idle/player_idle.aseprite \
  --sheet-type horizontal --sheet images/sprites/characters/player/player_idle.png
```

To rebuild the original drawn strip instead, run:

```sh
libresprite --batch --script art/player_idle/build_idle.js
```

The Godot `idle` animation stores the six frame times in `player/player.tscn`.
Keep these in sync if the native animation's durations change. `IdleSprite` uses
the same 100-pixel cells and position as `MovementSprite`; facing, damage flashes
and active-sprite effects include the new sprite.

Quick in-game check: stand still long enough to see the blink, walk in each
direction and stop, then attack, dash, crouch and hide/exit a hiding spot.
