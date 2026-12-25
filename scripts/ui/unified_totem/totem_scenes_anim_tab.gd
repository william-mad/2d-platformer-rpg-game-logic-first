class_name TotemScenesAnimTab
extends RefCounted

const ThemeHelper := preload("res://scripts/ui/unified_totem/unified_totem_theme.gd")

## Dev panel for Scene Warping (with spawn-point selection), live Player Animation
## preview/testing, and quick Narrative/Cutscene triggers.

const SCENE_CATALOG: Array[Dictionary] = [
	{
		"id": &"realhometest",
		"label": "Home Interior",
		"path": "res://scenes/testscenes/realhometest.tscn",
		"spawns": [&"", &"from_realtest1", &"from_mom_bedroom", &"intro_bed", &"curfew_bed", &"mom_magic_lesson"],
		"gameplay": true,
	},
	{
		"id": &"realtest1",
		"label": "Village Yard",
		"path": "res://scenes/testscenes/realtest1.tscn",
		"spawns": [&"", &"from_realhometest", &"from_path_to_jungle", &"from_realtest2", &"from_companion_route"],
		"gameplay": true,
	},
	{
		"id": &"realtest2",
		"label": "East Street",
		"path": "res://scenes/testscenes/realtest2.tscn",
		"spawns": [&"", &"from_realtest1", &"from_neighbor_2", &"from_neighbor_3", &"from_village_square"],
		"gameplay": true,
	},
	{
		"id": &"path_to_jungle",
		"label": "Path to Jungle",
		"path": "res://scenes/testscenes/path_to_jungle.tscn",
		"spawns": [&"", &"from_realtest1", &"from_jungle"],
		"gameplay": true,
	},
	{
		"id": &"procedural_expedition",
		"label": "Jungle Expedition",
		"path": "res://scenes/levels/procedural_expedition.tscn",
		"spawns": [&"", &"from_path_to_jungle"],
		"gameplay": true,
	},
	{
		"id": &"mom_bedroom",
		"label": "Mom's Bedroom",
		"path": "res://scenes/testscenes/mom_bedroom.tscn",
		"spawns": [&"", &"from_realhometest"],
		"gameplay": true,
	},
	{
		"id": &"start_game_intro",
		"label": "Start Intro",
		"path": "res://scenes/levels/start_game_intro.tscn",
		"spawns": [&""],
		"gameplay": false,
	},
	{
		"id": &"title_screen",
		"label": "Title Screen",
		"path": "res://scenes/levels/title_screen.tscn",
		"spawns": [&""],
		"gameplay": false,
	},
]

var host: Node
var root_control: Control
var close_on_play_anim: bool = false

var _scene_option: OptionButton
var _spawn_option: OptionButton
var _selected_scene_index: int = 0
var _available_scenes: Array[Dictionary] = []
var _current_spawns: Array[StringName] = []
var _anim_status_label: Label
var _anim_grid: GridContainer
var _close_anim_toggle: CheckButton
var _warp_button: Button


func build(owner_host: Node) -> Control:
	host = owner_host
	var page := ThemeHelper.make_scroll_page("ScenesAnimTabScroll")
	root_control = page["scroll"] as Control
	var content := page["content"] as VBoxContainer

	content.add_child(_build_scene_warper_card())
	content.add_child(_build_animation_tester_card())
	content.add_child(_build_narrative_triggers_card())

	refresh()
	return root_control


func refresh() -> void:
	_rebuild_animation_buttons()
	_refresh_anim_status()


func get_primary_focus_control() -> Control:
	return _warp_button


func hide_popups() -> void:
	for opt: OptionButton in [_scene_option, _spawn_option]:
		if opt != null:
			var popup: PopupMenu = opt.get_popup()
			if popup != null and popup.visible:
				popup.hide()


# Scene Warper API ------------------------------------------------------------

func warp_to_scene(scene_path: String, spawn_id: StringName = &"", is_gameplay_scene: bool = true) -> bool:
	var normalized := scene_path.strip_edges()
	if normalized.is_empty() or not ResourceLoader.exists(normalized, "PackedScene"):
		_notify("Scene not found: %s" % normalized, false)
		return false

	var player := _resolve_player()
	var scene_loader := _get_scene_loader()

	# Release SaveSpot's player control claim BEFORE requesting a player scene transition.
	if host != null and host.has_method("close_menu"):
		host.call("close_menu")

	if is_gameplay_scene and player != null and scene_loader != null and scene_loader.has_method("request_player_scene_transition"):
		var result: Dictionary = scene_loader.call("request_player_scene_transition", player, normalized, spawn_id, &"dev_warp")
		if bool(result.get("accepted", false)):
			return true
		# Fallback if player was mid-air or busy: still allow dev warp cleanly via PlayerRuntime + change_scene.
		var player_runtime := host.get_node_or_null("/root/PlayerRuntime") if host != null else null
		if player_runtime != null and player_runtime.has_method("capture_player"):
			player_runtime.call("capture_player", player, spawn_id, normalized)

	if scene_loader != null and scene_loader.has_method("change_scene"):
		return bool(scene_loader.call("change_scene", normalized))

	if host != null and host.get_tree() != null:
		return host.get_tree().change_scene_to_file(normalized) == OK
	return false


