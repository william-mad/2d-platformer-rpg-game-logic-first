class_name GameSettingsSystem extends Node

signal master_volume_changed(linear_value: float)
signal music_volume_changed(linear_value: float)
signal ambience_volume_changed(linear_value: float)
signal sfx_volume_changed(linear_value: float)
signal fullscreen_changed(enabled: bool)
signal sfw_mode_changed(enabled: bool)
signal clean_mode_changed(enabled: bool)
signal touch_light_changed(enabled: bool)
signal input_bindings_changed(action_name: StringName)
signal character_palettes_changed()

const AUDIO_SECTION := "audio"
const DISPLAY_SECTION := "display"
const CONTENT_SECTION := "content"
const INPUT_BINDINGS_SECTION := "input_bindings"
const CHARACTER_PALETTES_SECTION := "character_palettes"
const MASTER_VOLUME_KEY := "master_volume"
const MUSIC_VOLUME_KEY := "music_volume"
const AMBIENCE_VOLUME_KEY := "ambience_volume"
const SFX_VOLUME_KEY := "sfx_volume"
const FULLSCREEN_KEY := "fullscreen"
const SFW_MODE_KEY := "sfw_mode"
const CLEAN_MODE_KEY := "clean_mode"
const TOUCH_LIGHT_KEY := "touch_light"
const SILENT_DB := -80.0
const WINDOWED_CLIENT_SIZE := Vector2i(754, 496)
const DEFAULT_JOYPAD_DEADZONE := 0.2
const JOYPAD_AXIS_CAPTURE_DEADZONE := 0.5

const REBINDABLE_ACTION_CATALOG: Array[Dictionary] = [
	{"action": &"left", "label": "Move Left", "category": "Movement"},
	{"action": &"right", "label": "Move Right", "category": "Movement"},
	{"action": &"up", "label": "Up / Enter Door", "category": "Movement"},
	{"action": &"crouch", "label": "Crouch / Down", "category": "Movement"},
	{"action": &"jump", "label": "Jump", "category": "Movement"},
	{"action": &"attack", "label": "Attack / Select", "category": "Combat & Magic"},
	{"action": &"cast_mana_clone", "label": "Mana Clone", "category": "Combat & Magic"},
	{"action": &"swap_mana_clone", "label": "Clone Swap", "category": "Combat & Magic"},
	{"action": &"use_smoke_bomb", "label": "Smoke Bomb", "category": "Combat & Magic"},
	{"action": &"cycle_magic_loadout", "label": "Cycle Magic Slot", "category": "Combat & Magic"},
	{"action": &"magic_loadout_1", "label": "Magic Slot 1", "category": "Combat & Magic"},
	{"action": &"magic_loadout_2", "label": "Magic Slot 2", "category": "Combat & Magic"},
	{"action": &"magic_loadout_3", "label": "Magic Slot 3", "category": "Combat & Magic"},
	{"action": &"magic_loadout_4", "label": "Magic Slot 4", "category": "Combat & Magic"},
	{"action": &"charm", "label": "Interact / Charm", "category": "Interaction & Rope"},
	{"action": &"attach_rope", "label": "Rope Attach / Swing", "category": "Interaction & Rope"},
	{"action": &"attach_rope_npc", "label": "Rope Pull / Tie NPC", "category": "Interaction & Rope"},
	{"action": &"inventory", "label": "Inventory", "category": "Menus"},
	{"action": &"map", "label": "Village Map", "category": "Menus"},
	{"action": &"stats", "label": "Character Stats", "category": "Menus"},
	{"action": &"pause", "label": "Pause / Menu", "category": "Menus"},
]

@export var settings_path: String = "user://game_settings.cfg"

var master_volume: float = 1.0
var music_volume: float = 1.0
var ambience_volume: float = 1.0
var sfx_volume: float = 1.0
var fullscreen: bool = false
var sfw_mode: bool = false
var clean_mode: bool = false
var touch_light: bool = true

var _default_input_events: Dictionary = {}
var _default_input_deadzones: Dictionary = {}
var _input_binding_overrides: Dictionary = {}
var _input_deadzone_overrides: Dictionary = {}
var _last_binding_change_info: Dictionary = {}
var _character_palettes_data: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	fullscreen = _window_is_fullscreen()
	_snapshot_default_input_bindings()
	load_settings()


func _exit_tree() -> void:
	_default_input_events.clear()
	_default_input_deadzones.clear()
	_input_binding_overrides.clear()
	_input_deadzone_overrides.clear()
	_character_palettes_data.clear()


func load_settings() -> void:
	_snapshot_default_input_bindings()
	var config := ConfigFile.new()
	var load_error := config.load(settings_path)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_warning("Could not read game settings: %s" % error_string(load_error))

	master_volume = clampf(
		float(config.get_value(AUDIO_SECTION, MASTER_VOLUME_KEY, master_volume)),
		0.0,
		1.0
	)
	music_volume = clampf(
		float(config.get_value(AUDIO_SECTION, MUSIC_VOLUME_KEY, music_volume)),
		0.0,
		1.0
	)
	ambience_volume = clampf(
		float(config.get_value(AUDIO_SECTION, AMBIENCE_VOLUME_KEY, ambience_volume)),
		0.0,
		1.0
	)
	sfx_volume = clampf(
		float(config.get_value(AUDIO_SECTION, SFX_VOLUME_KEY, sfx_volume)),
		0.0,
		1.0
	)
	fullscreen = bool(config.get_value(
		DISPLAY_SECTION,
		FULLSCREEN_KEY,
		fullscreen
	))
	sfw_mode = bool(config.get_value(
		CONTENT_SECTION,
		SFW_MODE_KEY,
		sfw_mode
	))
	clean_mode = bool(config.get_value(
		DISPLAY_SECTION,
		CLEAN_MODE_KEY,
		clean_mode
	))
	touch_light = bool(config.get_value(
		DISPLAY_SECTION,
		TOUCH_LIGHT_KEY,
		touch_light
	))
	_load_input_bindings(config)
	_load_character_palettes(config)
	_apply_all_audio_volumes()
	_apply_fullscreen()


