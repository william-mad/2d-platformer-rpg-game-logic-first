# NPC World Simulation
## A deep dive into offscreen behavior

How records, needs, schedules, social choices, travel, and live NPCs fit together

Repository reviewed: 2d-platformer-rpg-game-logic-first  
Review date: 21 October 2026  
Scope: current NPC simulation code and the household NPC locations authored under scenes/testscenes, data/npc_spots, data/npc_simulated_locations, and data/npc_routes.

> **The key distinction:** The code does not ask whether an NPC is visible in the camera. It asks whether that NPC has a live Node registered in NpcLocations. An actor outside the viewport but still loaded is live. Record-based simulation takes over when the actor Node is unloaded.

This report is source analysis of the current code and authored resources. It does not claim a fresh Godot runtime playthrough.

---PAGE---

# Contents and how to use this report

The first half explains the system from its data boundary inward. The second half follows concrete NPCs and turns the source findings into an authoring checklist.

| Section | What it answers |
|---|---|
| 1. Control map | Which system plans, commits, executes, persists, and routes behavior. |
| 2. What offscreen means | The live-versus-record split, including NPCs outside the camera. |
| 3. Canonical record | What survives scene unloads and saves. |
| 4. Clock and queue | When decisions run, how work is budgeted, and what remains synchronous. |
| 5. One simulation pass | The actual order of branches for one record. |
| 6. Needs and values | Offscreen rates, pauses, activity progress, healing, starvation, fatigue, and decay. |
| 7. Activity selection | Spot eligibility, schedule windows, capacity, ranking, and utility. |
| 8. Social simulation | Partner gates, scoring, memory, arbitration, and paired rewards. |
| 9. Activities and travel | How work starts, progresses, returns, and resumes in a loaded scene. |
| 10. Current authored behavior | Dad, Mom, Maid, Bob, meal cycles, and simulated-only scenes. |
| 11. Existing behavior risks | Source-level gaps and schedule interactions already present. |
| 12. Adding scenes and NPCs | Where wiring, IDs, routes, resources, saves, and live spots can break. |
| 13. Debugging and study plan | Useful snapshots and a function-level reading sequence. |
| Appendices | Function map, spot inventory, route inventory, and glossary. |

**Fastest path for offscreen behavior:** Sections 2, 4, 5, 6, 8, 9, then risks in Sections 11 and 12.  
**Fastest path for a new simulated location:** Section 12, then the manifest and route examples in Sections 10 and Appendix B.

---PAGE---

# 1. The control map: there is no single planner

NPC behavior is split across cooperating authorities. Calling one of them the final decider without saying which decision would be misleading.

| Decision | Authority | Plain-language role |
|---|---|---|
| When to evaluate | WorldTime plus NpcWorldSimulation | Clock events, actor state changes, dirty records, and a fallback poll request decision work. |
| Which scheduled goal is eligible | NpcActivitySelector and NpcScheduleWindowPolicy | Reads spot resources, time windows, needs, runtime availability, memory, and capacity. |
| Who to socialize with | NpcSocialPlanner plus social policies | Filters same-scene candidates, scores them, arbitrates pairs, and reserves both participants. |
| Whether an activity can commit | NpcWorldSimulation plus NpcLocations | Validates the proposal and spot claim; the location service installs the canonical record. |
| Where an NPC travels | NpcSceneRoutes and NpcRouteLocationCoordinator | Finds and validates directed scene paths and advances route legs. |
| How a loaded NPC changes state | NpcStateMachine and NpcBehaviorController | Accepts or rejects live state/action requests, then runs movement and the state behavior. |
| Where durable state lives | NpcLocations | Keeps one record per actor ID and saves it when actor Nodes unload. |

**Who is the final decider?** For an offscreen scheduled choice, NpcWorldSimulation is the coordinator and NpcActivitySelector ranks eligible authored options. For a live NPC, the state machine remains the last gate on whether an action can take over. NpcLocations is the final owner of the committed location record; it is not the goal planner.

A useful function trace is: NpcWorldSimulation.simulate_now starts a pass; _prepare_idle_activity_plan asks for a candidate; _start_planned_scheduled_activity builds a session and route transaction; NpcLocations.begin_scheduled_activity records the accepted result. For social choices, trace _try_start_social_seek into NpcSocialPlanner.choose_candidate and then reserve_pair.

**Sources:** scripts/systems/npc_world_simulation.gd:680, 3256, 4173, 4285; scripts/systems/npc_activity_selector.gd:30; scripts/systems/npc_social_planner.gd:140, 212; scripts/systems/npc_locations.gd:941; scenes/creatures/npc/npc_state_machine.gd:1078, 1218, 1383.

---PAGE---

# 2. What "offscreen" means in this code

> **It means unloaded, not invisible.** NpcWorldSimulation asks NpcLocations.is_npc_live(npc_id). The simulation does not test a viewport rectangle, camera visibility, distance to the player, or Sprite2D visibility before choosing the passive simulation branch.

| Actor condition | What code does | What that means for behavior |
|---|---|---|
| Node exists in the active scene and is registered | NpcWorldSimulation treats it as live. | Physics, movement, perception, and state behavior run through the actual Node and state machine. The actor can be outside the camera and still be live. |
| Node is in another unloaded scene | Only the NpcLocations record remains. | No CharacterBody2D, state machine, sight area, animation, pathfinding, or physical interactions run. The world simulator applies saved-value changes and coarse activity progression. |
| Scene is explicitly simulated-only | It is an empty scene address with manifest metadata. | The record may say the NPC is at that place, but no actor Node is instantiated there. Position is a data endpoint, not a rendered position. |
| Node is present but not registered | The canonical location service cannot reliably identify it as live. | The record and visible actor can diverge. A location-tracked SocialNpc should register during _ready. |

## Transition into and out of live behavior

1. NpcLocationScene activates a scene by calling NpcLocations.activate_scene. The location service scans records whose scene_path matches the active scene.
2. NpcLocations._spawn_record_in_active_scene instantiates the stored npc_scene_path, restores node_state and inventory data, places the actor, adds it to the scene, registers it in live_npcs, and asks the world simulator to resume the committed activity.
3. When an actor leaves a scene without a cross-scene record move, SocialNpc._exit_tree calls unregister_npc. NpcLocations captures its latest stats, profile, position, inventory, and action descriptor, then drops only the live-node reference.
4. The next pass sees the record but no live Node. On re-entry, the saved record is applied and the live state machine resumes the action if the activity and target remain valid.

Turning a Sprite2D invisible does not switch the actor to the cheap record model. If the game needs distance-based simulation, it needs a deliberate unload or an explicit live/offscreen policy. Merely moving the actor outside the camera does not do that.

**Sources:** scripts/systems/npc_world_simulation.gd:680; scripts/systems/npc_locations.gd:29, 119, 176, 2331, 2369; scripts/systems/npc_location_scene.gd:9, 48; scripts/creatures/social_npc.gd:214, 261.

