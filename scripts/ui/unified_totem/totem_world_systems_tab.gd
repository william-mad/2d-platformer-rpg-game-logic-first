class_name TotemWorldSystemsTab
extends RefCounted

const ThemeHelper := preload("res://scripts/ui/unified_totem/unified_totem_theme.gd")

## Dev panel for WorldTime clock controls, MotherCareSystem anxiety/curfew/search
## controls, and live Debug/Visual toggles.

const TIME_PRESETS: Array[Dictionary] = [
	{"hour": 6.0, "label": "06:00 Dawn"},
	{"hour": 9.0, "label": "09:00 Morn"},
	{"hour": 12.0, "label": "12:00 Noon"},
	{"hour": 18.0, "label": "18:00 Sunset"},
	{"hour": 22.0, "label": "22:00 Curfew"},
	{"hour": 23.0, "label": "23:00 Warn"},
	{"hour": 23.5, "label": "23:30 Late"},
]

const ANXIETY_PRESETS: Array[Dictionary] = [
	{"value": 0.0, "label": "0 Calm", "accent": &"success"},
	{"value": 35.0, "label": "35 Concerned", "accent": &"default"},
	{"value": 50.0, "label": "50 Mid", "accent": &"default"},
	{"value": 85.0, "label": "85 Search", "accent": &"gold"},
	{"value": 100.0, "label": "100 Chase", "accent": &"danger"},
]

var host: Node
var root_control: Control

var _clock_status_label: Label
var _clock_pause_button: Button
var _mother_status_label: Label
var _curfew_toggle_button: Button
var _clean_mode_toggle: CheckButton
var _debug_clock_toggle: CheckButton
var _sfw_mode_toggle: CheckButton
var _stats_overlay_toggle: CheckButton
var _player_needs_toggle: CheckButton
var _config_flags_label: Label
var _first_time_button: Button
var _syncing_toggles: bool = false


func build(owner_host: Node) -> Control:
	host = owner_host
	var page := ThemeHelper.make_scroll_page("WorldSystemsTabScroll")
	root_control = page["scroll"] as Control
	var content := page["content"] as VBoxContainer

	content.add_child(_build_world_time_card())
	content.add_child(_build_mother_care_card())
	content.add_child(_build_toggles_card())

	refresh()
	return root_control


func refresh() -> void:
	_refresh_world_time_readout()
	_refresh_mother_care_readout()
	_refresh_toggles()


func get_primary_focus_control() -> Control:
	return _first_time_button


# WorldTime API ---------------------------------------------------------------

func set_hour(target_hour: float) -> bool:
	var world_time := _get_world_time()
	if world_time == null or not world_time.has_method("set_time_of_day_hours"):
		_notify("WorldTime autoload unavailable", false)
		return false
	world_time.call("set_time_of_day_hours", target_hour)
	_sync_debug_clock_now()
	refresh()
	var h := int(floor(target_hour)) % 24
	var m := int(round(fposmod(target_hour, 1.0) * 60.0)) % 60
	_notify("WorldTime jumped to %02d:%02d" % [h, m], true)
	return true


func advance_hours(delta_hours: float) -> bool:
	var world_time := _get_world_time()
	if world_time == null or not world_time.has_method("get_total_hours") or not world_time.has_method("set_total_hours"):
		_notify("WorldTime autoload unavailable", false)
		return false
	var next_total := float(world_time.call("get_total_hours")) + delta_hours
	world_time.call("set_total_hours", next_total)
	_sync_debug_clock_now()
	refresh()
	_notify("Advanced WorldTime by %+.0fh" % delta_hours, true)
	return true


func advance_days(delta_days: int) -> bool:
	return advance_hours(float(delta_days) * 24.0)


func set_clock_paused(paused: bool) -> bool:
	var world_time := _get_world_time()
	if world_time == null or not ("auto_advance" in world_time):
		_notify("WorldTime autoload unavailable", false)
		return false
	world_time.set("auto_advance", not paused)
	refresh()
	_notify("WorldTime clock %s" % ("PAUSED" if paused else "RESUMED"), true)
	return true


func toggle_clock_paused() -> bool:
	var world_time := _get_world_time()
	if world_time == null:
		return false
	var is_advancing := bool(world_time.get("auto_advance"))
	return set_clock_paused(is_advancing)


# MotherCare API --------------------------------------------------------------

func set_mom_anxiety(value: float) -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null or not mother_care.has_method("set_anxiety"):
		_notify("MotherCareSystem unavailable", false)
		return false
	mother_care.call("set_anxiety", value)
	refresh()
	_notify("Mom anxiety set to %.0f" % value, true)
	return true