func save_settings() -> bool:
	var config := ConfigFile.new()
	config.set_value(AUDIO_SECTION, MASTER_VOLUME_KEY, master_volume)
	config.set_value(AUDIO_SECTION, MUSIC_VOLUME_KEY, music_volume)
	config.set_value(AUDIO_SECTION, AMBIENCE_VOLUME_KEY, ambience_volume)
	config.set_value(AUDIO_SECTION, SFX_VOLUME_KEY, sfx_volume)
	config.set_value(DISPLAY_SECTION, FULLSCREEN_KEY, fullscreen)
	config.set_value(CONTENT_SECTION, SFW_MODE_KEY, sfw_mode)
	config.set_value(DISPLAY_SECTION, CLEAN_MODE_KEY, clean_mode)
	config.set_value(DISPLAY_SECTION, TOUCH_LIGHT_KEY, touch_light)
	for action_name: StringName in get_rebindable_actions():
		if not _input_binding_overrides.has(action_name):
			continue
		var override_event := _input_binding_overrides[action_name] as InputEvent
		if override_event == null:
			continue
		var deadzone := float(_input_deadzone_overrides.get(
			action_name,
			InputMap.action_get_deadzone(action_name) if InputMap.has_action(action_name) else DEFAULT_JOYPAD_DEADZONE
		))
		var serialized := _serialize_input_event(override_event, deadzone)
		if not serialized.is_empty():
			config.set_value(INPUT_BINDINGS_SECTION, String(action_name), serialized)
	for raw_char_id in _character_palettes_data.keys():
		var char_key := String(raw_char_id)
		var char_payload = _character_palettes_data[raw_char_id]
		if char_payload is Dictionary and not (char_payload as Dictionary).is_empty():
			config.set_value(CHARACTER_PALETTES_SECTION, char_key, JSON.stringify(char_payload))
	var save_error := config.save(settings_path)
	if save_error != OK:
		push_warning("Could not save game settings: %s" % error_string(save_error))
		return false
	return true


func get_rebindable_actions() -> Array[StringName]:
	var result: Array[StringName] = []
	for entry: Dictionary in REBINDABLE_ACTION_CATALOG:
		var action_name := StringName(entry["action"])
		if InputMap.has_action(action_name):
			result.append(action_name)
	return result


func get_rebindable_action_catalog() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in REBINDABLE_ACTION_CATALOG:
		var action_name := StringName(entry["action"])
		if InputMap.has_action(action_name):
			result.append(entry.duplicate(true))
	return result


func get_action_display_name(action_name: StringName) -> String:
	for entry: Dictionary in REBINDABLE_ACTION_CATALOG:
		if StringName(entry["action"]) == action_name:
			return String(entry["label"])
	return String(action_name).replace("_", " ").capitalize()


func get_action_binding(action_name: StringName) -> InputEvent:
	if action_name == &"" or not InputMap.has_action(action_name):
		return null
	var events: Array[InputEvent] = InputMap.action_get_events(action_name)
	if events.is_empty():
		return null
	return events[0]


func get_default_action_binding(action_name: StringName) -> InputEvent:
	_snapshot_default_input_bindings()
	var defaults: Array = _default_input_events.get(action_name, [])
	if defaults.is_empty():
		return null
	return (defaults[0] as InputEvent).duplicate(true) as InputEvent


func get_default_action_events(action_name: StringName) -> Array[InputEvent]:
	_snapshot_default_input_bindings()
	var result: Array[InputEvent] = []
	var defaults: Array = _default_input_events.get(action_name, [])
	for ev in defaults:
		if ev is InputEvent:
			result.append((ev as InputEvent).duplicate(true) as InputEvent)
	return result


func get_default_action_deadzone(action_name: StringName) -> float:
	_snapshot_default_input_bindings()
	return float(_default_input_deadzones.get(action_name, DEFAULT_JOYPAD_DEADZONE))


func is_action_binding_modified(action_name: StringName) -> bool:
	_snapshot_default_input_bindings()
	if not _is_rebindable_action(action_name) or not InputMap.has_action(action_name):
		return false
	if _input_binding_overrides.has(action_name):
		var default_primary := get_default_action_binding(action_name)
		var current_primary := get_action_binding(action_name)
		return not _events_equal(current_primary, default_primary)
	var default_events: Array = _default_input_events.get(action_name, [])
	var current_events: Array[InputEvent] = InputMap.action_get_events(action_name)
	return not _event_lists_equal(current_events, default_events)


func has_any_modified_input_bindings() -> bool:
	for action_name: StringName in get_rebindable_actions():
		if is_action_binding_modified(action_name):
			return true
	return false


func get_last_binding_change_info() -> Dictionary:
	return _last_binding_change_info.duplicate(true)


