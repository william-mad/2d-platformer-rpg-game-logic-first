class_name PlaytestSeedBar
extends CanvasLayer

## Unobtrusive Dev/Playtest Seed Bar + collapsible Level Config Editor for procedural expeditions.
## Visible ONLY when Dev/Debug tools are enabled; automatically hidden in Clean Mode.
## Displays Depth, active Seed, active Preset switcher, stitched chunk sequence,
## F6 quick-reroll, +Skills playtest unlock, and a live Level Config Drawer allowing
## full editing of level size, complexity tiers, skill-responsive structure rules,
## allowed structure categories, vine variety, and allowed monsters.

@export var generator_path: NodePath = NodePath("../ChunkLevelGenerator")
@export var reroll_hotkey: Key = KEY_F6

var _generator: ChunkLevelGenerator
var _panel: PanelContainer
var _config_panel: PanelContainer
var _seed_label: Label
var _chunks_label: Label
var _pool_status_label: Label
var _skills_status_label: Label
var _preset_dropdown: OptionButton
var _reroll_button: Button
var _skills_button: Button
var _config_button: Button
var _seed_input: LineEdit
var _apply_seed_button: Button

# Level Config Drawer controls
var _size_spin: SpinBox
var _min_tier_spin: SpinBox
var _max_tier_spin: SpinBox
var _skill_mode_dropdown: OptionButton
var _flat_only_check: CheckBox
var _no_repeats_check: CheckBox
var _monster_checks: Dictionary = {} # StringName -> CheckBox
var _category_checks: Dictionary = {} # StringName -> CheckBox
var _apply_config_button: Button
var _syncing_controls: bool = false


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


func select_preset_by_id(preset_id: StringName, regenerate: bool = true) -> Dictionary:
	var gen := _resolve_generator()
	if gen == null:
		return {}
	var report := gen.apply_preset_by_id(preset_id, regenerate)
	refresh_display()
	return report


func set_config_drawer_open(open: bool) -> void:
	if _config_panel != null:
		_config_panel.visible = open and is_dev_bar_allowed()
	if _config_button != null:
		_config_button.text = "Close" if (open and is_dev_bar_allowed()) else "Config"
	if open:
		_sync_controls_from_generator()


func is_config_drawer_open() -> bool:
	return _config_panel != null and _config_panel.visible


func apply_config_from_ui(reroll_new_seed: bool = true) -> Dictionary:
	var gen := _resolve_generator()
	if gen == null:
		return {}
	var profile := gen.get_or_create_editable_profile()
	profile.profile_id = &"custom"
	profile.display_name = "Custom"
	if _size_spin != null:
		profile.mid_chunk_count = int(_size_spin.value)
	if _min_tier_spin != null:
		profile.min_complexity_tier = int(_min_tier_spin.value)
	if _max_tier_spin != null:
		profile.max_complexity_tier = maxi(int(_max_tier_spin.value), profile.min_complexity_tier)
	if _skill_mode_dropdown != null:
		profile.skill_structure_mode = _skill_mode_dropdown.selected as ProceduralLevelProfile.SkillStructureMode
	if _flat_only_check != null:
		profile.require_no_platforming_flat_only = _flat_only_check.button_pressed
	if _no_repeats_check != null:
		profile.max_chunk_repeats_per_run = 1 if _no_repeats_check.button_pressed else 3

	profile.allow_slime = _read_monster_check(&"slime", true)
	profile.allow_sporeling = _read_monster_check(&"sporeling", true)
	profile.allow_puffshroom = _read_monster_check(&"puffshroom", true)
	profile.allow_spore_rocket = _read_monster_check(&"spore_rocket", true)
	profile.allow_roosting_bats = _read_monster_check(&"roosting_bats", true)
	profile.allow_rocket_lines = _read_monster_check(&"rocket_lines", true)
	profile.allow_rotten_vines = _read_monster_check(&"rotten_vines", true)
	profile.vine_variety_enabled = _read_monster_check(&"vine_variety", true)

	profile.allowed_structure_categories.clear()
	for cat in ProceduralLevelProfile.ALL_STRUCTURE_CATEGORIES:
		var cb := _category_checks.get(cat, null) as CheckBox
		if cb != null and cb.button_pressed:
			profile.allowed_structure_categories.append(cat)

	gen.apply_profile(profile, false)
	var report := gen.reroll_seed(false) if reroll_new_seed else gen.generate_level(gen.active_seed)
	refresh_display()
	return report


