class_name IntroMouseTestLight
extends PointLight2D

@export var follow_in_screen_space: bool = false
@export var hide_mouse_cursor: bool = true
@export var base_energy: float = 1.65

var _cursor_hidden_by_light: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	if texture == null:
		texture = _build_default_falloff_texture()
	base_energy = energy
	_previous_mouse_mode = Input.mouse_mode
	_update_cursor_visibility()
	_sync_to_mouse()


func _process(_delta: float) -> void:
	_update_cursor_visibility()
	_sync_to_mouse()


func _exit_tree() -> void:
	_restore_mouse_cursor()


func _sync_to_mouse() -> void:
	if not is_visible_in_tree():
		return
	var parent_canvas := get_parent() as CanvasItem
	if parent_canvas != null:
		energy = base_energy * clampf(parent_canvas.modulate.a, 0.0, 1.0)
	var viewport := get_viewport()
	if viewport == null:
		return
	if follow_in_screen_space:
		global_position = viewport.get_mouse_position()
	else:
		global_position = get_global_mouse_position()


func _update_cursor_visibility() -> void:
	if not hide_mouse_cursor or DisplayServer.get_name() == "headless":
		return
	var parent_canvas := get_parent() as CanvasItem
	var parent_visible := parent_canvas == null or parent_canvas.modulate.a > 0.01
	var should_hide := is_visible_in_tree() and parent_visible and not get_tree().paused
	if should_hide:
		if Input.mouse_mode != Input.MOUSE_MODE_HIDDEN:
			_previous_mouse_mode = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
			_cursor_hidden_by_light = true
	else:
		_restore_mouse_cursor()


func _restore_mouse_cursor() -> void:
	if not _cursor_hidden_by_light or DisplayServer.get_name() == "headless":
		return
	_cursor_hidden_by_light = false
	var target_mode := (
		_previous_mouse_mode
		if _previous_mouse_mode != Input.MOUSE_MODE_HIDDEN
		else Input.MOUSE_MODE_VISIBLE
	)
	Input.mouse_mode = target_mode


func _build_default_falloff_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 0.8, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.72),
		Color(1.0, 1.0, 1.0, 0.28),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var gradient_texture := GradientTexture2D.new()
	gradient_texture.gradient = gradient
	gradient_texture.width = 256
	gradient_texture.height = 256
	gradient_texture.fill = GradientTexture2D.FILL_RADIAL
	gradient_texture.fill_from = Vector2(0.5, 0.5)
	gradient_texture.fill_to = Vector2(1.0, 0.5)
	return gradient_texture
