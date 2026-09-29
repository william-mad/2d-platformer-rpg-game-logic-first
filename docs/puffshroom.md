# Puffshroom (Poisonous Kamikaze Mushroom)

A fragile rusher for the little-monsters arc: it waddle-rushes its target,
plants and **inflates** as a fuse telegraph, and detonates into a poison cloud.
The entire fight is a race against the fuse.

## Fight loop

1. **Alert rush** — it spots the player within 480px (fast 0.4s re-scan: it
   never stands blind) and waddle-rushes with a surge/ease sway (constant
   ground pressure, unlike the slime's big windup hops). Small charm hops keep
   it lively.
2. **Fuse** — within 78px it lights up **instantly** (no decision delay): it
   inflates from 1x to 1.7x, shifts from tan to toxic green, and pulses red
   faster and faster as the 0.8s fuse burns down. It keeps creeping toward its
   target at 70px/s while inflating, so walking away is not free.
3. **Defusal** — any damage during the fuse knocks the air out of it: the
   progress halves, it staggers, and re-inflates from there. Aggressive play
   defuses it.
4. **Chain reaction** — a detonation lights every other live puffshroom inside
   the blast radius; chained ones light up for a 0.18s beat, then pop with
   their own blast, rippling outward into one big explosion. Clusters are
   ambush traps: split them or die together.
5. **Outcomes**
   - **Killed before the fuse ends**: harmless pop, drops 1-2
     `toxic_puff_sac` (loot table `data/loot_tables/puffshroom_loot_table.tres`)
     plus `enemy_kill.puffshroom` XP (3 global / 4 combat).
   - **Fuse completes**: blast (110px radius, 2.0 damage, 25 knockout) plus a
     lingering `PoisonCloud` (~4s, 0.35 damage every 0.5s, 85px radius).
     A self-detonation drops **no loot** — killing it in time is the reward.

Never hurts other monsters; the blast and the cloud only threaten players,
NPCs, and props. If a puffshroom bursts near the monster bell, the bell rings.

## Spawner

- `scripts/monsters/puffshroom_hourly_spawner.gd` — daytime window (06:00-19:00),
  12% per hour, max 2 live. Placed in `realtest1.tscn` next to the other
  spawners; slimes own the edges by day, puffshrooms join them, sporelings own
  the night.
- `scenes/things/puffshroom_spawner.tscn` (`C: PUFF` debug pad at x=2240).

## Verification

```
godot --headless --path . --script test_puffshroom_runtime.gd
```

Covers identity, rush approach, fuse trigger/inflation, defusal by damage,
detonation (blast + cloud + no loot), death-before-detonation (loot, no cloud),
cloud ticks (players yes, monsters no), spawner window/cap/dedupe, and the
item/loot/XP resources.

## Art hookup (for the finished illustrations)

Everything visual lives under `BodyVisual` in `scenes/monsters/puffshroom.tscn`:

- `BodyVisual/PuffshroomSprite` is an `AnimatedSprite2D` wired to
  `images/sprites/monsters/puffshroom_frames.tres` (currently empty). Author
  frames into it exactly like `mushroom_frames.tres` was authored for the
  sporeling; the placeholder polygons below auto-hide as soon as any animation
  has frames (see `_hide_placeholder_if_art_exists` in the script).
- `BodyVisual/Placeholder` is the temporary polygon art (body, spots, sprout,
  shadow). Delete it once the sprite frames exist.
- Animation names the script requests (all guarded — missing ones are skipped):
  `idle`, `walk`, `fuse_loop`, `blast`, `hurt`. The fuse inflation itself is
  driven by code (`_apply_fuse_visual` scales `BodyVisual` from 1x to 1.7x), so
  a single looping "fuse" pose is enough — the scale-up reads on top.
- The collision capsule (16x32 at y=-16) and HP bar offsets are sized for the
  current placeholder footprint; revisit them if the finished art is larger.
