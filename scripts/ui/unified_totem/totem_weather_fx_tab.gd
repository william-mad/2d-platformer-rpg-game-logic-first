class_name TotemWeatherFxTab
extends RefCounted

## Weather & PixelFX tab migrated from PixelFxPreviewStation into the Unified SaveSpot.
## Combines instant world-weather presets + auto-cycle toggle with the full PixelFX browser.

const FX_PLAYER_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const WEATHER_OVERLAY_SCRIPT := preload("res://scripts/visual/scene_weather_overlay.gd")
const ThemeHelper := preload("res://scripts/ui/unified_totem/unified_totem_theme.gd")

const QUICK_WEATHERS: Array[Dictionary] = [
	{"id": &"", "label": "Clear"},
	{"id": &"weather/rain-1to1", "label": "Rain"},
	{"id": &"weather/storm-1to1", "label": "Storm"},
	{"id": &"weather/snow", "label": "Snow"},
	{"id": &"weather/fog", "label": "Fog"},
	{"id": &"weather/aurora-1to1", "label": "Aurora"},
	{"id": &"weather/fireflies-1to1", "label": "Fireflies"},
	{"id": &"weather/blizzard", "label": "Blizzard"},
]

var host: Node
var root_control: Control

var selected_effect_id: StringName = &""
var active_category: String = "all"
var search_query: String = ""
var preview_loop: bool = true
var scale_2x: bool = false

var _active_world_fx: Array[Node] = []
var _weather_status_label: Label
var _weather_buttons: Dictionary = {}
var _auto_cycle_toggle: CheckButton
var _category_option: OptionButton
var _search_edit: LineEdit
var _effect_scroll: ScrollContainer
var _effect_list: VBoxContainer
var _preview_stage: Control
var _preview_fx: PixelFxPlayer
var _info_label: Label
var _loop_toggle: CheckButton
var _scale_toggle: CheckButton
var _replay_button: Button
var _yard_button: Button
var _player_button: Button
var _clear_button: Button
var _category_keys: Array[String] = []
var _syncing_auto_toggle: bool = false


func build(owner_host: Node) -> Control:
	host = owner_host
	var outer := VBoxContainer.new()
	outer.name = "WeatherFxTab"
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 6)
	root_control = outer

	outer.add_child(_build_weather_strip())
	outer.add_child(_build_fx_browser())

	_rebuild_effect_list()
	if selected_effect_id == &"" and not FX_PLAYER_SCRIPT.get_catalog().is_empty():
		var first_entry: Dictionary = FX_PLAYER_SCRIPT.get_catalog()[0]
		select_effect(first_entry["id_name"])
	return root_control


func refresh() -> void:
	_refresh_weather_readout()
	if selected_effect_id != &"":
		_refresh_action_button_labels()


func get_primary_focus_control() -> Control:
	var clear_btn := _weather_buttons.get(&"", null) as Button
	if clear_btn != null and clear_btn.visible:
		return clear_btn
	return _category_option


func has_text_input_focus() -> bool:
	return _search_edit != null and _search_edit.has_focus()


func hide_popups() -> void:
	if _category_option != null:
		var popup := _category_option.get_popup()
		if popup != null and popup.visible:
			popup.hide()


func apply_weather(weather_id: StringName, weather_intensity: float = -1.0) -> bool:
	var resolved_intensity := weather_intensity if weather_intensity > 0.0 else (1.35 if scale_2x else 1.0)
	var weather_system := _get_weather_system()
	if weather_system != null:
		if "enabled" in weather_system:
			weather_system.set("enabled", true)
		if weather_id == &"":
			if weather_system.has_method("is_night_active") and bool(weather_system.call("is_night_active")):
				if weather_system.has_method("set_manual_override"):
					weather_system.call("set_manual_override", &"", 1.0)
			else:
				if weather_system.has_method("clear_manual_override"):
					weather_system.call("clear_manual_override")
		elif weather_system.has_method("set_manual_override"):
			weather_system.call("set_manual_override", weather_id, resolved_intensity)

		if host != null and host.get_tree() != null and host.get_tree().current_scene == null:
			if weather_id == &"":
				WEATHER_OVERLAY_SCRIPT.clear_weather(host)
			else:
				WEATHER_OVERLAY_SCRIPT.set_weather(host, weather_id, resolved_intensity)
	elif host != null:
		if weather_id == &"":
			WEATHER_OVERLAY_SCRIPT.clear_weather(host)
		else:
			WEATHER_OVERLAY_SCRIPT.set_weather(host, weather_id, resolved_intensity)

	_refresh_weather_readout()
	var label_name := "Clear" if weather_id == &"" else WorldWeatherSystem.get_weather_display_name(weather_id)
	_notify("Weather set to %s" % label_name, true)
	return true


