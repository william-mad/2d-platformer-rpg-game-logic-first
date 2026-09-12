# First breakfast opening

New games arriving through `intro_bed` now begin the household tutorial at day 0,
07:20. The existing bedroom fade remains; the bedside Mom exchange is replaced by
a persistent, non-interactive objective: “Leave the room. Let's get some breakfast.”
Mom, Dad and Maid wait at their authored meal seats. The player can walk to the
table and use the ordinary interaction button to **Join breakfast**.

The short family conversation introduces Mom's warmth, the Maid's consideration
and Dad's practical hunter attitude. Completing it resumes time at 07:20, removes
the objective and travel restriction, and returns the family to the real Eat
activity. Breakfast preparation, inventory reservations, shared food and cleanup
use the existing meal system. The regular 07:00–08:00 breakfast window is unchanged.
Training, timed help and relationship branches are later content.

## Ownership and saves

- `SaveSystem.global_values.first_breakfast_phase` is `join_family` or `complete`.
  Saves without this key remain ordinary free play. Active saves restore the
  family and objective; completed saves never rewind the morning.
- WorldTime's owned clock hold stops automatic time, without locking player
  movement. Runtime tokens are not serialized. Pause/dialogue locks remain
  independent; releasing either cannot accidentally end the tutorial hold.
- GameplayFlow's existing NPC claims keep the family in ScriptedHold with their
  existing eating presentation. Dad still uses the project's placeholder art.
- Travel doors receive an owner-bound player restriction; NPC route permissions
  and interior privacy rules are untouched. Scene removal releases the holds.
- Cancellation leaves the breakfast conversation retryable. No favor is awarded
  by the tutorial, so retrying does not farm relationship changes.

## Frozen-clock needs

Player passive needs/healing and NPC passive needs no longer accumulate real time
when the clock is stopped, including `auto_advance = false`. NPC Eat, Work, Rest,
Recreation, Sleep, Collapse, Talk and RoutineTask progress waits too. Existing
partial timers resume without charging for time spent on hold. Player sleep and
work/eating actions cannot start while held; already running timers wait.
Explicit damage, item effects and scripted time changes retain their own semantics.
Offscreen needs already use elapsed world hours.

## Check on PC

1. Start a new game and finish the intro. Wake in the bedroom at **07:20**.
2. Wait or open/close Pause: the objective returns and the time/needs stay put.
3. Walk to the table. Mom, Dad and Maid should still be at breakfast. Outside
   travel asks you to join them first; sleeping cannot skip the opening.
4. Select **Join breakfast** with the existing desktop interaction controls. Finish the conversation. The banner disappears, time
   starts moving, ordinary eating becomes available, and travel opens.
5. Save before joining and reload: the objective/family return at the saved time.
   Save after completion and reload: the tutorial does not replay.

Focused headless coverage: `test_first_breakfast_runtime.gd` checks intro entry,
clock/need holds, pause nesting, meal readiness, travel gating, serialized restore,
conversation retry/completion, normal Eat progression and orphaned clock ownership.
`test_world_progression_lock_runtime.gd` checks the existing modal/pause lock path;
its counting fixture now observes maintenance in the current budgeted scheduler.
The PC integration keeps the original HUD and theme, and positions the new
objective below the status bars. `test_pc_story_presentation_runtime.gd` checks
the original 754 x 496 desktop layout, HUD clearance and dialogue choice bounds.
Existing Dad animation and
Godot shutdown resource warnings are not resolved by this content change.