func toggle_curfew() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null:
		_notify("MotherCareSystem unavailable", false)
		return false
	var currently_active := bool(mother_care.call("is_curfew_active")) if mother_care.has_method("is_curfew_active") else bool(mother_care.get("curfew_active"))
	var world_time := _get_world_time()
	if not currently_active:
		# Move into curfew window so MotherCare's own tick loop keeps curfew active.
		if world_time != null and world_time.has_method("set_time_of_day_hours"):
			world_time.call("set_time_of_day_hours", 22.05)
		else:
			mother_care.set("curfew_active", true)
		_sync_debug_clock_now()
		refresh()
		_notify("Bedtime Curfew ENABLED (22:03)", true)
	else:
		if world_time != null and world_time.has_method("set_time_of_day_hours"):
			world_time.call("set_time_of_day_hours", 9.0)
		else:
			mother_care.set("curfew_active", false)
		_sync_debug_clock_now()
		refresh()
		_notify("Bedtime Curfew DISABLED (09:00)", true)
	return true


func reset_curfew_and_strikes() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null:
		_notify("MotherCareSystem unavailable", false)
		return false
	if "curfew_catch_count" in mother_care:
		mother_care.set("curfew_catch_count", 0)
	if "bedtime_reminder_pending" in mother_care:
		mother_care.set("bedtime_reminder_pending", false)
	if "sleep_required_triggered_night_key" in mother_care:
		mother_care.set("sleep_required_triggered_night_key", -1)
	if "drowsiness_elapsed_seconds" in mother_care:
		mother_care.set("drowsiness_elapsed_seconds", 0.0)
	if "search_cooldown_until_total_hours" in mother_care:
		mother_care.set("search_cooldown_until_total_hours", -1.0)
	refresh()
	_notify("Curfew strikes & timers cleared", true)
	return true


func trigger_mom_search() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null or not mother_care.has_method("request_mom_search"):
		_notify("MotherCareSystem unavailable", false)
		return false
	var ok := bool(mother_care.call("request_mom_search"))
	refresh()
	_notify("Mom search requested!" if ok else "Mom search blocked in current scene", ok)
	return ok


func resolve_mom_search() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null or not mother_care.has_method("resolve_mom_search"):
		_notify("MotherCareSystem unavailable", false)
		return false
	mother_care.call("resolve_mom_search", &"dev_resolved", true)
	refresh()
	_notify("Mom search resolved & calmed", true)
	return true


func reset_mother_care() -> bool:
	var mother_care := _get_mother_care()
	if mother_care == null or not mother_care.has_method("reset_state"):
		_notify("MotherCareSystem unavailable", false)
		return false
	mother_care.call("reset_state", true)
	refresh()
	_notify("MotherCareSystem reset to calm defaults", true)
	return true


# Debug & Display Toggles API -------------------------------------------------

func set_clean_mode_enabled(enabled: bool) -> bool:
	var clean_mode := _get_clean_mode()
	if clean_mode == null or not clean_mode.has_method("set_clean_mode"):
		_notify("CleanMode autoload unavailable", false)
		return false
	if clean_mode.has_method("is_build_locked_clean") and bool(clean_mode.call("is_build_locked_clean")):
		_notify("CleanMode is locked by build config", false)
		return false
	clean_mode.call("set_clean_mode", enabled, false)
	refresh()
	_notify("Clean Mode %s (re-enable Dev in Pause -> Options)" % ("ON" if enabled else "OFF"), true)
	return true


func set_debug_clock_enabled(enabled: bool) -> bool:
	var clock_hud := _get_debug_clock_hud()
	if clock_hud == null:
		_notify("DebugClockHud unavailable", false)
		return false
	if "debug_clock_enabled" in clock_hud:
		clock_hud.set("debug_clock_enabled", enabled)
	if clock_hud.has_method("_sync_clean_mode_visibility"):
		clock_hud.call("_sync_clean_mode_visibility")
	else:
		clock_hud.set("visible", enabled)
	refresh()
	_notify("DebugClockHud %s" % ("SHOWN" if enabled else "HIDDEN"), true)
	return true


func set_sfw_mode_enabled(enabled: bool) -> bool:
	var content_mode := _get_content_mode()
	if content_mode == null or not content_mode.has_method("set_sfw_mode"):
		_notify("ContentMode unavailable", false)
		return false
	content_mode.call("set_sfw_mode", enabled, false)
	refresh()
	_notify("Content Mode set to %s" % ("SFW" if enabled else "NSFW"), true)
	return true