---PAGE---

# 3. The canonical record: what the simulation reads

An offscreen NPC is a Dictionary keyed by stable npc_id in NpcLocations.npc_records. The live Node is a temporary representation. The record survives scene changes and save/load.

| Field group | Examples | Why it matters |
|---|---|---|
| Identity and construction | npc_id, node_name, npc_scene_path, character_profile | Selects the saved actor identity and which PackedScene is instantiated when the record's scene becomes active. |
| Where the actor is | scene_path, previous_scene_path, last_position, home_scene_path, home_position | Determines which scene owns the actor, the next spawn point, and where a completed scheduled trip should return. |
| Stat and simulation snapshot | node_state.social_stats, node_state.world_simulation_profile | Offscreen needs and policy decisions read these values without an actor Node. |
| Current behavior | activity, action, pending_travel | Activity is the persistent scheduled goal; action describes the current action session; pending_travel carries a route transaction. |
| Social state | social_visit_target_id, social_session_id, social_session_partner_id, last_completed_social_session_id | Prevents duplicate social commitments and makes paired simulation idempotent. |
| Durable intentions | routine stage records, suspended work intention | Preserves routine stage progress and allows eligible scheduled work to resume after a threat interruption. |
| Time and claims | last_simulated_total_hours, reservation_ids | Controls elapsed game-time integration and keeps spot capacity consistent. |

## Who writes the fields

- **Live capture:** NpcLocations._capture_live_npc_into_record calls SocialNpc.get_npc_location_save_data and reads the state machine action descriptor. It also refreshes last_position and last_simulated_total_hours.
- **Offscreen mutation:** NpcWorldSimulation updates a defensive record copy, then calls NpcLocations.update_simulated_record. That method refuses to replace a record currently marked live.
- **Scene entry:** register_npc and _spawn_record_in_active_scene apply the canonical node_state before the actor takes over. Registration rejects a duplicate live actor ID and rejects a record whose stored scene_path differs from the current scene.
- **Save/load:** get_save_data sanitizes records. apply_save_data normalizes older or malformed fields, repairs action/session mismatches, restores defaults such as last_simulated_total_hours, and can clear stale activity chains.

## Profile snapshot nuance

SocialNpc._get_world_simulation_profile snapshots the live machine's rates, fatigue settings, social settings, memory retry delays, relationship decay, personality, and goal utility. That snapshot is what an unloaded actor uses. On spawn, apply_npc_location_save_data restores stats and personality, but it does not copy every old policy number back into the state machine exports. After a live capture, the snapshot is refreshed from the currently loaded scene configuration.

> **Versioning risk:** An old saved record can keep using its old world_simulation_profile until a live capture refreshes it. If a new field changes offscreen behavior, give it a safe fallback and consider a save normalization or profile-refresh migration.

**Sources:** scripts/systems/npc_locations.gd:1707, 1892, 2013; scripts/creatures/social_npc.gd:1086, 1099, 1189.

---PAGE---

# 4. Clock, triggers, and the decision budget

| Mechanism | Current setting or trigger | Effect |
|---|---|---|
| Game clock | WorldTime.real_seconds_per_day defaults to 1800 seconds; auto_advance defaults true. | One game hour equals 75 real seconds at default 1x progression. NPC value math uses game hours, not wall-clock seconds. |
| Fallback simulation poll | NpcWorldSimulation.simulation_interval_seconds defaults to 10 seconds. | Requests a global maintenance pass, then queues actor decisions. It is a real-time polling interval. |
| Hour and day boundaries | WorldTime emits hour_changed and day_changed. | Hour changes process meal schedule events and queue actor work. Day changes apply daily growth to eligible shared spot values and queue work. |
| Actor registration | NpcLocations emits npc_registered. | Connects to state_changed and queues that NPC's initial decision. |
| Return to Idle | NpcStateMachine emits state_changed. | Queues the actor again so a newly free NPC need not wait for the next global poll. |
| Spot changes | set_spot_value and linked spot transitions. | Queue simulation when work availability or a linked cycle changes. |
| Locks and debug gates | World progression lock; troubleshooting kill switches. | Simulation is deferred while progression is locked. DEBUG_DISABLE_NPC_WORLD_SIMULATION_TICK can suppress the normal tick. |

## Two stages, with different budgets

1. **Global maintenance:** _run_queued_simulation synchronizes every live record, gets a complete record snapshot, repairs spot reservations, prunes diagnostics, and queues every actor ID. This is synchronous and outside the per-actor budget.
2. **Actor decisions:** _process_queued_decisions takes the normal decision queue first. Defaults are two actors per rendered frame and a 2 ms soft budget, checked between actor transactions. One decision or a paired social commit is not split mid-transaction.
3. **Deferred social phase:** after scheduled actors in a queue cycle have had a chance, social seekers run against fresh records. Participants used earlier in the cycle cannot receive a second simulated conversation reward.

## Explicit synchronous paths

simulate_now() with no selected IDs is a full synchronous simulation pass and clears background queues. The code comments keep this path complete for clock skips and diagnostic callers. Player sleep-skip and companion-return-skip paths also have special simulation functions; they do not use exactly the ordinary per-frame loop.

> **What the budget does not promise:** Actor decisions are bounded, but reservation repair and full live-record synchronization happen as global maintenance. A large population can still create a synchronous maintenance cost. The queue is a work limit, not a guaranteed frame-time target.

**Sources:** scripts/systems/world_time.gd:13, 31, 79, 162; scripts/systems/npc_world_simulation.gd:624, 641, 680; docs/npc_work_resumption_and_decision_budget.md.

---PAGE---

# 5. Exact order for one simulation pass

The order matters because one record's new activity claim changes the shared reservation state that later records see. This outline follows NpcWorldSimulation.simulate_now.