func set_action_binding(
	action_name: StringName,
	event: InputEvent,
	persist: bool = true
) -> bool:
	_snapshot_default_input_bindings()
	if not _is_rebindable_action(action_name) or not InputMap.has_action(action_name):
		_last_binding_change_info = {
			"ok": false,
			"action": action_name,
			"message": "Action cannot be rebound.",
		}
		return false

	var normalized := _normalize_bindable_event(event)
	if normalized == null:
		_last_binding_change_info = {
			"ok": false,
			"action": action_name,
			"message": "Unsupported input event.",
		}
		return false

	if _is_escape_event(normalized) and action_name != &"pause":
		_last_binding_change_info = {
			"ok": false,
			"action": action_name,
			"message": "Esc is reserved to cancel and open menus.",
		}
		return false

	var current_event := get_action_binding(action_name)
	if _events_equal(current_event, normalized):
		_last_binding_change_info = {
			"ok": true,
			"action": action_name,
			"changed": false,
			"event_label": format_event_label(normalized),
			"swapped_action": &"",
			"message": "%s is already bound to %s." % [
				get_action_display_name(action_name),
				format_event_label(normalized),
			],
		}
		if persist:
			save_settings()
		return true

	var conflicting_action := _find_conflicting_action(action_name, normalized)
	var previous_event: InputEvent = current_event.duplicate(true) as InputEvent if current_event != null else null
	var previous_deadzone := InputMap.action_get_deadzone(action_name)

	if conflicting_action != &"":
		if previous_event == null or (_is_escape_event(previous_event) and conflicting_action != &"pause"):
			_last_binding_change_info = {
				"ok": false,
				"action": action_name,
				"conflicting_action": conflicting_action,
				"message": "%s is already bound to %s. Rebind %s first or pick another input." % [
					format_event_label(normalized),
					get_action_display_name(conflicting_action),
					get_action_display_name(conflicting_action),
				],
			}
			return false

		var target_deadzone := _resolve_event_deadzone(normalized, action_name)
		_apply_single_or_default_binding(action_name, normalized, target_deadzone)
		_apply_single_or_default_binding(conflicting_action, previous_event, previous_deadzone)

		_last_binding_change_info = {
			"ok": true,
			"action": action_name,
			"changed": true,
			"event_label": format_event_label(normalized),
			"swapped_action": conflicting_action,
			"swapped_event_label": format_event_label(previous_event),
			"message": "Bound %s to %s (swapped %s to %s)" % [
				get_action_display_name(action_name),
				format_event_label(normalized),
				get_action_display_name(conflicting_action),
				format_event_label(previous_event),
			],
		}
		input_bindings_changed.emit(action_name)
		input_bindings_changed.emit(conflicting_action)
	else:
		var target_deadzone := _resolve_event_deadzone(normalized, action_name)
		_apply_single_or_default_binding(action_name, normalized, target_deadzone)
		_last_binding_change_info = {
			"ok": true,
			"action": action_name,
			"changed": true,
			"event_label": format_event_label(normalized),
			"swapped_action": &"",
			"message": "Bound %s to %s" % [
				get_action_display_name(action_name),
				format_event_label(normalized),
			],
		}
		input_bindings_changed.emit(action_name)

	if persist:
		save_settings()
	return true


func reset_action_binding(action_name: StringName, persist: bool = true) -> bool:
	_snapshot_default_input_bindings()
	if not _is_rebindable_action(action_name) or not InputMap.has_action(action_name):
		return false
	if not _default_input_events.has(action_name):
		return false
	if not is_action_binding_modified(action_name):
		_last_binding_change_info = {
			"ok": true,
			"action": action_name,
			"changed": false,
			"swapped_action": &"",
			"message": "%s is already at default." % get_action_display_name(action_name),
		}
		return true

	var previous_event := get_action_binding(action_name)
	var previous_copy: InputEvent = previous_event.duplicate(true) as InputEvent if previous_event != null else null
	var previous_deadzone := InputMap.action_get_deadzone(action_name)
	var default_primary := get_default_action_binding(action_name)
	var conflicting_action := _find_conflicting_action(action_name, default_primary) if default_primary != null else &""

	_restore_action_to_defaults(action_name)

	if conflicting_action != &"":
		if previous_copy != null and not (_is_escape_event(previous_copy) and conflicting_action != &"pause"):
			_apply_single_or_default_binding(conflicting_action, previous_copy, previous_deadzone)
		else:
			_restore_action_to_defaults(conflicting_action)
		_last_binding_change_info = {
			"ok": true,
			"action": action_name,
			"changed": true,
			"event_label": format_event_label(get_action_binding(action_name)),
			"swapped_action": conflicting_action,
			"swapped_event_label": format_event_label(get_action_binding(conflicting_action)),
			"message": "Reset %s to %s (updated %s to %s)" % [
				get_action_display_name(action_name),
				format_event_label(get_action_binding(action_name)),
				get_action_display_name(conflicting_action),
				format_event_label(get_action_binding(conflicting_action)),
			],
		}
		input_bindings_changed.emit(action_name)
		input_bindings_changed.emit(conflicting_action)
	else:
		_last_binding_change_info = {
			"ok": true,
			"action": action_name,
			"changed": true,
			"event_label": format_event_label(get_action_binding(action_name)),
			"swapped_action": &"",
			"message": "Reset %s to %s" % [
				get_action_display_name(action_name),
				format_event_label(get_action_binding(action_name)),
			],
		}
		input_bindings_changed.emit(action_name)

	if persist:
		save_settings()
	return true


func reset_all_input_bindings(persist: bool = true) -> void:
	_snapshot_default_input_bindings()
	var changed_actions: Array[StringName] = []
	for action_name: StringName in get_rebindable_actions():
		var was_modified := is_action_binding_modified(action_name)
		_restore_action_to_defaults(action_name)
		if was_modified:
			changed_actions.append(action_name)
	_input_binding_overrides.clear()
	_input_deadzone_overrides.clear()
	_character_palettes_data.clear()
	_last_binding_change_info = {
		"ok": true,
		"action": &"",
		"changed": not changed_actions.is_empty(),
		"swapped_action": &"",
		"message": "All controls reset to defaults.",
	}
	for action_name: StringName in changed_actions:
		input_bindings_changed.emit(action_name)
	if persist:
		save_settings()


