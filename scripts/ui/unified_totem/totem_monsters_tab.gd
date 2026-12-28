class_name TotemMonstersTab
extends RefCounted

## Monster Summon & Clear tab migrated from MonsterSummonStation into the Unified SaveSpot.
## Supports single/multi-count spawning, full waves, and clearing station or scene monsters.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const SUMMON_STATION_SCRIPT := preload("res://scripts/monsters/monster_summon_station.gd")
const ThemeHelper := preload("res://scripts/ui/unified_totem/unified_totem_theme.gd")

const SPAWN_COUNTS: Array[int] = [1, 2, 3, 5]
const SUMMON_FX_ID: StringName = &"spawn/spawn-portal"
const SPAWN_SPREAD_X: float = 36.0

var host: Node
var root_control: Control
var spawn_count: int = 1
var keep_menu_open: bool = true

var _scene_cache: Dictionary = {}
var _summoned_monsters: Array[Node] = []
var _count_buttons: Dictionary = {}
var _monster_buttons: Array[Button] = []
var _live_summary_label: Label
var _keep_open_toggle: CheckButton


func build(owner_host: Node) -> Control:
	host = owner_host
	var page := ThemeHelper.make_scroll_page("MonstersTabScroll")
	root_control = page["scroll"] as Control
	var content := page["content"] as VBoxContainer

	# Top control card: count selector + wave + clear
	var ctrl_card := ThemeHelper.make_section_card("Summon Controls", ThemeHelper.COLOR_SAGE)
	content.add_child(ctrl_card["panel"] as Control)
	var ctrl_body := ctrl_card["body"] as VBoxContainer

	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	ctrl_body.add_child(status_row)

	_live_summary_label = Label.new()
	_live_summary_label.name = "MonsterLiveSummary"
	_live_summary_label.text = "Summoned: 0 | Scene Monsters: 0"
	_live_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_live_summary_label)

	_keep_open_toggle = CheckButton.new()
	_keep_open_toggle.name = "MonsterKeepOpenToggle"
	_keep_open_toggle.text = "Keep Open"
	_keep_open_toggle.button_pressed = keep_menu_open
	_keep_open_toggle.toggled.connect(func(pressed: bool) -> void: keep_menu_open = pressed)
	status_row.add_child(_keep_open_toggle)

	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 5)
	ctrl_body.add_child(count_row)

	var count_lbl := Label.new()
	count_lbl.text = "Spawn Count:"
	count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_row.add_child(count_lbl)

	for count_val: int in SPAWN_COUNTS:
		var btn := ThemeHelper.make_action_button("x%d" % count_val, &"default", Vector2(44.0, 24.0))
		btn.name = "SpawnCount_%d" % count_val
		btn.pressed.connect(set_spawn_count.bind(count_val))
		count_row.add_child(btn)
		_count_buttons[count_val] = btn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_row.add_child(spacer)

	var core_entries := _get_catalog_by_category(&"core")
	var boss_entries := _get_catalog_by_category(&"boss")

	var wave_btn := ThemeHelper.make_action_button("Summon Wave (All %d)" % core_entries.size(), &"gold", Vector2(146.0, 26.0))
	wave_btn.name = "SummonWaveButton"
	wave_btn.pressed.connect(summon_wave)
	count_row.add_child(wave_btn)

	# Monster roster grid (Core enemies)
	var roster_card := ThemeHelper.make_section_card("Monster Roster", ThemeHelper.COLOR_TERRACOTTA)
	content.add_child(roster_card["panel"] as Control)
	var roster_body := roster_card["body"] as VBoxContainer

	var grid := GridContainer.new()
	grid.name = "MonsterRosterGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	roster_body.add_child(grid)

	_monster_buttons.clear()
	for entry: Dictionary in core_entries:
		var monster_id: StringName = entry["id"]
		var monster_name := String(entry.get("name", String(monster_id)))
		var btn := ThemeHelper.make_action_button("Summon %s" % monster_name, &"primary", Vector2(0.0, 34.0))
		btn.name = "SummonMonster_%s" % String(monster_id)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(summon_monster.bind(monster_id))
		grid.add_child(btn)
		_monster_buttons.append(btn)

	# Boss roster grid
	if not boss_entries.is_empty():
		var boss_card := ThemeHelper.make_section_card("Bosses", ThemeHelper.COLOR_GOLD)
		content.add_child(boss_card["panel"] as Control)
		var boss_body := boss_card["body"] as VBoxContainer

		var boss_grid := GridContainer.new()
		boss_grid.name = "BossRosterGrid"
		boss_grid.columns = 2
		boss_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		boss_grid.add_theme_constant_override("h_separation", 8)
		boss_grid.add_theme_constant_override("v_separation", 6)
		boss_body.add_child(boss_grid)

		for entry: Dictionary in boss_entries:
			var monster_id: StringName = entry["id"]
			var monster_name := String(entry.get("name", String(monster_id)))
			var btn := ThemeHelper.make_action_button("Summon %s" % monster_name, &"gold", Vector2(0.0, 36.0))
			btn.name = "SummonMonster_%s" % String(monster_id)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.pressed.connect(summon_monster.bind(monster_id))
			boss_grid.add_child(btn)
			_monster_buttons.append(btn)

	# Cleanup card
	var clear_card := ThemeHelper.make_section_card("Arena Cleanup", ThemeHelper.COLOR_DANGER)
	content.add_child(clear_card["panel"] as Control)
	var clear_body := clear_card["body"] as VBoxContainer

	var clear_row := HBoxContainer.new()
	clear_row.add_theme_constant_override("separation", 8)
	clear_body.add_child(clear_row)

	var clear_summoned_btn := ThemeHelper.make_action_button("Clear Summoned Monsters", &"danger", Vector2(0.0, 28.0))
	clear_summoned_btn.name = "ClearSummonedButton"
	clear_summoned_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_summoned_btn.pressed.connect(clear_summoned_monsters)
	clear_row.add_child(clear_summoned_btn)

	var clear_all_btn := ThemeHelper.make_action_button("Clear ALL Scene Monsters", &"danger", Vector2(0.0, 28.0))
	clear_all_btn.name = "ClearAllMonstersButton"
	clear_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_all_btn.pressed.connect(clear_all_scene_monsters)
	clear_row.add_child(clear_all_btn)

	_refresh_count_buttons()
	return root_control


