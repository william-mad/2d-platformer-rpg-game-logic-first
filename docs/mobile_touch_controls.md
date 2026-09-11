# Phone controls

The right movement pad keeps its original position, including the upper jump
sector. The left side now has four separate, labeled targets:

| Position | Button | Behavior |
| --- | --- | --- |
| Upper left | USE | Existing interaction action: talk, use a spot, join breakfast, hide. |
| Upper right | DOOR | Existing keyboard Up action: doors, travel and locked-door feedback. |
| Lower left | ATTACK | Tap/release to attack; hold and release for charged earth magic. |
| Lower right | DASH | Dash in the current movement direction, or facing when stationary. |

Jump no longer sends Up. A running jump through a doorway cannot also open it.
Keyboard mappings and door permissions still use their existing action/router
contracts. The walkable intro continues to show only horizontal movement arrows.

## Movement gestures

- Move either way by touching that side of the pad. Slide across the center to
  reverse without lifting; return to the center or lift to stop. Mobile retains
  its full running speed and air steering.
- Slide upward to jump while retaining horizontal movement. Keep the thumb high
  for a full jump; lower it or lift for a shorter jump.
- Slide deliberately downward to crouch or fast-fall. Shallow vertical drift
  while running no longer triggers jump/crouch as easily.
- An upward gesture in the last 140 ms before landing is remembered and launches
  once on floor contact. A gesture released before contact gives a short jump.
  Old gestures and interrupted falls clear the buffer. Coyote time, launch
  strength and velocity-driven animation frames keep their existing mapping.

Horizontal input engages at 20% of pad radius and releases at 12%; jump uses
50%/25%, and crouch 62%/38%. Separate engage/release thresholds reduce thumb
jitter. Axes are evaluated independently even outside the visible circle, so a
long upward swipe cannot cancel horizontal movement through vector normalization.

## Touch ownership and lifecycle

Only the first finger in the pad owns movement; an extra finger cannot take it
over or strand its held direction. Action touches keep their original button
until lifted, including when a charging thumb drifts outside the button. Each
button supports its own finger; overlapping target margins choose the nearest.

Hiding controls, resizing, switching apps, scene transitions and modal control
claims release touches. Cancellation discards attack charge without casting.
Hit-stop preserves held movement and existing buffered combat taps; full menu
pauses cancel touches. Reversing and pressing Dash in the same frame uses the
new input, before the player's next direction update.

Control drawing remains event-driven. This adds no per-frame scene search or
NPC processing. The jump buffer runs within the existing falling-state update.

## Verification

Godot 4.6 headless suites:

- `test/unit/test_mobile_gameplay_controls.gd`: gesture thresholds, independent
  door input, multi-touch ownership, drift, cleanup and landscape bounds.
- `test_mobile_controls_runtime.gd`: real door routing, dash reversal, canceled
  magic, dialogue ownership, hit-stop/menu handoff and actual buffered landings.
- Existing mobile movement, jump animation, dialogue touch and hit-stop suites.
- The breakfast save/resume suite passes as well; it still logs its existing
  Dad animation and resource-cleanup warnings during fixture removal/shutdown.

Control geometry was reviewed at 754×496, 1188×496 and 640×360. Device comfort
and Android safe-area behavior still need a phone check.

To test, update `mobile-dev` and run/export the project. Use DOOR to leave the
bedroom and USE to join breakfast. Outside, run and slide upward without lifting,
reverse and dash, try jumping just before landing, and hold ATTACK while moving.
Open the menu while holding a direction; resume and start a fresh touch. The
push contains project changes, not a rebuilt APK.