func refresh_display() -> void:
	var gen := _resolve_generator()
	if gen == null:
		return
	if _seed_label != null:
		_seed_label.text = "D%d | SEED %d" % [gen.depth, gen.active_seed]
	if _seed_input != null and not _seed_input.has_focus():
		_seed_input.text = str(gen.active_seed)
	if _chunks_label != null:
		var short_names: Array[String] = []
		for cid in gen.get_chunk_sequence_ids():
			var token := String(cid).replace("mid_straight_", "flat_").replace("mid_", "").replace("start_", "S:").replace("end_", "E:")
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
	_sync_controls_from_generator()


func get_seed_text() -> String:
	return _seed_label.text if _seed_label != null else ""


func get_chunks_text() -> String:
	return _chunks_label.text if _chunks_label != null else ""


func get_reroll_button() -> Button:
	return _reroll_button


func get_preset_dropdown() -> OptionButton:
	return _preset_dropdown


# Internal UI -----------------------------------------------------------------

func _build_ui() -> void:
	var anchor_root := Control.new()
	anchor_root.name = "SeedBarRoot"
	anchor_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(anchor_root)

	_build_config_drawer(anchor_root)
	_build_bottom_bar(anchor_root)


func _build_bottom_bar(anchor_root: Control) -> void:
	_panel = PanelContainer.new()
	_panel.name = "SeedBarPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.anchor_left = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 8.0
	_panel.offset_right = -8.0
	_panel.offset_top = -54.0
	_panel.offset_bottom = -6.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.13, 0.16, 0.88)
	style.border_color = Color(0.32, 0.68, 0.56, 0.78)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	_panel.add_theme_stylebox_override("panel", style)
	anchor_root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	_panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 5)
	vbox.add_child(top_row)

	_seed_label = Label.new()
	_seed_label.name = "SeedSummaryLabel"
	_seed_label.text = "D1 | SEED 0"
	_seed_label.add_theme_font_size_override("font_size", 10)
	_seed_label.add_theme_color_override("font_color", Color(0.84, 0.96, 0.88, 1.0))
	_seed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_seed_label)

	_preset_dropdown = OptionButton.new()
	_preset_dropdown.name = "PresetOptionButton"
	_preset_dropdown.focus_mode = Control.FOCUS_NONE
	_preset_dropdown.custom_minimum_size = Vector2(146.0, 20.0)
	_preset_dropdown.add_theme_font_size_override("font_size", 10)
	for preset in ChunkLevelGenerator.BUILTIN_PROFILES:
		_preset_dropdown.add_item(preset.display_name)
	_preset_dropdown.add_item("Custom")
	_preset_dropdown.item_selected.connect(_on_preset_selected)
	top_row.add_child(_preset_dropdown)

	_seed_input = LineEdit.new()
	_seed_input.name = "SeedLineEdit"
	_seed_input.placeholder_text = "Seed"
	_seed_input.custom_minimum_size = Vector2(78.0, 20.0)
	_seed_input.add_theme_font_size_override("font_size", 10)
	_seed_input.text_submitted.connect(func(_t: String) -> void: apply_entered_seed())
	top_row.add_child(_seed_input)

	_apply_seed_button = Button.new()
	_apply_seed_button.name = "ApplySeedButton"
	_apply_seed_button.text = "Go"
	_apply_seed_button.focus_mode = Control.FOCUS_NONE
	_apply_seed_button.custom_minimum_size = Vector2(28.0, 20.0)
	_apply_seed_button.add_theme_font_size_override("font_size", 10)
	_apply_seed_button.pressed.connect(apply_entered_seed)
	top_row.add_child(_apply_seed_button)

	_reroll_button = Button.new()
	_reroll_button.name = "RerollSeedButton"
	_reroll_button.text = "Reroll [F6]"
	_reroll_button.focus_mode = Control.FOCUS_NONE
	_reroll_button.custom_minimum_size = Vector2(74.0, 20.0)
	_reroll_button.add_theme_font_size_override("font_size", 10)
	_reroll_button.pressed.connect(trigger_reroll)
	top_row.add_child(_reroll_button)

	_skills_button = Button.new()
	_skills_button.name = "UnlockTraversalSkillsButton"
	_skills_button.text = "+Skills"
	_skills_button.tooltip_text = "Unlock Dash, Wall Jump, Rope Use/Toss, and Mana Clone Swap for playtesting all skill-responsive structures"
	_skills_button.focus_mode = Control.FOCUS_NONE
	_skills_button.custom_minimum_size = Vector2(54.0, 20.0)
	_skills_button.add_theme_font_size_override("font_size", 10)
	_skills_button.pressed.connect(unlock_traversal_skills_for_playtest)
	top_row.add_child(_skills_button)

	_config_button = Button.new()
	_config_button.name = "ConfigDrawerButton"
	_config_button.text = "Config"
	_config_button.tooltip_text = "Edit level size, complexity tiers, monsters, vine variety, and allowed structure types"
	_config_button.focus_mode = Control.FOCUS_NONE
	_config_button.custom_minimum_size = Vector2(52.0, 20.0)
	_config_button.add_theme_font_size_override("font_size", 10)
	_config_button.pressed.connect(func() -> void: set_config_drawer_open(not is_config_drawer_open()))
	top_row.add_child(_config_button)

	_chunks_label = Label.new()
	_chunks_label.name = "ChunksSequenceLabel"
	_chunks_label.text = ""
	_chunks_label.clip_text = true
	_chunks_label.add_theme_font_size_override("font_size", 10)
	_chunks_label.add_theme_color_override("font_color", Color(0.74, 0.80, 0.86, 0.92))
	vbox.add_child(_chunks_label)