func format_event_label(event: InputEvent) -> String:
	return format_event_label_static(event)


func format_event_short_label(event: InputEvent) -> String:
	return format_event_short_label_static(event)


static func format_event_label_static(event: InputEvent) -> String:
	if event == null:
		return "Unbound"
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		var code: Key = _extract_keycode(key_ev)
		var base := _format_keycode_name(code)
		if base.is_empty():
			return "Key"
		var parts: Array[String] = []
		if key_ev.ctrl_pressed and code != KEY_CTRL:
			parts.append("Ctrl")
		if key_ev.alt_pressed and code != KEY_ALT:
			parts.append("Alt")
		if key_ev.shift_pressed and code != KEY_SHIFT:
			parts.append("Shift")
		if key_ev.meta_pressed and code != KEY_META:
			parts.append("Meta")
		parts.append(base)
		return "+".join(PackedStringArray(parts))
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				return "LMB"
			MOUSE_BUTTON_RIGHT:
				return "RMB"
			MOUSE_BUTTON_MIDDLE:
				return "MMB"
			MOUSE_BUTTON_XBUTTON1:
				return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2:
				return "Mouse 5"
			MOUSE_BUTTON_WHEEL_UP:
				return "Wheel Up"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "Wheel Down"
			_:
				return "Mouse %d" % int(mb.button_index)
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		match jb.button_index:
			JOY_BUTTON_A:
				return "A"
			JOY_BUTTON_B:
				return "B"
			JOY_BUTTON_X:
				return "X"
			JOY_BUTTON_Y:
				return "Y"
			JOY_BUTTON_BACK:
				return "Back"
			JOY_BUTTON_GUIDE:
				return "Guide"
			JOY_BUTTON_START:
				return "Start"
			JOY_BUTTON_LEFT_STICK:
				return "L3"
			JOY_BUTTON_RIGHT_STICK:
				return "R3"
			JOY_BUTTON_LEFT_SHOULDER:
				return "LB"
			JOY_BUTTON_RIGHT_SHOULDER:
				return "RB"
			JOY_BUTTON_DPAD_UP:
				return "D-Up"
			JOY_BUTTON_DPAD_DOWN:
				return "D-Down"
			JOY_BUTTON_DPAD_LEFT:
				return "D-Left"
			JOY_BUTTON_DPAD_RIGHT:
				return "D-Right"
			_:
				return "Pad %d" % int(jb.button_index)
	if event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		var positive := jm.axis_value >= 0.0
		match jm.axis:
			JOY_AXIS_LEFT_X:
				return "LS Right" if positive else "LS Left"
			JOY_AXIS_LEFT_Y:
				return "LS Down" if positive else "LS Up"
			JOY_AXIS_RIGHT_X:
				return "RS Right" if positive else "RS Left"
			JOY_AXIS_RIGHT_Y:
				return "RS Down" if positive else "RS Up"
			JOY_AXIS_TRIGGER_LEFT:
				return "LT"
			JOY_AXIS_TRIGGER_RIGHT:
				return "RT"
			_:
				return "Axis %d%s" % [int(jm.axis), "+" if positive else "-"]
	return event.as_text()


static func format_event_short_label_static(event: InputEvent) -> String:
	if event == null:
		return "?"
	if event is InputEventKey:
		var code: Key = _extract_keycode(event as InputEventKey)
		match code:
			KEY_LEFT:
				return "←"
			KEY_RIGHT:
				return "→"
			KEY_UP:
				return "↑"
			KEY_DOWN:
				return "↓"
			KEY_SPACE:
				return "SPC"
			KEY_ENTER, KEY_KP_ENTER:
				return "ENT"
			KEY_ESCAPE:
				return "ESC"
			KEY_BACKSPACE:
				return "BSP"
			KEY_TAB:
				return "TAB"
			KEY_SHIFT:
				return "SHF"
			KEY_CTRL:
				return "CTL"
			KEY_ALT:
				return "ALT"
			_:
				var label := _format_keycode_name(code).to_upper()
				if label.begins_with("NUM "):
					return "N" + label.substr(4, 2)
				return label.substr(0, 4) if label.length() > 4 else label
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				return "LMB"
			MOUSE_BUTTON_RIGHT:
				return "RMB"
			MOUSE_BUTTON_MIDDLE:
				return "MMB"
			MOUSE_BUTTON_XBUTTON1:
				return "M4"
			MOUSE_BUTTON_XBUTTON2:
				return "M5"
			_:
				return "M%d" % int(mb.button_index)
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		match jb.button_index:
			JOY_BUTTON_A:
				return "A"
			JOY_BUTTON_B:
				return "B"
			JOY_BUTTON_X:
				return "X"
			JOY_BUTTON_Y:
				return "Y"
			JOY_BUTTON_LEFT_SHOULDER:
				return "LB"
			JOY_BUTTON_RIGHT_SHOULDER:
				return "RB"
			JOY_BUTTON_START:
				return "ST"
			JOY_BUTTON_BACK:
				return "BK"
			JOY_BUTTON_LEFT_STICK:
				return "L3"
			JOY_BUTTON_RIGHT_STICK:
				return "R3"
			JOY_BUTTON_DPAD_UP:
				return "D↑"
			JOY_BUTTON_DPAD_DOWN:
				return "D↓"
			JOY_BUTTON_DPAD_LEFT:
				return "D←"
			JOY_BUTTON_DPAD_RIGHT:
				return "D→"
			_:
				return "P%d" % int(jb.button_index)
	if event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		var positive := jm.axis_value >= 0.0
		match jm.axis:
			JOY_AXIS_LEFT_X:
				return "LS→" if positive else "LS←"
			JOY_AXIS_LEFT_Y:
				return "LS↓" if positive else "LS↑"
			JOY_AXIS_RIGHT_X:
				return "RS→" if positive else "RS←"
			JOY_AXIS_RIGHT_Y:
				return "RS↓" if positive else "RS↑"
			JOY_AXIS_TRIGGER_LEFT:
				return "LT"
			JOY_AXIS_TRIGGER_RIGHT:
				return "RT"
			_:
				return "AX%d" % int(jm.axis)
	var fallback := format_event_label_static(event).to_upper()
	return fallback.substr(0, 4) if fallback.length() > 4 else fallback


