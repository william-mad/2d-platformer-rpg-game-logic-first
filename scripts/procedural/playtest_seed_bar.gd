class_name PlaytestSeedBar
extends CanvasLayer

## Unobtrusive Dev/Playtest Seed Bar for procedural expeditions.
## Visible ONLY when Dev/Debug tools are enabled; automatically hidden in Clean Mode.
## Displays Depth, active Seed, stitched chunk list, one-click Reroll Seed button,
## and F6 quick-reroll hotkey.

@export var generator_path: NodePath = NodePath("../ChunkLevelGenerator")
@export var reroll_hotkey: Key = KEY_F6

var _generator: ChunkLevelGenerator
var _panel: PanelContainer
var _seed_label: Label
var _chunks_label: Label
var _reroll_button: Button
var _skills_button: Button
var _seed_input: LineEdit
var _apply_seed_button: Button


func _ready() -> void:
	layer = 92
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_ui()
	_bind_generator()
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_sync_visibility()
	refresh_display()


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)
	if _generator != null and is_instance_valid(_generator):
		if _generator.level_generated.is_connected(_on_level_generated):
			_generator.level_generated.disconnect(_on_level_generated)


func _unhandled_input(event: InputEvent) -> void:
	if not is_dev_bar_allowed() or not is_inside_tree() or get_tree().paused:
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == reroll_hotkey or key_event.physical_keycode == reroll_hotkey:
		if _can_trigger_reroll_hotkey():
			trigger_reroll()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()


func is_dev_bar_allowed() -> bool:
	return (
		DebugToolsConfig.UNIFIED_DEV_TOTEM_ENABLED
		and not CleanModeSystem.is_clean_active(self)
	)


func trigger_reroll() -> Dictionary:
	var gen := _resolve_generator()
	if gen == null:
		return {}
	return gen.reroll_seed(false)


func unlock_traversal_skills_for_playtest() -> bool:
	var progression := get_node_or_null("/root/ProgressionSystem") as GameProgressionSystem
	if progression == null:
		return false
	for ability_id: StringName in [
		ProgressionIds.ABILITY_DASH,
		ProgressionIds.ABILITY_WALL_JUMP,
		ProgressionIds.ABILITY_ROPE_USE,
		ProgressionIds.ABILITY_ROPE_TOSS,
		ProgressionIds.ABILITY_BASIC_MAGIC,
		ProgressionIds.ABILITY_MANA_CLONE,
		ProgressionIds.ABILITY_CLONE_SWAP,
	]:
		if progression.has_method("dev_set_ability_unlocked"):
			progression.dev_set_ability_unlocked(ability_id, true)
	var player := get_tree().get_first_node_in_group(&"player") if is_inside_tree() else null
	if player != null and player.has_method("sync_stats_to_hud"):
		player.set("mana_2_amount", float(player.call("get_effective_max_mana")))
		player.call("sync_stats_to_hud")
	refresh_display()
	var gen := _resolve_generator()
	if gen != null:
		gen.reroll_seed(false)
	return true


func apply_entered_seed() -> Dictionary:
	var gen := _resolve_generator()
	if gen == null or _seed_input == null:
		return {}
	var text := _seed_input.text.strip_edges()
	_seed_input.release_focus()
	if text.is_empty():
		return gen.reroll_seed(false)
	if text.is_valid_int():
		var parsed := maxi(int(text), 0)
		return gen.set_and_generate_seed(parsed)
	return gen.set_and_generate_seed(int(abs(text.hash()) & 0x7FFFFFFF))


func refresh_display() -> void:
	var gen := _resolve_generator()
	if gen == null:
		return
	if _seed_label != null:
		_seed_label.text = "DEPTH %d  |  SEED %d" % [gen.depth, gen.active_seed]
	if _seed_input != null and not _seed_input.has_focus():
		_seed_input.text = str(gen.active_seed)
	if _chunks_label != null:
		var short_names: Array[String] = []
		for cid in gen.get_chunk_sequence_ids():
			var token := String(cid).replace("mid_", "").replace("start_", "S:").replace("end_", "E:")
			short_names.append(token)
		_chunks_label.text = " -> ".join(short_names)
	if _skills_button != null:
		var progression := get_node_or_null("/root/ProgressionSystem") as GameProgressionSystem
		var all_unlocked := (
			progression != null
			and progression.is_ability_unlocked(ProgressionIds.ABILITY_DASH)
			and progression.is_ability_unlocked(ProgressionIds.ABILITY_WALL_JUMP)
			and progression.is_ability_unlocked(ProgressionIds.ABILITY_ROPE_USE)
			and progression.is_ability_unlocked(ProgressionIds.ABILITY_ROPE_TOSS)
		)
		_skills_button.text = "Skills OK" if all_unlocked else "+Skills"


func get_seed_text() -> String:
	return _seed_label.text if _seed_label != null else ""


func get_chunks_text() -> String:
	return _chunks_label.text if _chunks_label != null else ""


