# Combat disciplines, mastery XP and attack responsiveness

## Implemented scope

This implements reliable attack attribution, independent unarmed/sword mastery
and baseline recovery buffering. Equipped sword moves and inventory controls are
described in `docs/equipment_movesets.md`. It does not add branching combo unlocks
or new input bindings. Mana charging/thresholds/costs, rope behavior, dummy
rebound/knockdown, PC sprite scale, global XP and Dad's five rewards stay intact.

## Where to tune it

Open `data/progression/skill_domains/unarmed.tres` or `sword.tres` in the Inspector. Each is a
`CombatDisciplineDefinition`, extending the existing `SkillDomainDefinition`.

| Rank | Cumulative mastery XP | Attack rate |
| --- | ---: | ---: |
| 1 | 0 | 1.0000x |
| 2 | 50 | 1.0375x |
| 3 | 150 | 1.0750x |
| 4 | 300 | 1.1125x |
| 5 | 500 | 1.1500x |

- `rank_xp_thresholds`: strictly increasing cumulative XP, beginning at zero.
- `maximum_attack_rate`: rate at the last rank, interpolated between ranks. The
  runtime safety cap is 1.2x; unarmed uses 1.15x. One-rank disciplines stay at 1x.
- `practice_xp_per_hit` and `combat_xp_per_hit`: independent reward budgets,
  currently 1 each. Set either to zero to disable that kind of reward.

Only accepted unarmed damage earns unarmed XP. Misses, rejected damage, repeated
hurtbox/body overlaps, NPC attacks and spells do not. The practice dummy's
invulnerable training mode still accepts training hits, as it did before.
Depleted ordinary dummies do not accept hits until reset.

The existing lifetime dummy reward ladder still awards **global** XP:
10 hits = +1, 20 = +2, 30 = +3, etc. This legacy counter still includes all its
previously accepted attack types. Dad's watched-hit totals and +10 global XP
conversations are unchanged; this pass does not invent new coaching challenges.
Do not award mastery again in `DummyPracticeProgression.player_struck`.

## Adding another discipline

1. Duplicate `unarmed.tres` inside `data/progression/skill_domains/`.
2. Give it a unique `id` (not the existing `unarmed` or `sword`), a display name, thresholds and hit XP.
   The existing resource-directory loader registers it automatically.
3. Set the new moves' `AttackDefinition.discipline_id` to that new ID.
4. Use the normal `PlayerComboAttackState`/`PlayerAttackHitbox` runner. Attribution,
   XP, saves, rank speed and the notice use the new ID without special-case code.
5. Assign the weapon's `EquipmentProfile.moveset` to its combo resources. The
   wooden sword demonstrates this route; its crouching fallback remains unarmed.

Useful `ProgressionSystem` APIs:

```gdscript
ProgressionSystem.add_skill_xp(&"sword", 10, &"sword.lesson")
var rank := ProgressionSystem.get_skill_rank(&"sword")
var rate := ProgressionSystem.get_attack_rate(&"sword")
var summary := ProgressionSystem.get_discipline_summary(&"sword")
```

`skill_xp_changed` remains available. `skill_rank_changed(domain_id, rank,
previous_rank)` only fires on a rank boundary; `progression_restored` clears
transient feedback/input after reset/load. Existing ability resources can gate
unlocks with `required_skill_xp`. No new combo unlocks are wired in this pass.

Empty/non-discipline `discipline_id` values have rate 1 and earn no per-hit mastery. Existing
magic/combat domains keep their existing authored rewards; there is no implicit
parent-domain or hybrid double payment.

## Confirmed-hit contract

`PlayerAttackHitbox` wraps synchronous damage delivery with
`DamageEvents.begin_attack_delivery(attacker, victim, context)` and
`end_attack_delivery()`. Context contains `discipline_id`, `attack_id`,
`attack_instance_id` and `strike_serial`.

