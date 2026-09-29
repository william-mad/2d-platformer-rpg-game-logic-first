# Spore Rocket (flying kamikaze variant)

The puffshroom's airborne cousin: a planted mushroom-rocket that launches
straight up when it perceives the player, tips over mid-air, and homes in like
a missile. No poison — the threat is a single big impact blast.

## Fight loop

1. **Dormant** — it sits planted and scans every 0.4s (never stands blind).
2. **Windup** — perceiving a player within 480px starts a 0.35s pressurizing
   tremble: the only grounded warning, and the moment to start repositioning.
3. **Launch** — it fires straight up at 520px/s for 0.3s. Collision switches to
   terrain + players/NPCs only; it can never be blocked by other monsters.
4. **Homing flight** — simple missile steering: each frame the velocity turns
   toward the target at a capped rate (`flight_turn_rate` 3.4 rad/s at
   520px/s = a ~153px turning radius). The body visually rotates to face its
   flight direction, so the finished art should be authored facing up.
   Dodging works by forcing an overshoot: the turn radius means a well-timed
   dash pushes its closest pass outside the blast.
5. **Impact** — the first thing it touches (terrain, player, NPC) — or a
   target passing within the 45px proximity fuse — detonates it:
   **200px radius, 4.0 damage, 45 knockout** via `apply_radial_damage`, with a
   one-shot `ImpactBurst` visual (orange flash + expanding ring). No poison,
   no lingering zone.
   A rocket that never hits anything self-detonates after
   `flight_timeout_seconds` (4s).

## Loot rules

- Killed on the ground (before launch): drops 1-2 `toxic_puff_sac` +
  `enemy_kill.spore_rocket` XP (4 global / 5 combat).
- Shot down mid-flight: harmless pop, payload burns up — no loot, no blast.
  The reward is not being hit by 4.0 damage.
- Impact: no loot either. Dodge it or it hurts.

## Spawner

- `scripts/monsters/spore_rocket_hourly_spawner.gd` — daytime window
  (06:00-19:00), 8% per hour, max 2 live. Placed in `realtest1.tscn` next to
  the other spawners (x=2100 pad, `C: ROCKET`).

## Art hookup

Same pattern as the sporeling/puffshroom: `BodyVisual/SporeRocketSprite` is an
`AnimatedSprite2D` wired to the empty
`images/sprites/monsters/spore_rocket_frames.tres`; author frames into it and
the polygon placeholder (`BodyVisual/Placeholder`) auto-hides
(`_hide_placeholder_if_art_exists`). Animation names the script requests:
`idle`, `launch` (windup + blast-off), `fly`, `hurt`, `blast`. **Author the
rocket facing up** — the script rotates `BodyVisual` to the velocity direction
during flight. The collision capsule (12x28) and HP bar are sized for the
placeholder; revisit them with the final art.

## Verification

```
godot --headless --path . --script test_spore_rocket_runtime.gd
```

Covers identity, dormant start, perception-triggered launch, upward launch
velocity and collision mask, homing turn + body rotation, impact blast damage
on a player, terrain impact, flight timeout self-detonation, ground-kill loot,
air-kill suppression (no blast, no loot), spawner window/cap/dedupe, and the
loot/XP resources.
