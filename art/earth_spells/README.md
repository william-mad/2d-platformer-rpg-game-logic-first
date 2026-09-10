# Earth spells

Drawn with LibreSprite 1.2's integer pixel API. The casting poses use the existing
walking character's palette and original hair/face pixels; their provenance is
unchanged. The stone, dust, cracks and impact pixels are original project art.
There are no generated images, filtered rotations, lights or soft particles.

| Spell | Charge | Casting frames | Release | Effect |
| --- | --- | --- | --- | --- |
| Rock | One third | 0–5 | 180 ms | Four tumbling poses, short trail, five-frame shatter |
| Moving wall | Two thirds | 6–11 | 200 ms | Stone rises from the ground, pushes forward and sheds dust |
| Earthquake | Full | 12–17 | 240 ms after grounding | Two pulses of ground cracks, lifted stone and upward hit debris |

Each cast has six poses with weight transfer. The wall uses both hands; the
quake raises both fists and folds the hips/knees into a ground strike. Airborne
quakes retain the original downward slam and start their windup on landing.
The state seeks the animation from its own clock so release matches the contact
pose even if a mobile frame crosses the release deadline. Facing stays committed
until the cast ends. A separate CastSprite participates in damage flashes and
returns to the usual movement/idle/combat visuals on exit.

Mana costs, charge thresholds, damage scaling, knockout, collision masks, wall
push, spell ranges and the earthquake's two radial damage pulses are retained.
Ground cracks are presentation: the quake still affects airborne hurtboxes in
its existing radius. Each victim receives one damage application per pulse.

Confirmed hits request at most one shared hit-stop per cast: rock 25 ms, wall
40 ms, quake 45 ms. PauseSystem retains ownership and its existing total cap.
Wall expiry sheds chips without a contact flash. Rock misses expire quietly.
Earthquake shake has one additive owner per camera, restores the baseline, and
cannot accumulate competing tweens when casts overlap.

The quake replaces 56 CPU particles and continuous vector rings with eight
cropped ground tiles per pulse at the default radius. Its collision query is
allocated once per cast and run only for the two damage pulses. Contact visuals
are capped at eight per pulse/wall; the cap does not skip damage. Wall collision
shape updates stop once growth completes. All textures use nearest filtering,
lossless imports and no mipmaps.

Rock uses one bounded shape sweep per movement step instead of delayed Area2D
overlap notifications. Wall sweeps solid obstacles and retains its hurtbox
monitoring/push behavior. This catches terrain along the travel path and places
shatter pixels at the reported contact, including TileMapLayer terrain. Source
collision exceptions are collected once at launch. Wall sweeps leave a tiny
floor clearance so it can emerge and travel along the ground.

## Editable sources

The `.aseprite` files contain real animation frames. `player_casts.aseprite`
contains three consecutive groups of six 100 × 100 poses, with feet on row 99.
The other source files export horizontally:

| Source | Cell size | Durations in ms | Anchor |
| --- | --- | --- | --- |
| rock | 64 × 48 | 70, 70, 70, 70 | Rock centre (40, 24) |
| wall | 80 × 144 | 80, 80, 80, 80 | Body x=6–73, ground y=140 |
| impact | 80 × 64 | 40, 50, 50, 60, 60 | Contact (24, 32), travels right |
| quake | 100 × 64 | 70, 70, 70, 70, 70, 70 | Ground y=48 |
| dust | 80 × 32 | 80, 80, 80, 80 | Ground y=24 |

From the project root, regenerate the pixel sheets:

```sh
libresprite --batch --script art/earth_spells/build_effects.js
libresprite --batch --script art/earth_spells/build_casts.js
```

Or export edited native files (replace `rock` with the desired effect name):

```sh
libresprite --batch art/earth_spells/rock.aseprite --sheet-type horizontal \
  --sheet images/sprites/effects/earth/rock.png
libresprite --batch art/earth_spells/player_casts.aseprite --sheet-type rows \
  --sheet-width 600 --sheet images/sprites/characters/player/player_casts.png
```

Casting pose durations are 90/90/60/80/70/60 ms for rock,
100/100/70/80/60/40 ms for wall, and 120/120/60/120/120/80 ms for quake.
Timing changes must also update `player/player.tscn` and the corresponding
release/recovery values in `player/states/special_attack.gd`.

## Phone check

Hold ATTACK and release at one third, two thirds and full charge. Try each in
both directions against the dummy or a monster. Rock should shatter at contact;
wall should rise, push and crumble; earthquake should visibly strike the ground
and pulse twice. Jump before releasing a full charge to check the air slam.
Then walk, punch and open a menu to check that ordinary controls resume.

Focused automated coverage: `test_player_earth_spells_runtime.gd` exercises real
rock sweeps and wall overlaps, hurtbox deduplication, source/knockout/magic tags,
terrain contact, charge selection, cast cancellation, airborne poses, pulse
deadlines, camera restoration and effect cleanup. The existing hand-attack suite
checks that the added casting visual does not disturb normal attacks.
