# Editing tutorial highlights

The tutorial visuals are separate from story logic. Open `scenes/ui/tutorial_presentation.tscn` to edit the objective banner and reward message. Open `scenes/ui/tutorial_highlight.tscn` to edit the outline, arrow and target caption independently. Both preview in Godot's 2D editor and do not change controls, clock state, NPC schedules, sprite sizes or existing HUD layout.

## Inspector workflow

1. Instance **TutorialPresentation** in a level or tutorial prefab. Its root is a CanvasLayer. The existing combat prefab, `scenes/instances/first_combat_tutorial.tscn`, already contains it as **Presentation**.
2. Select **Presentation** to edit **Objective Text**, **Banner Width** and **Banner Top**. The default 480-pixel banner starts at y=96, below the existing desktop HP/MP and needs indicators. **Reward Text**, **Reward Width** and **Reward Top** control the separate reward panel. Empty text hides either panel.
3. Select its **Highlight** child to choose **Target Path**. This path is relative to the Highlight node, not to the level root. Use Godot's node picker instead of typing it when possible. To edit children of an instance from another scene, enable **Editable Children** on that instance.
4. Automatic bounds use the selected Control's rectangle, or the visible Sprite2D/AnimatedSprite2D/Polygon2D art beneath a world actor. NPC debug labels, collision shapes and status bars do not enlarge the body outline. A plain marker with no art uses **Target Local Bounds** as a fallback.
5. Turn on **Use Explicit Bounds** when a door, marker or unusually composed prop needs a hand-authored focus area. The rectangle is in the target's local coordinates; camera zoom, movement and canvas transforms are applied automatically. **Padding** is added in overlay pixels, so the outline keeps a consistent gap at different zooms.
6. Adjust **Highlight Color**, **Line Width**, **Pulse Enabled**, **Pulse Period**, **Show Arrow**, **Arrow Size** and **Caption**. Disable pulsing for a static cue. **Preview When Unassigned** shows **Preview Screen Bounds** only in the editor; an unassigned target never produces a sample outline during play.

The highlight can also be instanced by itself under a CanvasLayer. All of its Controls ignore mouse input and keyboard focus. It marks a target without intercepting its normal interaction.

The combat lesson and repeat-practice instances override the default banner position to **116** and reward position to **190**. These leave the original PC knockout meter visible when the returning dummy knocks the player down; only the new tutorial panels move.

For actors with extra world graphics such as sight cones, choose their **BodyVisual** child rather than the actor root. The combat lesson does this for Dad, so debug perception polygons cannot enlarge his highlight.

## Runtime interface

Call after the presentation has entered the scene tree:

```gdscript
@onready var presentation: TutorialPresentation = $Presentation

func explain_practice(dummy: Node) -> void:
    presentation.set_message("Face the dummy and land three attacks.")
    presentation.show_target(dummy, "Practice dummy")

func announce_reward() -> void:
    presentation.set_message("")
    presentation.set_reward_text("First combat lesson complete!\nLevel 2 reached!")
    presentation.show_target(presentation.reward_panel)

func hide_tutorial() -> void:
    presentation.set_message("")
    presentation.set_reward_text("")
    presentation.clear_target()
```

`show_target(target, caption = "")` accepts a world CanvasItem or HUD Control and overrides the Inspector target at runtime. Missing/freed/hidden targets safely remove the outline. `clear_target()` clears the cue without changing either message. The standalone Highlight exposes the same `show_target` and `clear_target` calls, plus `get_highlight_rect()` for diagnostics.

The story owner decides when to hide the CanvasLayer for dialogue and when to dismiss rewards; the presentation starts no gameplay timers. A runtime tutorial may replace Inspector preview text as its saved phase changes. The combat lesson currently owns those state changes in `scripts/instances/first_combat_tutorial.gd`.

For a top-edge HUD target such as the level label, leave the caption empty: the reward panel already explains the result, and another label above the HUD would obscure it. The established desktop theme and 14-pixel body font remain unchanged.

## Verification

With `GODOT_BIN` set to the Godot console executable, run:

```text
node tools/run_pc_validation.mjs test_tutorial_highlight_runtime.gd test_first_combat_tutorial_runtime.gd
```

The runner isolates saves/settings from normal player profiles. Highlight coverage includes world camera movement/zoom, HUD CanvasLayer transforms, explicit authoring bounds, original desktop font/layout, input pass-through and freed targets. Combat coverage includes cancelled/retried dialogue, a real player punch collision, rejected non-player/non-melee/zero-damage contacts, saved practice/spacing, grounded retreat, and a one-time top-up to level 2 without resetting advanced characters.

For rendered QA, run `test_first_combat_tutorial_runtime.gd` without `--headless` and pass `-- --pc-capture`. It uses the PC 754×496 viewport and writes `.godot/pc-combat-talk.png`, `.godot/pc-combat-hits.png` and `.godot/pc-combat-reward.png`. Use an isolated test profile for manual launches too.