| Order | Action | Behavioral effect |
|---|---|---|
| 1 | Flush pending live meal-food deltas; stop if world progression is locked or simulation is debug-disabled. | Avoids persisting a half-applied live food transaction and respects story locks. |
| 2 | Read one WorldTime snapshot and process all meal-cycle events up to total_hours. | Meal prep, calls, and cleanup can be replayed for events crossed by a clock jump. |
| 3 | For a full pass, synchronize live actors and take all record snapshots. For a targeted pass, refresh selected actors and, when social planning is possible, their same-scene participants. | Creates the input state used by selection and relationship checks. |
| 4 | Begin a social planning pass; build public/owned spot indexes; prune descriptors; rebuild spot claims for a full pass. | Makes capacities, candidates, and social pair availability consistent for this pass. |
| 5 | Iterate selected IDs or record keys. Skip active travel companions. Validate profiles and identify current activity and pending route. | A companion is governed by its travel policy/live behavior while active. |
| 6 | If the record is not live, advance passive needs using elapsed game hours before processing its route or activity. | The stat clock advances even while an offscreen activity or route is in progress. |
| 7 | If pending_travel exists, advance or retry that route and stop processing this NPC for this pass. | No second goal is selected while the actor is already travelling. |
| 8 | Else if activity exists, validate continuation, advance offscreen progress or reconnect the live state machine, then finish if complete. | A committed activity owns the actor. The selector is not rerun until a later free decision. |
| 9 | Else consume sleep-skip wake pause, attempt suspended work resumption, then prepare a new idle plan. | Work checkpoint and the one-turn post-sleep pause can take precedence over a fresh goal. |
| 10 | For idle records, compare social seeking against the selected schedule. Defer only genuine social contention; failed previews fall back to schedule. | High talk_need alone does not guarantee a conversation. |
| 11 | Commit social pair or scheduled activity; update the canonical record and reservation ledger. | This is the transition from proposal to durable behavior. |

Flow: record -> live? -> pending travel? -> active activity? -> work resume? -> plan social or spot

The live/offscreen split is applied before pending-route and activity branches. An unloaded NPC with current Sleep activity receives passive-needs calculations with paused_state_name='Sleep', then sleep activity progress. A live NPC does not receive the record-based passive pass; its actual state machine runs its own live passive-needs timer.

**Sources:** scripts/systems/npc_world_simulation.gd:680-830, 1404; scripts/systems/npc_locations.gd:200, 1081.

---PAGE---

# 6. Offscreen needs: rates, pauses, and consequences

NpcNeedsSimulator.advance_needs takes a serialized record, elapsed game hours, the activity state_name, and optional multipliers. Ordinary offscreen world simulation calls it with no multiplier dictionary, so the NPC profile rates apply directly.

| Value | Default growth | Paused by activity state | Offscreen consequence |
|---|---|---|---|
| sleep_need | +5.1 per game hour | Sleep and Collapse | A Sleep spot also applies its own value_delta_per_game_hour, currently -12.5/h for Dad, Mom, and Maid. Passive increase pauses while asleep; the committed activity reduces the need. |
| hunger | +7 per game hour | Eat | An Eat activity reduces hunger only when the shared food resource supplies the requested amount. Missing or depleted food means it cannot actually satisfy hunger. |
| boredom | +8 per game hour | Work, Recreation, RoutineTask | The activity may apply its own negative delta; Mom's work and Dad's simulated job reduce boredom through their spot definitions. |
| talk_need | +8 each 20 game minutes, equivalent to +24/h | Talk | At 100, the value wraps back to 60 and increments lonely. Large jumps can cross more than one threshold. |
| tired | +25 per action hour; +60 per Fight hour | Idle, Sleep, Collapse, Downed, DisabledDead are inactive states | Rest reduces tired by 100/h to the configured floor, normally 40. A record with no current activity has a special recovery rule when tired is at least 50. |
| lonely | No direct growth rate | Not applicable | Talk-need wrap increments it. If talk_need remains below 50, default recovery reaches zero over about 5 game hours. |
| hp | +10 per game day passive healing | Not applicable | Healing requires hunger below 100, disabled below 1, and hp between 0 and 100. |
| hp from starvation | -5 per game day after hunger is full | Paused if hunger growth is paused by Eat | Once hunger reaches 100, starvation time is integrated. If starvation damage occurs during a step, passive healing is skipped for that step. |
| anger and fear | Per-profile relationship decay | Not applicable | Stored in Relationships, not the broad social_stats dictionary. Fear has a panic floor/cooldown plus slower decay. |

## Useful implications

- Activity state is a pause key, not a general pause for every stat. Sleep pauses sleep_need, but hunger, boredom, and talk_need still grow unless separately paused.
- Rest and Sleep are different. Sleep pauses sleep_need and its spot delta reduces sleep_need. Rest recovers tired; sleep_need can still grow during Rest.
- Offscreen activity and passive need math are separate. During Work, passive boredom growth is paused, then the job's negative boredom delta is applied. During Eat, hunger growth is paused, then actual food consumption reduces hunger.
- Profile passive_needs_enabled=false returns before both need changes and offscreen relationship decay. It does not only stop hunger or sleep.
- Stat keys missing from social_stats are skipped, except tired may be initialized from the profile. A custom record with no social_stats dictionary gets no passive advancement.

> **Back-of-envelope example:** With default hunger growth of 7/h and an initial hunger of 35, a record reaches hunger 100 after about 9.3 game hours. At 75 real seconds per game hour, that is about 11.6 minutes of uninterrupted 1x game time. After hunger is full, default starvation loss is 5 HP per game day. This is a rate illustration, not a measured playthrough.

**Sources:** scripts/systems/npc_needs_simulator.gd:15-320; scripts/creatures/social_npc.gd:1099; scenes/creatures/npc/npc_state_machine.gd:162-220.

---PAGE---

# 7. How a scheduled activity is selected

The system does not invent a destination from scratch. It searches loaded NpcSpotDefinition resources. Each definition states the scene and position, activity state, need/value, priority, owner IDs, capacity, time windows, mutable spot values, optional routine stages, and optional meal-cycle settings.

## Candidate gates, in source order

1. **Definition is loaded and typed.** _load_spot_definitions scans the top level of res://data/npc_spots for .tres resources and accepts only valid NpcSpotDefinition resources.
2. **Candidate index includes this NPC.** Ownerless definitions are public. Other definitions are indexed under called_npc_ids when present, otherwise owner_ids. During evaluation, allows_npc_id is authoritative; called_npc_ids takes precedence over owner IDs.
3. **Schedule is open.** Ordinary definitions use NpcScheduleWindowPolicy.evaluate_definition. Meal-cycle definitions use their dedicated meal state and timing gate.
4. **Routine stage is not already complete.** Stage checkpoints use a stable routine template and schedule occurrence.
5. **Capacity and runtime resource are available.** A zero capacity means unlimited; a positive capacity checks the reservation ledger. Mutable spots must remain above their done threshold; meal definitions use meal-cycle availability.
6. **Need threshold is satisfied when required.** If require_npc_value_threshold is false, the need threshold and maximum do not gate the candidate. Timed thresholds and mutable spot values can change the effective threshold.
7. **Target memory allows the spot.** Recent failure memories can suppress a target/place/action for a retry interval.
8. **Social group compatibility allows it.** Rest/Recreation spot preference can use activity social-affinity metadata; an incompatible group is discarded.

## How candidates compare