func _snapshot_default_input_bindings() -> void:
	if not _default_input_events.is_empty():
		return
	var autoload := get_node_or_null("/root/GameSettings")
	if autoload != null and autoload != self and autoload.has_method("get_default_action_events"):
		for entry: Dictionary in REBINDABLE_ACTION_CATALOG:
			var action_name := StringName(entry["action"])
			if not InputMap.has_action(action_name):
				continue
			var default_list: Variant = autoload.call("get_default_action_events", action_name)
			if default_list is Array and not (default_list as Array).is_empty():
				var cloned_list: Array[InputEvent] = []
				for ev in default_list:
					if ev is InputEvent:
						cloned_list.append((ev as InputEvent).duplicate(true) as InputEvent)
				_default_input_events[action_name] = cloned_list
				if autoload.has_method("get_default_action_deadzone"):
					_default_input_deadzones[action_name] = float(
						autoload.call("get_default_action_deadzone", action_name)
					)
				else:
					_default_input_deadzones[action_name] = DEFAULT_JOYPAD_DEADZONE
		if not _default_input_events.is_empty():
			return

	for entry: Dictionary in REBINDABLE_ACTION_CATALOG:
		var action_name := StringName(entry["action"])
		if not InputMap.has_action(action_name):
			continue
		var cloned: Array[InputEvent] = []
		var dz := InputMap.action_get_deadzone(action_name)
		var setting_key := "input/" + String(action_name)
		if ProjectSettings.has_setting(setting_key):
			var cfg_val: Variant = ProjectSettings.get_setting(setting_key)
			if cfg_val is Dictionary:
				var cfg_dict := cfg_val as Dictionary
				dz = float(cfg_dict.get("deadzone", dz))
				var raw_events: Variant = cfg_dict.get("events", [])
				if raw_events is Array:
					for ev in raw_events:
						if ev is InputEvent:
							cloned.append((ev as InputEvent).duplicate(true) as InputEvent)
		if cloned.is_empty():
			for ev: InputEvent in InputMap.action_get_events(action_name):
				cloned.append(ev.duplicate(true) as InputEvent)
		_default_input_events[action_name] = cloned
		_default_input_deadzones[action_name] = dz


func _load_input_bindings(config: ConfigFile) -> void:
	var rebindable := get_rebindable_actions()
	var before_events: Dictionary = {}
	for action_name: StringName in rebindable:
		var existing: Array[InputEvent] = []
		for ev: InputEvent in InputMap.action_get_events(action_name):
			existing.append(ev.duplicate(true) as InputEvent)
		before_events[action_name] = existing
		_restore_action_to_defaults(action_name)

	_input_binding_overrides.clear()
	_input_deadzone_overrides.clear()
	_character_palettes_data.clear()

	if config.has_section(INPUT_BINDINGS_SECTION):
		for action_name: StringName in rebindable:
			var key := String(action_name)
			if not config.has_section_key(INPUT_BINDINGS_SECTION, key):
				continue
			var raw: Variant = config.get_value(INPUT_BINDINGS_SECTION, key, null)
			var parsed := _deserialize_input_event(raw)
			if parsed.is_empty():
				continue
			var loaded_event := parsed.get("event", null) as InputEvent
			var normalized := _normalize_bindable_event(loaded_event)
			if normalized == null:
				continue
			if _is_escape_event(normalized) and action_name != &"pause":
				continue
			var deadzone := float(parsed.get("deadzone", _resolve_event_deadzone(normalized, action_name)))
			_apply_single_or_default_binding(action_name, normalized, deadzone)

	for action_name: StringName in rebindable:
		var prev_list: Array = before_events.get(action_name, [])
		var next_list: Array[InputEvent] = InputMap.action_get_events(action_name)
		if not _event_lists_equal(prev_list, next_list):
			input_bindings_changed.emit(action_name)


func _restore_action_to_defaults(action_name: StringName) -> void:
	if not InputMap.has_action(action_name):
		return
	InputMap.action_erase_events(action_name)
	var default_events: Array = _default_input_events.get(action_name, [])
	for ev in default_events:
		if ev is InputEvent:
			InputMap.action_add_event(action_name, (ev as InputEvent).duplicate(true) as InputEvent)
	var default_deadzone := float(_default_input_deadzones.get(action_name, DEFAULT_JOYPAD_DEADZONE))
	InputMap.action_set_deadzone(action_name, default_deadzone)
	_input_binding_overrides.erase(action_name)
	_input_deadzone_overrides.erase(action_name)


func _apply_single_or_default_binding(
	action_name: StringName,
	event: InputEvent,
	deadzone: float
) -> void:
	var default_primary := get_default_action_binding(action_name)
	if default_primary != null and _events_equal(event, default_primary):
		_restore_action_to_defaults(action_name)
		return
	InputMap.action_erase_events(action_name)
	var copy := event.duplicate(true) as InputEvent
	InputMap.action_add_event(action_name, copy)
	var clamped_deadzone := clampf(deadzone, 0.05, 0.95)
	InputMap.action_set_deadzone(action_name, clamped_deadzone)
	_input_binding_overrides[action_name] = copy.duplicate(true) as InputEvent
	_input_deadzone_overrides[action_name] = clamped_deadzone


