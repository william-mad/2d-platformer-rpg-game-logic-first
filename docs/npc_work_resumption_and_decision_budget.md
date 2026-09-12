# Scheduled work continuity and shared decision budget

Ordinary scheduled Work can survive a Fight, Flee or LookForMonster interruption.
This also covers approaching a work spot and an outbound scheduled scene route.
Meal-cycle work retains its dedicated stage/ownership policy; return routes are
completed work and do not create a suspended goal.

## Goal and execution ownership

`NpcLocations` captures one `suspended_work_intention` only when a different
accepted threat action becomes active. It clears the old activity/route and
releases their claim through the existing reservation owner. The goal stores
stable IDs, its absolute schedule occurrence, and a travelling/working checkpoint.
It never stores executable state, leases, movement coordinates or shared progress.

The version-one record is included in ordinary location saves. A strict field
whitelist discards unknown/malformed data, and old saves require no migration.
The behavior controller mirrors this descriptor for inspection; it is not a
second storage or reservation authority. Scheduled work intentions use the same
durable identity across replacement action sessions.

When the NPC is available, world simulation checks the original window, target,
assignment, work availability and current ownership. Live resumption waits for
Idle, including the end of threat search, and respects Talk/scripted ownership.
Occupied work spots cause waiting. Invalid/closed work is abandoned. A failed
route or assignment does not revive the old executable session. Offscreen NPCs
use the existing coarse activity/route pipeline rather than combat physics.

Resumption creates a new action session and reacquires the spot. Shared work is
read from its current authoritative value; time spent fighting is not work time.
A suspended occurrence cannot enter overtime after its original window closes.
Terminal callbacks remain guarded by exact action-session IDs. Completed or
failed emergency actions no longer count as active schedule ownership.

The existing optional feedback presenter shows a brief “Back to work” cue only
after a live resume commits. Restoration, offscreen work and unsuccessful
attempts produce no cue.

## Runtime scheduling

`NpcDecisionQueue` coalesces dirty actor IDs. Idle/registration events request that
actor rather than a whole-population pass. Clock/fallback requests still perform
atomic record synchronization and reservation repair, then enqueue the actors.

The default runtime limit is **two actor decisions per rendered frame**, with a
**2 ms soft budget** checked between decisions. One request or paired transaction
may exceed that budget: an in-progress transaction is never divided across frames.
There is no increase in passive-need, perception or combat update frequency.

Each cycle evaluates scheduled obligations before committing deferred social
choices. Social candidates are revalidated from fresh records in that later
phase. Successful pair participation survives between frames of the same cycle,
so an NPC cannot receive a second simulated conversation reward by becoming the
next seeker. New dirty events cannot starve actors already in the current cycle.

Explicit `simulate_now()` remains synchronous and processes all records, including
existing clock-skip and diagnostic callers. Save restoration clears pending
decision queues. World progression locks pause queue execution normally.

## Search scope and profiling

Targeted decisions refresh only the selected live actor. Routine activity and
travel updates copy only that actor's record; potential social seekers obtain
full defensive records for their scene. Other scenes are omitted from these
snapshots. Social planning indexes IDs by scene and rejects remote candidates
before node gates or relationship reads, preserving existing local-only selection.
Activity indexes retain public/meal definitions and definitions assigned to the
current NPC. Capacity, timing, needs and runtime availability are still evaluated
at selection/commit time. Indexes last only for the current decision pass.

`get_decision_queue_debug_descriptor()` exposes queued actor/social counts,
configured limits, the last decision-batch duration and the last global
maintenance duration. Existing world-simulation stage counters remain available.
Global maintenance is still synchronous and outside the actor budget; its cost
should be measured separately on the target PC. These changes provide work limits and
narrower queries, not a promised frame-rate increase.

Focused coverage lives in `test_npc_work_intention_runtime.gd` and
`test_npc_decision_budget_runtime.gd`, alongside the existing activity transaction,
schedule completion, world simulation, social allocation and scene-route checks.