| Tier | What wins |
|---|---|
| Normal ordering | Higher effective priority, then greater urgency, then lexicographically smaller stable spot_id. |
| Same Rest or Recreation state | Priority still comes first. At equal priority, urgency plus authored social-affinity bonus chooses the location; stable spot_id breaks the tie. |
| Goal utility enabled | Only ordinary need candidates compete on utility. Serious Eat/Rest pressure at or above 90 enters the protected high band; remaining needs compare normalized pressure adjusted by optional weights and personality. |
| Protected activity | Authored schedules, meal coordination, and non-ordinary activities do not become ordinary needs simply because their state is Eat, Rest, or Recreation. Windows, meal_cycle_id, and require_npc_value_threshold are part of the ordinary-need definition. |

> **Threshold nuance:** Dad's and Maid's scheduled Sleep definitions show need_threshold=71 but require_npc_value_threshold=false. The value 71 does not prevent the scheduled Sleep candidate from starting; timing and activity gates do.

**Sources:** scripts/systems/npc_activity_selector.gd:30-388; scripts/systems/npc_schedule_window_policy.gd:17; scripts/resources/npc_spot_definition.gd:88, 222; scripts/systems/npc_world_simulation.gd:2738, 5719.

---PAGE---

# 8. Schedule windows, routines, and work continuity

## Ordinary schedule windows

A window uses total game hours and an occurrence key, so midnight crossings and clock jumps have a stable identity. Starts are inclusive and ends exclusive. A window without an explicit start_policy is hard. A flexible start can wait through grace without interrupting a busy live primary activity; after grace, the existing state ownership gate applies again. Late priority bonus ramps through the remainder of the window.

Completion is separate from start. The default stop_at_window_end stops at the window boundary. finish_current preserves an already committed action only until its absolute overtime deadline; maximum overtime is capped at 240 game minutes. The activity copies its schedule occurrence and completion metadata so a later pass does not interpret it as a different day.

## Routine stages

NpcActivityStage resources give multi-step actions stable stage IDs, animation names, durations, and value effects. Dad's dummy coaching is authored as a 110-game-minute RoutineTask with a template ID. Offscreen progression advances the checkpoint and applies stage deltas; it does not play the animation. The checkpoint is saved in record and activity metadata, then restored when the live NPC returns.

## Suspended work

Threat interruptions can suspend a scheduled work intention. WorkIntention stores stable identity and a checkpoint, not a live Node, movement coordinate, lease, or executable state. When the NPC is available again, _try_resume_suspended_work checks the original occurrence, definition, availability, current ownership, and spot capacity; it reacquires the spot and creates a new action session. Shared work reads the current authoritative spot value, so time spent fighting is not counted as work.

This matters for offscreen actors because their work intention is still data. It is not a frozen Work state machine. The same broad schedule identity can survive an interruption while activity sessions and claims are replaced safely.

> **Missed windows:** Regular spot selection happens at decision times; it is not a minute-by-minute replay of every ordinary schedule window. If a large clock jump skips an entire window before an actor is evaluated, that occurrence is not retroactively run. Meal-cycle events are different: their controller explicitly enumerates crossed prep/call/cleanup events.

**Sources:** scripts/systems/npc_schedule_window_policy.gd:17, 115; scripts/systems/npc_world_simulation.gd:3942, 4173, 4931; docs/npc_schedule_windows.md; docs/npc_work_resumption_and_decision_budget.md.

---PAGE---

# 9. Social simulation: who can talk, and how

## It starts with a threshold, not a guaranteed conversation

World social seeking is enabled by default in the state-machine profile. Default requester threshold is talk_need 70, priority 60, and minimum reciprocal NPC favor 10. A custom profile can override those values. An idle schedule plan supplies the priority that can block social seeking; Mom's enabled goal utility can compare ordinary needs and social need before the social planner is called.

## The partner filter

1. The seeker must be enabled, not travelling, not already socially engaged, and at or above its talk_need threshold.
2. Candidates are records in the seeker's current scene. The planner indexes records by scene and rejects other scenes before relationship reads, live gates, or scoring.
3. The player is eligible only when a live player exists. A live NPC candidate must have a usable state machine and not be socially engaged, asleep, in a conversation, blocked by interaction ownership, or unavailable to the schedule gate.
4. An offscreen NPC candidate must have a valid record and not be disabled/dead/downed, knocked out, travelling, already in a simulated conversation, reserved by a social visit, asleep, or in a non-interruptible activity.
5. For NPC-to-NPC candidates, favor must clear the seeker's configured minimum in both directions. Simulated recipients then check their own memory and relationship acceptance: default favor at least 20, anger below 70, fear below 80.
6. Refusal, harm, and repeat-conversation memories apply retry windows. Defaults are 0.25 game hours after refusal, 0.5 after harm, and 0.125 after a completed conversation.

## Candidate scoring

When eligible, the requester scores each candidate from the directed relationship: favor ranges around a neutral baseline of 50, love adds preference, fear and anger subtract, and risk_tolerance adjusts the fear penalty. An authored preferred target adds 20 points. Distance can subtract up to 10 points, but only when both actors are live and have positions. Highest score wins; ties prefer live distance candidates, then shorter distance, then smaller candidate ID.

## Commit and reward

NpcSocialPlanner.reserve_pair checks both participants before marking either one. The pass stores reservations so neither can join another simulated conversation in that same decision cycle. A live pair enters the state-machine handshake. If both participants are offscreen, _complete_simulated_conversation atomically updates both records: seeker talk_need -40, partner talk_need -25, seeker boredom -10, then clears temporary session fields and writes the same completed session ID to both sides. The repository records the completed conversation for each participant. A repeated session is idempotent.

> **Cross-scene names are misleading:** Profile fields retain legacy names such as cross_scene_talk_need_threshold, but the current world social planner is local to the record's current scene. _try_start_social_seek rejects a candidate whose scene_path differs with remote_social_visit_disabled. A route between locations does not make social planning remote.

**Sources:** scripts/systems/npc_world_simulation.gd:3256, 3787; scripts/systems/npc_social_planner.gd:40, 74, 140, 212, 484, 576; scripts/systems/npc_behavior/npc_social_candidate_scorer.gd:21; scripts/systems/npc_behavior/npc_social_acceptance_policy.gd:21; scripts/systems/npc_behavior/npc_social_memory_policy.gd:40.

---PAGE---

# 10. Committing, progressing, and finishing an activity

## The proposal is a transaction

1. _start_planned_scheduled_activity constructs an action-session descriptor containing stable session IDs, spot_id, state_name, target scene and position, return scene and position, schedule metadata, routine checkpoint, and optional social-affinity metadata.
2. If target_scene_path differs from the record's scene, the planner prepares a directed route. A new spot claim is acquired before the pending route is installed. If route installation fails, the new claim is released.
3. For a same-scene destination, NpcLocations.begin_scheduled_activity asks NpcWorldSimulation.accept_scheduled_activity_proposal to validate the definition, state, scene, access, meal availability, runtime state, and capacity.
4. For a live actor, the proposal also requires the live spot, state machine, scheduled-activity availability, and successful action/state request. The state machine can reject a transition because of an emergency, scripted owner, current state's exit rule, or active interaction.
5. When accepted, NpcLocations writes activity, action descriptor, scene_path, last_position, return data, and clears pending_travel. The simulator confirms the transaction and emits scheduled_activity_committed.

