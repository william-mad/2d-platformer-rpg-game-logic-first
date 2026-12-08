# First breakfast and Dad's first combat lesson

New games arriving through `intro_bed` begin at day 0, **07:00**. The original
bedroom fade, desktop controls, sprite sizes, HUD and rope behaviour are unchanged.
Only the intro opts into the saved story; existing free-play saves do not restart it.

## Scripted morning

1. **07:00 — Join the family.** Time and passive needs are held while the player
   walks to the table. Mom, Dad and the maid use their existing meal seats.
2. Finish the first family conversation: consume the first course from the real
   shared breakfast pool and jump to **07:20**. Dad walks to the existing outside
   door, then travels through `NpcLocations`. He is not teleported across the room.
3. After Dad leaves, Mom and the maid continue the conversation. A cancelled
   conversation can be restarted at the table without consuming another course.
4. Finish the second conversation: consume the final course, jump to **07:40**,
   unlock the outside door and display the objective to talk to Dad by the dummy.
5. Dad explains reach, recovery and spacing. The banner shows the current PC
   interaction/attack keys. Land **three damaging melee hits**, step back out of
   reach on the ground, wait out the rebound, then talk to Dad to conclude.
   A knockdown requires another strike-and-retreat attempt, not lost hit progress.
6. Award enough global XP to reach **level 2** (50 XP from a fresh level-1 save).
   Show the reward and highlight the existing level indicator. Resume the clock.

The player loses up to 10 hunger points per completed course (20 total). Dad eats
up to 35 before leaving; Mom and the maid eat up to 10 per course. All values are
clamped to current hunger and food actually available: no food or hunger is
invented. Explicit meal consumption is necessary because ordinary eating and
passive needs correctly stop during a clock hold. Preparation, shared food,
ingredient reservations and the regular 07:00–08:00 cleanup cycle remain unchanged.

The 07:40 clock hold lasts through the first lesson, so dialogue reading speed
cannot make Dad leave before the player learns the controls. Home and yard remain
connected; side-route travel opens after this one-time lesson.

## Permanent daily activity

`data/npc_spots/dad_training.tres` schedules Dad at the yard's unchanged dummy every
day from **07:40 until 09:30**. It uses the normal daily scheduler, the same general
mechanism as household routines such as showering, not a permanent scripted claim.
The coaching marker is at `(-420, 384)` beside the dummy at `(-520, 384)`.

The 110-game-minute routine respects clock holds, stops at the end of its window,
and resets for the next day. Dad's existing 10:00 workplace obligation is unchanged.
Normal NPC safety/reaction rules still apply. The first lesson's completion and XP
are separate from this repeating appointment; returning tomorrow does not farm XP.

## Ownership and saves

- `first_breakfast_phase`: `join_family`, `dad_leaving`, `finish_breakfast`, `complete`.
- `first_combat_tutorial_phase`: `talk_to_dad`, `hit_dummy`, `make_space`,
  `report_to_dad`, `complete`.
- `first_combat_tutorial_hits`: confirmed player melee contacts during the lesson.
- `first_combat_tutorial_spacing_retry` records a caught rebound's retry.
- These keys use `SaveSystem.global_values`. Runtime ownership tokens are not
  serialized. Loading restores only the current stage, not earlier meals or XP.
- Completing the lesson tops up XP; it never removes XP or demotes an advanced save.
- Pause, dialogue and scene transitions retain independent ownership. Scene exit
  disconnects callbacks and releases owned clock/player/NPC/travel claims.
- The dummy publishes confirmed hits and has a separate nonlethal rebound hazard.
  See `docs/dummy_practice.md` for daily coaching rewards, responsive recoil and
  the explicitly requested faster walking/run-after-attack follow-up.

## Editing presentation and content

- `scenes/instances/first_combat_tutorial.tscn`: reusable lesson controller plus
  presentation. Set `Dummy Path` in the yard instance and `Exit Door Path` at home;
  the Inspector also exposes hit count, retreat distance and reward lifetime.
- `scenes/ui/tutorial_presentation.tscn`: independent objective/reward banner. Its
  defaults fit the original 754 × 496 PC viewport below the status bars.
- `scenes/ui/tutorial_highlight.tscn`: independent world/HUD target outline, arrow
  and caption, with Inspector bounds, padding, colour and pulse controls. See
  `docs/tutorial_highlights.md` for authoring examples. No existing UI is resized.
- Dialogue is authored in `data/dialogue/first_breakfast.tres`,
  `first_breakfast_after_dad.tres`, `dad_first_combat.tres`, and
  `dad_first_combat_complete.tres`.

## PC checks

Play a new intro, wait/pause at each stage, and verify 07:00 → 07:20 → 07:40. Watch
Dad walk out before the remaining breakfast lines. Check hunger drops, then walk
outside. Talk first, hit the dummy three times, step back and report. Verify level
2 and a moving clock. Save/reload during breakfast and partway through the hits.
On a later day, check Dad's 07:40–09:30 attendance without replaying the reward.

Focused automated coverage lives in `test_first_breakfast_runtime.gd`,
`test_first_combat_tutorial_runtime.gd`, `test_dad_training_schedule_runtime.gd`,
`test_breakfast_training_transition_runtime.gd`, and
`test_tutorial_highlight_runtime.gd`. Run through `tools/run_pc_validation.mjs`
with `GODOT_BIN` set to the desktop Godot executable; this isolates test saves from
the player's AppData. `test_pc_story_presentation_runtime.gd` protects the original
desktop story layout. Existing Dad placeholder-animation and engine shutdown
resource warnings are outside this content change.

### Verified on PC (2026-09-13)

- All six focused checks pass together: breakfast, combat lesson, real saved
  home-to-yard transition, daily schedule, reusable highlights and PC story layout.
- Rendered the talk, hit and reward screens at 754 × 496 and visually checked
  them. Dad's cue targets only BodyVisual, excluding his debug sight geometry;
  existing NPC/HUD labels are not covered by duplicate tutorial captions.
- The desktop-preservation check passes: 45 protected files and existing scene
  geometry remain unchanged. No input, rope, sprite or HUD configuration changes.
- The wider 110-test run produced the same seven documented baseline failures
  listed in `docs/pc_mobile_integration.md`, plus four engine shutdown crashes
  after their test-success markers. Focused story-layout and offscreen-schedule
  reruns passed. Food/progression assertions also reported success, but some
  reruns still crashed at engine shutdown. No new assertion failure was found.
