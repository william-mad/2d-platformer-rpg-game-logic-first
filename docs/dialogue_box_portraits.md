# Square dialogue portraits

Every dialogue line shows its current speaker in one square frame inside the box. The player defaults to the left; the other characters default to the right. The frame moves when the speaker changes. Choices occupy the full width below the portrait and text, and hiding the portrait returns its space to the text.

## Change a picture, side, or visibility

Open **`data/dialogue/portraits/catalog.tres`** in Godot's Inspector and expand **Portraits**. Select the named character entry:

| Setting | What it does |
| --- | --- |
| Texture | Drop in a replacement image. Square images work best; other proportions are cropped to fill the square. |
| Side | Choose **Left** or **Right** for that character. |
| Enabled | Uncheck to hide that character's portrait. Check again to restore the saved image and side. |
| Character Id | The stable character identity used by dialogue. Keep it unique. |
| Aliases | Additional speaker IDs that should use the same picture. |

The catalog's top-level **Enabled** checkbox switches all square portraits off or on. Clearing **Portrait Catalog** on `ModalDialogueUI` also gives text-only dialogue. An empty Texture hides that entry cleanly.

## Override a single line

In any `DialogueNode`, expand **Box Portrait (optional overrides)**:

- **Portrait Side → Default** uses the character's setting.
- **Left / Right** puts this line's portrait on that side.
- **Hidden** removes it for this line only; the next line returns to its own setting.
- **Portrait Character Id** can select another catalog entry for that line (for example, a disguise or expression). Leave it empty for normal speaker matching.

These overrides do not change speaker names, dialogue routes, choices, or character identities.

## Current placeholders

The editable SVG files are in `images/dialog/placeholders/`. Replace the catalog's Texture without changing any dialogue logic.

| Character | Character Id | Existing aliases | Default side |
| --- | --- | --- | --- |
| Player | `player` | `__player__` | Left |
| Fantasy Mom | `mom` | — | Right |
| Maid | `maid` | — | Right |
| Dad | `dad` | — | Right |
| Bob | `bob` | — | Right |
| Real Mom | `real_mom` | `caller` | Right |
| Goddess | `goddess` | `memory` | Right |
| Generic / unknown speaker | `npc` | — | Right |

Shared NPC dialogue often uses `speaker_id = npc`. The dialogue controller resolves this to the actual NPC's stable identity, so Maid, Dad, and Bob still get their own pictures. The two Moms resolve separately even though both display the name “Mom”.

Unknown IDs use the generic placeholder. To make unknown speakers text-only, clear the catalog's **Fallback Character Id**. To intentionally remove a known character's portrait, uncheck its **Enabled** setting rather than deleting its entry and falling back to the generic image.

## Add a character

1. Add an image to the project.
2. Add a new `DialogueBoxPortrait` resource to the catalog's **Portraits** array (or duplicate an existing entry).
3. Set its unique **Character Id**, **Texture**, **Side**, and **Enabled** settings.
4. Use that ID in dialogue's **Speaker Id**. For a live NPC using shared `npc` lines, use its stable **Location Id** as the catalog ID. Add an alias if a scripted scene uses a different speaker ID.

No controller or UI code changes are needed. An alternate expression can be another entry selected by a line's **Portrait Character Id**.

## Module and layout

- `scenes/ui/dialogue_box_portrait.tscn` is the reusable frame and image. Its **Portrait Size** defaults to 88 pixels. It accepts a `DialogueBoxPortrait` with `show_portrait()` and clears with `clear()`.
- `ModalDialogueUI` selects the current entry and moves the frame within `SpeechRow`. You can remove the `SpeakerPortrait` scene instance entirely; dialogue continues without it.
- The box uses containers to keep portraits and text separate, wraps long answers, and expands upward from its bottom margin. Portrait removal leaves no reserved blank slot.
- The old full-height portraits retain their separate switches in `dialogue_controller.gd`. Maid and Fantasy Mom's old portraits remain disabled; those switches do not affect these new square portraits.

## Verification

Run `test_dialogue_box_portraits_runtime.gd` in Godot with `--headless --path . --script res://test_dialogue_box_portraits_runtime.gd`. It checks the whole cast, NPC role resolution, both Moms, side changes, visibility, missing images, new entries, module removal, and text/choice geometry at the game's 754 × 496 viewport.

For rendered examples, run it without `--headless` and append `-- --capture`. Images are saved in `test_artifacts/dialogue_box_portraits/`.
