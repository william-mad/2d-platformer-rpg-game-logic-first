@tool
class_name TutorialPresentation extends CanvasLayer

## Instance scenes/ui/tutorial_presentation.tscn in any level. Set the text,
## banner position/width and reward position here; select its Highlight child to
## configure target paths, bounds, outline, arrow and caption in the Inspector.
## This scene owns only tutorial visuals: no clock, input, HUD sizing or story
## state. Runtime owners call set_message/show_target/clear_target/set_reward_text.
## All text uses the existing desktop theme; the banner defaults below PC needs.

@export_group("Objective Banner")
@export_multiline var objective_text := "":
	set(value):
		objective_text = value
		_refresh()
@export_range(160.0, 700.0, 1.0, "suffix:px") var banner_width := 480.0
@export_range(0.0, 400.0, 1.0, "suffix:px") var banner_top := 96.0
@export_range(0.0, 40.0, 1.0, "suffix:px") var screen_margin := 12.0

@export_group("Reward")
@export_multiline var reward_text := "":
	set(value):
		reward_text = value
		_refresh()
@export_range(160.0, 700.0, 1.0, "suffix:px") var reward_width := 360.0
@export_range(0.0, 440.0, 1.0, "suffix:px") var reward_top := 170.0

@onready var highlight: TutorialHighlight = $Highlight
@onready var objective_panel: Panel = $Objective
@onready var objective_label: Label = $Objective/Label
@onready var reward_panel: Panel = $Reward
@onready var reward_label: Label = $Reward/Label

var _layout_viewport: Viewport


func _enter_tree() -> void:
	# _ready only runs once; editor scene reuse/reparenting needs a fresh resize
	# subscription on every entry, after the node acquires its new viewport.
	_layout_viewport = get_viewport()
	if is_instance_valid(_layout_viewport) and not _layout_viewport.size_changed.is_connected(_refresh):
		_layout_viewport.size_changed.connect(_refresh)
	_refresh.call_deferred()


func _exit_tree() -> void:
	if is_instance_valid(_layout_viewport) and _layout_viewport.size_changed.is_connected(_refresh):
		_layout_viewport.size_changed.disconnect(_refresh)
	_layout_viewport = null


func _ready() -> void:
	set_process(Engine.is_editor_hint())
	_refresh()


func _process(_delta: float) -> void:
	# Inspector edits preview immediately without changing any gameplay state.
	_refresh()


func set_message(text: String) -> void:
	objective_text = text


func show_target(target: Node, caption: String = "") -> void:
	highlight.show_target(target, caption)


func clear_target() -> void:
	highlight.clear_target()


func set_reward_text(text: String) -> void:
	# Lifetime belongs to the tutorial owner, so pausing/loading cannot leave a
	# hidden timer that prematurely dismisses a newly restored reward message.
	reward_text = text


func _refresh() -> void:
	# @tool setters and deferred callbacks can run after removal: ready alone
	# does not guarantee a viewport. Keep text saved, but defer layout until entry.
	if not is_inside_tree() or not is_node_ready() or is_queued_for_deletion():
		return
	if not is_instance_valid(_layout_viewport):
		return
	var safe := _layout_viewport.get_visible_rect().grow(-screen_margin)
	objective_label.text = objective_text
	reward_label.text = reward_text
	objective_panel.visible = not objective_text.is_empty()
	reward_panel.visible = not reward_text.is_empty()
	_layout_panel(objective_panel, objective_label, banner_width, banner_top, safe)
	_layout_panel(reward_panel, reward_label, reward_width, reward_top, safe)


func _layout_panel(panel: Panel, label: Label, desired_width: float, top: float, safe: Rect2) -> void:
	var width := maxf(1.0, minf(desired_width, safe.size.x))
	var text_width := maxf(1.0, width - 32.0)
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var text_height := ceilf(font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, text_width, font_size).y)
	# Set width before wrapping so an initial zero-sized label cannot cache a
	# one-character-per-line minimum height in the original desktop layout.
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.position = Vector2(16.0, 10.0)
	label.size = Vector2(text_width, text_height)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.size = Vector2(width, text_height + 20.0)
	panel.position = Vector2(
		safe.get_center().x - width * 0.5,
		clampf(top, safe.position.y, maxf(safe.position.y, safe.end.y - panel.size.y))
	)