func _build_config_drawer(anchor_root: Control) -> void:
	_config_panel = PanelContainer.new()
	_config_panel.name = "LevelConfigDrawer"
	_config_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_config_panel.visible = false
	_config_panel.anchor_left = 0.0
	_config_panel.anchor_right = 1.0
	_config_panel.anchor_top = 1.0
	_config_panel.anchor_bottom = 1.0
	_config_panel.offset_left = 8.0
	_config_panel.offset_right = -8.0
	_config_panel.offset_top = -316.0
	_config_panel.offset_bottom = -58.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.11, 0.14, 0.94)
	style.border_color = Color(0.42, 0.78, 0.64, 0.86)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	_config_panel.add_theme_stylebox_override("panel", style)
	anchor_root.add_child(_config_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 5)
	_config_panel.add_child(main_vbox)

	# Row 1: Size, Complexity Tiers, Skill Mode, Flat-only, No Repeats
	var row_top := HBoxContainer.new()
	row_top.add_theme_constant_override("separation", 6)
	main_vbox.add_child(row_top)

	row_top.add_child(_make_small_label("Size:"))
	_size_spin = SpinBox.new()
	_size_spin.name = "LevelSizeSpin"
	_size_spin.min_value = 2
	_size_spin.max_value = 24
	_size_spin.step = 1
	_size_spin.value = 10
	_size_spin.custom_minimum_size = Vector2(58.0, 20.0)
	row_top.add_child(_size_spin)

	row_top.add_child(_make_small_label("Tier:"))
	_min_tier_spin = SpinBox.new()
	_min_tier_spin.name = "MinTierSpin"
	_min_tier_spin.min_value = 1
	_min_tier_spin.max_value = 4
	_min_tier_spin.step = 1
	_min_tier_spin.value = 1
	_min_tier_spin.custom_minimum_size = Vector2(46.0, 20.0)
	row_top.add_child(_min_tier_spin)

	row_top.add_child(_make_small_label("-"))
	_max_tier_spin = SpinBox.new()
	_max_tier_spin.name = "MaxTierSpin"
	_max_tier_spin.min_value = 1
	_max_tier_spin.max_value = 4
	_max_tier_spin.step = 1
	_max_tier_spin.value = 4
	_max_tier_spin.custom_minimum_size = Vector2(46.0, 20.0)
	row_top.add_child(_max_tier_spin)

	row_top.add_child(_make_small_label("Skills:"))
	_skill_mode_dropdown = OptionButton.new()
	_skill_mode_dropdown.name = "SkillModeOption"
	_skill_mode_dropdown.focus_mode = Control.FOCUS_NONE
	_skill_mode_dropdown.custom_minimum_size = Vector2(138.0, 20.0)
	_skill_mode_dropdown.add_theme_font_size_override("font_size", 10)
	_skill_mode_dropdown.add_item("Auto (Player Skills)")
	_skill_mode_dropdown.add_item("All Safe Structures")
	_skill_mode_dropdown.add_item("Basic Only")
	row_top.add_child(_skill_mode_dropdown)

	_flat_only_check = _make_small_checkbox("FlatOnlyCheck", "Flat Only")
	row_top.add_child(_flat_only_check)

	_no_repeats_check = _make_small_checkbox("NoRepeatsCheck", "No Repeats")
	row_top.add_child(_no_repeats_check)

	# Row 2: Two side-by-side columns — Monsters/Hazards (left) & Structure Categories (right)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(columns)

	var monster_col := VBoxContainer.new()
	monster_col.add_theme_constant_override("separation", 2)
	monster_col.custom_minimum_size = Vector2(215.0, 0.0)
	columns.add_child(monster_col)
	monster_col.add_child(_make_section_header("MONSTERS & HAZARDS"))

	var monster_grid := GridContainer.new()
	monster_grid.columns = 2
	monster_grid.add_theme_constant_override("h_separation", 8)
	monster_grid.add_theme_constant_override("v_separation", 1)
	monster_col.add_child(monster_grid)
	var monster_defs: Array[Array] = [
		[&"slime", "Slime"],
		[&"sporeling", "Sporeling"],
		[&"puffshroom", "Puffshroom"],
		[&"spore_rocket", "Spore Rocket"],
		[&"roosting_bats", "Roosting Bats"],
		[&"rocket_lines", "Rocket Lines"],
		[&"rotten_vines", "Rotten Vines"],
		[&"vine_variety", "Vine Variety"],
	]
	for entry in monster_defs:
		var mid := entry[0] as StringName
		var cb := _make_small_checkbox("Monster_%s" % String(mid), String(entry[1]))
		_monster_checks[mid] = cb
		monster_grid.add_child(cb)

	var struct_col := VBoxContainer.new()
	struct_col.add_theme_constant_override("separation", 2)
	struct_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(struct_col)
	struct_col.add_child(_make_section_header("ALLOWED STRUCTURES"))

	var struct_grid := GridContainer.new()
	struct_grid.columns = 4
	struct_grid.add_theme_constant_override("h_separation", 6)
	struct_grid.add_theme_constant_override("v_separation", 1)
	struct_col.add_child(struct_grid)
	for cat in ProceduralLevelProfile.ALL_STRUCTURE_CATEGORIES:
		var cb := _make_small_checkbox("Cat_%s" % String(cat), ProceduralLevelProfile.get_category_label(cat))
		_category_checks[cat] = cb
		struct_grid.add_child(cb)

	# Row 3: Live skill/pool status + Apply & Generate button
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	main_vbox.add_child(footer)

	_skills_status_label = _make_small_label("Unlocked Skills: (base jump)")
	_skills_status_label.add_theme_color_override("font_color", Color(0.64, 0.88, 0.98, 0.94))
	_skills_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_skills_status_label)

	_pool_status_label = _make_small_label("Eligible Pool: 0")
	_pool_status_label.add_theme_color_override("font_color", Color(0.95, 0.84, 0.52, 0.95))
	footer.add_child(_pool_status_label)

	_apply_config_button = Button.new()
	_apply_config_button.name = "ApplyConfigGenerateButton"
	_apply_config_button.text = "Apply & Generate"
	_apply_config_button.focus_mode = Control.FOCUS_NONE
	_apply_config_button.custom_minimum_size = Vector2(124.0, 22.0)
	_apply_config_button.add_theme_font_size_override("font_size", 10)
	_apply_config_button.pressed.connect(func() -> void: apply_config_from_ui(true))
	footer.add_child(_apply_config_button)


