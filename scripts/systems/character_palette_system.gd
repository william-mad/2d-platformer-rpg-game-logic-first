class_name CharacterPaletteManager
extends Node

## Lightweight autoload managing data-driven CharacterPaletteProfiles, active
## custom palettes & consistent/player-controlled shadow settings per character,
## live signal broadcasts to CharacterPaletteControllers, and persistence
## through both GameSettings and SaveSystem.

signal palette_changed(character_id: StringName, state: Dictionary)
signal palettes_restored()

const GAME_SETTINGS_PATH := "/root/GameSettings"

var _profiles: Dictionary = {}
var _character_order: Array[StringName] = []
var _states: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_initialized()
	_load_from_game_settings()


func _exit_tree() -> void:
	_profiles.clear()
	_states.clear()
	_character_order.clear()


func _ensure_initialized() -> void:
	if not _profiles.is_empty():
		return
	_character_order = CharacterPaletteProfile.get_builtin_character_order()
	_profiles = CharacterPaletteProfile.build_builtin_profiles()
	for char_id: StringName in _character_order:
		var profile := _profiles.get(char_id) as CharacterPaletteProfile
		if profile != null:
			_states[char_id] = profile.build_default_state()


func get_character_ids() -> Array[StringName]:
	_ensure_initialized()
	return _character_order.duplicate()


func get_profile(character_id: StringName) -> CharacterPaletteProfile:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	return _profiles.get(key) as CharacterPaletteProfile


func get_character_state(character_id: StringName) -> Dictionary:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	if not _states.has(key):
		var profile := get_profile(key)
		return profile.build_default_state() if profile != null else {}
	return (_states[key] as Dictionary).duplicate(true)


func get_shadow_state(character_id: StringName) -> Dictionary:
	var state := get_character_state(character_id)
	var raw_shadow = state.get("shadow", {})
	return CharacterPaletteProfile.normalize_shadow_state(
		raw_shadow if raw_shadow is Dictionary else {}
	)


func is_character_customized(character_id: StringName) -> bool:
	var state := get_character_state(character_id)
	var zones: Dictionary = state.get("zones", {})
	if _has_any_modified_zone(zones):
		return true
	var raw_shadow = state.get("shadow", {})
	if raw_shadow is Dictionary and CharacterPaletteProfile.is_shadow_state_modified(raw_shadow as Dictionary):
		return true
	return false


func get_active_preset_id(character_id: StringName) -> StringName:
	var state := get_character_state(character_id)
	return StringName(String(state.get("preset_id", "default")))


func apply_preset(
	character_id: StringName,
	preset_id: StringName,
	persist: bool = true
) -> bool:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	var profile := get_profile(key)
	if profile == null:
		return false
	if profile.get_preset_by_id(preset_id).is_empty():
		return false
	_states[key] = profile.build_preset_state(preset_id)
	if persist:
		_save_to_game_settings()
	palette_changed.emit(key, get_character_state(key))
	return true


func set_zone_hsv(
	character_id: StringName,
	zone_id: StringName,
	hue: float,
	saturation: float,
	brightness: float,
	persist: bool = true
) -> bool:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	var profile := get_profile(key)
	if profile == null or profile.get_zone_index(zone_id) < 0:
		return false
	var state := get_character_state(key)
	var zones: Dictionary = state.get("zones", {})
	var zone_key := String(zone_id)
	var current: Dictionary = zones.get(zone_key, CharacterPaletteProfile.make_default_zone_state())
	var current_target: Color = current.get("target_color", Color(0.0, 0.0, 0.0, 0.0)) as Color
	var h := clampf(hue, -0.5, 0.5)
	var s := clampf(saturation, -1.0, 1.0)
	var v := clampf(brightness, -1.0, 1.0)
	if int(current.get("mode", CharacterPaletteProfile.MODE_OFF)) == CharacterPaletteProfile.MODE_TARGET_RECOLOR and current_target.a > 0.001:
		zones[zone_key] = CharacterPaletteProfile.make_target_zone_state(current_target, current_target.a, h, s, v)
	else:
		zones[zone_key] = CharacterPaletteProfile.make_hsv_zone_state(h, s, v)
	state["zones"] = zones
	state["preset_id"] = "custom" if _is_state_modified(state) else "default"
	_states[key] = state
	if persist:
		_save_to_game_settings()
	palette_changed.emit(key, get_character_state(key))
	return true


func set_zone_target_color(
	character_id: StringName,
	zone_id: StringName,
	color: Color,
	strength: float = 1.0,
	persist: bool = true
) -> bool:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	var profile := get_profile(key)
	if profile == null or profile.get_zone_index(zone_id) < 0:
		return false
	var state := get_character_state(key)
	var zones: Dictionary = state.get("zones", {})
	zones[String(zone_id)] = CharacterPaletteProfile.make_target_zone_state(color, strength)
	state["zones"] = zones
	state["preset_id"] = "custom" if _is_state_modified(state) else "default"
	_states[key] = state
	if persist:
		_save_to_game_settings()
	palette_changed.emit(key, get_character_state(key))
	return true