func warp_to_selected_scene() -> bool:
	if _selected_scene_index < 0 or _selected_scene_index >= _available_scenes.size():
		_notify("No destination scene selected", false)
		return false
	var entry: Dictionary = _available_scenes[_selected_scene_index]
	var spawn_id: StringName = &""
	if _spawn_option != null and _spawn_option.selected >= 0 and _spawn_option.selected < _current_spawns.size():
		spawn_id = _current_spawns[_spawn_option.selected]
	return warp_to_scene(String(entry["path"]), spawn_id, bool(entry.get("gameplay", true)))


# Animation Tester API --------------------------------------------------------

func get_player_animation_names() -> Array[StringName]:
	var names: Array[StringName] = []
	var anim_player := _get_player_animation_player()
	if anim_player == null:
		return names
	var raw_list: PackedStringArray = anim_player.get_animation_list()
	var sorted: Array[String] = []
	for item: String in raw_list:
		if not item.is_empty() and item != "RESET":
			sorted.append(item)
	sorted.sort()
	for anim_str: String in sorted:
		names.append(StringName(anim_str))
	return names


func play_player_animation(anim_name: StringName) -> bool:
	var player := _resolve_player()
	var anim_player := _get_player_animation_player()
	if player == null or anim_player == null:
		_notify("Live Player AnimationPlayer not found", false)
		return false
	if not anim_player.has_animation(anim_name):
		_notify("Animation missing on Player: %s" % String(anim_name), false)
		return false

	anim_player.play(anim_name)
	anim_player.advance(0.0)
	if player.has_method("_sync_player_animation_visual"):
		player.call("_sync_player_animation_visual", anim_name)
	_refresh_anim_status()
	_notify("Playing player animation: %s" % String(anim_name), true)
	if close_on_play_anim and host != null and host.has_method("close_menu"):
		host.call("close_menu")
	return true


func stop_player_animation_preview() -> bool:
	return play_player_animation(&"idle")


# Narrative & Cutscene Triggers API -------------------------------------------

func trigger_first_breakfast() -> bool:
	var current := _get_current_scene()
	if current != null:
		var breakfast := current.get_node_or_null("FirstBreakfast")
		if breakfast != null and breakfast.has_method("begin_from_intro"):
			if host != null and host.has_method("close_menu"):
				host.call("close_menu")
			breakfast.call("begin_from_intro", false)
			if breakfast.has_method("reveal_objective"):
				breakfast.call("reveal_objective")
			return true

	var save_system := host.get_node_or_null("/root/SaveSystem") if host != null else null
	if save_system != null and save_system.has_method("set_value"):
		save_system.call("set_value", &"first_breakfast_phase", &"join_family")
	return warp_to_scene("res://scenes/testscenes/realhometest.tscn", &"intro_bed", true)


func clear_first_breakfast_lock() -> bool:
	var save_system := host.get_node_or_null("/root/SaveSystem") if host != null else null
	if save_system != null:
		if save_system.has_method("erase_value"):
			save_system.call("erase_value", &"first_breakfast_phase")
		if save_system.has_method("set_value"):
			save_system.call("set_value", &"day1_run_unlocked", true)
	var player := _resolve_player()
	if player != null and player.has_method("sync_story_run_unlock"):
		player.call("sync_story_run_unlock")
	_notify("Cleared First Breakfast lock & unlocked Day 1 run", true)
	return true


func trigger_magic_lesson() -> bool:
	var current := _get_current_scene()
	var player := _resolve_player()
	if current != null:
		var lesson_spot := current.get_node_or_null("MomMagicLessonSpot")
		if lesson_spot != null and player != null:
			var locations := host.get_node_or_null("/root/NpcLocations") if host != null else null
			var mom: Node2D = locations.call("get_live_npc", "mom") as Node2D if (locations != null and locations.has_method("get_live_npc")) else current.get_node_or_null("MomNpc") as Node2D
			if mom != null and lesson_spot.has_method("start_lesson"):
				if host != null and host.has_method("close_menu"):
					host.call("close_menu")
				var result = lesson_spot.call("start_lesson", mom, player)
				if result is Dictionary and bool(result.get("accepted", false)):
					return true
	return warp_to_scene("res://scenes/testscenes/realhometest.tscn", &"mom_magic_lesson", true)


