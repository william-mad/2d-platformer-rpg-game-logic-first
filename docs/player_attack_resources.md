# Player Attack Resources

The standing light combo now uses Resource data instead of separate hardcoded attack scripts.

## Replaced Files

The old hitbox scripts were removed:

- `player/scripts/attack_1.gd`
- `player/scripts/attack_2.gd`
- `player/scripts/attack_3.gd`

The old per-step state scripts were also removed:

- `player/states/attack_1.gd`
- `player/states/attack_2.gd`
- `player/states/attack_3.gd`

They were replaced by:

- `player/scripts/player_attack_hitbox.gd`
- `player/states/player_combo_attack.gd`
- `player/combat/attack_definition.gd`
- `player/combat/combo_definition.gd`

## Current Resources

Attack definitions live in `player/combat/attacks/`:

- `light_1.tres`
- `light_2.tres`
- `light_3.tres`
- `crouch_attack.tres`
- `sword_slash.tres`, `sword_overhead.tres`, `sword_thrust.tres`

Combo definitions live in `player/combat/combos/`:

- `standing_light_combo.tres`
- `crouch_combo.tres`
- `sword_combo.tres`

Equipment can override the standing/crouching combo through
`WeaponMovesetDefinition`. See `docs/equipment_movesets.md` for inventory controls,
heavy sword timings, independent XP and adding more weapons. Missing moveset
slots retain the player's base combo rather than returning an invalid attack.

## Standing Combo Mapping

`standing_light_combo.tres` maps to the old combo like this:

- Step 1: `light_1.tres`
- Step 2: `light_2.tres`
- Step 3: `light_3.tres`

Damage, knockout, collision masks and progression tags retain the existing
balance. Hand attacks now have six-pose pixel animations. Their startup, active
window, recovery and reach are authored around the moving fists. See
`art/player_attacks/README.md` for the frame and timing table.

## Editing An Attack

For discipline XP, rank-based speed, and the new recovery input settings, see
`docs/combat_mastery.md`. All four hand moves explicitly use `discipline_id =
&"unarmed"`; weapon equipment alone does not change an attack's discipline.

Open an `AttackDefinition` Resource and edit:

- `damage`
- `knockout_damage`
- `hitbox_size`
- `hitbox_offset`
- `startup_seconds`
- `active_seconds`
- `state_duration`
- `combo_window_seconds`
- `animation_name`
- `move_speed_multiplier`
- `collision_mask`
- `tags`
- `show_contact_effect`
- `hit_stop_seconds`

`PlayerComboAttackState` owns the attack clock. It seeks the animation from that
clock, opens the hitbox after startup, and closes it at recovery. One immediate
bounded overlap query catches targets already touching the fist; subsequent
overlap signals share the same per-victim deduplication. Canceling the state
cancels its hitbox and leaves no delayed startup callback.

A released attack tap buffers one follow-up. The next step can begin during
`combo_window_seconds` at the end of the state, after the active hit window has
finished. Each tap queues at most one step. Facing is committed for the current
strike; held reverse input is applied after it or at the start of the next step.
The feet stop on recovery, when dash cancellation is available. The cross also
honors its existing `allow_ground_jump_cancel` flag during recovery.

The hitbox still owns damage, equipment multipliers, source attribution and
per-victim hit deduplication. Its default `activate()` API retains timed expiry
for independent callers; the combo passes `auto_expire = false` and closes it
from its shared animation clock. Directional contact bursts are separate from
swing art and only spawn for valid damageable contacts with positive attack
damage. They use the captured attack facing, not the player's later facing or
the target root's position.

`hit_stop_seconds` requests a short shared world pause through `PauseSystem`,
once per swing. It defaults to zero for unrelated attack definitions. The four
hand attacks use 25–45 ms. The pause freezes physics, the attack clock, world
time and the first impact frame together. The pause owner uses real time to
resume, preserves other clock locks, and hands ownership to menus without
automatically closing them. Desktop directions remain held; attack taps,
double-tap direction events and both rope endpoint press/releases made during
hit-stop are replayed after resume without mutating held input state. The PC
rope handlers and physics are unchanged. No global time-scale changes are used.

## Crouch Attack

`crouch_attack.tres` is a low melee attack with no knockout damage. It uses the
same generic hitbox and combo state as the standing combo, with a dedicated
`crouch_attack` animation and the crouched collision stance throughout the move.

When the crouch attack finishes:

- if the crouch button is still held and the player is on the floor, the player returns to crouch
- otherwise the player returns to idle or fall

## Adding More Attacks

To add another standing, crouched, or airborne attack:

1. Create a new `AttackDefinition` Resource.
2. Add it to a `ComboDefinition`, or make a new combo Resource.
3. Assign that combo/index to a `PlayerComboAttackState` node in the player scene.
4. Only write a new script when the attack has behavior the generic hitbox cannot represent.
