# Player crouch and ledge grab

Eight poses drawn with LibreSprite's integer pixel API, using the existing
walking palette and the idle character's face/hair pixels. No smoothed scaling
or rotated body parts are baked into the art. Original character provenance
still applies.

`images/sprites/characters/player/player_stances.png` is a 400 × 200 sheet:
four columns, two rows, 100 × 100 cells. StanceSprite sits at `(0, -50)`.

| Frames | Use | Playback |
| --- | --- | --- |
| 0, 1, 2 | Crouch: lower, compress, settle | 0, 60, 120 ms; finish at 160 ms |
| 2, 3 | Crouch: held breathing | 900 ms per pose |
| 4, 5, 6 | Ledge: catch, take weight, settle | 0, 80, 160 ms; finish at 240 ms |
| 6, 7 | Ledge: held breathing | 800 ms per pose |

Crouch feet remain on cell row 99. Ledge hands remain fixed at row 36,
matching the existing grab segment at player-local y = -64. The elbows, hips
and knees settle around those anchors. Both animations mirror with facing;
direction input cannot flip the player or the supporting detector during a grab.

Held loops begin when the entry animation finishes. Crouch release is immediate;
there is no input lock or extra movement delay. Returning from a low punch or
landing goes straight to the low stance. Rolls reuse that stance, with their
visual pivot at the crouched body's center and the original transform restored
on exit. All sprites participate in hiding and damage feedback.

Jump keeps the 1/3/3/1 pose structure and velocity thresholds. Sampling now happens
after physics movement, and repeated samples of the same pose skip property-track
evaluation. Punches and spells use the same discrete sampler; their independent
damage/release clocks are unchanged. The helper reads keys from the scene's
animations and falls back to normal seeking for multi-track or non-discrete
animations. Float tolerances preserve exact contact frames.

Jump strength, gravity, mobile buffering, coyote time, early release, collision
dimensions and ledge drop/jump controls are unchanged. The existing jump/fall
ledge collider is updated only when its enabled state changes, before movement.

## Editing

`player_stances.aseprite` contains eight editable frames. The native preview
durations also include the two held poses. `stances_preview.gif` illustrates
both animations with a fixed floor/ledge; it is not a gameplay recording.

Rebuild from the repository root:

```sh
libresprite --batch --script art/player_stances/build_stances.js
```

Export edits from the native source:

```sh
libresprite --batch art/player_stances/player_stances.aseprite --sheet-type rows \
  --sheet-width 400 --sheet images/sprites/characters/player/player_stances.png
```

Focused runtime checks cover crouch/low-punch/roll transitions, real ledge contact
on both sides, facing stability, jump/drop exits, hiding/damage effects, complete
jump/landing motion, mobile controls, hand-attack timing and all three earth spells.

On phone: hold/release down, punch while crouched, dash into a roll, grab an edge
from either direction, move the thumb away while hanging, then jump or drop.
Also try a full jump, a short released jump and fast fall while moving.