func set_stats_overlay_visible(enabled: bool) -> bool:
	var overlay := _find_stats_overlay()
	if overlay == null:
		_notify("CharacterStatsOverlay not found in scene", false)
		return false
	overlay.visible = enabled
	refresh()
	_notify("CharacterStatsOverlay %s" % ("SHOWN" if enabled else "HIDDEN"), true)
	return true


func set_player_needs_enabled(enabled: bool) -> bool:
	var player := _resolve_player()
	if player == null or not ("player_needs_enabled" in player):
		_notify("No active Player found", false)
		return false
	player.set("player_needs_enabled", enabled)
	refresh()
	_notify("Player Hunger/Sleep drain %s" % ("ENABLED" if enabled else "PAUSED"), true)
	return true


# UI Builders -----------------------------------------------------------------

func _build_world_time_card() -> Control:
	var card := ThemeHelper.make_section_card("WorldTime Clock", ThemeHelper.COLOR_GOLD)
	var body := card["body"] as VBoxContainer

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	body.add_child(top_row)

	_clock_status_label = Label.new()
	_clock_status_label.name = "WorldTimeStatusLabel"
	_clock_status_label.text = "Day 0 | 06:00 | dawn | Running"
	_clock_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_clock_status_label)

	_clock_pause_button = ThemeHelper.make_action_button("Pause Clock", &"default", Vector2(104.0, 24.0))
	_clock_pause_button.name = "ToggleClockPauseButton"
	_clock_pause_button.pressed.connect(toggle_clock_paused)
	top_row.add_child(_clock_pause_button)

	var jump_row := HBoxContainer.new()
	jump_row.name = "TimeJumpRow"
	jump_row.add_theme_constant_override("separation", 4)
	body.add_child(jump_row)

	for idx in range(TIME_PRESETS.size()):
		var entry: Dictionary = TIME_PRESETS[idx]
		var hour_val := float(entry["hour"])
		var btn := ThemeHelper.make_action_button(String(entry["label"]), &"default", Vector2(0.0, 24.0))
		btn.name = "TimePreset_%d" % idx
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(set_hour.bind(hour_val))
		jump_row.add_child(btn)
		if idx == 0:
			_first_time_button = btn

	var step_row := HBoxContainer.new()
	step_row.add_theme_constant_override("separation", 5)
	body.add_child(step_row)

	for spec in [
		["+1 Hour", func() -> void: advance_hours(1.0), &"primary", "Advance1hBtn"],
		["+3 Hours", func() -> void: advance_hours(3.0), &"default", "Advance3hBtn"],
		["+1 Day", func() -> void: advance_days(1), &"gold", "Advance1dBtn"],
		["Reset Day 0 06:00", func() -> void: _reset_world_time(), &"danger", "ResetClockBtn"],
	]:
		var btn := ThemeHelper.make_action_button(String(spec[0]), spec[2] as StringName, Vector2(0.0, 24.0))
		btn.name = String(spec[3])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(spec[1] as Callable)
		step_row.add_child(btn)

	return card["panel"] as Control


func _build_mother_care_card() -> Control:
	var card := ThemeHelper.make_section_card("MotherCare System (Anxiety & Curfew)", ThemeHelper.COLOR_TERRACOTTA)
	var body := card["body"] as VBoxContainer

	_mother_status_label = Label.new()
	_mother_status_label.name = "MotherCareStatusLabel"
	_mother_status_label.text = "Anxiety: 0 (calm) | Curfew: OFF | Strikes: 0 | Search: NO"
	_mother_status_label.clip_text = true
	body.add_child(_mother_status_label)

	var anx_row := HBoxContainer.new()
	anx_row.name = "AnxietyPresetRow"
	anx_row.add_theme_constant_override("separation", 4)
	body.add_child(anx_row)

	for entry: Dictionary in ANXIETY_PRESETS:
		var val := float(entry["value"])
		var btn := ThemeHelper.make_action_button(String(entry["label"]), entry["accent"] as StringName, Vector2(0.0, 24.0))
		btn.name = "AnxietyPreset_%d" % int(val)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(set_mom_anxiety.bind(val))
		anx_row.add_child(btn)

	var actions_row := HBoxContainer.new()
	actions_row.add_theme_constant_override("separation", 4)
	body.add_child(actions_row)

	_curfew_toggle_button = ThemeHelper.make_action_button("Toggle Curfew", &"arcane", Vector2(0.0, 25.0))
	_curfew_toggle_button.name = "ToggleCurfewButton"
	_curfew_toggle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_curfew_toggle_button.pressed.connect(toggle_curfew)
	actions_row.add_child(_curfew_toggle_button)

	for spec in [
		["Reset Strikes", &"default", reset_curfew_and_strikes, "ResetStrikesBtn"],
		["Start Mom Search", &"gold", trigger_mom_search, "TriggerMomSearchBtn"],
		["Resolve Search", &"success", resolve_mom_search, "ResolveMomSearchBtn"],
		["Reset All", &"danger", reset_mother_care, "ResetMotherCareBtn"],
	]:
		var btn := ThemeHelper.make_action_button(String(spec[0]), spec[1] as StringName, Vector2(0.0, 25.0))
		btn.name = String(spec[3])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(spec[2] as Callable)
		actions_row.add_child(btn)

	return card["panel"] as Control


