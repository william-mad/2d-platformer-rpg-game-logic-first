# Combat relationships and recent changes

The shared combat social policy checks the actual victim of a damage event.
Witnessing hits on monsters or training dummies does not apply social penalties
or broad anger. The existing event-attention request still runs, and redundant
attention requests remain suppressed during Fight. Hits on people retain their
existing witness and direct-damage consequences, including player friendly fire.
Reprimands also exclude monster/training victims.

Clamped relationship batches return the existing relationship snapshot without
emitting a false change. Direct damage can therefore still trigger Fight when
anger is already 100 and favor is already 0. Fear recovery now uses the remainder
of an update after crossing the panic floor, so small steps and time jumps agree.
The existing recovery rates and final fear floor remain in effect.

## Optional history

Open **Menu → Characters → a character**, select the opinion subject, and expand
**Recent changes** below the opinion bars. It starts collapsed and follows the
selected owner/subject pair. Entries show the responsible actor, a readable
reason, and actual metric deltas with before/after values. NPC gossip identifies
the speaker separately from the person being discussed.

The log stores at most 128 event transactions across the game and displays the
latest 12 matching entries, newest first. It is session-only and clears when
relationships are reset or a save is loaded. Passive recovery is omitted so
frequent decay updates cannot bury meaningful events. History reads do not write
relationships. No polling or new physics processing is involved.

## Quick checks in the game

1. Fight monsters near an awake NPC without hitting the NPC. Their trust/favor
   should not fall merely for witnessing your hits.
2. Hit an NPC directly. Existing damage, favor, anger, and reprimand behavior
   should still occur. Check Recent changes for the actual consequence.
3. Switch the relationship subject or character. The history should follow that
   pair. Scroll the existing PC detail column or use keyboard focus to reach the
   new history toggle. Escape resumes normally; no touch navigation is imported.
4. Load a save. Relationship values remain saved; the session history starts empty.

Focused automated coverage: `test_npc_relationship_events_runtime.gd`, existing
social-write routing and reprimand checks, and desktop history/layout coverage
in `test_pc_story_presentation_runtime.gd`. The original PC theme, two-column
layout and 34-pixel navigation size are retained.
