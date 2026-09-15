# Equipment and heavy sword combat

## Playing

Open inventory with **I**. Select the Wooden Sword and click **Equip**, or drag
its backpack tile into the **WEAPON** slot. Clicking the occupied weapon slot
unequips it; clicking it empty equips the currently selected weapon. The starter
inventory already contains a wooden sword. Existing saves retain their inventory;
this feature does not grant extra items or automatically equip them.

The equipped item remains owned in the backpack and shows an **E** badge. Its
single copy is reserved, so dumping/selling cannot consume it while equipped.
Drops from other inventories, incompatible items, unavailable copies and stale
drag payloads are rejected. Weapon is the only supported equipment slot for now.
The slot scene is reusable when further slot support is implemented.

## The three-hit combo

Equipping the wooden sword changes the standing attack sequence. Unequipping
restores the existing punches. Attack input is unchanged: completed Z taps queue
one next strike. Held Z and charged releases retain their existing mana behavior.

| Move | Forward reach | Startup | Contact window | Full base duration |
| --- | ---: | ---: | ---: | ---: |
| Horizontal slash | 63 px | 0.17 s | 0.10 s | 0.56 s |
| Overhead cut | 78 px | 0.24 s | 0.12 s | 0.72 s |
| Long thrust | 92 px | 0.20 s | 0.11 s | 0.70 s |

All three extend beyond the longest hand attack (47 px). Their damage shapes are
also different: a medium horizontal cut, tall overhead sweep, and long narrow
thrust. These are deliberately heavy base timings: anticipation and recovery
are slower than fists, while contact remains crisp. Buffered taps can chain in
the last 0.18/0.20 seconds of the first/second move; they cannot skip contact.
Existing late-finisher, movement and escape buffers remain available.

Sword mastery raises attack rate to 1.15x at rank 5. This scales poses and hitboxes
together and never alters shared attack resources. Each strike snapshots its own
rate, so leveling on contact does not suddenly retime that strike.

Changing equipment cancels only an active melee state and its hitbox/buffers.
It does not cancel a spell, modify mana charging, or change rope/locomotion state.
The sword currently replaces standing moves only; crouching retains the existing
low unarmed attack and earns unarmed XP. No aerial sword moves are added.

## XP and saves

Accepted sword hits earn **Sword** mastery, independently of **Hand-to-Hand**:
one XP per accepted dummy hit, and one per accepted combat hit. The cumulative
rank thresholds are 0, 50, 150, 300 and 500. Misses and duplicate hurtboxes do not
award extra XP. The existing mastery notice shows Sword progress and rank-ups.

The lifetime dummy counter stays shared across disciplines. Its existing global
XP ladder remains 10 hits = +1, 20 = +2, 30 = +3, etc., paid once per milestone.
Dad's watched-hit conversations and rewards stay shared as well. There is no
second global payout just because the player switches weapons.

Equipment uses its existing item-ID save data; mastery uses the existing skill-XP
dictionary. Sword XP starts at zero in older saves, since old mixed hits cannot
be reliably assigned a weapon. Loading does not replay rewards or rank notices.

## Editing and extending

- `ui/inventory/inventory_equipment_slot.tscn`: slot appearance and labels.
- `ui/inventory/player_inventory_screen.tscn`: PC inventory arrangement.
- `data/items/equipment/wooden_sword.tres`: item's equipment profile and moveset.
- `player/combat/movesets/sword.tres`: standing/crouching combo routing.
- `player/combat/combos/sword_combo.tres`: ordered attack definitions.
- `player/combat/attacks/sword_*.tres`: reach, timings, movement, damage and tags.
- `data/progression/skill_domains/sword.tres`: Sword XP and mastery speed curve.
- `art/player_sword_attacks/player_sword_attacks.aseprite`: layered native art.

Another weapon can point its `EquipmentProfile.moveset` to another
`WeaponMovesetDefinition`. Assign standing/crouching `ComboDefinition` resources
and give their attacks an explicit `discipline_id`. An empty moveset slot falls
back to the corresponding base combo. The current player has three standing
states and one crouching state; longer combos require additional state nodes.
New animations need matching player animation tracks and visual routing; weapon
selection itself needs no new player input or per-weapon combat state script.

Equipment's existing applicable-tag damage/knockout modifiers still apply after
attack selection. Wooden Sword retains its 1.5x melee damage multiplier; its
slash/cut/thrust base damage is 1.5/2/3 (effective 2.25/3/4.5). Crouching fallback
retains that existing melee bonus but remains an unarmed discipline attack.

The sword uses an expanded transparent canvas at native pixel scale, with the
original player's feet anchor. Existing PC art, dimensions, collision shapes,
fonts, mana and rope configuration remain unchanged. See the art folder's README
for Aseprite rebuild/export instructions and the CC0 motion-reference provenance.

## Verification

`test_inventory_equipment_drag_runtime.gd` covers click/drop behavior, ownership,
reservations, stale payloads, unsupported slots, food compatibility and PC fit.
`test_player_sword_combat_runtime.gd` covers real collision reach, all 18 poses,
heavy timing, combo transitions, facing, damage flash, equipment interruption,
independent XP, global dummy milestones, saves and unchanged mana release tiers.

The focused five suites, ten combat/XP/dummy/mana/rope regression suites and three
locomotion-animation suites all passed (18 distinct suites). Mouse dragging also
passed through Godot's real Control input path, not just direct callback tests.
The rendered inventory was checked at the native 754 x 496 PC viewport.
The PC preservation check passes with 43 protected files; only the explicitly
requested inventory screen was exempted from its former exact-layout check.
Godot still reports an environment certificate-store warning and some existing
resource-teardown warnings; these are not hidden by the test runner.