func _build_toggles_card() -> Control:
	var card := ThemeHelper.make_section_card("Debug & Display Toggles", ThemeHelper.COLOR_SAGE)
	var body := card["body"] as VBoxContainer

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 2)
	body.add_child(grid)

	_clean_mode_toggle = CheckButton.new()
	_clean_mode_toggle.name = "CleanModeDevToggle"
	_clean_mode_toggle.text = "Clean Mode"
	_clean_mode_toggle.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_toggles:
			set_clean_mode_enabled(pressed)
	)
	grid.add_child(_clean_mode_toggle)

	_debug_clock_toggle = CheckButton.new()
	_debug_clock_toggle.name = "DebugClockHudToggle"
	_debug_clock_toggle.text = "DebugClockHud"
	_debug_clock_toggle.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_toggles:
			set_debug_clock_enabled(pressed)
	)
	grid.add_child(_debug_clock_toggle)

	_sfw_mode_toggle = CheckButton.new()
	_sfw_mode_toggle.name = "SfwModeDevToggle"
	_sfw_mode_toggle.text = "SFW Mode"
	_sfw_mode_toggle.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_toggles:
			set_sfw_mode_enabled(pressed)
	)
	grid.add_child(_sfw_mode_toggle)

	_stats_overlay_toggle = CheckButton.new()
	_stats_overlay_toggle.name = "StatsOverlayToggle"
	_stats_overlay_toggle.text = "Stats Overlay"
	_stats_overlay_toggle.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_toggles:
			set_stats_overlay_visible(pressed)
	)
	grid.add_child(_stats_overlay_toggle)

	_player_needs_toggle = CheckButton.new()
	_player_needs_toggle.name = "PlayerNeedsToggle"
	_player_needs_toggle.text = "Player Needs"
	_player_needs_toggle.toggled.connect(func(pressed: bool) -> void:
		if not _syncing_toggles:
			set_player_needs_enabled(pressed)
	)
	grid.add_child(_player_needs_toggle)

	_config_flags_label = Label.new()
	_config_flags_label.name = "DebugToolsConfigSummary"
	_config_flags_label.theme_type_variation = &"MutedLabel"
	_config_flags_label.clip_text = true
	_config_flags_label.text = "DebugToolsConfig: ClockHUD=%s | Stats=%s | Watchdog=%s | Troubleshoot=%s" % [
		str(DebugToolsConfig.CLOCK_HP_EVENTS_HUD_ENABLED),
		str(DebugToolsConfig.CHARACTER_STATS_OVERLAY_ENABLED),
		str(DebugToolsConfig.PERFORMANCE_WATCHDOG_ENABLED),
		str(DebugToolsConfig.TROUBLESHOOTING_MODE),
	]
	body.add_child(_config_flags_label)

	return card["panel"] as Control


func _reset_world_time() -> void:
	var world_time := _get_world_time()
	if world_time == null or not world_time.has_method("reset_time"):
		_notify("WorldTime autoload unavailable", false)
		return
	world_time.call("reset_time", true)
	_sync_debug_clock_now()
	refresh()
	_notify("WorldTime reset to Day 0 06:00", true)


func _refresh_world_time_readout() -> void:
	var world_time := _get_world_time()
	if world_time == null:
		if _clock_status_label != null:
			_clock_status_label.text = "WorldTime unavailable"
		return
	var snap: Dictionary = world_time.call("get_snapshot") if world_time.has_method("get_snapshot") else {}
	var day_val := int(snap.get("day", 0))
	var hour_val := int(snap.get("hour", 0))
	var min_val := int(snap.get("minute", 0))
	var period_str := String(snap.get("period", &"day")).capitalize()
	var auto_adv := bool(world_time.get("auto_advance")) if "auto_advance" in world_time else false
	if _clock_status_label != null:
		_clock_status_label.text = "Day %d  |  %02d:%02d  |  %s  |  Clock: %s" % [
			day_val, hour_val, min_val, period_str, "Running" if auto_adv else "PAUSED",
		]
	if _clock_pause_button != null:
		_clock_pause_button.text = "Pause Clock" if auto_adv else "Resume Clock"
		ThemeHelper.apply_button_accent(_clock_pause_button, &"default" if auto_adv else &"success")


