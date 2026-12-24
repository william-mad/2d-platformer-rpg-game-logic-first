class_name CleanModeSystem extends Node

signal mode_changed(clean_enabled: bool)

## Flip to `true` (or export with custom feature tag `clean_build`) for a clean build:
## - Forces Clean Visuals mode ON regardless of saved settings.
## - Hides debug graphic overlays (character state/name labels, spot boxes/labels,
##   debug HP/event feed on the clock HUD, stats overlay, traversal/talk diagnostics, dev pickups)
##   while keeping the gameplay clock visible.
## - Hides/disables the Clean Visuals toggle in the Title Screen and Pause Options menus.
const LOCK_CLEAN_BUILD := false
const CLEAN_BUILD_FEATURE := "clean_build"

var _clean_enabled: bool = false
var _build_locked_clean: bool = LOCK_CLEAN_BUILD
var _syncing_from_settings: bool = false


func _init() -> void:
	_build_locked_clean = _resolve_build_locked_clean()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_locked_clean = _resolve_build_locked_clean()
	_bind_game_settings()


func is_clean() -> bool:
	return _build_locked_clean or _clean_enabled


func show_debug_graphics() -> bool:
	return not is_clean()


func is_build_locked_clean() -> bool:
	return _build_locked_clean


func is_toggle_visible() -> bool:
	return not _build_locked_clean


func set_clean_mode(enabled: bool, persist: bool = true) -> void:
	if _build_locked_clean:
		return
	var previous_effective := is_clean()
	_clean_enabled = enabled
	var game_settings := _get_game_settings()
	if game_settings != null and game_settings.has_method("set_clean_mode"):
		_syncing_from_settings = true
		game_settings.call("set_clean_mode", _clean_enabled, persist)
		_syncing_from_settings = false
	if is_clean() != previous_effective:
		mode_changed.emit(is_clean())


func toggle_clean_mode(persist: bool = true) -> bool:
	if _build_locked_clean:
		return true
	set_clean_mode(not is_clean(), persist)
	return is_clean()


## Runtime helper for tests to verify clean-locked build behavior without modifying LOCK_CLEAN_BUILD.
func set_build_lock_clean(locked: bool) -> void:
	var previous_effective := is_clean()
	var previous_lock := _build_locked_clean
	_build_locked_clean = locked
	if is_clean() != previous_effective or _build_locked_clean != previous_lock:
		mode_changed.emit(is_clean())


func reset_build_lock() -> void:
	set_build_lock_clean(_resolve_build_locked_clean())


static func is_clean_active(context: Node = null) -> bool:
	if context != null and context.is_inside_tree():
		var clean_mode := context.get_node_or_null("/root/CleanMode")
		if clean_mode != null and clean_mode.has_method("is_clean"):
			return bool(clean_mode.call("is_clean"))
	return _resolve_build_locked_clean()


static func is_build_locked_active(context: Node = null) -> bool:
	if context != null and context.is_inside_tree():
		var clean_mode := context.get_node_or_null("/root/CleanMode")
		if clean_mode != null and clean_mode.has_method("is_build_locked_clean"):
			return bool(clean_mode.call("is_build_locked_clean"))
	return _resolve_build_locked_clean()


static func connect_mode_changed(context: Node, callback: Callable) -> void:
	if context == null or not context.is_inside_tree():
		return
	var clean_mode := context.get_node_or_null("/root/CleanMode")
	if clean_mode != null and clean_mode.has_signal(&"mode_changed"):
		if not clean_mode.is_connected(&"mode_changed", callback):
			clean_mode.connect(&"mode_changed", callback)


static func disconnect_mode_changed(context: Node, callback: Callable) -> void:
	if context == null or not context.is_inside_tree():
		return
	var clean_mode := context.get_node_or_null("/root/CleanMode")
	if clean_mode != null and clean_mode.has_signal(&"mode_changed"):
		if clean_mode.is_connected(&"mode_changed", callback):
			clean_mode.disconnect(&"mode_changed", callback)


static func _resolve_build_locked_clean() -> bool:
	return LOCK_CLEAN_BUILD or OS.has_feature(CLEAN_BUILD_FEATURE)


func _bind_game_settings() -> void:
	var game_settings := _get_game_settings()
	if game_settings == null:
		return
	if game_settings.has_method("is_clean_mode"):
		_clean_enabled = bool(game_settings.call("is_clean_mode"))
	if game_settings.has_signal(&"clean_mode_changed"):
		var callback := Callable(self, "_on_game_settings_clean_mode_changed")
		if not game_settings.is_connected(&"clean_mode_changed", callback):
			game_settings.connect(&"clean_mode_changed", callback)


func _on_game_settings_clean_mode_changed(enabled: bool) -> void:
	if _syncing_from_settings:
		return
	var previous_effective := is_clean()
	_clean_enabled = enabled
	if is_clean() != previous_effective:
		mode_changed.emit(is_clean())


func _get_game_settings() -> Node:
	return get_node_or_null("/root/GameSettings")
