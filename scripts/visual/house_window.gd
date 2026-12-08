class_name HouseWindow extends Area2D

## Individual interactive exterior house window.
## Starts closed (using the shuttered window artwork) and toggles open/closed
## when the player presses C (`charm`). While open, its sprite and optional
## warm interior night glow track the active day/night brightness.

signal open_state_changed(is_open: bool)

const SAVE_KEY_PREFIX: String = "house_window_open_"

@export var window_id: StringName = &""
@export var starts_open: bool = false
@export var toggle_on_interact: bool = true
@export var persist_in_save_system: bool = true

@export_group("Interaction")
@export var player_group: StringName = &"player"
@export var interaction_action: StringName = &"up"
@export var interaction_priority: int = 25
@export var open_prompt: String = "Open window"
@export var close_prompt: String = "Close window"
@export var peek_action: StringName = &"charm"
@export var peek_priority_bonus: int = 5
@export var peek_prompt: String = "Look through window"
@export var peek_room_id: StringName = &""
@export_file("*.tscn") var peek_scene_path: String = "res://scenes/testscenes/realhometest.tscn"
@export var prompt_offset: Vector2 = Vector2(0.0, -50.0)
@export var ground_interaction_y_offset: float = 85.0

@export_group("Visuals")
@export var closed_texture: Texture2D
@export var day_open_texture: Texture2D
@export var night_open_texture: Texture2D
@export var window_region: Rect2 = Rect2()
@export var sprite_path: NodePath = ^"WindowSprite"
@export var night_light_path: NodePath = ^"WindowLight"

@export_group("Night Light")
@export_range(0.0, 3.0, 0.01) var night_light_energy: float = 0.52
@export_range(0.0, 1.0, 0.01) var turn_on_brightness: float = 0.65
@export_range(0.0, 1.0, 0.01) var full_night_brightness: float = 0.15

var _window_sprite: Sprite2D
var _window_light: PointLight2D
var _shared_closed_texture: Texture2D
var _shared_day_open_texture: Texture2D
var _shared_night_open_texture: Texture2D
var _is_open: bool = false
var _is_night_lit: bool = false
var _last_brightness: float = 1.0
var _player_inside: bool = false
var _active_player: Node2D
var _peek_interactable: Node


func _ready() -> void:
	add_to_group(&"house_window")
	_resolve_nodes()
	_wrap_exported_textures()
	_configure_sprite_region()
	_configure_night_light()
	_is_open = _load_initial_open_state()
	_connect_world_time()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)
	_ensure_peek_interactable()
	call_deferred("_refresh_overlapping_player")
	apply_from_current_time()


func _exit_tree() -> void:
	if _active_player != null and is_instance_valid(_active_player):
		if _active_player.has_method("unregister_interaction_candidate"):
			_active_player.call("unregister_interaction_candidate", self)
			if _peek_interactable != null and is_instance_valid(_peek_interactable):
				_active_player.call("unregister_interaction_candidate", _peek_interactable)
	_active_player = null
	_player_inside = false


func is_window_open() -> bool:
	return _is_open


func is_night_lit() -> bool:
	return _is_night_lit


func set_shared_textures(
	closed_tex: Texture2D,
	day_tex: Texture2D,
	night_tex: Texture2D
) -> void:
	_shared_closed_texture = SpriteNormalMapBinder.wrap_texture(closed_tex)
	_shared_day_open_texture = SpriteNormalMapBinder.wrap_texture(day_tex)
	_shared_night_open_texture = SpriteNormalMapBinder.wrap_texture(night_tex)
	_refresh_visual()


func set_window_open(should_open: bool, persist: bool = true) -> void:
	var changed := _is_open != should_open
	_is_open = should_open
	if persist:
		_persist_open_state()
	_refresh_visual()
	if changed:
		open_state_changed.emit(_is_open)


func apply_from_current_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		apply_for_hour(12.0)
		return
	var snapshot: Dictionary = world_time.call("get_snapshot")
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


func apply_for_hour(hour: float) -> void:
	var brightness := RealTest1HandmadeBackground.brightness_for_hour(hour)
	apply_for_brightness(brightness)