func set_auto_cycle_enabled(enabled: bool) -> void:
	var weather_system := _get_weather_system()
	if weather_system == null:
		_notify("WeatherSystem unavailable", false)
		return
	if enabled:
		if "enabled" in weather_system:
			weather_system.set("enabled", true)
		if weather_system.has_method("clear_manual_override"):
			weather_system.call("clear_manual_override")
		if weather_system.has_method("sync_current_scene_now"):
			weather_system.call("sync_current_scene_now")
		_notify("Nightly weather auto-cycle enabled", true)
	else:
		var active_id := StringName(weather_system.call("get_active_weather")) if weather_system.has_method("get_active_weather") else &""
		var active_intensity := float(weather_system.call("get_active_intensity")) if weather_system.has_method("get_active_intensity") else 1.0
		if weather_system.has_method("set_manual_override"):
			weather_system.call("set_manual_override", active_id, active_intensity)
		_notify("Weather locked to manual (%s)" % WorldWeatherSystem.get_weather_display_name(active_id), true)
	_refresh_weather_readout()


func cycle_next_weather() -> StringName:
	var weather_system := _get_weather_system()
	var current_id: StringName = &""
	if weather_system != null and weather_system.has_method("get_active_weather"):
		current_id = StringName(weather_system.call("get_active_weather"))
	var next_idx := 0
	for i in range(QUICK_WEATHERS.size()):
		if StringName(QUICK_WEATHERS[i]["id"]) == current_id:
			next_idx = (i + 1) % QUICK_WEATHERS.size()
			break
	var next_id := StringName(QUICK_WEATHERS[next_idx]["id"])
	apply_weather(next_id)
	return next_id


func set_category_filter(category: String) -> void:
	active_category = category
	if _category_option != null:
		var idx := _category_keys.find(category)
		if idx >= 0 and _category_option.selected != idx:
			_category_option.select(idx)
	_rebuild_effect_list()


func set_search_query(query: String) -> void:
	search_query = query.strip_edges().to_lower()
	if _search_edit != null and _search_edit.text != query:
		_search_edit.text = query
	_rebuild_effect_list()


func select_effect(effect_id: StringName) -> bool:
	var entry := _get_browser_entry(effect_id)
	if entry.is_empty():
		return false
	selected_effect_id = effect_id
	_play_live_preview(entry)
	_update_info_label(entry)
	_refresh_action_button_labels()
	return true


func spawn_selected_in_yard() -> PixelFxPlayer:
	if selected_effect_id == &"":
		return null
	if WEATHER_OVERLAY_SCRIPT.is_weather_id(selected_effect_id):
		apply_weather(selected_effect_id, 1.35 if scale_2x else 1.0)
		return null
	var pos := _get_spawn_position()
	var fx := _spawn_world_fx(selected_effect_id, pos)
	if fx != null:
		_notify("Played %s in yard (Active FX: %d)" % [String(selected_effect_id), get_active_world_fx_count()], true)
	return fx


func spawn_selected_on_player() -> PixelFxPlayer:
	if selected_effect_id == &"":
		return null
	if WEATHER_OVERLAY_SCRIPT.is_weather_id(selected_effect_id):
		apply_weather(selected_effect_id, 1.35 if scale_2x else 1.0)
		if host != null and host.has_method("close_menu"):
			host.call("close_menu")
		return null
	var target := _resolve_player()
	var pos := target.global_position if target != null else _get_spawn_position()
	var fx := _spawn_world_fx(selected_effect_id, pos)
	if fx != null:
		_notify("Cast %s on player" % String(selected_effect_id), true)
	return fx