func trigger_curfew_warning_1() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null or not mother_care.has_method("trigger_curfew_first_warning"):
		_notify("MotherCareSystem unavailable", false)
		return false
	var player := _resolve_player()
	if host != null and host.has_method("close_menu"):
		host.call("close_menu")
	mother_care.call("trigger_curfew_first_warning", player)
	return true


func trigger_curfew_catch_2() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null or not mother_care.has_method("trigger_curfew_second_catch"):
		_notify("MotherCareSystem unavailable", false)
		return false
	var player := _resolve_player()
	if host != null and host.has_method("close_menu"):
		host.call("close_menu")
	mother_care.call("trigger_curfew_second_catch", player)
	return true


func trigger_bedtime_reminder() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null or not mother_care.has_method("trigger_bedtime_reminder_dialogue"):
		_notify("MotherCareSystem unavailable", false)
		return false
	var player := _resolve_player()
	if host != null and host.has_method("close_menu"):
		host.call("close_menu")
	mother_care.call("trigger_bedtime_reminder_dialogue", player)
	return true


func trigger_sleep_transition() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null or not mother_care.has_method("trigger_sleep_required"):
		_notify("MotherCareSystem unavailable", false)
		return false
	var player := _resolve_player()
	if host != null and host.has_method("close_menu"):
		host.call("close_menu")
	mother_care.call("trigger_sleep_required", &"dev_totem", player)
	return true


# UI Builders -----------------------------------------------------------------