A receiver's existing `emit_damage_dealt` confirms accepted damage within that
scope, emitting `attack_confirmed(amount, attacker, target, context)` once. The
dummy uses `confirm_attack` directly, avoiding a new world-assault event that
could affect NPC behavior. The existing contact signal is not an XP source.

Receivers must only confirm genuinely accepted damage. New asynchronous damage
types should open their own attributed scope when damage actually lands, never
leave a scope open across `await`. The stack isolates nested attributed hits;
attacker/target matching prevents unrelated damage borrowing the current attack.

Collision layers remain perception/physics data. Spell scripts explicitly mark
their magic tags, including direct-body damage; fists retain melee tags without
the previous automatic magic tag.

## Timing and controls

- Rate is snapshotted at attack entry. A hit that earns a rank does not retime
  its own strike; the next strike uses the new rank.
- The one attack clock advances by `delta * attack_rate`. Poses, startup,
  contact, recovery and combo eligibility stay synchronized. Shared `.tres`
  resources and global time scale are never changed.
- Hit-stop duration stays independent; stopped gameplay does not age buffers.
- Existing combo taps still queue one follow-up, including during startup.
- A completed tap in the last **140 ms** of a finisher can start a new jab after
  full recovery. Held crouch restarts the low attack; rope payout still takes
  precedence. Holding Z never auto-repeats punches.
- A fresh attack press cancels the old queued tap, leaving the existing mana
  charging system in control. Release still checks all three spell tiers first.
- Jump and double-tap dash inputs can buffer for **140 ms**. Dash executes only
  once the active hit window closes, with facing deferred until then. Cross
  retains its existing recovery jump cancel; other moves wait until full expiry.
- Held movement can exit the last **60 ms** of recovery when no combo/jump is
  waiting. No movement exit skips an active hit window or held crouch.
- Each attack resource exposes `recovery_input_buffer_seconds` and
  `movement_exit_seconds`; these are gameplay seconds, not accelerated seconds.
- State exits (including control claims/knockdowns), world locks and progression
  loads clear pending inputs. No queue survives a lesson/dialogue/load transition.

## Presentation and saves

`scenes/ui/combat_mastery_notice.tscn` is a separate editable PC notice in the
HUD's bottom-right corner. It shows progress every 10 mastery XP and highlights
rank-ups with the actual speed benefit. Edit placement, fonts, colors and notice
interval/lifetimes without touching combat or the existing HP/mana bars.
The notice does no per-frame work when idle; it starts processing only for a
reward and stops when dismissed. Its labels are populated on demand.

Mastery XP uses the existing `skill_xp` save dictionary. Rank is derived from XP,
not stored twice. Old saves retain global XP, generic combat XP, all dummy counts
and claimed lessons; new disciplines start at zero because old mixed hit totals cannot
be accurately backfilled. Loading never pays rewards or replays rank notices.

## Verification

`test_combat_mastery_runtime.gd` checks accepted/rejected/duplicate hits, direct
and hurtbox routes, magic attribution, extensible sword XP, locks/save restore,
snapshot speed, synchronized hit windows, finisher/jump/dash buffers, fresh hold
behavior, unchanged spell tiers/costs, and notice lifecycle.

`test/unit/test_progression_system.gd` covers curve validity, thresholds, rank
signals, rate caps, independent disciplines and legacy saves. Existing hand,
dummy, spell, hit-stop, control-claim, locomotion and rope tests remain relevant.

The equipment follow-up passed 18 distinct selected suites, including progression
units and all mastery tests. Earlier runs intermittently crashed inside Godot
4.6.2 at unit-test shutdown after all assertions passed; older
`pc-validation-kUElnU` and `pc-validation-H6ZApO` logs show this with the previous
10-test suite too. That historical engine issue is not claimed fixed. Existing
certificate-store and teardown/resource warnings remain outside this feature.
The PC preservation contract now passes for 43 protected files; the user-requested
inventory update is verified by its focused runtime and rendered-layout checks.