func _make_small_label(text_value: String) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.94, 0.95))
	return lbl


func _make_section_header(text_value: String) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(0.56, 0.94, 0.74, 0.96))
	return lbl


func _make_small_checkbox(node_name: String, label_text: String) -> CheckBox:
	var cb := CheckBox.new()
	cb.name = node_name
	cb.text = label_text
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 10)
	return cb


func _read_monster_check(key: StringName, fallback: bool) -> bool:
	var cb := _monster_checks.get(key, null) as CheckBox
	return cb.button_pressed if cb != null else fallback


func _sync_controls_from_generator() -> void:
	var gen := _resolve_generator()
	if gen == null or _syncing_controls:
		return
	_syncing_controls = true

	var profile := gen.get_active_profile()
	if _preset_dropdown != null:
		var matched_idx := ChunkLevelGenerator.BUILTIN_PROFILES.size() # "Custom"
		if profile != null:
			for i in range(ChunkLevelGenerator.BUILTIN_PROFILES.size()):
				if ChunkLevelGenerator.BUILTIN_PROFILES[i].profile_id == profile.profile_id:
					matched_idx = i
					break
		_preset_dropdown.select(matched_idx)

	if _size_spin != null:
		_size_spin.value = gen.mid_chunk_count
	if _min_tier_spin != null:
		_min_tier_spin.value = profile.min_complexity_tier if profile != null else 1
	if _max_tier_spin != null:
		_max_tier_spin.value = profile.max_complexity_tier if profile != null else 4
	if _skill_mode_dropdown != null:
		_skill_mode_dropdown.select(int(profile.skill_structure_mode) if profile != null else 0)
	if _flat_only_check != null:
		_flat_only_check.button_pressed = profile.require_no_platforming_flat_only if profile != null else false
	if _no_repeats_check != null:
		_no_repeats_check.button_pressed = (profile.max_chunk_repeats_per_run if profile != null else gen.max_chunk_repeats_per_run) <= 1

	_set_monster_check(&"slime", profile.allow_slime if profile != null else true)
	_set_monster_check(&"sporeling", profile.allow_sporeling if profile != null else true)
	_set_monster_check(&"puffshroom", profile.allow_puffshroom if profile != null else true)
	_set_monster_check(&"spore_rocket", profile.allow_spore_rocket if profile != null else true)
	_set_monster_check(&"roosting_bats", (profile.allow_roosting_bats if profile != null else gen.spawn_roosting_bats))
	_set_monster_check(&"rocket_lines", (profile.allow_rocket_lines if profile != null else gen.spawn_rocket_lines))
	_set_monster_check(&"rotten_vines", profile.allow_rotten_vines if profile != null else true)
	_set_monster_check(&"vine_variety", profile.vine_variety_enabled if profile != null else true)

	for cat in ProceduralLevelProfile.ALL_STRUCTURE_CATEGORIES:
		var cb := _category_checks.get(cat, null) as CheckBox
		if cb != null:
			cb.button_pressed = true if profile == null else profile.is_category_allowed(cat)

	if _pool_status_label != null:
		_pool_status_label.text = "Eligible Structures: %d" % gen.get_eligible_mid_chunk_ids().size()
	if _skills_status_label != null:
		_skills_status_label.text = "Player Skills: %s" % _format_unlocked_skills()

	_syncing_controls = false