func clear_world_fx() -> int:
	var weather_system := _get_weather_system()
	var had_weather := false
	if host != null:
		had_weather = WEATHER_OVERLAY_SCRIPT.get_active_weather(host) != &""
	if weather_system != null and weather_system.has_method("clear_manual_override"):
		weather_system.call("clear_manual_override")
	if host != null:
		WEATHER_OVERLAY_SCRIPT.clear_weather(host)
	var cleared := 0
	for fx in _active_world_fx:
		if fx != null and is_instance_valid(fx):
			fx.queue_free()
			cleared += 1
	_active_world_fx.clear()
	_refresh_weather_readout()
	if had_weather:
		_notify("Cleared weather override & %d active FX" % cleared, true)
	else:
		_notify("Cleared %d active FX" % cleared, true)
	return cleared


func get_active_world_fx_count() -> int:
	_prune_active_world_fx()
	return _active_world_fx.size()


func get_visible_effect_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	if _effect_list == null:
		return buttons
	for child in _effect_list.get_children():
		var btn := child as Button
		if btn != null and btn.visible:
			buttons.append(btn)
	return buttons


func _build_weather_strip() -> Control:
	var card := ThemeHelper.make_section_card("World Weather Controls", ThemeHelper.COLOR_ARCANE)
	var body := card["body"] as VBoxContainer

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	body.add_child(top_row)

	_weather_status_label = Label.new()
	_weather_status_label.name = "WeatherStatusLabel"
	_weather_status_label.text = "Active: Clear | Auto Nightly"
	_weather_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weather_status_label.clip_text = true
	top_row.add_child(_weather_status_label)

	_auto_cycle_toggle = CheckButton.new()
	_auto_cycle_toggle.name = "AutoCycleWeatherToggle"
	_auto_cycle_toggle.text = "Auto-Cycle"
	_auto_cycle_toggle.toggled.connect(_on_auto_cycle_toggled)
	top_row.add_child(_auto_cycle_toggle)

	var next_btn := ThemeHelper.make_action_button("Next", &"arcane", Vector2(54.0, 23.0))
	next_btn.name = "CycleWeatherButton"
	next_btn.pressed.connect(cycle_next_weather)
	top_row.add_child(next_btn)

	var presets_row := HBoxContainer.new()
	presets_row.name = "QuickWeatherRow"
	presets_row.add_theme_constant_override("separation", 4)
	body.add_child(presets_row)

	for entry: Dictionary in QUICK_WEATHERS:
		var wid: StringName = entry["id"]
		var btn := ThemeHelper.make_action_button(String(entry["label"]), &"default", Vector2(0.0, 24.0))
		btn.name = "WeatherPreset_%s" % (String(wid).replace("/", "_") if wid != &"" else "clear")
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(apply_weather.bind(wid))
		presets_row.add_child(btn)
		_weather_buttons[wid] = btn

	return card["panel"] as Control


