class_name ContentModeSystem extends Node

signal mode_changed(sfw_enabled: bool)

## Flip to `true` (or export with custom feature tag `sfw_build`) for an SFW-only build:
## - Forces SFW mode ON regardless of saved settings.
## - Hides all SFW/NSFW toggle buttons in the Title Screen and Options menus.
const LOCK_SFW_BUILD := false
const SFW_BUILD_FEATURE := "sfw_build"

## Gameplay mechanics and features disabled when SFW mode is active.
## Add future SFW-gated mechanic IDs here so every system checks one source of truth.
const SFW_DISABLED_FEATURES: Dictionary = {
	&"flirt": true,
}

var _sfw_enabled: bool = false
var _build_locked_sfw: bool = LOCK_SFW_BUILD
var _syncing_from_settings: bool = false


func _init() -> void:
	_build_locked_sfw = _resolve_build_locked_sfw()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_locked_sfw = _resolve_build_locked_sfw()
	_bind_game_settings()


func is_sfw() -> bool:
	return _build_locked_sfw or _sfw_enabled


func is_nsfw() -> bool:
	return not is_sfw()


func is_build_locked_sfw() -> bool:
	return _build_locked_sfw


func is_toggle_visible() -> bool:
	return not _build_locked_sfw


func get_mode_label() -> String:
	return "SFW" if is_sfw() else "NSFW"


func set_sfw_mode(enabled: bool, persist: bool = true) -> void:
	if _build_locked_sfw:
		return
	var previous_effective := is_sfw()
	_sfw_enabled = enabled
	var game_settings := _get_game_settings()
	if game_settings != null and game_settings.has_method("set_sfw_mode"):
		_syncing_from_settings = true
		game_settings.call("set_sfw_mode", _sfw_enabled, persist)
		_syncing_from_settings = false
	if is_sfw() != previous_effective:
		mode_changed.emit(is_sfw())


func toggle_sfw_mode(persist: bool = true) -> bool:
	if _build_locked_sfw:
		return true
	set_sfw_mode(not is_sfw(), persist)
	return is_sfw()


func allows_feature(feature_id: StringName) -> bool:
	if not is_sfw():
		return true
	return not bool(SFW_DISABLED_FEATURES.get(feature_id, false))


func pick(nsfw_value: Variant, sfw_value: Variant) -> Variant:
	return sfw_value if is_sfw() else nsfw_value


func pick_resource(nsfw_resource: Resource, sfw_resource: Resource) -> Resource:
	if is_sfw() and sfw_resource != null:
		return sfw_resource
	return nsfw_resource


func pick_texture(nsfw_texture: Texture2D, sfw_texture: Texture2D) -> Texture2D:
	if is_sfw() and sfw_texture != null:
		return sfw_texture
	return nsfw_texture


func pick_text(nsfw_text: String, sfw_text: String) -> String:
	if is_sfw() and not sfw_text.is_empty():
		return sfw_text
	return nsfw_text


## Runtime helper for tests to verify SFW-locked build behavior without modifying LOCK_SFW_BUILD.
func set_build_lock_sfw(locked: bool) -> void:
	var previous_effective := is_sfw()
	var previous_lock := _build_locked_sfw
	_build_locked_sfw = locked
	if is_sfw() != previous_effective or _build_locked_sfw != previous_lock:
		mode_changed.emit(is_sfw())


func reset_build_lock() -> void:
	set_build_lock_sfw(_resolve_build_locked_sfw())


static func _resolve_build_locked_sfw() -> bool:
	return LOCK_SFW_BUILD or OS.has_feature(SFW_BUILD_FEATURE)


func _bind_game_settings() -> void:
	var game_settings := _get_game_settings()
	if game_settings == null:
		return
	if game_settings.has_method("is_sfw_mode"):
		_sfw_enabled = bool(game_settings.call("is_sfw_mode"))
	if game_settings.has_signal(&"sfw_mode_changed"):
		var callback := Callable(self, "_on_game_settings_sfw_mode_changed")
		if not game_settings.is_connected(&"sfw_mode_changed", callback):
			game_settings.connect(&"sfw_mode_changed", callback)


func _on_game_settings_sfw_mode_changed(enabled: bool) -> void:
	if _syncing_from_settings:
		return
	var previous_effective := is_sfw()
	_sfw_enabled = enabled
	if is_sfw() != previous_effective:
		mode_changed.emit(is_sfw())


func _get_game_settings() -> Node:
	return get_node_or_null("/root/GameSettings")
