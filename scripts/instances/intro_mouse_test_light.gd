class_name IntroMouseTestLight
extends PointLight2D

const LIGHT_COLORS: Array[Color] = [
	Color(1.0, 0.96, 0.88, 1.0), # 1. Warm Torch White
	Color(1.0, 0.68, 0.24, 1.0), # 2. Golden Amber
	Color(1.0, 0.25, 0.30, 1.0), # 3. Crimson Red
	Color(0.85, 0.32, 1.0, 1.0), # 4. Violet / Magenta
	Color(0.26, 0.86, 1.0, 1.0), # 5. Cyan / Ice Blue
	Color(0.32, 1.0, 0.46, 1.0), # 6. Emerald Green
	Color(0.45, 0.58, 1.0, 1.0), # 7. Royal Blue
]
const OFF_MODE_INDEX: int = 7
const TOTAL_MODES: int = 8

static var _shared_mode_index: int = 0
static var _last_click_frame: int = -1
static var _instances: Array[IntroMouseTestLight] = []

@export var follow_in_screen_space: bool = false
@export var hide_mouse_cursor: bool = true
@export var base_energy: float = 1.9

var _dot_layer: CanvasLayer
var _black_dot: Sprite2D


func _enter_tree() -> void:
	if not _instances.has(self):
		_instances.append(self)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if texture == null:
		texture = _build_default_falloff_texture()
	if _is_root_autoload():
		energy = 1.9
		base_energy = 1.9
		texture_scale = 1.4
		height = 38.0
		range_layer_min = -10
		range_layer_max = 1
	else:
		base_energy = energy
	_create_black_dot_overlay()
	_update_cursor_visibility()
	_apply_current_mode()
	_sync_to_mouse()


func _input(event: InputEvent) -> void:
	var mouse_button := event as InputEventMouseButton
	if (
		mouse_button != null
		and mouse_button.button_index == MOUSE_BUTTON_LEFT
		and mouse_button.pressed
		and not mouse_button.is_echo()
	):
		var frame := Engine.get_process_frames()
		if frame != _last_click_frame:
			_last_click_frame = frame
			_shared_mode_index = (_shared_mode_index + 1) % TOTAL_MODES
			for instance in _instances:
				if instance != null and is_instance_valid(instance):
					instance._apply_current_mode()


func _process(_delta: float) -> void:
	_update_cursor_visibility()
	_apply_current_mode()
	_sync_to_mouse()


func _exit_tree() -> void:
	_instances.erase(self)
	if _dot_layer != null and is_instance_valid(_dot_layer):
		_dot_layer.queue_free()
	if _instances.is_empty() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _is_root_autoload() -> bool:
	var tree := get_tree()
	return tree != null and get_parent() == tree.root


func _has_active_scene_instance() -> bool:
	for instance in _instances:
		if (
			instance != null
			and is_instance_valid(instance)
			and not instance._is_root_autoload()
			and instance.is_visible_in_tree()
		):
			var parent_canvas := instance.get_parent() as CanvasItem
			if parent_canvas == null or parent_canvas.modulate.a > 0.01:
				return true
	return false


func _is_active_light_owner() -> bool:
	if _is_root_autoload():
		return not _has_active_scene_instance()
	if not is_visible_in_tree():
		return false
	var parent_canvas := get_parent() as CanvasItem
	return parent_canvas == null or parent_canvas.modulate.a > 0.01


func _is_dot_owner() -> bool:
	var root_node := get_tree().root.get_node_or_null("MouseLight") if get_tree() != null else null
	if root_node != null and is_instance_valid(root_node):
		return self == root_node
	return not _instances.is_empty() and _instances[0] == self


func _apply_current_mode() -> void:
	var is_off := _shared_mode_index >= LIGHT_COLORS.size()
	if _black_dot != null and is_instance_valid(_black_dot):
		_black_dot.visible = is_off and _is_dot_owner()

	if is_off or not _is_active_light_owner():
		enabled = false
		energy = 0.0
		return

	enabled = true
	color = LIGHT_COLORS[_shared_mode_index]
	var parent_canvas := get_parent() as CanvasItem
	var alpha_factor := clampf(parent_canvas.modulate.a, 0.0, 1.0) if parent_canvas != null else 1.0
	energy = base_energy * alpha_factor


func _sync_to_mouse() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var screen_mouse := viewport.get_mouse_position()
	if _black_dot != null and is_instance_valid(_black_dot):
		_black_dot.position = screen_mouse

	if not _is_active_light_owner():
		return
	if follow_in_screen_space:
		global_position = screen_mouse
	else:
		global_position = get_global_mouse_position()


func _update_cursor_visibility() -> void:
	if not hide_mouse_cursor or DisplayServer.get_name() == "headless":
		return
	if Input.mouse_mode != Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _create_black_dot_overlay() -> void:
	_dot_layer = CanvasLayer.new()
	_dot_layer.layer = 126
	_dot_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_dot_layer)

	_black_dot = Sprite2D.new()
	_black_dot.texture = _build_black_dot_texture()
	_black_dot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_black_dot.visible = false
	_dot_layer.add_child(_black_dot)


func _build_black_dot_texture() -> ImageTexture:
	var size := 8
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(3.5, 3.5)
	for y in range(size):
		for x in range(size):
			var dist := Vector2(x, y).distance_to(center)
			if dist <= 2.3:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.96))
			elif dist <= 3.1:
				img.set_pixel(x, y, Color(0.12, 0.12, 0.12, 0.45))
			else:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
	return ImageTexture.create_from_image(img)


func _build_default_falloff_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.36, 0.72, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.76),
		Color(1.0, 1.0, 1.0, 0.24),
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
