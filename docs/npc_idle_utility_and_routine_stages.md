# Idle goal utility and routine stages

Steps 3 and 4 extend the existing producers, intention gate, action sessions and
spot reservations. There is no replacement brain, physics-tick decision loop,
generic job board, or alternate inventory/work authority.

## Initial rollout

Mom enables idle goal utility. Other NPCs retain their existing rules. In an
NPC's `NpcStateMachine`, **Idle Goal Utility / Goal Utility Mode** accepts:

| Mode | Behavior |
| --- | --- |
| Off (0) | Existing priority selection. |
| Shadow (1) | Existing selection plus a read-only utility comparison. |
| Enabled (2) | Utility ranks eligible ordinary idle goals. |

`goal_utility_weights` optionally accepts Eat, Rest, Recreation and
LookForTalkTarget. Missing entries equal 1.0; weights are bounded to 0.5–1.5.
The settings accompany the existing world simulation profile in location saves.

Mom's shower is the first reusable staged routine: wash for 20 game minutes,
then rinse for 10. It uses the existing shower animation and keeps the original
30-minute duration, schedule, privacy, spot ID and capacity. This is a behavior
change; no new animation assets or menu controls were added.

## Utility boundaries

The policy reads already eligible candidates without nodes, random draws,
reservations or world writes. Physical needs at 90 or higher form an urgent band;
other choices use 75% normalized current pressure plus 25% normalized excess
above the authored threshold. Personality weights affect scores within a band.
Equal scores use legacy priority and stable IDs.

Live rules still check thresholds, target availability and current state. Only
idle Eat, Rest, Recreation and autonomous talk seeking compete. Direct Talk
remains an interaction overlay. Target memory filtering and randomized spot
selection execute through their existing path after choosing a goal; shadow
does not run an extra target search. A rejected target remains rejected.

Offscreen selection keeps its spot-capacity, schedule, meal, shared-state and
group-compatibility checks. Only unscheduled threshold-driven personal needs are
rescored. Same-goal spot selection still uses the existing affinity/urgency
policy. Utility can change social admission against an ordinary need, but the
social planner still validates partners, memories, acceptance and pair ownership.

Scores do not become action priorities. Pending events and authored schedules
retain their priority boundaries, and final requests still pass the existing
intention/commitment gate. Active tasks are not reconsidered by utility, preserving
their existing commitment and switching margins. Evaluation remains event driven
and uses the existing budgeted world queue and slower passive-need updates.

Developer inspection: `NpcStateMachine.get_goal_utility_debug_descriptor()` and
`NpcWorldSimulation.get_goal_utility_debug_descriptor(npc_id)`. Comparisons are
not shown as player-facing thoughts or written to saves.

## Authoring and checkpoint ownership

`NpcSpotDefinition.capability_tags` supplies authoring/discovery metadata; tags
grant no access. An optional `routine_template_id` and up to eight
`NpcActivityStage` resources make a staged RoutineTask. Each stage has a stable
ID, animation, game-minute duration and optional continuous tired/boredom recovery
rates (-100 to 0 per game hour). Recovery is monotonic so batching across stages
preserves clamping behavior.
Increment the template ID when changing timing, stage order or effects. Staged
definitions keep legacy value effects empty so the two paths cannot both apply.

The same pure stage policy integrates live and offscreen progress. Large ticks
split effects at stage boundaries and stop at completion. Live effects and
checkpoint publication are batched at the routine's existing one-second cadence.
An interruption may discard less than one uncommitted tick; that interval has
applied no effects and cannot duplicate a reward.

Action metadata carries the current checkpoint. NpcLocations mirrors it only
for the matching session, spot and schedule occurrence. Saves retain one latest
semantic checkpoint per spot, with a bounded field whitelist. No checkpoint
contains a body, lease, item reservation or action session ID.

Interrupted routines release their old claim. Normal scheduling can resume the
same occurrence after revalidating eligibility, ownership, window and capacity,
creating a fresh session and reservation. Completed occurrences cannot restart;
the next occurrence or changed template starts fresh. Live scene snapshots move
the coarse clock baseline forward, and offscreen progress carries back into the
next live action. A coarse update crossing a schedule deadline accounts only for
the valid interval before finishing.

Work continues to use its semantic work intention and authoritative shared spot
progress. Eat continues to use FoodConsumptionService and its item reservations.
Meal preparation/serving/cleanup continue to use the meal controller. Validation
rejects attaching these generic routine stages to those consumptive/shared
families, or using stages to grant hunger recovery or arbitrary effects.

## Focused checks

The new utility and routine-stage runtime suites exercise ranking, shadow
isolation, event/schedule authority, capacity, social admission, real session
interruption/resumption, stage effects, live/coarse handoff, save normalization,
completion, window deadlines and invalid activity families. Existing transaction,
social allocation, work resumption and food-consumption suites cover adjacent
contracts. Headless shutdown can report the project's existing resource warnings;
these checks do not measure Android frame time.

## Step 5 extension

Saved memory now informs coarse social and ordinary target policies. The existing
utility ranking also accepts bounded personality modifiers, initially authored on
Mom. See [memory, personality and system review](npc_memory_personality_and_system_review.md)
for precise trait effects, persistence behavior and the remaining rollout scope.