## How offscreen progress differs

For an unloaded actor, the action is a descriptor, not an executing state. _update_activity checks schedule continuation and finish conditions. _apply_offscreen_activity_progress integrates elapsed game time into a need stat, routine stage, or shared mutable spot value, and moves last_position to the activity's data endpoint. It then writes the record back.

When a time jump crosses the window close or overtime deadline, progress is clamped to the allowed endpoint before the normal finish path. Offscreen routines can update their stage checkpoints; they do not run animation frames, physics, interaction callbacks, collision, or real-time action timers.

## Finish and return

Finishing a scheduled activity releases its exact reservation/session claim. If return_scene_path differs from the actor's current scene, the world simulator installs a mode='finish' route. Offscreen routes fast-forward through unloaded scenes. The record's scene_path and position are updated; if a route enters the currently loaded scene, that hop is committed so the NPC can spawn and continue visibly.

## Re-entry validation

NpcWorldSimulation.resume_live_activity reconnects the persistent activity to the scene's live spot node and state machine. If the definition, live spot, action session, activity window, state ownership, or route no longer matches, it can reject or roll back the live assignment. The live behavior resumes through request_action_from_descriptor and the actor state machine.

**Sources:** scripts/systems/npc_world_simulation.gd:1982, 2143, 4285, 4581, 4931, 5089, 5294, 1598; scripts/systems/npc_locations.gd:941, 1539; scenes/creatures/npc/npc_state_machine.gd:1078, 1383.

---PAGE---

# 11. Multi-scene travel and simulated-only places

NpcSceneRoutes is a directed graph of NpcSceneRouteEdge resources. A route edge names a source scene, target scene, stable edge ID, target arrival position, and optional allow/block lists. Loaded movement needs a physical departure door; offscreen simulation can advance a route record without an actor Node.

| Route state | Loaded NPC | Unloaded NPC |
|---|---|---|
| Starts a scheduled trip | Uses a matching NpcTravelDoor, then the state machine moves the actor through the scene. | Installs pending_travel on the canonical record and advances route legs. |
| Intermediate scene is unloaded | Scene transitions remain physical and visible. | Route can fast-forward across the unloaded scene. |
| Next route scene is currently loaded | Door/arrival behavior stays physical. | Commits one hop and leaves the remaining route in pending_travel so the NPC can spawn in the loaded scene. |
| Route or permission invalid | Live route is rejected or cancelled; committed finish activity may be replanned for structural failures. | Transaction is rolled back or retained for an exact retry, depending on failure class. |

## A simulated-only location is a contract, not a room scene

Each NpcSimulatedLocationDefinition lists location_id, scene_path, spot_ids, npc_ids, and expected_origin_scene_paths. Its scene root must have metadata _npc_simulated_only=true and a matching location_id, and the scene must have zero children. The NPC's spot resources own behavior and position; no actor, player, playable geometry, or NpcLocationScene belongs there.

audit_simulated_locations checks the manifest, scene contract, whether declared spots point to the scene and allow each listed NPC, and whether route plans exist inbound and back to each expected origin. With validate_live_departure_scenes=true, it also instantiates source scenes and checks that each route edge has a matching physical NPC travel door.

| Location ID | NPC | Spot | Expected origin scenes |
|---|---|---|---|
| dad_workplace | dad | dad_workplace_work | realtest1 |
| maid_room | maid | maid_room_sleep | realtest1 and realhometest |

> **Startup audit is intentionally lighter:** NpcWorldSimulation._ready schedules audit_simulated_locations(false). This validates the simulated scene and route graph without instantiating every playable source scene. Run the full audit path when verifying that live departure doors and route_edge resources are wired correctly.

**Sources:** scripts/resources/npc_simulated_location_definition.gd:16; scripts/systems/npc_world_simulation.gd:2437, 2484, 2551-2675; scripts/systems/npc_scene_route_manager.gd:68, 118; data/npc_routes/README.md.

---PAGE---

# 12. Current authored household behavior

The project launches at title_screen.tscn. The current household NPC schedule example is authored across test scenes realtest1.tscn, realhometest.tscn, mom_bedroom.tscn, plus two empty simulated-only scenes. The table describes authored rules, not a runtime observation.

| NPC | Current authored behavior | Where it is encoded |
|---|---|---|
| Dad | Dummy coaching RoutineTask in realtest1 from 07:40 to 09:30 (110 game minutes, priority 88). Work at dad_workplace from 10:00 to 18:00 (priority 90). Sleep at mom_bedroom from 22:00 to 06:00 (priority 70). Breakfast and dinner meal seats; no lunch meal call while working. | dad_training.tres, dad_workplace_work.tres, dad_bed.tres, dad_meal_eat.tres; routes through realtest1 and realhometest. |
| Mom | Shower RoutineTask 08:00-08:30; yard Work 09:00-10:00 and 16:00-18:00, flexible start with 30-minute grace and up to 30-minute finish overtime; daily InvitePlayer lesson 15:00-16:00; sleep 22:00-06:00; meal prep/eat/cleanup coordinated by meal cycle. | mom_shower.tres, mom_work.tres, mom_magic_lesson.tres, mom_bed.tres, meal-cycle resources. |
| Maid | Sleep in empty maid_room address 22:00-06:00; breakfast/lunch/dinner meal seat access; can be an owner for scheduled prep/cleanup work in the meal cycle. | maid_room_sleep.tres, maid_meal_eat.tres, mom_eat_prep.tres, mom_meal_table_cleanup.tres. |
| Bob | Authored as a household actor in realtest1 with stable ID bob. No loaded spot definition names bob as an owner/called NPC, and all current spot definitions are restricted to other IDs. Offscreen, this leaves no scheduled Eat/Rest/Recreation or job candidate for Bob. | bob_npc.tscn, data/npc_spots. |

## Meal-cycle timeline

| Meal | Prep event | Food call | Cleanup event | Food owners |
|---|---|---|---|---|
| Breakfast | 06:00 | 07:00 | 08:00 | Mom, Dad, Maid, Player |
| Lunch | 11:00 | 12:00 | 13:00 | Mom, Maid, Player |
| Dinner | 19:00 | 20:00 | 21:00 | Mom, Dad, Maid, Player |

The meal-cycle controller is stored on mom_eat_prep. The schedule is processed in total-hour order, even when the clock moves across several event times. Prep and cleanup are shared work stages. Food seat resources present separate positions over the same shared food pool; consuming at one seat reduces the same remaining supply. The authored recipe can restock four batches at each prep event.

## Influence from authored profiles

