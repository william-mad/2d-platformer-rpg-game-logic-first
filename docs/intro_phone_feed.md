# Intro pace, dialogue hold and phone feed

## Controls

- **Hold Z during dialogue:** reveal letters at 8× speed, not a whole-line skip.
  Releasing that hold never advances the line or selects a newly shown choice.
  A fresh short Z tap after the line is complete still advances/selects. Up/Down
  choice navigation and other existing dialogue controls are unchanged.
- **During the post-call walk:** Left/Right moves the player at 60 px/s by default.
  This is an intro-only walk ratio; ordinary running, walking, air profiles and
  rope behavior are unchanged. The scripted approach still uses its own speed.
- **In the feed:** hold Up/Down to scroll; press Z to show the six-frame pink
  heart at its native 64px size, centered on the most visible image (not the fixed
  window). The center is clamped so every frame stays inside the square.
  Holding Z does not repeatedly like. Scrolling dismisses the heart so it
  cannot accidentally appear over the next image. Likes give no XP.

## Scene and artwork

Open `scenes/ui/phone_social_feed.tscn`. It is a self-contained **248×248** square
with clipped, edge-to-edge images, no frame, inner margins, header or scrollbar.
A faint exterior shine is drawn separately; **Faint Edge Shine** controls its
strength, radius and color (strength 0 disables it). Only the Content child clips,
so images/hearts stay inside while the glow remains outside and fades with the feed.
It works standalone; the intro instances the same scene with Active On Start off.

Select the root and populate **Content > Images** with textures in feed order.
The empty list previews three labeled colored placeholders for artwork still
to be made. Null entries also render placeholders. Square 248×248 artwork is a
natural fit; larger/non-square artwork covers the square with a centered crop.
The feed uses two reusable image nodes, not one node per image.

**Controls and Timing** exposes actions, scroll speed and fade duration. The
existing six 64px heart frames are reused at native scale, without enlargement;
no source assets or player sprite sizes are altered.

## Intro integration

`intro_walk_interlude.tscn` is the scene entered after the phone dialogue. Its
controller exposes **Walking > Slow Walk Speed** and **Post-call Phone Feed >
Phone Feed Delay Seconds** (2 seconds). The square fades in above/right of center,
48px right and 24px up from its initial placement, while the player walks below
it. Move its instance under **PhoneFeedLayer >
Screen** to change placement. The headlight sequence immediately stops feed
input and fades it out before the cinematic; pause stops feed activity too.

Dialogue speed and tap duration are Inspector settings on ModalDialogueUI.
The pre-GUI Z handler prevents the shared ui_accept key from accepting focused
answers through keyboard repeats. The phone-answer slider remains unchanged.

Checks: `test_dialogue_hold_speed_runtime.gd`, `test_intro_phone_feed_runtime.gd`,
the existing modal-dialogue test and intro-montage tests cover input separation,
typewriter timing, edge-to-edge scrolling, bounded content, hearts, pause/fades,
intro-only movement, and unchanged story handoffs.