func apply_for_brightness(brightness: float) -> void:
	_last_brightness = clampf(brightness, 0.0, 1.0)
	_refresh_visual()


func can_interact(actor: Node) -> bool:
	if not toggle_on_interact and _is_open:
		return false
	return (
		monitoring
		and actor != null
		and is_instance_valid(actor)
		and actor == _get_active_player()
		and actor.is_in_group(String(player_group))
		and _player_inside
	)


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	var next_open := (not _is_open) if toggle_on_interact else true
	set_window_open(next_open, true)
	var router := actor.get_node_or_null("InteractionRouter")
	if router != null and router.has_method("notify_candidate_changed"):
		router.call("notify_candidate_changed", self)
		if _peek_interactable != null and is_instance_valid(_peek_interactable):
			router.call("notify_candidate_changed", _peek_interactable)
	return true


func get_interaction_action(_actor: Node) -> StringName:
	return interaction_action


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(_actor: Node) -> String:
	return close_prompt if _is_open else open_prompt


func get_interaction_prompt_position(_actor: Node) -> Vector2:
	return global_position + prompt_offset


func get_interaction_position(_actor: Node) -> Vector2:
	return global_position + Vector2(0.0, ground_interaction_y_offset)


func get_window_sprite() -> Sprite2D:
	if _window_sprite == null:
		_resolve_nodes()
	return _window_sprite


func get_window_light() -> PointLight2D:
	if _window_light == null:
		_resolve_nodes()
	return _window_light


func _resolve_nodes() -> void:
	if _window_sprite == null:
		_window_sprite = get_node_or_null(sprite_path) as Sprite2D
	if _window_light == null:
		_window_light = get_node_or_null(night_light_path) as PointLight2D


func _wrap_exported_textures() -> void:
	closed_texture = SpriteNormalMapBinder.wrap_texture(closed_texture)
	day_open_texture = SpriteNormalMapBinder.wrap_texture(day_open_texture)
	night_open_texture = SpriteNormalMapBinder.wrap_texture(night_open_texture)


func _configure_sprite_region() -> void:
	if _window_sprite == null:
		return
	_window_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if window_region.size.x > 0.0 and window_region.size.y > 0.0:
		_window_sprite.region_enabled = true
		_window_sprite.region_rect = window_region


func _configure_night_light() -> void:
	if _window_light == null:
		return
	if _window_light.texture == null:
		_window_light.texture = NightPointLight._get_shared_falloff_texture()
	_window_light.range_layer_min = -20
	_window_light.range_layer_max = 1
	_window_light.range_z_min = -1024
	_window_light.range_z_max = 1024


func _refresh_visual() -> void:
	_resolve_nodes()
	var night_factor := NightPointLight.night_factor_for_brightness(
		_last_brightness,
		full_night_brightness,
		turn_on_brightness
	)
	_is_night_lit = night_factor > 0.005

	if _window_sprite != null:
		var target_texture := _resolve_target_texture()
		if target_texture != null and _window_sprite.texture != target_texture:
			_window_sprite.texture = target_texture

	if _window_light != null:
		var light_active := _is_open and _is_night_lit
		_window_light.energy = night_light_energy * night_factor if light_active else 0.0
		_window_light.enabled = light_active


func _resolve_target_texture() -> Texture2D:
	if not _is_open:
		return closed_texture if closed_texture != null else _shared_closed_texture
	if _is_night_lit:
		var night_tex := night_open_texture if night_open_texture != null else _shared_night_open_texture
		if night_tex != null:
			return night_tex
	return day_open_texture if day_open_texture != null else _shared_day_open_texture


func _get_save_key() -> StringName:
	if window_id == &"":
		return &""
	return StringName("%s%s" % [SAVE_KEY_PREFIX, String(window_id)])


func _load_initial_open_state() -> bool:
	if not persist_in_save_system:
		return starts_open
	var save_key := _get_save_key()
	if save_key == &"":
		return starts_open
	var save_system := get_node_or_null("/root/SaveSystem")
	if save_system == null or not save_system.has_method("get_value"):
		return starts_open
	return bool(save_system.call("get_value", save_key, starts_open))