Mom explicitly sets personality traits (sociability 0.35, diligence 0.25, risk_tolerance -0.25) and enables Goal Utility. Other inspected household scene files do not override these profile fields, so inherited defaults apply. Defaults influence passive rates, social seeking, memory retry delays, fear/anger decay, and schedule interruption gates.

**Sources:** project.godot:14; scenes/testscenes/realtest1.tscn, realhometest.tscn, mom_bedroom.tscn; scenes/creatures/mom_npc.tscn:744-770, 907; data/npc_spots; scripts/systems/npc_meal_cycle_runtime.gd:264-470.

---PAGE---

# 13. Existing behavior risks and source-level gaps

These are items visible in source and authored data. Findings marked inference should be checked in the running game before changing intended design.

| Priority | Finding | Why it matters / next check |
|---|---|---|
| High | Bob has no matching spot resource owner. | His serialized hunger starts at 35 in BlueprintSocialNpc and default hunger rises by 7/h offscreen. With no owned/public Eat spot, he cannot select a meal. Once hunger reaches 100, passive healing stops and default starvation damage is 5 HP per game day. Add a Bob food/rest plan, grant access to shared public spots, or disable these rates intentionally. |
| High | Viewport invisibility does not activate record simulation. | If the goal is to reduce background CPU for actors outside the camera, current code does not do that. The actor must be unloaded or a visibility/distance policy must be added. |
| Medium | Dad's coaching overlaps breakfast. | Training is priority 88 from 07:40-09:30. Dad's breakfast seat is priority 50, food is called at 07:00, and the meal cycle moves to cleanup at 08:00. Selector priority favors training if both candidates compete after 07:40. Inference: Dad can miss breakfast if he has not eaten before training. Confirm intended behavior in-game. |
| Medium | Dad workplace manifest audits only realtest1 as an origin. | The route graph also permits Dad through realhometest to realtest1 to dad_workplace. If the saved return_scene_path or current location can be realhometest at shift time, add it to expected_origin_scene_paths so full audit checks the home-scene door leg too. |
| Medium | New profile values can be stale in old offscreen records. | Old node_state.world_simulation_profile remains the offline input until a live capture refreshes it. A new profile key needs a fallback and, if its prior value must change, a normalization/migration strategy. |
| Medium | Global maintenance is synchronous. | Actor decisions are bounded, but full live-record synchronization and reservation repair happen as one global pass. Measure it if NPC population grows substantially. |
| Medium | Full-pass activity start ordering is not explicitly sorted by stable NPC ID. | simulate_now uses records.keys() for the full actor list. Social seekers are explicitly sorted later, but ordinary activity starts can compete for capacity in record iteration order. If deterministic winners matter, sort this path explicitly. |
| Medium | Simulated-only startup validation does not inspect every physical departure door. | The automatic startup audit passes false. A graph can plan a route while a loaded scene lacks the matching NpcTravelDoor.route_edge. Use the full audit before accepting a new location. |
| Low | A missing live spot can invalidate a valid offscreen plan at re-entry. | Loaded behavior needs the live spot node registered under the same spot_id and correct scene. The simulator warns when live node scene or position differs from its resource. |
| Low | Ordinary schedules are evaluated at decision times, not replayed as a full timeline. | A large time jump can cross and miss an ordinary window. Meal-cycle events are explicitly replayed; ordinary candidate starts are not. |

> **Interpretation boundary:** The Bob starvation path and Dad breakfast conflict follow from current eligibility and rates, but this report has not run a new Godot playthrough. Treat those as the highest-value runtime checks before changing data.

**Sources:** scenes/creatures/npc/blueprint_social_npc.tscn:6; scripts/systems/npc_needs_simulator.gd:15, 109; scripts/systems/npc_activity_selector.gd:30, 100; data/npc_spots/dad_training.tres, dad_meal_eat.tres, mom_eat_prep.tres; data/npc_simulated_locations/dad_workplace.tres; scripts/systems/npc_world_simulation.gd:680, 641, 2437.

---PAGE---

# 14. Failure points when adding a scene or NPC

## Adding a persistent NPC

| Authoring requirement | Failure when missed |
|---|---|
| Unique, stable location_id, such as new_guard | Duplicate ID causes registration rejection and the later actor is queued for deletion. An unstable path-based identity can work temporarily but is omitted from persistent saves. |
| Explicit npc_scene_path pointing to the PackedScene | NpcLocations cannot instantiate a missing record into a later active scene if the path is empty or invalid. |
| NpcLocationScene in each scene that should own or spawn persistent records | Without scene activation, NpcLocations may keep the wrong active_scene_path and never spawn matching records. |
| SocialNpc inventory component API if using SocialNpc | Registration rejects SocialNpc actors missing get/apply/reset inventory APIs. |
| NpcStateMachine for hybrid live behavior | Offscreen planner can update records, but a live scheduled action needs a state machine and a registered live target spot to resume. |
| Consistent save data and stat keys | Missing social_stats keys are not all auto-created. A stat absent from the record cannot accumulate or satisfy an ordinary threshold. |
| Spot owner or called_npc_ids entry | The actor will never see a restricted spot in its candidate index. called_npc_ids overrides owner_ids for NPC access. |

## Adding an ordinary scene

- Keep scene_file_path stable. Scene paths are copied into saved records, spot definitions, activity descriptors, routes, and home/return fields.
- Add NpcLocationScene and ensure its tracked scene path equals the actual PackedScene path. The spawn parent must exist after scene entry.
- For any actor expected to persist between scene changes, ensure all paths call the location service rather than freeing the actor without moving or capturing its record.
- Add a physical scene door for every loaded route leg. The door must target the matching scene and use the exact route edge resource from the route map.

## Adding a simulated-only place

- Create an empty scene root with metadata _npc_simulated_only=true and matching location_id. Keep it child-free; the runtime contract rejects children.
- Create an NpcSimulatedLocationDefinition manifest listing scene_path, every spot_id, every NPC, and every plausible origin scene.
- Create at least one spot definition that points to the simulated scene and allows each declared NPC.
- Author inbound and return routes for each NPC. Include matching live source doors on all playable legs.
- Add every route edge to a configured NpcSceneRouteMap and give each direction a unique stable edge_id plus finite target_arrival_position.
- Run audit_simulated_locations(true); then inspect get_simulated_location_runtime_status for record_missing, stranded, travelling_to_location, active, or activity_scene_mismatch.

## Adding a spot or need

- Put the .tres directly in data/npc_spots; the current loader scans immediate entries, not arbitrary subfolders.
- Use a unique spot_id. Duplicate IDs keep the first loaded definition, so the actual winner can be surprising.
- Check scene_path exists, position is finite, state_name is a valid machine state, and active_time_windows validate.
- Set owner_ids/called_npc_ids deliberately, capacity deliberately, require_npc_value_threshold deliberately, and finish_when_npc_value_sated deliberately.
- If the scene is playable, add a matching live spot node with the same spot_id/world_definition. Make its scene path and global position agree with the resource; current diagnostics warn above a two-pixel mismatch.
- If it is not a scheduled need, decide whether goal utility should treat it as protected. Ordinary utility only recognizes the specific unwindowed Eat/Rest/Recreation definitions tied to hunger/tired/boredom.