func _build_fx_browser() -> Control:
	var split := HBoxContainer.new()
	split.name = "PixelFxBrowserSplit"
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 8)

	# Left column: category + search + effect list
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(238.0, 0.0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	split.add_child(left)

	_category_option = OptionButton.new()
	_category_option.name = "FxCategoryOption"
	_category_option.clip_text = true
	_category_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_populate_category_options()
	_category_option.item_selected.connect(_on_category_selected)
	var popup := _category_option.get_popup()
	if popup != null:
		popup.max_size = Vector2i(240, 220)
	left.add_child(_category_option)

	_search_edit = LineEdit.new()
	_search_edit.name = "FxSearchEdit"
	_search_edit.placeholder_text = "Search PixelFX..."
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(func(new_text: String) -> void: set_search_query(new_text))
	left.add_child(_search_edit)

	_effect_scroll = ScrollContainer.new()
	_effect_scroll.name = "FxEffectScroll"
	_effect_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_effect_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_effect_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_effect_scroll.follow_focus = true
	left.add_child(_effect_scroll)

	_effect_list = VBoxContainer.new()
	_effect_list.name = "FxEffectList"
	_effect_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_effect_list.add_theme_constant_override("separation", 2)
	_effect_scroll.add_child(_effect_list)

	# Right column: live stage + info + options + cast buttons
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 5)
	split.add_child(right)

	var stage_frame := PanelContainer.new()
	stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_frame.custom_minimum_size = Vector2(220.0, 122.0)
	right.add_child(stage_frame)

	_preview_stage = Control.new()
	_preview_stage.name = "FxPreviewStage"
	_preview_stage.clip_contents = true
	_preview_stage.custom_minimum_size = Vector2(212.0, 114.0)
	_preview_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_stage.resized.connect(_recenter_preview_fx)
	stage_frame.add_child(_preview_stage)

	var stage_bg := ColorRect.new()
	stage_bg.color = Color(0.08, 0.10, 0.12, 1.0)
	stage_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_stage.add_child(stage_bg)

	_preview_fx = FX_PLAYER_SCRIPT.new()
	_preview_fx.name = "LivePreviewFx"
	_preview_fx.process_mode = Node.PROCESS_MODE_ALWAYS
	_preview_stage.add_child(_preview_fx)
	_recenter_preview_fx()

	var info_scroll := ScrollContainer.new()
	info_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	info_scroll.custom_minimum_size = Vector2(0.0, 38.0)
	right.add_child(info_scroll)

	_info_label = Label.new()
	_info_label.name = "FxInfoLabel"
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_label.add_theme_font_size_override("font_size", 11)
	_info_label.text = "Select an effect on the left to preview."
	info_scroll.add_child(_info_label)

	var opts_row := HBoxContainer.new()
	opts_row.add_theme_constant_override("separation", 6)
	_loop_toggle = CheckButton.new()
	_loop_toggle.name = "FxLoopToggle"
	_loop_toggle.text = "Loop"
	_loop_toggle.button_pressed = preview_loop
	_loop_toggle.toggled.connect(func(pressed: bool) -> void:
		preview_loop = pressed
		if selected_effect_id != &"":
			select_effect(selected_effect_id)
	)
	opts_row.add_child(_loop_toggle)

	_scale_toggle = CheckButton.new()
	_scale_toggle.name = "FxScale2xToggle"
	_scale_toggle.text = "2x Size"
	_scale_toggle.button_pressed = scale_2x
	_scale_toggle.toggled.connect(func(pressed: bool) -> void:
		scale_2x = pressed
		if selected_effect_id != &"":
			select_effect(selected_effect_id)
	)
	opts_row.add_child(_scale_toggle)

	_replay_button = ThemeHelper.make_action_button("Replay", &"default", Vector2(62.0, 24.0))
	_replay_button.name = "FxReplayButton"
	_replay_button.pressed.connect(func() -> void:
		if _preview_fx != null:
			_preview_fx.replay()
	)
	opts_row.add_child(_replay_button)
	right.add_child(opts_row)

	var actions_row := HBoxContainer.new()
	actions_row.add_theme_constant_override("separation", 5)

	_yard_button = ThemeHelper.make_action_button("Play in Yard", &"primary", Vector2(0.0, 26.0))
	_yard_button.name = "FxPlayInYardButton"
	_yard_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_yard_button.pressed.connect(spawn_selected_in_yard)
	actions_row.add_child(_yard_button)

	_player_button = ThemeHelper.make_action_button("Play on Player", &"arcane", Vector2(0.0, 26.0))
	_player_button.name = "FxPlayOnPlayerButton"
	_player_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_button.pressed.connect(spawn_selected_on_player)
	actions_row.add_child(_player_button)

	_clear_button = ThemeHelper.make_action_button("Clear", &"danger", Vector2(56.0, 26.0))
	_clear_button.name = "FxClearButton"
	_clear_button.pressed.connect(clear_world_fx)
	actions_row.add_child(_clear_button)
	right.add_child(actions_row)

	return split


func _on_auto_cycle_toggled(pressed: bool) -> void:
	if _syncing_auto_toggle:
		return
	set_auto_cycle_enabled(pressed)


func _on_category_selected(index: int) -> void:
	if index >= 0 and index < _category_keys.size():
		active_category = _category_keys[index]
		_rebuild_effect_list()