func set_shadow_mode(
	character_id: StringName,
	mode: int,
	persist: bool = true
) -> bool:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	var profile := get_profile(key)
	if profile == null:
		return false
	var state := get_character_state(key)
	var shadow := CharacterPaletteProfile.normalize_shadow_state(
		state.get("shadow", {}) as Dictionary if state.get("shadow", {}) is Dictionary else {}
	)
	shadow["mode"] = clampi(mode, CharacterPaletteProfile.SHADOW_MODE_OFF, CharacterPaletteProfile.SHADOW_MODE_CUSTOM)
	state["shadow"] = shadow
	state["preset_id"] = "custom" if _is_state_modified(state) else "default"
	_states[key] = state
	if persist:
		_save_to_game_settings()
	palette_changed.emit(key, get_character_state(key))
	return true


func set_shadow_color(
	character_id: StringName,
	color: Color,
	switch_to_custom: bool = true,
	persist: bool = true
) -> bool:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	var profile := get_profile(key)
	if profile == null:
		return false
	var state := get_character_state(key)
	var shadow := CharacterPaletteProfile.normalize_shadow_state(
		state.get("shadow", {}) as Dictionary if state.get("shadow", {}) is Dictionary else {}
	)
	shadow["color"] = Color(color.r, color.g, color.b, 1.0)
	shadow["hue"] = 0.0
	shadow["saturation"] = 0.0
	if switch_to_custom:
		shadow["mode"] = CharacterPaletteProfile.SHADOW_MODE_CUSTOM
	state["shadow"] = shadow
	state["preset_id"] = "custom" if _is_state_modified(state) else "default"
	_states[key] = state
	if persist:
		_save_to_game_settings()
	palette_changed.emit(key, get_character_state(key))
	return true


func set_shadow_tuning(
	character_id: StringName,
	hue: float,
	saturation: float,
	strength: float,
	persist: bool = true
) -> bool:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	var profile := get_profile(key)
	if profile == null:
		return false
	var state := get_character_state(key)
	var shadow := CharacterPaletteProfile.normalize_shadow_state(
		state.get("shadow", {}) as Dictionary if state.get("shadow", {}) is Dictionary else {}
	)
	shadow["hue"] = clampf(hue, -0.5, 0.5)
	shadow["saturation"] = clampf(saturation, -1.0, 1.0)
	shadow["strength"] = clampf(strength, 0.0, 1.0)
	state["shadow"] = shadow
	state["preset_id"] = "custom" if _is_state_modified(state) else "default"
	_states[key] = state
	if persist:
		_save_to_game_settings()
	palette_changed.emit(key, get_character_state(key))
	return true


func reset_shadow(character_id: StringName, persist: bool = true) -> void:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	var profile := get_profile(key)
	if profile == null:
		return
	var state := get_character_state(key)
	state["shadow"] = CharacterPaletteProfile.make_default_shadow_state()
	if not _is_state_modified(state):
		state["preset_id"] = "default"
	_states[key] = state
	if persist:
		_save_to_game_settings()
	palette_changed.emit(key, get_character_state(key))


func reset_character(character_id: StringName, persist: bool = true) -> void:
	_ensure_initialized()
	var key := _normalize_character_id(character_id)
	var profile := get_profile(key)
	if profile == null:
		return
	_states[key] = profile.build_default_state()
	if persist:
		_save_to_game_settings()
	palette_changed.emit(key, get_character_state(key))


func reset_all(persist: bool = true) -> void:
	_ensure_initialized()
	for char_id: StringName in _character_order:
		var profile := get_profile(char_id)
		if profile != null:
			_states[char_id] = profile.build_default_state()
	if persist:
		_save_to_game_settings()
	palettes_restored.emit()
	for char_id: StringName in _character_order:
		palette_changed.emit(char_id, get_character_state(char_id))


func get_save_data() -> Dictionary:
	_ensure_initialized()
	var characters_data: Dictionary = {}
	for char_id: StringName in _character_order:
		var state := get_character_state(char_id)
		characters_data[String(char_id)] = _serialize_character_state(state)
	return {
		"version": 2,
		"characters": characters_data,
	}


func apply_save_data(data: Dictionary) -> void:
	_ensure_initialized()
	if data.is_empty():
		reset_all(false)
		return
	var raw_characters = data.get("characters", data)
	if not (raw_characters is Dictionary):
		reset_all(false)
		return
	var chars_dict := raw_characters as Dictionary
	for char_id: StringName in _character_order:
		var profile := get_profile(char_id)
		if profile == null:
			continue
		var char_key := String(char_id)
		if chars_dict.has(char_key) and chars_dict[char_key] is Dictionary:
			_states[char_id] = _deserialize_character_state(profile, chars_dict[char_key] as Dictionary)
		else:
			_states[char_id] = profile.build_default_state()
	_save_to_game_settings()
	palettes_restored.emit()
	for char_id: StringName in _character_order:
		palette_changed.emit(char_id, get_character_state(char_id))