> **Do not confuse the two scene models:** A simulated-only scene needs resource-backed behavior and a route contract, not live NPC or spot nodes. A playable scene needs the location activation/spawn contract plus live spot and physical route wiring when activities are meant to execute visibly.

**Sources:** scripts/resources/npc_spot_definition.gd:88, 222; scripts/resources/npc_simulated_location_definition.gd:16; scripts/systems/npc_world_simulation.gd:2738, 2437; scripts/systems/npc_locations.gd:29, 176, 2369; data/npc_routes/README.md.

---PAGE---

# 15. Practical debugging path

For a question such as "why is Dad still at work?" follow one authoritative record and one decision descriptor at a time. These functions already expose diagnostic data.

| Question | Inspect |
|---|---|
| Does the NPC have a canonical record and where is it? | NpcLocations.get_record_snapshot(npc_id), get_records_snapshot(), scene_path, previous_scene_path, last_position, npc_scene_path. |
| Is the actor actually live or only visible/stored? | NpcLocations.is_npc_live(npc_id), get_live_npc(npc_id), NpcLocations.active_scene_path. |
| Is work queued or being rate-limited? | NpcWorldSimulation.get_decision_queue_debug_descriptor(): queued_npcs, queued_social_seekers, per-frame limit, soft budget, last batch and global maintenance durations. |
| Why did a schedule win or lose? | get_schedule_decision_debug_descriptor(npc_id), get_goal_utility_debug_descriptor(npc_id), current activity, selected spot resource and priority. |
| Why did social seeking fail? | get_social_selection_debug_descriptor(npc_id), get_npc_memory_policy_snapshot(npc_id), social profile validation issues, debug log [NpcSocial]. |
| Is the simulated-only place configured and occupied correctly? | audit_simulated_locations(true), get_simulated_location_diagnostics(), get_simulated_location_runtime_status(). |
| Is the route graph valid and which leg failed? | NpcSceneRoutes.get_debug_snapshot(), get_diagnostic_events(), pending_travel.scene_route, edge IDs, diagnostic reason. |
| Why is a spot unavailable? | get_spot_reservation_diagnostics(spot_id), spot capacity, spot runtime value, reservation session ID, live_spots[spot_id]. |

## A reliable trace order

1. Read the canonical record before interpreting any visible sprite.
2. Compare record.scene_path with NpcLocations.active_scene_path and is_npc_live.
3. Check pending_travel first, then activity, then suspended work intention. A committed activity owns the next transition.
4. If idle, inspect enabled spot definitions, access lists, active windows, thresholds, capacity, and runtime values.
5. If social is possible, inspect requester settings, selected-candidate descriptor, both directed relationships, participant availability, and retry memories.
6. For any cross-scene choice, validate route graph permissions and physical door wiring separately.

Useful methods include NpcWorldSimulation.simulate_now, get_decision_queue_debug_descriptor, get_schedule_decision_debug_descriptor, get_goal_utility_debug_descriptor, get_social_selection_debug_descriptor, get_simulated_location_runtime_status, and get_spot_reservation_diagnostics; NpcLocations provides defensive record snapshots.

**Sources:** scripts/systems/npc_world_simulation.gd:669, 680, 2437, 2484, 3465, 4281, 5968, 6237; scripts/systems/npc_locations.gd:200, 224; scripts/systems/npc_scene_route_manager.gd:586, 612.

---PAGE---

# 16. A function-level plan to learn the code

Read the system in this order. Each step answers one question and leads into the next layer.

| Pass | Read | Question to answer |
|---|---|---|
| 1. Time | scripts/systems/world_time.gd: _process, advance_real_seconds, get_snapshot, _emit_time_changes | How do real seconds become game hours and which boundaries emit signals? |
| 2. Records | scripts/systems/npc_locations.gd: register_npc, unregister_npc, activate_scene, get_record_snapshot, _build_initial_record, _capture_live_npc_into_record | Which data exists when no actor Node exists? |
| 3. Simulation entry | scripts/systems/npc_world_simulation.gd: _process, _process_queued_decisions, _run_queued_simulation, simulate_now | When is the population snapshot taken and how are actor IDs selected? |
| 4. Needs | scripts/systems/npc_needs_simulator.gd: advance_needs and each _apply_* helper | Which values grow, pause, wrap, heal, or decay? |
| 5. Candidate list | scripts/systems/npc_world_simulation.gd: _build_activity_candidate_index and _find_best_candidate; scripts/systems/npc_activity_selector.gd: find_best_candidate | Which authored spots are visible to this actor and why does one win? |
| 6. Windows | scripts/systems/npc_schedule_window_policy.gd: evaluate_definition and evaluate_active_activity | Does the occurrence open, become late, continue overtime, or stop? |
| 7. Social | scripts/systems/npc_world_simulation.gd: _try_start_social_seek; scripts/systems/npc_social_planner.gd: choose_candidate, get_participant_availability, reserve_pair | Who is eligible, how is a target selected, and how is double use prevented? |
| 8. Commit | scripts/systems/npc_world_simulation.gd: _start_planned_scheduled_activity and accept_scheduled_activity_proposal; scripts/systems/npc_locations.gd: begin_scheduled_activity | When does a proposal become a durable activity and reservation? |
| 9. Travel | scripts/systems/npc_scene_route_manager.gd: rebuild_graph and plan_route; NpcWorldSimulation._update_pending_travel; NpcLocations route transaction functions | Which route leg is committed now, and what stays pending? |
| 10. Live return | NpcWorldSimulation.resume_live_activity; scenes/creatures/npc/npc_state_machine.gd: request_action_from_descriptor, request_behavior_intent, change_state | Why can a live actor accept or reject the stored plan? |
| 11. Data | data/npc_spots, data/npc_routes/edges, data/npc_simulated_locations | Which parts of behavior are data rather than code? |

## Suggested trace exercises

1. Trace Dad at 10:00 from realhometest to dad_workplace: find the record, evaluate the work window, verify the route, follow pending travel, then inspect offscreen activity and return.
2. Trace Maid from 22:00 to 06:00: compare passive need pauses with sleep activity progress and observe scene_path transitions into and out of maid_room.
3. Trace Bob after leaving realtest1: list every spot that allows bob, inspect candidate selection, then compare hunger before and after several game hours.
4. Trace a simulated conversation: follow both records through pair reservation, acceptance gates, stat deltas, completed-session markers, and memory repository writes.

---PAGE---

# Appendix A. Function and file reference map

