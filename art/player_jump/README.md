# Player jump and landing

Eight poses drawn with LibreSprite 1.2's integer pixel API, using the walking
character's palette and original hair/face pixels. Knees, hips, ankles and arms
are posed independently: load, push off, tuck, float, descend, extend, brace,
then absorb contact. The original character art's provenance still applies.

The runtime sheet is `images/sprites/characters/player/player_jump.png`:
400 × 200 pixels, four columns and two rows of 100 × 100 cells. AirSprite sits
at `(0, -50)`. Windup and landing feet stay on pixel row 99. The visual squash
does not resize the player or change any collision shape.

| Frame | Pose | Jump animation key |
| --- | --- | --- |
| 0 | Windup | 0.00 |
| 1 | Rising: push off | 0.05 |
| 2 | Rising: gather the legs | 0.20 |
| 3 | Rising: near the apex | 0.35 |
| 4 | Falling: open the limbs | 0.50 |
| 5 | Falling: lower the feet | 0.65 |
| 6 | Falling: brace | 0.83 |
| 7 | Landing: absorb contact | 1.00, contact only |

The existing frame-selection logic is retained. Jump maps vertical velocity
from `-active_jump_velocity..0` to timeline `0..0.5`; Fall maps `0..1000` to
`0.5..1`. AnimationPlayer remains paused. The states sample after physics movement,
using `Player.seek_animation_pose` to select the authored discrete frame directly.
The helper caches key times and writes the sprite only when the selected key
changes; it does not re-evaluate property tracks every rendered frame. Backward
velocity changes select the correct pose without reverse-seek traversal.
There is no fixed airborne animation loop or extra takeoff delay. A short jump
may use fewer descent poses than a long jump, as dictated by its velocity.

Fall clamps the result below 1.0, so even a very fast fall cannot show the
landing frame in midair. Negative velocity after an aerial action can still
select a rising pose; only a new jump uses the windup. Both states apply their
initial pose immediately on entry.

Actual floor contact shows frame 7 for 80 ms through PlayerAirVisual. The
underlying ground state and its animation continue normally. Walking/running
remain available; jumping, attacking, casting, dashing or hiding replace the
pose immediately. The helper processes only during those 80 ms and respects
scene pause. Ledge-grab and earthquake slam poses retain their own behavior.

Jump strength, early-release height control, mobile/walk/run profiles, coyote
time, gravity, fast fall, air control and collision dimensions are unchanged.
The new sprite shares facing, hiding and damage-flash handling with the others.

## Editable source and preview

`player_jump.aseprite` contains eight editable frames. Native preview durations
are 50, 150, 150, 150, 150, 180, 170 and 80 ms. They correspond to the timeline
intervals for convenient editing; gameplay samples by velocity instead.

`jump_preview.gif` is an illustrative arc in both directions, composed from the
authored pixels. It is not a gameplay recording or a replacement motion curve.

Rebuild the sheet from the project root:

```sh
libresprite --batch --script art/player_jump/build_jump.js
```

Export edits to the native animation:

```sh
libresprite --batch art/player_jump/player_jump.aseprite --sheet-type rows \
  --sheet-width 400 --sheet images/sprites/characters/player/player_jump.png
```

The focused jump runtime check covers a complete jump and landing, velocity
frame selection, fast falls, early release, coyote/ledge jump preservation,
landing movement and interruption, visibility and damage flashes. Existing
mobile movement tests also cover the run profile and authored intro walking.

On the phone, try a full jump, an early release, fast fall, and landing while
holding a direction. Try jumping or attacking again as soon as you land.