func _refresh_mother_care_readout() -> void:
	var mother_care := _get_mother_care()
	if mother_care == null:
		if _mother_status_label != null:
			_mother_status_label.text = "MotherCareSystem unavailable"
		return
	var snap: Dictionary = mother_care.call("get_snapshot") if mother_care.has_method("get_snapshot") else {}
	var anx := float(snap.get("anxiety", 0.0))
	var tier := String(snap.get("tier", &"calm")).capitalize()
	var zone := String(snap.get("zone_label", snap.get("zone_id", "Unknown")))
	var curfew := bool(snap.get("curfew_active", false))
	var strikes := int(snap.get("curfew_catch_count", 0))
	var searching := bool(snap.get("is_searching", false))
	if _mother_status_label != null:
		_mother_status_label.text = "Anxiety: %.0f (%s) | Zone: %s | Curfew: %s | Strikes: %d | Search: %s" % [
			anx, tier, zone, "ON" if curfew else "OFF", strikes, "ACTIVE" if searching else "No",
		]
	if _curfew_toggle_button != null:
		_curfew_toggle_button.text = "Curfew: ON" if curfew else "Curfew: OFF"
		ThemeHelper.apply_button_accent(_curfew_toggle_button, &"danger" if curfew else &"arcane")


func _refresh_toggles() -> void:
	_syncing_toggles = true
	var clean_mode := _get_clean_mode()
	if _clean_mode_toggle != null:
		_clean_mode_toggle.button_pressed = clean_mode != null and clean_mode.has_method("is_clean") and bool(clean_mode.call("is_clean"))
		_clean_mode_toggle.disabled = clean_mode == null or (clean_mode.has_method("is_build_locked_clean") and bool(clean_mode.call("is_build_locked_clean")))

	var clock_hud := _get_debug_clock_hud()
	if _debug_clock_toggle != null:
		_debug_clock_toggle.button_pressed = clock_hud != null and bool(clock_hud.get("debug_clock_enabled"))
		_debug_clock_toggle.disabled = clock_hud == null

	var content_mode := _get_content_mode()
	if _sfw_mode_toggle != null:
		_sfw_mode_toggle.button_pressed = content_mode != null and content_mode.has_method("is_sfw") and bool(content_mode.call("is_sfw"))
		_sfw_mode_toggle.disabled = content_mode == null or (content_mode.has_method("is_build_locked_sfw") and bool(content_mode.call("is_build_locked_sfw")))

	var overlay := _find_stats_overlay()
	if _stats_overlay_toggle != null:
		_stats_overlay_toggle.button_pressed = overlay != null and overlay.visible
		_stats_overlay_toggle.disabled = overlay == null

	var player := _resolve_player()
	if _player_needs_toggle != null:
		_player_needs_toggle.button_pressed = player != null and ("player_needs_enabled" in player) and bool(player.get("player_needs_enabled"))
		_player_needs_toggle.disabled = player == null
	_syncing_toggles = false


func _sync_debug_clock_now() -> void:
	var clock_hud := _get_debug_clock_hud()
	if clock_hud != null and clock_hud.has_method("_update_clock"):
		clock_hud.call("_update_clock")


func _find_stats_overlay() -> CanvasLayer:
	if host == null or host.get_tree() == null:
		return null
	var current := host.get_tree().current_scene
	if current != null:
		var found := current.get_node_or_null("CharacterStatsOverlay") as CanvasLayer
		if found != null:
			return found
	return host.get_node_or_null("/root/PauseStatsOverlay") as CanvasLayer


func _get_world_time() -> Node:
	return host.get_node_or_null("/root/WorldTime") if host != null else null


func _get_mother_care() -> Node:
	return host.get_node_or_null("/root/MotherCareSystem") if host != null else null


func _get_clean_mode() -> Node:
	return host.get_node_or_null("/root/CleanMode") if host != null else null


func _get_debug_clock_hud() -> Node:
	return host.get_node_or_null("/root/DebugClockHud") if host != null else null


func _get_content_mode() -> Node:
	return host.get_node_or_null("/root/ContentMode") if host != null else null


func _resolve_player() -> Node2D:
	if host != null and host.has_method("resolve_player"):
		return host.call("resolve_player") as Node2D
	return null


func _notify(message: String, success: bool) -> void:
	if host != null and host.has_method("show_toast"):
		host.call("show_toast", message, success)
