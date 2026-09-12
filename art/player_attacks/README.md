# Hand attacks

Made with LibreSprite 1.2's integer pixel API, based on the player's walking
character and the matching idle. The original hair/face pixels are retained;
the shirt, arms, fists, shorts, knees and feet are posed for each strike. The
character uses only the walking palette. The existing source art's provenance
still applies; no external character art was added.

`player_attacks.aseprite` is the editable 24-frame source. Its six-frame groups
are jab, cross, finishing body punch and low punch. Every group contains load,
drive, contact, follow-through, recoil and settle poses. The hips shift and turn
under the shoulders, with bent knees and a pivoting rear foot. Pixel resampling
and antialiasing are not used.

The game sheet is `images/sprites/characters/player/player_attacks.png`:
600 × 400 pixels, six columns and four rows of 100 × 100 cells. Like the walking
and idle sprites, the feet remain on row 99 and the node sits at `(0, -50)`.

| Attack | Frames | Pose durations (ms) | Damage window (ms) | Earliest chain (ms) |
| --- | --- | --- | --- | --- |
| Jab | 0–5 | 50, 40, 40, 30, 80, 120 | 90–160 | 220 |
| Cross | 6–11 | 60, 50, 40, 40, 90, 120 | 110–190 | 260 |
| Finisher | 12–17 | 80, 60, 50, 40, 110, 140 | 140–230 | — |
| Low punch | 18–23 | 60, 40, 40, 40, 70, 110 | 100–180 | — |

`combo_preview.gif` shows the standing combo with buffered follow-ups and a
longer final rest for viewing. `low_preview.gif` shows the crouched attack.

To rebuild the game sheet and the separate contact burst from the project root:

```sh
libresprite --batch --script art/player_attacks/build_attacks.js
libresprite --batch --script art/player_attacks/build_impact.js
```

To export edits from the native animation:

```sh
libresprite --batch art/player_attacks/player_attacks.aseprite \
  --sheet-type rows --sheet-width 600 \
  --sheet images/sprites/characters/player/player_attacks.png
```

When changing timing, update the corresponding `AttackDefinition` resource and
the frame keys in `player/player.tscn`. The attack state explicitly seeks the
animation from its own elapsed time, so the pose and hit window share a clock.

The four-frame `punch_impact.png` is a separate 96 × 24 texture. Its 24 × 24 cells
show compressed contact, expansion, outward streaks and dissipation. The bright
core is at `(12, 12)` and the burst travels right. The hitbox captures facing at
attack activation and mirrors the burst for left strikes, with no filtered
rotation. It places the core at the contacted hurtbox, rather than at the
target's feet. Each victim gets one burst; misses get none.

`punch_impact.aseprite` is the editable four-frame source, with durations of
30, 40, 40 and 30 ms. `impact_preview.gif` shows both directions with the contact
frame held longer to illustrate hit-stop. Export native edits with:

```sh
libresprite --batch art/player_attacks/punch_impact.aseprite \
  --sheet-type horizontal --sheet images/sprites/characters/player/punch_impact.png
```

Positive-damage contacts also request a brief shared world stop: jab/low punch
25 ms, cross 33 ms, finisher 45 ms. At lower frame rates this rounds up to the
next displayed frame. The contact pose and first burst frame hold together;
then the burst runs for 140 ms. The effect does not move the camera.

`PauseSystem` owns hit-stop separately from manual/menu pauses and releases it
using real time. Each swing requests it once, even when it hits several victims.
Concurrent requests use the longer stop instead of adding durations, with a
60 ms cap. Scene transitions and deleting the attacker cancel the temporary
pause. Clock locks owned by other systems remain intact.

Mobile controls retain held directions during hit-stop. Combat taps are buffered
and delivered to the same player after resume, without changing held-key state.
Opening a modal discards these buffered taps and takes over the pause. The
`hit_stop_enabled` and `maximum_hit_stop_seconds` exports on `PauseSystem`, plus
each attack's `hit_stop_seconds`, control its strength without altering damage.

## In-game check

Tap ATTACK for a jab and tap twice more for the cross and finisher. An early tap
buffers one follow-up; it does not skip startup. Hold a direction to step gently
into the strike. Reverse input turns the player after the committed strike.
Crouch and tap ATTACK to hit low targets. Check both directions against the dummy
or a monster, then swing out of range to see that the spark only accompanies
contact. Charging special attacks outside the combo keeps its existing controls.