func get_reroll_button() -> Button:
	return _reroll_button


# Internal UI -----------------------------------------------------------------

func _build_ui() -> void:
	var anchor_root := Control.new()
	anchor_root.name = "SeedBarRoot"
	anchor_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(anchor_root)

	_panel = PanelContainer.new()
	_panel.name = "SeedBarPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# Compact bottom-left playtest strip so top HUD (HP/Mana + Clock) stays completely clear.
	_panel.anchor_left = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 10.0
	_panel.offset_right = 636.0
	_panel.offset_top = -54.0
	_panel.offset_bottom = -8.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.14, 0.17, 0.84)
	style.border_color = Color(0.32, 0.68, 0.56, 0.72)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	_panel.add_theme_stylebox_override("panel", style)
	anchor_root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	_panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	vbox.add_child(top_row)

	_seed_label = Label.new()
	_seed_label.name = "SeedSummaryLabel"
	_seed_label.text = "DEPTH 1  |  SEED 0"
	_seed_label.add_theme_font_size_override("font_size", 11)
	_seed_label.add_theme_color_override("font_color", Color(0.84, 0.96, 0.88, 1.0))
	_seed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_seed_label)

	_seed_input = LineEdit.new()
	_seed_input.name = "SeedLineEdit"
	_seed_input.placeholder_text = "Seed"
	_seed_input.custom_minimum_size = Vector2(96.0, 20.0)
	_seed_input.add_theme_font_size_override("font_size", 10)
	_seed_input.text_submitted.connect(func(_t: String) -> void: apply_entered_seed())
	top_row.add_child(_seed_input)

	_apply_seed_button = Button.new()
	_apply_seed_button.name = "ApplySeedButton"
	_apply_seed_button.text = "Go"
	_apply_seed_button.focus_mode = Control.FOCUS_NONE
	_apply_seed_button.custom_minimum_size = Vector2(30.0, 20.0)
	_apply_seed_button.add_theme_font_size_override("font_size", 10)
	_apply_seed_button.pressed.connect(apply_entered_seed)
	top_row.add_child(_apply_seed_button)

	_reroll_button = Button.new()
	_reroll_button.name = "RerollSeedButton"
	_reroll_button.text = "Reroll [F6]"
	_reroll_button.focus_mode = Control.FOCUS_NONE
	_reroll_button.custom_minimum_size = Vector2(80.0, 20.0)
	_reroll_button.add_theme_font_size_override("font_size", 10)
	_reroll_button.pressed.connect(trigger_reroll)
	top_row.add_child(_reroll_button)

	_skills_button = Button.new()
	_skills_button.name = "UnlockTraversalSkillsButton"
	_skills_button.text = "+Skills"
	_skills_button.tooltip_text = "Unlock Dash, Wall Jump, Rope Use/Toss, and Mana Clone Swap for playtesting all skill routes"
	_skills_button.focus_mode = Control.FOCUS_NONE
	_skills_button.custom_minimum_size = Vector2(58.0, 20.0)
	_skills_button.add_theme_font_size_override("font_size", 10)
	_skills_button.pressed.connect(unlock_traversal_skills_for_playtest)
	top_row.add_child(_skills_button)

	_chunks_label = Label.new()
	_chunks_label.name = "ChunksSequenceLabel"
	_chunks_label.text = ""
	_chunks_label.clip_text = true
	_chunks_label.add_theme_font_size_override("font_size", 10)
	_chunks_label.add_theme_color_override("font_color", Color(0.74, 0.80, 0.86, 0.92))
	vbox.add_child(_chunks_label)


func _bind_generator() -> void:
	_generator = _resolve_generator()
	if _generator != null and not _generator.level_generated.is_connected(_on_level_generated):
		_generator.level_generated.connect(_on_level_generated)


func _resolve_generator() -> ChunkLevelGenerator:
	if _generator != null and is_instance_valid(_generator):
		return _generator
	if not String(generator_path).is_empty():
		_generator = get_node_or_null(generator_path) as ChunkLevelGenerator
	if _generator == null and is_inside_tree():
		_generator = get_tree().get_first_node_in_group(&"chunk_level_generator") as ChunkLevelGenerator
	return _generator


func _on_level_generated(_report: Dictionary) -> void:
	refresh_display()


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_sync_visibility()


func _sync_visibility() -> void:
	var allowed := is_dev_bar_allowed()
	visible = allowed
	if _panel != null:
		_panel.visible = allowed


func _can_trigger_reroll_hotkey() -> bool:
	if _seed_input != null and _seed_input.has_focus():
		return false
	var dialogue := get_node_or_null("/root/DialogueController")
	if dialogue != null and dialogue.has_method("is_dialogue_active") and bool(dialogue.call("is_dialogue_active")):
		return false
	var pause_sys := get_node_or_null("/root/PauseSystem")
	if pause_sys != null and pause_sys.has_method("is_pause_menu_open") and bool(pause_sys.call("is_pause_menu_open")):
		return false
	return true