func _find_conflicting_action(
	target_action: StringName,
	candidate_event: InputEvent
) -> StringName:
	for other_action: StringName in get_rebindable_actions():
		if other_action == target_action:
			continue
		var other_primary := get_action_binding(other_action)
		if _events_equal(other_primary, candidate_event):
			return other_action
	return &""


func _is_rebindable_action(action_name: StringName) -> bool:
	for entry: Dictionary in REBINDABLE_ACTION_CATALOG:
		if StringName(entry["action"]) == action_name:
			return true
	return false


func _resolve_event_deadzone(event: InputEvent, action_name: StringName) -> float:
	if event is InputEventJoypadMotion:
		return JOYPAD_AXIS_CAPTURE_DEADZONE
	return float(_default_input_deadzones.get(action_name, DEFAULT_JOYPAD_DEADZONE))


func _normalize_bindable_event(event: InputEvent) -> InputEvent:
	if event == null:
		return null
	if event is InputEventKey:
		var src := event as InputEventKey
		var phys := src.physical_keycode
		var kc := src.keycode
		if phys == KEY_NONE and kc == KEY_NONE:
			if src.key_label != KEY_NONE:
				kc = src.key_label
			else:
				return null
		var normalized := InputEventKey.new()
		normalized.device = -1
		if phys != KEY_NONE:
			normalized.physical_keycode = phys
			normalized.keycode = KEY_NONE
		else:
			normalized.keycode = kc
			normalized.physical_keycode = KEY_NONE
		normalized.pressed = false
		normalized.echo = false
		return normalized
	if event is InputEventMouseButton:
		var src_mb := event as InputEventMouseButton
		if int(src_mb.button_index) <= 0:
			return null
		var normalized_mb := InputEventMouseButton.new()
		normalized_mb.device = -1
		normalized_mb.button_index = src_mb.button_index
		normalized_mb.pressed = false
		return normalized_mb
	if event is InputEventJoypadButton:
		var src_jb := event as InputEventJoypadButton
		if int(src_jb.button_index) < 0:
			return null
		var normalized_jb := InputEventJoypadButton.new()
		normalized_jb.device = -1
		normalized_jb.button_index = src_jb.button_index
		normalized_jb.pressed = false
		return normalized_jb
	if event is InputEventJoypadMotion:
		var src_jm := event as InputEventJoypadMotion
		if is_zero_approx(src_jm.axis_value):
			return null
		var normalized_jm := InputEventJoypadMotion.new()
		normalized_jm.device = -1
		normalized_jm.axis = src_jm.axis
		normalized_jm.axis_value = 1.0 if src_jm.axis_value > 0.0 else -1.0
		return normalized_jm
	return null


func _serialize_input_event(event: InputEvent, deadzone: float) -> Dictionary:
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		return {
			"type": "key",
			"physical_keycode": int(key_ev.physical_keycode),
			"keycode": int(key_ev.keycode),
			"shift_pressed": key_ev.shift_pressed,
			"ctrl_pressed": key_ev.ctrl_pressed,
			"alt_pressed": key_ev.alt_pressed,
			"meta_pressed": key_ev.meta_pressed,
		}
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return {
			"type": "mouse_button",
			"button_index": int(mb.button_index),
		}
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		return {
			"type": "joypad_button",
			"button_index": int(jb.button_index),
		}
	if event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		return {
			"type": "joypad_motion",
			"axis": int(jm.axis),
			"axis_value": 1.0 if jm.axis_value >= 0.0 else -1.0,
			"deadzone": clampf(deadzone, 0.05, 0.95),
		}
	return {}


func _deserialize_input_event(raw: Variant) -> Dictionary:
	var data: Dictionary = {}
	if raw is Dictionary:
		data = raw as Dictionary
	elif raw is Array and not (raw as Array).is_empty() and (raw as Array)[0] is Dictionary:
		data = (raw as Array)[0] as Dictionary
	else:
		return {}

	var kind := String(data.get("type", ""))
	match kind:
		"key":
			var key_ev := InputEventKey.new()
			key_ev.device = -1
			key_ev.physical_keycode = int(data.get("physical_keycode", 0)) as Key
			key_ev.keycode = int(data.get("keycode", 0)) as Key
			key_ev.shift_pressed = bool(data.get("shift_pressed", false))
			key_ev.ctrl_pressed = bool(data.get("ctrl_pressed", false))
			key_ev.alt_pressed = bool(data.get("alt_pressed", false))
			key_ev.meta_pressed = bool(data.get("meta_pressed", false))
			if key_ev.physical_keycode == KEY_NONE and key_ev.keycode == KEY_NONE:
				return {}
			return {"event": key_ev, "deadzone": DEFAULT_JOYPAD_DEADZONE}
		"mouse_button":
			var idx := int(data.get("button_index", 0))
			if idx <= 0:
				return {}
			var mb := InputEventMouseButton.new()
			mb.device = -1
			mb.button_index = idx as MouseButton
			return {"event": mb, "deadzone": DEFAULT_JOYPAD_DEADZONE}
		"joypad_button":
			var btn_idx := int(data.get("button_index", -1))
			if btn_idx < 0:
				return {}
			var jb := InputEventJoypadButton.new()
			jb.device = -1
			jb.button_index = btn_idx as JoyButton
			return {"event": jb, "deadzone": DEFAULT_JOYPAD_DEADZONE}
		"joypad_motion":
			var axis_idx := int(data.get("axis", -1))
			var axis_val := float(data.get("axis_value", 0.0))
			if axis_idx < 0 or is_zero_approx(axis_val):
				return {}
			var jm := InputEventJoypadMotion.new()
			jm.device = -1
			jm.axis = axis_idx as JoyAxis
			jm.axis_value = 1.0 if axis_val > 0.0 else -1.0
			var dz := clampf(float(data.get("deadzone", JOYPAD_AXIS_CAPTURE_DEADZONE)), 0.05, 0.95)
			return {"event": jm, "deadzone": dz}
		_:
			return {}