func _build_scene_warper_card() -> Control:
	var card := ThemeHelper.make_section_card("Scene Warper (SceneLoader)", ThemeHelper.COLOR_ARCANE)
	var body := card["body"] as VBoxContainer

	_available_scenes.clear()
	for entry: Dictionary in SCENE_CATALOG:
		if ResourceLoader.exists(String(entry["path"]), "PackedScene"):
			_available_scenes.append(entry)

	var picker_row := HBoxContainer.new()
	picker_row.add_theme_constant_override("separation", 5)
	body.add_child(picker_row)

	_scene_option = OptionButton.new()
	_scene_option.name = "WarpSceneOption"
	_scene_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scene_option.clip_text = true
	for entry: Dictionary in _available_scenes:
		_scene_option.add_item("%s (%s)" % [String(entry["label"]), String(entry["id"])])
	_scene_option.item_selected.connect(_on_scene_selected)
	picker_row.add_child(_scene_option)

	_spawn_option = OptionButton.new()
	_spawn_option.name = "WarpSpawnOption"
	_spawn_option.custom_minimum_size = Vector2(168.0, 0.0)
	_spawn_option.clip_text = true
	picker_row.add_child(_spawn_option)

	_warp_button = ThemeHelper.make_action_button("Warp Now", &"arcane", Vector2(92.0, 26.0))
	_warp_button.name = "WarpNowButton"
	_warp_button.pressed.connect(warp_to_selected_scene)
	picker_row.add_child(_warp_button)

	# Quick one-click jump buttons for key gameplay scenes
	var quick_row := GridContainer.new()
	quick_row.name = "QuickWarpRow"
	quick_row.columns = 3
	quick_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_row.add_theme_constant_override("h_separation", 4)
	quick_row.add_theme_constant_override("v_separation", 4)
	body.add_child(quick_row)

	for entry: Dictionary in _available_scenes:
		if not bool(entry.get("gameplay", true)):
			continue
		var btn := ThemeHelper.make_action_button(String(entry["label"]), &"default", Vector2(0.0, 24.0))
		btn.name = "QuickWarp_%s" % String(entry["id"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(warp_to_scene.bind(String(entry["path"]), &"", true))
		quick_row.add_child(btn)

	_on_scene_selected(0)
	return card["panel"] as Control


func _build_animation_tester_card() -> Control:
	var card := ThemeHelper.make_section_card("Player Animation Tester", ThemeHelper.COLOR_TERRACOTTA)
	var body := card["body"] as VBoxContainer

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	body.add_child(top_row)

	_anim_status_label = Label.new()
	_anim_status_label.name = "AnimStatusLabel"
	_anim_status_label.text = "Current: idle"
	_anim_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_anim_status_label.clip_text = true
	top_row.add_child(_anim_status_label)

	_close_anim_toggle = CheckButton.new()
	_close_anim_toggle.name = "CloseOnAnimToggle"
	_close_anim_toggle.text = "Close on Play"
	_close_anim_toggle.button_pressed = close_on_play_anim
	_close_anim_toggle.toggled.connect(func(pressed: bool) -> void: close_on_play_anim = pressed)
	top_row.add_child(_close_anim_toggle)

	var idle_btn := ThemeHelper.make_action_button("Reset Idle", &"default", Vector2(82.0, 23.0))
	idle_btn.name = "ResetIdleAnimButton"
	idle_btn.pressed.connect(stop_player_animation_preview)
	top_row.add_child(idle_btn)

	_anim_grid = GridContainer.new()
	_anim_grid.name = "PlayerAnimationGrid"
	_anim_grid.columns = 4
	_anim_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_anim_grid.add_theme_constant_override("h_separation", 4)
	_anim_grid.add_theme_constant_override("v_separation", 4)
	body.add_child(_anim_grid)

	return card["panel"] as Control


func _build_narrative_triggers_card() -> Control:
	var card := ThemeHelper.make_section_card("Narrative & Cutscene Triggers", ThemeHelper.COLOR_GOLD)
	var body := card["body"] as VBoxContainer

	var grid := GridContainer.new()
	grid.name = "NarrativeTriggersGrid"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)

	for spec in [
		["First Breakfast", &"primary", trigger_first_breakfast, "TriggerFirstBreakfastBtn"],
		["Clear Breakfast Lock", &"default", clear_first_breakfast_lock, "ClearBreakfastLockBtn"],
		["Magic Lesson", &"arcane", trigger_magic_lesson, "TriggerMagicLessonBtn"],
		["Curfew Warning (1)", &"gold", trigger_curfew_warning_1, "TriggerCurfewWarn1Btn"],
		["Curfew Catch (2)", &"danger", trigger_curfew_catch_2, "TriggerCurfewCatch2Btn"],
		["Bedtime Reminder", &"default", trigger_bedtime_reminder, "TriggerBedtimeReminderBtn"],
		["Sleep Transition", &"arcane", trigger_sleep_transition, "TriggerSleepTransitionBtn"],
	]:
		var btn := ThemeHelper.make_action_button(String(spec[0]), spec[1] as StringName, Vector2(0.0, 25.0))
		btn.name = String(spec[3])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(spec[2] as Callable)
		grid.add_child(btn)

	return card["panel"] as Control


func _on_scene_selected(index: int) -> void:
	_selected_scene_index = index
	if _spawn_option == null:
		return
	_spawn_option.clear()
	_current_spawns.clear()
	if index < 0 or index >= _available_scenes.size():
		return
	var entry: Dictionary = _available_scenes[index]
	var spawns: Array = entry.get("spawns", [&""])
	for raw_spawn in spawns:
		var sid := StringName(raw_spawn)
		_current_spawns.append(sid)
		_spawn_option.add_item("Default Spawn" if sid == &"" else "Spawn: %s" % String(sid))
	if _spawn_option.item_count > 0:
		_spawn_option.select(0)


func _rebuild_animation_buttons() -> void:
	if _anim_grid == null:
		return
	for child in _anim_grid.get_children():
		_anim_grid.remove_child(child)
		child.queue_free()

	var anim_names := get_player_animation_names()
	if anim_names.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No live Player AnimationPlayer available."
		empty_lbl.theme_type_variation = &"MutedLabel"
		_anim_grid.add_child(empty_lbl)
		return

	for anim_name: StringName in anim_names:
		var btn := ThemeHelper.make_action_button(String(anim_name), &"default", Vector2(0.0, 23.0))
		btn.name = "PlayAnim_%s" % String(anim_name)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(play_player_animation.bind(anim_name))
		_anim_grid.add_child(btn)


func _refresh_anim_status() -> void:
	if _anim_status_label == null:
		return
	var anim_player := _get_player_animation_player()
	if anim_player == null:
		_anim_status_label.text = "AnimationPlayer: unavailable"
		return
	var current_name := String(anim_player.current_animation)
	if current_name.is_empty():
		current_name = String(anim_player.assigned_animation)
	_anim_status_label.text = "Playing: %s  (%d animations)" % [
		current_name if not current_name.is_empty() else "none",
		get_player_animation_names().size(),
	]


func _get_player_animation_player() -> AnimationPlayer:
	var player := _resolve_player()
	if player == null:
		return null
	if "animation_player" in player:
		var direct := player.get("animation_player") as AnimationPlayer
		if direct != null and is_instance_valid(direct):
			return direct
	return player.get_node_or_null("AnimationPlayer") as AnimationPlayer


func _get_scene_loader() -> Node:
	return host.get_node_or_null("/root/SceneLoader") if host != null else null


func _get_mother_care() -> Node:
	return host.get_node_or_null("/root/MotherCareSystem") if host != null else null


func _get_current_scene() -> Node:
	if host != null and host.get_tree() != null:
		return host.get_tree().current_scene
	return null


func _resolve_player() -> Node2D:
	if host != null and host.has_method("resolve_player"):
		return host.call("resolve_player") as Node2D
	return null


func _notify(message: String, success: bool) -> void:
	if host != null and host.has_method("show_toast"):
		host.call("show_toast", message, success)