func refresh() -> void:
	_prune_summoned_monsters()
	_refresh_count_buttons()
	if _live_summary_label != null:
		_live_summary_label.text = "Station Summoned: %d  |  Active Scene Monsters: %d" % [
			_summoned_monsters.size(),
			_find_all_scene_monsters().size(),
		]


func get_primary_focus_control() -> Control:
	if not _monster_buttons.is_empty():
		return _monster_buttons[0]
	return null


func set_spawn_count(next_count: int) -> void:
	spawn_count = maxi(next_count, 1)
	_refresh_count_buttons()


func summon_monster(monster_id: StringName, count_override: int = -1) -> Array[Node]:
	var spawned: Array[Node] = []
	var entry := _find_catalog_entry(monster_id)
	if entry.is_empty():
		_notify("Unknown monster: %s" % String(monster_id), false)
		return spawned

	var monster_scene := _get_monster_scene(entry)
	var parent := _get_spawn_parent()
	if monster_scene == null or parent == null:
		_notify("Could not load monster scene for %s" % String(monster_id), false)
		return spawned

	var total := count_override if count_override > 0 else spawn_count
	var base_pos := _get_spawn_position()
	var spread_x := 112.0 if entry.get("category", &"core") == &"boss" else SPAWN_SPREAD_X
	for idx in range(total):
		var monster := monster_scene.instantiate()
		if monster == null:
			continue
		parent.add_child(monster)
		var offset_x := (float(idx) - float(total - 1) * 0.5) * spread_x
		var offset_y := float(entry.get("spawn_offset_y", 0.0))
		var spawn_pos := base_pos + Vector2(offset_x, offset_y)
		if monster is Node2D:
			(monster as Node2D).global_position = spawn_pos
		if SUMMON_FX_ID != &"" and PIXEL_FX_SCRIPT.has_effect(SUMMON_FX_ID):
			PIXEL_FX_SCRIPT.spawn(parent, SUMMON_FX_ID, spawn_pos, {
				"loop": false,
				"auto_free": true,
				"unshaded": true,
				"z_index": 18,
			})
		_summoned_monsters.append(monster)
		spawned.append(monster)

	_prune_summoned_monsters()
	refresh()
	var monster_name := String(entry.get("name", String(monster_id)))
	_notify("Summoned %dx %s (Live: %d)" % [spawned.size(), monster_name, _summoned_monsters.size()], true)
	if not keep_menu_open and host != null and host.has_method("close_menu"):
		host.call("close_menu")
	return spawned