func _persist_open_state() -> void:
	if not persist_in_save_system:
		return
	var save_key := _get_save_key()
	if save_key == &"":
		return
	var save_system := get_node_or_null("/root/SaveSystem")
	if save_system != null and save_system.has_method("set_value"):
		save_system.call("set_value", save_key, _is_open)


func _connect_world_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_signal("time_changed"):
		return
	var callback := Callable(self, "_on_world_time_changed")
	if not world_time.is_connected("time_changed", callback):
		world_time.connect("time_changed", callback)


func _on_world_time_changed(snapshot: Dictionary) -> void:
	if not is_inside_tree():
		return
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


func _on_body_entered(body: Node2D) -> void:
	if body == null or not body.is_in_group(String(player_group)):
		return
	_player_inside = true
	_active_player = body
	if body.has_method("register_interaction_candidate"):
		body.call("register_interaction_candidate", self)
		if _peek_interactable != null:
			body.call("register_interaction_candidate", _peek_interactable)


func _on_body_exited(body: Node2D) -> void:
	if body == null or not body.is_in_group(String(player_group)):
		return
	if body.has_method("unregister_interaction_candidate"):
		body.call("unregister_interaction_candidate", self)
		if _peek_interactable != null:
			body.call("unregister_interaction_candidate", _peek_interactable)
	if body == _active_player:
		_active_player = null
	_player_inside = false


func _refresh_overlapping_player() -> void:
	for body in get_overlapping_bodies():
		if body is Node2D and body.is_in_group(String(player_group)):
			_on_body_entered(body)
			return


func _get_active_player() -> Node2D:
	if _active_player != null and is_instance_valid(_active_player):
		return _active_player
	for body in get_overlapping_bodies():
		var body_2d := body as Node2D
		if body_2d != null and body_2d.is_in_group(String(player_group)):
			return body_2d
	return null


func get_peek_interactable() -> Node:
	_ensure_peek_interactable()
	return _peek_interactable


func can_peek(actor: Node) -> bool:
	return _is_open and peek_room_id != &"" and can_interact(actor)


func peek_inside(actor: Node) -> bool:
	if not can_peek(actor):
		return false
	var runtime := get_node_or_null("/root/PlayerRuntime")
	if runtime == null or not runtime.has_method("start_window_peek"):
		return false
	var current_scene := get_tree().current_scene
	var return_scene := current_scene.scene_file_path if current_scene != null else "res://scenes/testscenes/realtest1.tscn"
	if return_scene.is_empty():
		return_scene = "res://scenes/testscenes/realtest1.tscn"
	var return_pos := (actor as Node2D).global_position if actor is Node2D else global_position
	return bool(runtime.call(
		"start_window_peek",
		actor,
		window_id,
		peek_room_id,
		return_scene,
		return_pos,
		peek_scene_path
	))


func _ensure_peek_interactable() -> void:
	if _peek_interactable != null and is_instance_valid(_peek_interactable):
		return
	var helper := WindowPeekInteractable.new()
	helper.name = "WindowPeekInteractable"
	helper.owner_window = self
	add_child(helper)
	_peek_interactable = helper


class WindowPeekInteractable extends Node:
	var owner_window: HouseWindow

	func can_interact(actor: Node) -> bool:
		return owner_window != null and is_instance_valid(owner_window) and owner_window.can_peek(actor)

	func interact(actor: Node) -> bool:
		return owner_window != null and is_instance_valid(owner_window) and owner_window.peek_inside(actor)

	func get_interaction_action(_actor: Node) -> StringName:
		return owner_window.peek_action if owner_window != null else &"charm"

	func get_interaction_priority(_actor: Node) -> int:
		return (owner_window.interaction_priority + owner_window.peek_priority_bonus) if owner_window != null else 30

	func get_interaction_prompt(_actor: Node) -> String:
		return owner_window.peek_prompt if owner_window != null else "Look through window"

	func get_interaction_prompt_position(actor: Node) -> Vector2:
		return owner_window.get_interaction_prompt_position(actor) if owner_window != null else Vector2.ZERO

	func get_interaction_position(actor: Node) -> Vector2:
		return owner_window.get_interaction_position(actor) if owner_window != null else Vector2.ZERO
