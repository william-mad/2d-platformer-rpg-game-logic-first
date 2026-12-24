class_name IntroMouseTestLight
extends PointLight2D

const POINTER_TEXTURE_PATH := "res://images/system/ui/mouse_pointer.png"
# Embedded PopupMenus / OptionButton dropdowns render on Godot's internal
# SUBWINDOW_CANVAS_LAYER (1024), so the software pointer must sit above it.
const POINTER_CANVAS_LAYER := 4096
const LIGHT_COLORS: Array[Color] = [
	Color(1.0, 0.96, 0.88, 1.0), # 1. Warm Torch White
	Color(1.0, 0.68, 0.24, 1.0), # 2. Golden Amber
	Color(1.0, 0.25, 0.30, 1.0), # 3. Crimson Red
	Color(0.85, 0.32, 1.0, 1.0), # 4. Violet / Magenta
	Color(0.26, 0.86, 1.0, 1.0), # 5. Cyan / Ice Blue
	Color(0.32, 1.0, 0.46, 1.0), # 6. Emerald Green
	Color(0.45, 0.58, 1.0, 1.0), # 7. Royal Blue
]

static var _shared_color_index: int = -1
static var _is_light_held: bool = false
static var _last_right_press_event: InputEvent
static var _last_right_release_event: InputEvent
static var _last_touch_press_event: InputEvent
static var _last_touch_release_event: InputEvent
static var _active_touches: Dictionary = {}
static var _active_touch_id: int = -1
static var _instances: Array[IntroMouseTestLight] = []

@export var follow_in_screen_space: bool = false
@export var hide_mouse_cursor: bool = true
@export var base_energy: float = 1.9

var _pointer_layer: CanvasLayer
var _pointer_sprite: Sprite2D
var _pointer_gem: Sprite2D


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
	_bind_touch_light_setting()
	_ensure_pointer_overlay()
	_update_cursor_visibility()
	_apply_current_mode()
	_sync_to_mouse()


func _input(event: InputEvent) -> void:
	if OS.has_feature("mobile"):
		if not _is_touch_light_enabled():
			if _is_light_held or not _active_touches.is_empty():
				_active_touches.clear()
				_active_touch_id = -1
				_is_light_held = false
				_broadcast_state()
			return
		var touch := event as InputEventScreenTouch
		if touch != null:
			if touch.pressed and not touch.canceled:
				if touch == _last_touch_press_event:
					return
				_last_touch_press_event = touch
				_last_touch_release_event = null
				_active_touches[touch.index] = touch.position
				_active_touch_id = touch.index
				_shared_color_index = (_shared_color_index + 1) % LIGHT_COLORS.size()
				_is_light_held = true
				_broadcast_state()
			elif touch != _last_touch_release_event:
				_last_touch_release_event = touch
				_last_touch_press_event = null
				_active_touches.erase(touch.index)
				if _active_touches.is_empty():
					_active_touch_id = -1
					_is_light_held = false
				elif _active_touch_id == touch.index:
					_active_touch_id = int(_active_touches.keys()[_active_touches.size() - 1])
				_broadcast_state()
			return
		var drag := event as InputEventScreenDrag
		if drag != null:
			_active_touches[drag.index] = drag.position
			if _active_touch_id < 0:
				_active_touch_id = drag.index
			_sync_to_mouse()
		return

	if event is InputEventMouseMotion:
		_sync_to_mouse()
		return

	var mouse_button := event as InputEventMouseButton
	if mouse_button == null or mouse_button.button_index != MOUSE_BUTTON_RIGHT:
		return

	if mouse_button.pressed:
		if mouse_button.is_echo() or mouse_button == _last_right_press_event:
			return
		_last_right_press_event = mouse_button
		_last_right_release_event = null
		_shared_color_index = (_shared_color_index + 1) % LIGHT_COLORS.size()
		_is_light_held = true
		_broadcast_state()
	elif mouse_button != _last_right_release_event:
		_last_right_release_event = mouse_button
		_last_right_press_event = null
		_is_light_held = false
		_broadcast_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_active_touches.clear()
		_active_touch_id = -1
		if _is_light_held:
			_is_light_held = false
			_broadcast_state()


func _process(_delta: float) -> void:
	if (
		not OS.has_feature("mobile")
		and DisplayServer.get_name() != "headless"
		and _is_light_held
		and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	):
		_is_light_held = false
	_ensure_pointer_overlay()
	_update_cursor_visibility()
	_apply_current_mode()
	_sync_to_mouse()