func _refresh_weather_readout() -> void:
	var weather_system := _get_weather_system()
	var active_id: StringName = &""
	var is_manual := false
	var is_enabled := true
	var is_night := false
	if weather_system != null:
		if weather_system.has_method("get_active_weather"):
			active_id = StringName(weather_system.call("get_active_weather"))
		if weather_system.has_method("has_manual_override"):
			is_manual = bool(weather_system.call("has_manual_override"))
		if "enabled" in weather_system:
			is_enabled = bool(weather_system.get("enabled"))
		if weather_system.has_method("is_night_active"):
			is_night = bool(weather_system.call("is_night_active"))

	if _weather_status_label != null:
		var name_str := WorldWeatherSystem.get_weather_display_name(active_id)
		var mode_str := "Manual Override" if is_manual else ("Auto Nightly" if is_enabled else "Disabled")
		var phase_str := "Night" if is_night else "Day"
		_weather_status_label.text = "Active: %s  |  %s (%s)" % [name_str, mode_str, phase_str]

	if _auto_cycle_toggle != null:
		_syncing_auto_toggle = true
		_auto_cycle_toggle.button_pressed = is_enabled and not is_manual
		_syncing_auto_toggle = false

	for wid_variant in _weather_buttons.keys():
		var wid := StringName(wid_variant)
		var btn := _weather_buttons[wid_variant] as Button
		if btn != null:
			ThemeHelper.apply_button_accent(btn, &"toggle_on" if wid == active_id else &"default")


func _populate_category_options() -> void:
	_category_option.clear()
	_category_keys.clear()
	var catalog := _get_browser_catalog()
	var counts: Dictionary = {}
	for entry in catalog:
		var cat := String(entry.get("category", ""))
		counts[cat] = int(counts.get(cat, 0)) + 1

	_category_keys.append("all")
	_category_option.add_item("All FX (%d)" % catalog.size())
	for cat in FX_PLAYER_SCRIPT.get_categories():
		_category_keys.append(cat)
		_category_option.add_item("%s (%d)" % [cat.capitalize(), int(counts.get(cat, 0))])


func _get_browser_catalog() -> Array[Dictionary]:
	var merged: Array[Dictionary] = []
	var modular_by_base: Dictionary = {}
	for mod_entry in WEATHER_OVERLAY_SCRIPT.get_modular_weather_entries():
		var base_id: StringName = mod_entry.get("base_id", &"")
		if not modular_by_base.has(base_id):
			modular_by_base[base_id] = []
		(modular_by_base[base_id] as Array).append(mod_entry)

	for entry in FX_PLAYER_SCRIPT.get_catalog():
		merged.append(entry)
		var eid: StringName = entry.get("id_name", &"")
		if modular_by_base.has(eid):
			for mod_entry in modular_by_base[eid]:
				merged.append(mod_entry)
	return merged


func _get_browser_entry(effect_id: StringName) -> Dictionary:
	var fx_entry := FX_PLAYER_SCRIPT.get_entry(effect_id)
	if not fx_entry.is_empty():
		return fx_entry
	return WEATHER_OVERLAY_SCRIPT.get_modular_weather_entry(effect_id)


func _rebuild_effect_list() -> void:
	if _effect_list == null:
		return
	for child in _effect_list.get_children():
		_effect_list.remove_child(child)
		child.queue_free()

	for entry in _get_browser_catalog():
		var cat := String(entry.get("category", ""))
		if active_category != "all" and cat != active_category:
			continue
		var id_str := String(entry.get("id", ""))
		var title_str := String(entry.get("name", id_str))
		if not search_query.is_empty():
			var haystack := ("%s %s %s" % [id_str, title_str, String(entry.get("desc", ""))]).to_lower()
			if not haystack.contains(search_query):
				continue

		var fx_id: StringName = entry["id_name"]
		var btn := Button.new()
		btn.name = "Fx_%s" % id_str.replace("/", "_")
		btn.text = "%s [%s]" % [title_str, cat]
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 22.0)
		btn.pressed.connect(select_effect.bind(fx_id))
		_effect_list.add_child(btn)


