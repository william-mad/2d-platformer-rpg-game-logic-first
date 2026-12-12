class_name GameSettingsSystem extends Node

signal master_volume_changed(linear_value: float)
signal fullscreen_changed(enabled: bool)
signal sfw_mode_changed(enabled: bool)
signal clean_mode_changed(enabled: bool)
signal touch_light_changed(enabled: bool)

const AUDIO_SECTION := "audio"
const DISPLAY_SECTION := "display"
const CONTENT_SECTION := "content"
const MASTER_VOLUME_KEY := "master_volume"
const FULLSCREEN_KEY := "fullscreen"
const SFW_MODE_KEY := "sfw_mode"
const CLEAN_MODE_KEY := "clean_mode"
const TOUCH_LIGHT_KEY := "touch_light"
const SILENT_DB := -80.0
const WINDOWED_CLIENT_SIZE := Vector2i(754, 496)

@export var settings_path: String = "user://game_settings.cfg"

var master_volume: float = 1.0
var fullscreen: bool = false
var sfw_mode: bool = false
var clean_mode: bool = false
var touch_light: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	fullscreen = _window_is_fullscreen()
	load_settings()


func load_settings() -> void:
	var config := ConfigFile.new()
	var load_error := config.load(settings_path)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_warning("Could not read game settings: %s" % error_string(load_error))

	master_volume = clampf(
		float(config.get_value(AUDIO_SECTION, MASTER_VOLUME_KEY, master_volume)),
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
	_apply_master_volume()
	_apply_fullscreen()


func save_settings() -> bool:
	var config := ConfigFile.new()
	config.set_value(AUDIO_SECTION, MASTER_VOLUME_KEY, master_volume)
	config.set_value(DISPLAY_SECTION, FULLSCREEN_KEY, fullscreen)
	config.set_value(CONTENT_SECTION, SFW_MODE_KEY, sfw_mode)
	config.set_value(DISPLAY_SECTION, CLEAN_MODE_KEY, clean_mode)
	config.set_value(DISPLAY_SECTION, TOUCH_LIGHT_KEY, touch_light)
	var save_error := config.save(settings_path)
	if save_error != OK:
		push_warning("Could not save game settings: %s" % error_string(save_error))
		return false
	return true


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


func _apply_master_volume() -> void:
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus < 0:
		return
	AudioServer.set_bus_volume_db(
		master_bus,
		linear_to_db(master_volume) if master_volume > 0.0 else SILENT_DB
	)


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
