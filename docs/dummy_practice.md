# Rebounding dummy, persistent coaching and combat locomotion

## How practice works

The dummy gives an immediate eight-degree kick on impact, swings away and then
rebounds past upright. Defaults are a 64-degree swing envelope, a 1.25-second
period and a 3.2-second settling time. The damped motion reaches farther and
responds faster than the initial 44-degree/1.6-second version. Additional hits
give a small immediate shove without restarting the wind-up or preventing its
return. Its existing base stays planted and its incoming hurtbox/aim follows
the moving body without resizing the PC art or original collision shape.

The separate returning-body hazard uses the player's real collision body,
sampled along the swing to avoid missed contact on slow frames. It triggers the
existing recoverable Downed state once per player per swing, with no HP loss.
It cannot knock out Dad/NPCs. Recoil freezes during pause/dialogue/scene-loading
locks but still runs during the first lesson's 07:40 story-clock hold. Loading
clears transient recoil; health regeneration does not cancel a moving spring.

The first lesson now requires a grounded, conscious retreat until the dummy
settles. A caught rebound saves a retry requirement: get up, land one fresh melee
hit and retreat safely. Valid lifetime hits and earned XP are never removed.

## XP and Dad's five conversations

- Every **10 valid damaging player hits** gives **1 global XP**, whether or not
  Dad is watching. Zero-damage contacts, depleted-target spam and paused/modal
  contacts do not count. The cadence continues beyond 500 hits.
- Dad's separate witnessed total only increases when he is live, conscious,
  nearby, at his training marker, and executing his normal scheduled coaching
  activity during **07:40–09:30**. Walking past or being interrupted is not watching.
- At **100, 200, 300, 400 and 500 witnessed hits**, a banner/highlight offers a
  conversation using the ordinary interaction key (C by default). These cover
  leaving space, timing, finishing position, fatigue and disciplined practice.
- Finishing each conversation grants **10 XP once per save**. Cancelling leaves
  it pending. Several owed conversations are collected in order. There is no
  sixth conversation at 600, and leaving the yard does not discard owed talks.
- The first lesson and its level-2 reward keep presentation/interaction priority;
  later milestone talks do not interrupt the player during that tutorial.
- While actively practising, the compact banner shows the lifetime count and
  Dad's progress toward the next milestone, or that Dad is not watching.

Saved global keys: `dummy_practice_total_hits`,
`dummy_practice_dad_witnessed_hits`, `dummy_practice_dad_claimed_milestones` and
`first_combat_tutorial_spacing_retry`. Counts, ten-hit progress and claimed talks
carry across lessons, days, scene transitions and save/reload. Dummy health and
short-lived local practice timers are independent of these saved totals.

## Movement follow-up

Grounded walking reads **90% of the current level-scaled run speed**, every
movement update. At the default level-1 run speed of 260 this is 234 rather than
the old fixed 120. Changing run speed or the Inspector ratio updates walking
immediately. The original 120-speed walk-jump/air profile is kept separately so
this faster ground movement does not silently alter jump/rope trajectories.

Melee, crouch attacks and spells select run preference on entry but finish their
normal attack/cast animation and recovery. Moving recovery runs; stationary
recovery remains Idle, held crouch still wins, and air attacks retain the run
landing profile. The original idle timeout still returns to walk preference.
Input bindings, run-speed curve, dash, roll, rope behaviour and sprite/HUD sizing
are unchanged. The desktop guard allows only the specifically authorized ground
walk/base-profile edits while retaining all other protected-file checks.

## Inspector controls and content

- `scenes/instances/practice_dummy.tscn`: select the root and edit **Rebound
  Practice** for amplitude, period, settling duration, contact kick and hazard
  bounds. No new image assets are required.
- `scenes/instances/dummy_practice_progression.tscn`: edit **Practice Rewards**
  for hit cadence, small XP, talk XP and message lifetime; **Practice Targets**
  controls watching and conversation distances. The yard instance points to its
  existing PracticeDummy and DadTrainingSpot.
- `player/states/walk.gd`: the Walk state's **Walk Run Speed Ratio** controls
  ground pace; **Air Profile Speed** preserves the separately authored jump pace.
- `data/dialogue/dad_practice_100.tres` through `dad_practice_500.tres` contain the
  five conversations. They use the existing dialogue system, not hard-coded text.
- Combat presentation instances use banner y=116 and reward y=190 to leave the
  original knockout meter readable. The separate highlight scene remains fully
  editable; see `docs/tutorial_highlights.md`.

## Verification

The combined 18-check run passes: swing/contact/knockout, persistent rewards and
all five conversations, caught-rebound retry, first lesson, breakfast/travel,
daily scheduling, combat locomotion, melee/spells, player animation/control
claims, rope, world locks, reusable highlights and desktop story presentation.
The desktop-preservation check passes with the two narrow authorized locomotion
substitutions. Rendered PC checks cover outward recoil, returning collision and
the milestone banner. Tests use isolated saves, not the player's AppData.