func _load_from_game_settings() -> void:
	var settings := get_node_or_null(GAME_SETTINGS_PATH)
	if settings == null or not settings.has_method("get_character_palettes_data"):
		return
	var raw_data: Variant = settings.call("get_character_palettes_data")
	if not (raw_data is Dictionary) or (raw_data as Dictionary).is_empty():
		return
	var chars_dict := raw_data as Dictionary
	for char_id: StringName in _character_order:
		var profile := get_profile(char_id)
		if profile == null:
			continue
		var char_key := String(char_id)
		if chars_dict.has(char_key) and chars_dict[char_key] is Dictionary:
			_states[char_id] = _deserialize_character_state(profile, chars_dict[char_key] as Dictionary)


func _save_to_game_settings() -> void:
	var settings := get_node_or_null(GAME_SETTINGS_PATH)
	if settings == null or not settings.has_method("set_character_palettes_data"):
		return
	var payload := get_save_data().get("characters", {}) as Dictionary
	settings.call("set_character_palettes_data", payload, true)


func _serialize_character_state(state: Dictionary) -> Dictionary:
	var out_zones: Dictionary = {}
	var zones: Dictionary = state.get("zones", {})
	for raw_key in zones.keys():
		var z_key := String(raw_key)
		var norm := CharacterPaletteProfile.normalize_zone_state(zones[raw_key] as Dictionary)
		var tc: Color = norm.get("target_color", Color(0.0, 0.0, 0.0, 0.0)) as Color
		out_zones[z_key] = {
			"mode": int(norm.get("mode", 0)),
			"hue": float(norm.get("hue", 0.0)),
			"saturation": float(norm.get("saturation", 0.0)),
			"brightness": float(norm.get("brightness", 0.0)),
			"target_color": tc.to_html(true) if tc.a > 0.001 else "",
		}
	var raw_shadow = state.get("shadow", {})
	var norm_shadow := CharacterPaletteProfile.normalize_shadow_state(
		raw_shadow if raw_shadow is Dictionary else {}
	)
	var scol: Color = norm_shadow.get("color", CharacterPaletteProfile.DEFAULT_SHADOW_COLOR) as Color
	return {
		"preset_id": String(state.get("preset_id", "default")),
		"zones": out_zones,
		"shadow": {
			"mode": int(norm_shadow.get("mode", CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC)),
			"color": scol.to_html(false),
			"strength": float(norm_shadow.get("strength", CharacterPaletteProfile.DEFAULT_SHADOW_STRENGTH)),
			"hue": float(norm_shadow.get("hue", 0.0)),
			"saturation": float(norm_shadow.get("saturation", 0.0)),
		},
	}


func _deserialize_character_state(profile: CharacterPaletteProfile, raw: Dictionary) -> Dictionary:
	var state := profile.build_default_state()
	state["preset_id"] = String(raw.get("preset_id", "default"))
	var raw_zones = raw.get("zones", {})
	var target_zones: Dictionary = state["zones"]
	if raw_zones is Dictionary:
		var rz := raw_zones as Dictionary
		for raw_key in rz.keys():
			var z_key := String(raw_key)
			if not target_zones.has(z_key):
				continue
			if rz[raw_key] is Dictionary:
				target_zones[z_key] = CharacterPaletteProfile.normalize_zone_state(rz[raw_key] as Dictionary)
	state["zones"] = target_zones
	var raw_shadow = raw.get("shadow", null)
	if raw_shadow is Dictionary:
		state["shadow"] = CharacterPaletteProfile.normalize_shadow_state(raw_shadow as Dictionary)
	if not _is_state_modified(state):
		state["preset_id"] = "default"
	return state


func _is_state_modified(state: Dictionary) -> bool:
	var zones: Dictionary = state.get("zones", {})
	if _has_any_modified_zone(zones):
		return true
	var raw_shadow = state.get("shadow", {})
	if raw_shadow is Dictionary and CharacterPaletteProfile.is_shadow_state_modified(raw_shadow as Dictionary):
		return true
	return false


func _has_any_modified_zone(zones: Dictionary) -> bool:
	for raw_key in zones.keys():
		var entry = zones[raw_key]
		if entry is Dictionary and CharacterPaletteProfile.is_zone_state_modified(entry as Dictionary):
			return true
	return false


func _normalize_character_id(character_id: StringName) -> StringName:
	var lower := String(character_id).strip_edges().to_lower()
	match lower:
		"", "hero", "__player__", "player":
			return &"player"
		"mom", "momnpc", "mom_npc":
			return &"mom"
		"dad", "dadnpc", "dad_npc":
			return &"dad"
		"maid", "maidnpc", "maid_npc":
			return &"maid"
		_:
			return StringName(lower)