static func _extract_keycode(key_ev: InputEventKey) -> Key:
	if key_ev == null:
		return KEY_NONE
	if key_ev.physical_keycode != KEY_NONE:
		return key_ev.physical_keycode
	if key_ev.keycode != KEY_NONE:
		return key_ev.keycode
	return key_ev.key_label


static func _is_escape_event(event: InputEvent) -> bool:
	var key_ev := event as InputEventKey
	if key_ev == null:
		return false
	return _extract_keycode(key_ev) == KEY_ESCAPE


static func _events_equal(a: InputEvent, b: InputEvent) -> bool:
	if a == null or b == null:
		return a == null and b == null
	if a is InputEventKey and b is InputEventKey:
		var ka := a as InputEventKey
		var kb := b as InputEventKey
		return (
			_extract_keycode(ka) == _extract_keycode(kb)
			and ka.shift_pressed == kb.shift_pressed
			and ka.ctrl_pressed == kb.ctrl_pressed
			and ka.alt_pressed == kb.alt_pressed
			and ka.meta_pressed == kb.meta_pressed
		)
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	if a is InputEventJoypadButton and b is InputEventJoypadButton:
		return (a as InputEventJoypadButton).button_index == (b as InputEventJoypadButton).button_index
	if a is InputEventJoypadMotion and b is InputEventJoypadMotion:
		var ma := a as InputEventJoypadMotion
		var mb := b as InputEventJoypadMotion
		return ma.axis == mb.axis and ((ma.axis_value >= 0.0) == (mb.axis_value >= 0.0))
	return false


static func _event_lists_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if not _events_equal(a[i] as InputEvent, b[i] as InputEvent):
			return false
	return true


static func _format_keycode_name(code: Key) -> String:
	match code:
		KEY_NONE:
			return ""
		KEY_LEFT:
			return "Left Arrow"
		KEY_RIGHT:
			return "Right Arrow"
		KEY_UP:
			return "Up Arrow"
		KEY_DOWN:
			return "Down Arrow"
		KEY_SPACE:
			return "Space"
		KEY_ESCAPE:
			return "Esc"
		KEY_ENTER:
			return "Enter"
		KEY_KP_ENTER:
			return "Num Enter"
		KEY_BACKSPACE:
			return "Backspace"
		KEY_TAB:
			return "Tab"
		KEY_SHIFT:
			return "Shift"
		KEY_CTRL:
			return "Ctrl"
		KEY_ALT:
			return "Alt"
		KEY_META:
			return "Meta"
		KEY_CAPSLOCK:
			return "Caps Lock"
		KEY_DELETE:
			return "Del"
		KEY_INSERT:
			return "Ins"
		KEY_PAGEUP:
			return "PgUp"
		KEY_PAGEDOWN:
			return "PgDn"
		KEY_HOME:
			return "Home"
		KEY_END:
			return "End"
		KEY_MINUS:
			return "-"
		KEY_EQUAL:
			return "="
		KEY_BRACKETLEFT:
			return "["
		KEY_BRACKETRIGHT:
			return "]"
		KEY_SEMICOLON:
			return ";"
		KEY_APOSTROPHE:
			return "'"
		KEY_COMMA:
			return ","
		KEY_PERIOD:
			return "."
		KEY_SLASH:
			return "/"
		KEY_BACKSLASH:
			return "\\"
		KEY_QUOTELEFT:
			return "`"
		KEY_KP_0:
			return "Num 0"
		KEY_KP_1:
			return "Num 1"
		KEY_KP_2:
			return "Num 2"
		KEY_KP_3:
			return "Num 3"
		KEY_KP_4:
			return "Num 4"
		KEY_KP_5:
			return "Num 5"
		KEY_KP_6:
			return "Num 6"
		KEY_KP_7:
			return "Num 7"
		KEY_KP_8:
			return "Num 8"
		KEY_KP_9:
			return "Num 9"
		KEY_KP_ADD:
			return "Num +"
		KEY_KP_SUBTRACT:
			return "Num -"
		KEY_KP_MULTIPLY:
			return "Num *"
		KEY_KP_DIVIDE:
			return "Num /"
		_:
			return OS.get_keycode_string(code)


func set_master_volume(linear_value: float, persist: bool = true) -> void:
	var next_value := clampf(linear_value, 0.0, 1.0)
	if is_equal_approx(master_volume, next_value):
		if persist:
			save_settings()
		return
	master_volume = next_value
	_apply_master_volume()
	master_volume_changed.emit(master_volume)
	if persist:
		save_settings()


func get_master_volume() -> float:
	return master_volume


func set_music_volume(linear_value: float, persist: bool = true) -> void:
	var next_value := clampf(linear_value, 0.0, 1.0)
	if is_equal_approx(music_volume, next_value):
		if persist:
			save_settings()
		return
	music_volume = next_value
	_apply_music_volume()
	music_volume_changed.emit(music_volume)
	if persist:
		save_settings()


func get_music_volume() -> float:
	return music_volume