func _play_live_preview(entry: Dictionary) -> void:
	if _preview_fx == null:
		return
	var preview_id: StringName = entry.get("base_id", entry["id_name"])
	var preview_entry := FX_PLAYER_SCRIPT.get_entry(preview_id)
	var fs: Array = preview_entry.get("frameSize", entry.get("frameSize", [48, 48]))
	var max_dim := maxi(int(fs[0]), int(fs[1]))
	var preview_scale := 2.0 if scale_2x else (2.0 if max_dim <= 48 else 1.0)
	_preview_fx.play(preview_id, {
		"scale": preview_scale,
		"loop": preview_loop,
		"auto_free": false,
		"unshaded": true,
	})
	_recenter_preview_fx()


func _recenter_preview_fx() -> void:
	if _preview_fx == null or _preview_stage == null:
		return
	var stage_size := _preview_stage.size
	if stage_size.x < 10.0 or stage_size.y < 10.0:
		stage_size = _preview_stage.custom_minimum_size
	var fs := _preview_fx.get_frame_size()
	var pv := _preview_fx.get_pivot()
	var s := _preview_fx.scale.x
	var center := stage_size * 0.5
	var visual_center_offset := Vector2((float(fs.x) * 0.5 - pv.x) * s, (float(fs.y) * 0.5 - pv.y) * s)
	_preview_fx.position = (center - visual_center_offset).round()


func _update_info_label(entry: Dictionary) -> void:
	if _info_label == null:
		return
	var fs: Array = entry.get("frameSize", [0, 0])
	var eid: StringName = entry["id_name"]
	var mode_str := "Weather (1:1)" if WEATHER_OVERLAY_SCRIPT.is_modular_weather_id(eid) else (
		"Scene Weather" if WEATHER_OVERLAY_SCRIPT.is_weather_id(eid) else (
			"Loop" if bool(entry.get("loop", false)) else "One-shot"
		)
	)
	_info_label.text = "%s (%s) — %dx%d | %d f @ %dfps | %s\n%s" % [
		String(entry.get("name", "")),
		String(entry.get("id", "")),
		int(fs[0]),
		int(fs[1]),
		int(entry.get("frames", 0)),
		int(entry.get("fps", 30)),
		mode_str,
		String(entry.get("desc", "")),
	]


func _refresh_action_button_labels() -> void:
	var is_weather := WEATHER_OVERLAY_SCRIPT.is_weather_id(selected_effect_id)
	if _yard_button != null:
		_yard_button.text = "Apply Weather" if is_weather else "Play in Yard"
	if _player_button != null:
		_player_button.text = "Apply & Close" if is_weather else "Play on Player"


func _spawn_world_fx(effect_id: StringName, world_pos: Vector2) -> PixelFxPlayer:
	var parent := _get_spawn_parent()
	if parent == null:
		return null
	var entry := FX_PLAYER_SCRIPT.get_entry(effect_id)
	var use_loop := bool(entry.get("loop", false)) if not preview_loop else false
	var fx := FX_PLAYER_SCRIPT.spawn(parent, effect_id, world_pos, {
		"scale": 2.0 if scale_2x else 1.0,
		"loop": use_loop,
		"auto_free": not use_loop,
		"unshaded": true,
		"z_index": 25,
	})
	if fx != null:
		_active_world_fx.append(fx)
		_prune_active_world_fx()
	return fx


func _prune_active_world_fx() -> void:
	var kept: Array[Node] = []
	for fx in _active_world_fx:
		if fx != null and is_instance_valid(fx) and not fx.is_queued_for_deletion():
			kept.append(fx)
	_active_world_fx = kept


func _get_weather_system() -> Node:
	return host.get_node_or_null("/root/WeatherSystem") if host != null else null


func _get_spawn_position() -> Vector2:
	if host != null and host.has_method("get_spawn_position"):
		return host.call("get_spawn_position") as Vector2
	return Vector2.ZERO


func _get_spawn_parent() -> Node:
	if host != null and host.has_method("get_spawn_parent"):
		return host.call("get_spawn_parent") as Node
	return null


func _resolve_player() -> Node2D:
	if host != null and host.has_method("resolve_player"):
		return host.call("resolve_player") as Node2D
	return null


func _notify(message: String, success: bool) -> void:
	if host != null and host.has_method("show_toast"):
		host.call("show_toast", message, success)
