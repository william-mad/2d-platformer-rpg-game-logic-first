# NPC memory, personality, and system review

Historical mobile-branch review retained for the shared system's design context.
For the current desktop port, exclusions, timings and verification results, see
[PC integration notes](pc_mobile_integration.md).

Reviewed on 2026-09-09, starting from `mobile-dev` commit `f1bd2c1` and including
step 5 in this change. This covers the NPC architecture introduced in steps 1–5,
its surrounding schedule/social/combat systems, and source-level mobile costs.
It does not measure Android frame time or judge the feel of the game.

## Assessment

The project has a coherent systemic NPC foundation. Producers propose activities;
intention and priority rules govern admission; action sessions and reservations
own execution; location records preserve coarse world state. The recent work
builds on these authorities consistently. Replacing the architecture would lose
useful safeguards without addressing the main remaining problems.

The biggest remaining concerns are uneven content rollout, occasional global
simulation work outside the decision budget, and the concentration of integration
logic in two large scripts. The next useful milestone is a reliable, readable
in-game day with several different NPCs, supported by a brief phone profile.

## Step 5: implemented behavior

### Saved memory

`GameSaveSystem` version 6 includes `npc_memory`, supplied by
`NpcMemoryRuntimeRepository`. It captures live owners and cached unloaded NPCs.
World time is restored before memory, so expiry uses the loaded world's clock.
Loading replaces the previous session's observations, clears outgoing live
memory, and invalidates old ownership tokens. An old scene's exit callback cannot
overwrite the loaded snapshot. Surviving bindings reconnect after a load that
keeps the current scene. Ordinary scene handoffs retain their existing merge
semantics.

Older saves and new games start with empty memory. The internal memory payload
remains version 1. Unsupported memory payload versions are ignored after clearing
the previous session; they do not import incompatible observations. Expired events
stay expired. An observation made at absolute world hour zero retains that time,
rather than acquiring a new cooldown when restored.

Memory remains bounded and short lived. Persistence means saving the current
observations and their remaining game-time eligibility, not permanent recall.
Relationship values retain their separate authority and save format. The optional
relationship change-history UI still describes the current session and is not
made persistent by this change.

### Offscreen policy consistency

Decision code reads detached snapshots. Repository reads do not emit memory
signals, allocate NPC or memory Nodes, or mutate observations. Cached expiry is
filtered against supplied absolute game time. The import sanitizer now reuses the
live memory decoder and capacity ordering without allocating a temporary Node.

- Social seekers skip a recently refusing or harmful partner and respect the
  recent-conversation cooldown while unloaded, just as live seekers do.
- Offscreen recipients use their own directed relationships, memory and saved
  acceptance thresholds. Recent harm is a social decline; a recent conversation
  is temporary unavailability. Candidate inspection never creates a refusal.
- A committed offscreen conversation records completion for both participants.
  Failed pair updates and replayed sessions do not create duplicate memories or
  repeat rewards. A new pair attempt is checked again before committing.
- Ordinary unscheduled Eat/Rest/Recreation target selection reads recent target
  failures. Authored schedules and meal controllers keep their existing authority.
- Shared Rest/Recreation affinity reads remembered partners while unloaded.

Movement-failure observations used scene paths as their place, while live target
selection previously supplied only the spot ID. Selection now uses the same scene
namespace, retaining compatibility with memories explicitly scoped to a stable
spot. Without this correction, a real movement failure could fail to suppress its
own target.

### Lightweight individuality

`SocialNpc.personality_traits` accepts three values from -1 to 1. Invalid or missing
values become neutral. Values are saved in the NPC's existing world profile and
restored into the live actor; the same profile feeds offscreen choices.

| Trait | Influence | Boundary |
| --- | --- | --- |
| Sociability | Ordinary social utility weight varies by up to 20%. | Does not change social eligibility or force a partner to accept. |
| Diligence | Recreation utility weight varies inversely by up to 10%. | Does not alter work schedules, deadlines, overtime or emergency priorities. |
| Risk tolerance | Directed fear's social-ranking penalty varies inversely by up to 25%. | Does not change combat AI, flee rules, harm cooldowns or acceptance thresholds. |

Final utility weights still clamp to the existing 0.5–1.5 range. Urgent physical
needs keep their higher band. Utility must be enabled to let its trait-adjusted
ranking control ordinary choices; shadow mode still preserves the legacy result.

Mom is the initial authored example: sociability 0.35, diligence 0.25 and risk
tolerance -0.25. Other NPCs remain neutral until authored. The effect is deliberately
small: comparable eligible choices can differ, while a hungry or threatened NPC
still follows its obligations. Diligence currently means reduced discretionary
leisure bias, not a complete model of conscientious work behavior.

The existing committed `work_resumed` feedback already supplies the requested
occasional return-to-work cue. Imported historical memories do not replay cues.

## Whole-system evaluation