| Subsystem | Primary functions to read |
|---|---|
| Clock | scripts/systems/world_time.gd: _process, advance_real_seconds, set_total_hours, get_snapshot, _emit_time_changes. |
| World sim loop | scripts/systems/npc_world_simulation.gd: _ready, _process, _process_queued_decisions, _run_queued_simulation, simulate_now. |
| Offscreen values | scripts/systems/npc_world_simulation.gd: _simulate_offscreen_passive_values, _decay_offscreen_relationships; scripts/systems/npc_needs_simulator.gd: advance_needs. |
| Scheduled goal selection | scripts/systems/npc_world_simulation.gd: _build_activity_candidate_index, _find_best_candidate, _prepare_idle_activity_plan, _start_planned_scheduled_activity; scripts/systems/npc_activity_selector.gd: find_best_candidate. |
| Schedule policy | scripts/systems/npc_schedule_window_policy.gd: evaluate_definition, evaluate_active_activity. |
| Social planning | scripts/systems/npc_world_simulation.gd: _try_start_social_seek, _process_deferred_social_seekers, _complete_simulated_conversation; scripts/systems/npc_social_planner.gd: choose_candidate, reserve_pair. |
| Travel | scripts/systems/npc_scene_route_manager.gd: rebuild_graph, plan_route, get_debug_snapshot; scripts/systems/npc_world_simulation.gd: _update_pending_travel; scripts/systems/npc_locations.gd: prepare_scheduled_travel, resume_pending_scheduled_travel, complete_pending_route_hop. |
| Persistence | scripts/systems/npc_locations.gd: register_npc, unregister_npc, get_save_data, apply_save_data, _normalize_loaded_record; scripts/systems/npc_identity_persistence.gd: sanitize_location_records_for_save. |
| Live execution | scenes/creatures/npc/npc_state_machine.gd: _physics_process, get_scheduled_activity_ownership_gate, request_behavior_intent, change_state, evaluate_value_reactions, _find_best_matching_rule. |
| Actor profile | scripts/creatures/social_npc.gd: get_npc_location_save_data, _get_world_simulation_profile, apply_npc_location_save_data, _setup_location_tracking. |
| Authoring contracts | scripts/resources/npc_spot_definition.gd; scripts/resources/npc_simulated_location_definition.gd; scripts/resources/npc_scene_route_edge.gd. |

## Relevant repository docs

- docs/simulated_only_npc_locations.md - simulated scene contract, manifests, and route validation.
- docs/npc_work_resumption_and_decision_budget.md - work intentions, queued decisions, bounded processing.
- docs/npc_social_planning.md and docs/npc_social_state_schema.md - social selection, state, and persistence.
- docs/npc_schedule_windows.md - hard/flexible starts, grace, completion, and overtime.
- docs/npc_short_term_memory.md and docs/npc_memory_personality_and_system_review.md - memory gates and profile effects.
- docs/npc_idle_utility_and_routine_stages.md - utility scoring and routine checkpoint behavior.
- data/npc_routes/README.md - route resource and live door authoring.

---PAGE---

# Appendix B. Compact current spot inventory

This inventory is limited to the .tres resources under data/npc_spots at review time. It is intended to make owner/access omissions visible.

| spot_id | Scene | State | NPC access / note |
|---|---|---|---|
| dad_bed | mom_bedroom | Sleep | dad; 22:00-06:00 |
| dad_meal_eat | realhometest | Eat | dad; breakfast and dinner; not lunch |
| dad_training | realtest1 | RoutineTask | dad; 07:40-09:30 |
| dad_workplace_work | dad_workplace | Work | dad; 10:00-18:00 |
| maid_meal_eat | realhometest | Eat | maid; breakfast, lunch, dinner |
| maid_room_sleep | maid_room | Sleep | maid; 22:00-06:00 |
| mom_bed | mom_bedroom | Sleep | mom; 22:00-06:00 |
| mom_eat_prep | realhometest | Work | mom and player; meal-cycle prep |
| mom_eat | realhometest | Eat | mom; breakfast, lunch, dinner |
| mom_magic_lesson | realhometest | InvitePlayer | mom; 15:00-16:00 |
| mom_meal_table_cleanup | realhometest | Work | player and maid; meal-cycle cleanup |
| mom_shower | realhometest | RoutineTask | mom; 08:00-08:30 |
| mom_work | realtest1 | Work | mom and player; 09:00-10:00 and 16:00-18:00 |
| player_meal_eat | realhometest | Eat | player only |

## Current household route edges

| Edge | From -> to | Allowed NPCs |
|---|---|---|
| household.realtest1_to_dad_workplace | realtest1 -> dad_workplace | dad |
| household.dad_workplace_to_realtest1 | dad_workplace -> realtest1 | dad |
| household.realhometest_to_mom_bedroom | realhometest -> mom_bedroom | mom, dad |
| household.mom_bedroom_to_realhometest | mom_bedroom -> realhometest | mom, dad |
| household.realhometest_to_maid_room | realhometest -> maid_room | maid |
| household.maid_room_to_realhometest | maid_room -> realhometest | maid |
| household.realtest1_to_realhometest | realtest1 -> realhometest | mom, dad, maid |
| household.realhometest_to_realtest1 | realhometest -> realtest1 | mom, dad, maid |

Routes are directed. A return edge is a separate resource. The route map and physical door should reference the same edge resource, not two copies with matching-looking values.

---PAGE---

# Appendix C. Terms used in this report

| Term | Meaning in this project |
|---|---|
| Live NPC | An NPC Node registered in NpcLocations.live_npcs. It may be outside the camera. |
| Offscreen NPC | A canonical location record without a registered live actor Node; the world simulation advances it without a loaded state machine. |
| Spot definition | A data resource describing a scheduled activity's location, eligibility, timing, target behavior, and optional shared resource. |
| Activity | Persistent scheduled goal descriptor. It is not the same thing as the live state machine's current state. |
| Action session | Stable identity and lifecycle descriptor for a committed behavior; ties activity, reservation, and live assignment together. |
| Pending travel | A serialized route transaction, usually carrying the target scene, route progress, and nested activity. |
| Reservation | An authoritative capacity claim keyed by reservation/session identity and repaired from committed records. |
| Simulated-only location | An empty scene used as a stable scene_path destination for records; it has no actor or playable world. |
| World simulation profile | Saved snapshot of NPC rates and policy settings consumed when that NPC is unloaded. |
| Goal utility | Optional re-ranking among eligible idle needs. It does not replace eligibility, schedule priority, or live ownership. |

> **Bottom-line model:** The offscreen system advances data, not a hidden copy of the full actor. Time and profile values change; spots can be selected; activities progress; routes update scene and position records; social pairs can be simulated. Anything requiring live geometry, physics, perception, animation, or a loaded target must wait until a real scene actor and target are available.

End of report.