func set_ambience_volume(linear_value: float, persist: bool = true) -> void:
	var next_value := clampf(linear_value, 0.0, 1.0)
	if is_equal_approx(ambience_volume, next_value):
		if persist:
			save_settings()
		return
	ambience_volume = next_value
	_apply_ambience_volume()
	ambience_volume_changed.emit(ambience_volume)
	if persist:
		save_settings()


func get_ambience_volume() -> float:
	return ambience_volume


func set_sfx_volume(linear_value: float, persist: bool = true) -> void:
	var next_value := clampf(linear_value, 0.0, 1.0)
	if is_equal_approx(sfx_volume, next_value):
		if persist:
			save_settings()
		return
	sfx_volume = next_value
	_apply_sfx_volume()
	sfx_volume_changed.emit(sfx_volume)
	if persist:
		save_settings()


func get_sfx_volume() -> float:
	return sfx_volume


func get_bus_volume(bus_name: StringName) -> float:
	match bus_name:
		&"Master":
			return master_volume
		&"Music":
			return music_volume
		&"Ambience":
			return ambience_volume
		&"SFX", &"UI":
			return sfx_volume
		_:
			return master_volume


func set_fullscreen(enabled: bool, persist: bool = true) -> void:
	if fullscreen == enabled:
		if persist:
			save_settings()
		return
	fullscreen = enabled
	_apply_fullscreen()
	fullscreen_changed.emit(fullscreen)
	if persist:
		save_settings()


func is_fullscreen() -> bool:
	return fullscreen


func set_sfw_mode(enabled: bool, persist: bool = true) -> void:
	if sfw_mode == enabled:
		if persist:
			save_settings()
		return
	sfw_mode = enabled
	sfw_mode_changed.emit(sfw_mode)
	if persist:
		save_settings()


func is_sfw_mode() -> bool:
	return sfw_mode


func set_clean_mode(enabled: bool, persist: bool = true) -> void:
	if clean_mode == enabled:
		if persist:
			save_settings()
		return
	clean_mode = enabled
	clean_mode_changed.emit(clean_mode)
	if persist:
		save_settings()


func is_clean_mode() -> bool:
	return clean_mode


func set_touch_light(enabled: bool, persist: bool = true) -> void:
	if touch_light == enabled:
		if persist:
			save_settings()
		return
	touch_light = enabled
	touch_light_changed.emit(touch_light)
	if persist:
		save_settings()


func is_touch_light_enabled() -> bool:
	return touch_light


func get_character_palettes_data() -> Dictionary:
	return _character_palettes_data.duplicate(true)


func set_character_palettes_data(palettes: Dictionary, persist: bool = true) -> void:
	_character_palettes_data = palettes.duplicate(true)
	character_palettes_changed.emit()
	if persist:
		save_settings()


func _load_character_palettes(config: ConfigFile) -> void:
	_character_palettes_data.clear()
	if not config.has_section(CHARACTER_PALETTES_SECTION):
		return
	for key: String in config.get_section_keys(CHARACTER_PALETTES_SECTION):
		var raw: Variant = config.get_value(CHARACTER_PALETTES_SECTION, key, "")
		if raw is Dictionary:
			_character_palettes_data[key] = (raw as Dictionary).duplicate(true)
		elif raw is String and not String(raw).is_empty():
			var json := JSON.new()
			if json.parse(String(raw)) == OK and json.data is Dictionary:
				_character_palettes_data[key] = (json.data as Dictionary).duplicate(true)


func _apply_all_audio_volumes() -> void:
	_apply_master_volume()
	_apply_music_volume()
	_apply_ambience_volume()
	_apply_sfx_volume()


func _apply_master_volume() -> void:
	_apply_bus_volume_db(&"Master", master_volume)


func _apply_music_volume() -> void:
	var duck_db := 0.0
	if get_node_or_null("/root/GameSettings") == self:
		var audio_director := get_node_or_null("/root/AudioDirector")
		if audio_director != null and audio_director.has_method("get_music_duck_db"):
			duck_db = float(audio_director.call("get_music_duck_db"))
	_apply_bus_volume_db(&"Music", music_volume, duck_db)


func _apply_ambience_volume() -> void:
	var duck_db := 0.0
	if get_node_or_null("/root/GameSettings") == self:
		var audio_director := get_node_or_null("/root/AudioDirector")
		if audio_director != null and audio_director.has_method("get_ambience_duck_db"):
			duck_db = float(audio_director.call("get_ambience_duck_db"))
	_apply_bus_volume_db(&"Ambience", ambience_volume, duck_db)


func _apply_sfx_volume() -> void:
	_apply_bus_volume_db(&"SFX", sfx_volume)
	_apply_bus_volume_db(&"UI", sfx_volume)


func _apply_bus_volume_db(
	bus_name: StringName,
	linear_value: float,
	attenuation_db: float = 0.0
) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return
	var clamped := clampf(linear_value, 0.0, 1.0)
	if clamped <= 0.0:
		AudioServer.set_bus_volume_db(bus_index, SILENT_DB)
		return
	var target_db := clampf(linear_to_db(clamped) + attenuation_db, SILENT_DB, 6.0)
	AudioServer.set_bus_volume_db(bus_index, target_db)


func _apply_fullscreen() -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	# Restore the client area after leaving fullscreen. The Windows title bar and
	# frame then sit outside the 754x496 game surface instead of consuming it.
	call_deferred("_restore_windowed_client_size")


func _restore_windowed_client_size() -> void:
	if fullscreen or DisplayServer.get_name().to_lower() == "headless":
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	DisplayServer.window_set_size(WINDOWED_CLIENT_SIZE)


func _window_is_fullscreen() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return false
	var mode := DisplayServer.window_get_mode()
	return mode in [
		DisplayServer.WINDOW_MODE_FULLSCREEN,
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
	]