| Area | Current assessment | Practical limitation |
| --- | --- | --- |
| Intentions and commitments | Clear admission gate with switching margins and session identity. | There is still substantial orchestration in the state machine. |
| Work interruption | A saved semantic goal can resume through a new session and fresh claims. | General suspension is implemented for scheduled work, not every possible goal. |
| Schedules | Occurrence identity, eligible windows and final revalidation guard resumption. | More content is needed to expose conflicts across a whole day. |
| Action/reservation ownership | Atomic pair updates, matching session checks and terminal cleanup protect shared state. | A transaction may exceed a frame's soft time budget. |
| Ordinary utility | Pure ranking; urgency bands and protected activity priorities remain explicit. | Enabled only for Mom; different NPC behavior still needs authored profiles. |
| Staged routines | Semantic progress and bounded stage effects work across interruptions and scene/save transitions. | Mom's shower is the initial example; food and shared work correctly use their own progress authorities. |
| Memory | Bounded semantic events now persist and inform both live and coarse policy paths. | Primarily cooldowns and recent outcomes; no broad autobiographical or successful-help memory. |
| Relationships | Directed values, explicit write routing and candidate-owned acceptance are distinct from memory. | Debug change history is session-only; UI history is not NPC memory. |
| Combat | Decisions are sampled around 0.4 seconds, with movement/collision and immediate invalidation kept responsive. | Performance and attack feel still need a physical-device check. |
| World simulation | Selective records, scene/assignment filtering and phased queues limit optional bursts. | Global maintenance and explicit full simulation remain synchronous. |
| Feedback | Existing discreet cues follow committed outcomes; debug descriptors expose choices. | A technically correct decision can still be hard for a player to understand. |

The recent combat relationship fix is retained: witness consequences inspect the
actual victim. Hitting a monster or training dummy does not by itself reduce a
witness's opinion of the player. Hitting a person during that fight still has
social consequences. Step 5 does not adjust these values or combat decisions.

## Remaining priorities

1. **Profile the global maintenance boundary on the phone.**
   `_run_queued_simulation()` still synchronizes live records, copies the population
   snapshot and rebuilds claims together. The 2 ms soft budget limits actor decision
   batches; it does not cap this maintenance or split an individual transaction.
   Explicit full `simulate_now()` calls, including time skips, also run synchronously.
   Inspect `last_maintenance_usec` and `last_decision_batch_usec` in the existing
   queue descriptor during a busy meal and a scene transition before choosing the
   next optimization.

2. **Expand a small set of contrasting NPCs through a full day.**
   Utility and the new traits are a limited rollout. Add distinct profiles only
   after watching comparable needs produce sensible choices. Verify work, food,
   social activity, threat interruption, travel, sleep and the next schedule
   occurrence together. More traits alone will not make the current content feel
   richer.

3. **Extract execution responsibilities as they are touched.**
   The state machine is about 7,800 lines and world simulation about 6,600. The
   extracted policies help, but save restoration, live/coarse handoffs, interaction
   ownership and task transitions still meet in these coordinators. Move one
   cohesive responsibility at a time behind the existing interfaces and preserve
   the reservation/session contracts. Avoid a general behavior rewrite now.

4. **Keep fidelity differences explicit.**
   Offscreen conversations currently complete as coarse atomic updates. Movement,
   dialogue timing and exact combat are not simulated at the same fidelity there.
   Memory eligibility is now consistent across this boundary, but the experiences
   are not identical. Introduce more simulation levels only if profiling identifies
   a concrete loaded-scene cost worth that extra transition complexity.

5. **Build richer memory only from authoritative outcomes.**
   Successful help still needs a reliable committed result to observe. Attempts,
   proximity, candidate searches and displayed feedback must not become evidence
   that somebody actually helped or rejected another character.

## Validation and limits

The new persistence/personality suite passed 11 focused checks, including actual
SaveSystem disk load, loading a version-5 payload, world-clock restoration,
outgoing-token rejection, surviving live bindings, immutable snapshot behavior,
hour-zero expiry, offscreen pair outcomes, target filtering and trait boundaries.

Relevant existing suites passed for memory repository ownership, short-term memory,
social and target memory policies, goal utility, social planning/allocation, work
resumption, routine checkpoints and shared-activity affinity. Test logs were checked
for script errors as well as exit codes. The engine was Godot 4.6 stable. Existing
headless shutdown warnings about retained resources remain.

No Android build, device frame-time measurement, or full visual playthrough was
performed. These checks establish specific integration contracts; they do not
establish that every emergent NPC combination is bug-free.

## Quick play check

- Have an NPC refuse or react to harm, save immediately, then reload. The existing
  recent-memory response should remain for its remaining in-game duration. Wait
  beyond the cooldown and confirm ordinary eligibility returns.
- Leave the scene while that memory is active and return before expiry. Scene
  travel should not erase it or restart its time window.
- Interrupt Mom during work and her shower, then end the threat before the schedule
  window closes. Valid work/routine progress should continue with the existing cue.
- Watch Mom with comparable nonurgent social and recreation needs. Her profile
  mildly favors socializing. It should not override urgent hunger, work, a busy
  partner or recent harm.