func _set_monster_check(key: StringName, pressed: bool) -> void:
	var cb := _monster_checks.get(key, null) as CheckBox
	if cb != null:
		cb.button_pressed = pressed


func _format_unlocked_skills() -> String:
	var progression := get_node_or_null("/root/ProgressionSystem") as GameProgressionSystem
	if progression == null:
		return "Base Jump"
	var unlocked: Array[String] = []
	var labels: Array[Array] = [
		[ProgressionIds.ABILITY_DASH, "Dash"],
		[ProgressionIds.ABILITY_WALL_JUMP, "WallJump"],
		[ProgressionIds.ABILITY_ROPE_USE, "Rope"],
		[ProgressionIds.ABILITY_ROPE_TOSS, "RopeToss"],
		[ProgressionIds.ABILITY_CLONE_SWAP, "CloneSwap"],
	]
	for item in labels:
		if progression.is_ability_unlocked(item[0] as StringName):
			unlocked.append(String(item[1]))
	return "Base Jump" if unlocked.is_empty() else ", ".join(unlocked)


func _on_preset_selected(index: int) -> void:
	if _syncing_controls:
		return
	var gen := _resolve_generator()
	if gen == null:
		return
	if index >= 0 and index < ChunkLevelGenerator.BUILTIN_PROFILES.size():
		var preset := ChunkLevelGenerator.BUILTIN_PROFILES[index]
		gen.apply_profile(preset, true)
		refresh_display()
	else:
		set_config_drawer_open(true)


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
	if not allowed and _config_panel != null:
		_config_panel.visible = false
		if _config_button != null:
			_config_button.text = "Config"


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