func _exit_tree() -> void:
	_instances.erase(self)
	enabled = false
	if _pointer_sprite != null and is_instance_valid(_pointer_sprite):
		_pointer_sprite.texture = null
	if _pointer_gem != null and is_instance_valid(_pointer_gem):
		_pointer_gem.texture = null
	if _pointer_layer != null and is_instance_valid(_pointer_layer):
		_pointer_layer.queue_free()
	if _instances.is_empty():
		_is_light_held = false
		_active_touches.clear()
		_active_touch_id = -1
		_last_right_press_event = null
		_last_right_release_event = null
		_last_touch_press_event = null
		_last_touch_release_event = null
		if not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _broadcast_state() -> void:
	for instance in _instances:
		if instance != null and is_instance_valid(instance):
			instance._ensure_pointer_overlay()
			instance._apply_current_mode()
			instance._sync_to_mouse()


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


func _is_pointer_owner() -> bool:
	var root_node := get_tree().root.get_node_or_null("MouseLight") if get_tree() != null else null
	if root_node != null and is_instance_valid(root_node):
		return self == root_node
	return not _instances.is_empty() and _instances[0] == self


func _apply_current_mode() -> void:
	var pointer_owner := _is_pointer_owner()
	if _pointer_sprite != null and is_instance_valid(_pointer_sprite):
		_pointer_sprite.visible = pointer_owner

	var light_on := _is_light_held and _shared_color_index >= 0 and (not OS.has_feature("mobile") or _is_touch_light_enabled())
	var active_index := clampi(_shared_color_index, 0, LIGHT_COLORS.size() - 1)
	var active_color := LIGHT_COLORS[active_index]

	if _pointer_gem != null and is_instance_valid(_pointer_gem):
		_pointer_gem.visible = pointer_owner and light_on
		if light_on:
			_pointer_gem.modulate = active_color

	if not light_on or not _is_active_light_owner():
		enabled = false
		energy = 0.0
		return

	enabled = true
	color = active_color
	var parent_canvas := get_parent() as CanvasItem
	var alpha_factor := clampf(parent_canvas.modulate.a, 0.0, 1.0) if parent_canvas != null else 1.0
	energy = base_energy * alpha_factor


func _sync_to_mouse() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	if OS.has_feature("mobile"):
		if not _is_active_light_owner() or _active_touch_id < 0 or not _active_touches.has(_active_touch_id):
			return
		var touch_pos: Vector2 = _active_touches[_active_touch_id]
		if follow_in_screen_space:
			global_position = touch_pos
		else:
			global_position = get_canvas_transform().affine_inverse() * touch_pos
		return

	var screen_mouse := viewport.get_mouse_position()
	if _pointer_sprite != null and is_instance_valid(_pointer_sprite) and _is_pointer_owner():
		_pointer_sprite.position = screen_mouse.floor()

	if not _is_active_light_owner():
		return
	if follow_in_screen_space:
		global_position = screen_mouse
	else:
		global_position = get_global_mouse_position()


func _update_cursor_visibility() -> void:
	if OS.has_feature("mobile") or not hide_mouse_cursor or DisplayServer.get_name() == "headless":
		return
	if Input.mouse_mode != Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _ensure_pointer_overlay() -> void:
	if OS.has_feature("mobile") or not _is_pointer_owner() or _pointer_layer != null:
		return
	_pointer_layer = CanvasLayer.new()
	_pointer_layer.layer = POINTER_CANVAS_LAYER
	_pointer_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pointer_layer)

	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	_pointer_sprite = Sprite2D.new()
	_pointer_sprite.texture = load(POINTER_TEXTURE_PATH) as Texture2D
	_pointer_sprite.centered = false
	_pointer_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pointer_sprite.material = unshaded
	_pointer_sprite.visible = true
	_pointer_layer.add_child(_pointer_sprite)

	_pointer_gem = Sprite2D.new()
	_pointer_gem.texture = _build_pointer_gem_texture()
	_pointer_gem.centered = false
	_pointer_gem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pointer_gem.use_parent_material = true
	_pointer_gem.visible = false
	_pointer_sprite.add_child(_pointer_gem)


func _build_pointer_gem_texture() -> ImageTexture:
	var img := Image.create(9, 13, false, Image.FORMAT_RGBA8)
	img.set_pixel(2, 5, Color(1.0, 1.0, 1.0, 0.95))
	img.set_pixel(2, 6, Color(0.88, 0.88, 0.88, 1.0))
	img.set_pixel(3, 6, Color(0.88, 0.88, 0.88, 1.0))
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


func _is_touch_light_enabled() -> bool:
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null and settings.has_method("is_touch_light_enabled"):
		return bool(settings.call("is_touch_light_enabled"))
	return true


func _bind_touch_light_setting() -> void:
	if not OS.has_feature("mobile"):
		return
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null or not settings.has_signal(&"touch_light_changed"):
		return
	var callback := Callable(self, "_on_touch_light_setting_changed")
	if not settings.is_connected(&"touch_light_changed", callback):
		settings.connect(&"touch_light_changed", callback)


func _on_touch_light_setting_changed(setting_enabled: bool) -> void:
	if not setting_enabled:
		_active_touches.clear()
		_active_touch_id = -1
		_is_light_held = false
	_broadcast_state()