func summon_wave() -> Array[Node]:
	var wave_spawned: Array[Node] = []
	var parent := _get_spawn_parent()
	if parent == null:
		return wave_spawned
	var base_pos := _get_spawn_position()
	var catalog: Array[Dictionary] = _get_catalog_by_category(&"core")
	for idx in range(catalog.size()):
		var entry: Dictionary = catalog[idx]
		var monster_scene := _get_monster_scene(entry)
		if monster_scene == null:
			continue
		var monster := monster_scene.instantiate()
		if monster == null:
			continue
		parent.add_child(monster)
		var offset_x := (float(idx) - float(catalog.size() - 1) * 0.5) * 48.0
		var offset_y := float(entry.get("spawn_offset_y", 0.0))
		var spawn_pos := base_pos + Vector2(offset_x, offset_y)
		if monster is Node2D:
			(monster as Node2D).global_position = spawn_pos
		if SUMMON_FX_ID != &"" and PIXEL_FX_SCRIPT.has_effect(SUMMON_FX_ID):
			PIXEL_FX_SCRIPT.spawn(parent, SUMMON_FX_ID, spawn_pos, {
				"loop": false,
				"auto_free": true,
				"unshaded": true,
				"z_index": 18,
			})
		_summoned_monsters.append(monster)
		wave_spawned.append(monster)

	_prune_summoned_monsters()
	refresh()
	_notify("Summoned mixed wave of %d monsters!" % wave_spawned.size(), true)
	if not keep_menu_open and host != null and host.has_method("close_menu"):
		host.call("close_menu")
	return wave_spawned


func clear_summoned_monsters() -> int:
	var cleared := 0
	for monster in _summoned_monsters:
		if monster != null and is_instance_valid(monster) and not monster.is_queued_for_deletion():
			monster.queue_free()
			cleared += 1
	_summoned_monsters.clear()
	refresh()
	_notify("Cleared %d summoned monster(s)" % cleared, true)
	return cleared


func clear_all_scene_monsters() -> int:
	var targets := _find_all_scene_monsters()
	var cleared := 0
	for monster in targets:
		if monster != null and is_instance_valid(monster) and not monster.is_queued_for_deletion():
			monster.queue_free()
			cleared += 1
	_summoned_monsters.clear()
	refresh()
	_notify("Cleared %d active scene monster(s)" % cleared, true)
	return cleared


func get_live_summoned_count() -> int:
	_prune_summoned_monsters()
	return _summoned_monsters.size()


func _refresh_count_buttons() -> void:
	for count_val_variant in _count_buttons.keys():
		var count_val := int(count_val_variant)
		var btn := _count_buttons[count_val_variant] as Button
		if btn != null:
			ThemeHelper.apply_button_accent(btn, &"toggle_on" if count_val == spawn_count else &"default")


func _find_all_scene_monsters() -> Array[Node]:
	var found: Array[Node] = []
	var seen: Dictionary = {}
	for tracked in _summoned_monsters:
		if tracked != null and is_instance_valid(tracked) and not tracked.is_queued_for_deletion():
			seen[tracked.get_instance_id()] = true
			found.append(tracked)
	var parent := _get_spawn_parent()
	if parent != null:
		for child in parent.get_children():
			if child == null or not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if seen.has(child.get_instance_id()):
				continue
			if child is Monster:
				seen[child.get_instance_id()] = true
				found.append(child)
	return found


func _get_catalog_by_category(category: StringName) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry: Dictionary in SUMMON_STATION_SCRIPT.MONSTER_CATALOG:
		if entry.get("category", &"core") == category:
			entries.append(entry)
	return entries


func _find_catalog_entry(monster_id: StringName) -> Dictionary:
	for entry: Dictionary in SUMMON_STATION_SCRIPT.MONSTER_CATALOG:
		if entry["id"] == monster_id:
			return entry
	return {}


func _get_monster_scene(entry: Dictionary) -> PackedScene:
	var scene_path := String(entry.get("scene_path", ""))
	if scene_path.is_empty():
		return null
	if _scene_cache.has(scene_path):
		return _scene_cache[scene_path] as PackedScene
	var loaded := ResourceLoader.load(scene_path) as PackedScene
	if loaded != null:
		_scene_cache[scene_path] = loaded
	return loaded


func _prune_summoned_monsters() -> void:
	var kept: Array[Node] = []
	for monster in _summoned_monsters:
		if monster != null and is_instance_valid(monster) and not monster.is_queued_for_deletion():
			kept.append(monster)
	_summoned_monsters = kept


func _get_spawn_position() -> Vector2:
	if host != null and host.has_method("get_spawn_position"):
		return host.call("get_spawn_position") as Vector2
	return Vector2.ZERO


func _get_spawn_parent() -> Node:
	if host != null and host.has_method("get_spawn_parent"):
		return host.call("get_spawn_parent") as Node
	return null


func _notify(message: String, success: bool) -> void:
	if host != null and host.has_method("show_toast"):
		host.call("show_toast", message, success)
