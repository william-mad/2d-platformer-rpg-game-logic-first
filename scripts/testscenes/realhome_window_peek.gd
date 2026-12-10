class_name RealHomeWindowPeekController
extends Node

## Activates when RealHomeTest is loaded via an open exterior HouseWindow.
## Disables/hides the Player and indoor triggers so NPCs inside never react,
## reveals only the peeked room, mounts a room-clamped panning Camera2D,
## draws a subtle window-glass tint + frame vignette, and exits back outside
## to the exact window on [C] (`charm`) or Esc (`pause`).

const ROOM_CONFIGS := {
	&"bedroom": {
		"blackout": "BedroomBlackout",
		"bounds": Rect2(-991.0, 111.0, 429.5, 277.0),
		"label": "Bedroom Window",
	},
	&"classroom": {
		"blackout": "ClassroomBlackout",
		"bounds": Rect2(-561.5, 111.0, 525.5, 277.0),
		"label": "Living Room Window",
	},
	&"kitchen": {
		"blackout": "KitchenBlackout",
		"bounds": Rect2(-36.0, 111.0, 472.0, 277.0),
		"label": "Kitchen Window",
	},
	&"hall": {
		"blackout": "HallBlackout",
		"bounds": Rect2(436.0, 111.0, 250.0, 277.0),
		"label": "Corridor Window",
	},
}

const EXIT_GRACE_SECONDS := 0.25

@export var camera_zoom: Vector2 = Vector2(2.0, 2.0)
@export var pan_speed: float = 170.0
@export var glass_tint_color: Color = Color(0.58, 0.78, 0.88, 0.16)
@export var frame_color: Color = Color(0.05, 0.04, 0.04, 0.88)
@export var frame_thickness: float = 14.0

var _peek_active: bool = false
var _target_room: StringName = &""
var _room_bounds: Rect2 = Rect2()
var _peek_camera: Camera2D
var _overlay_layer: CanvasLayer
var _elapsed: float = 0.0
var _exiting: bool = false
var _previous_hud_visible: bool = true
var _drag_touch_id: int = -1
var _drag_last_pos: Vector2 = Vector2.ZERO
var _exit_button: Button


func _ready() -> void:
	var runtime := get_node_or_null("/root/PlayerRuntime")
	if runtime == null or not runtime.has_method("is_window_peek_active") or not bool(runtime.call("is_window_peek_active")):
		set_process(false)
		set_process_input(false)
		return

	var session: Dictionary = runtime.call("get_window_peek_session")
	_target_room = StringName(session.get("target_room", &"bedroom"))
	if not ROOM_CONFIGS.has(_target_room):
		_target_room = &"bedroom"
	_room_bounds = ROOM_CONFIGS[_target_room]["bounds"]
	_peek_active = true

	_neutralize_player_and_indoor_triggers()
	_reveal_only_target_room()
	_setup_peek_camera()
	_build_glass_overlay()

	set_process(true)
	set_process_input(true)


func _exit_tree() -> void:
	var hud := get_node_or_null("/root/PlayerHud")
	if _peek_active and hud != null and is_instance_valid(hud):
		hud.visible = _previous_hud_visible


func is_peek_active() -> bool:
	return _peek_active


func get_peek_camera() -> Camera2D:
	return _peek_camera


func get_glass_overlay() -> CanvasLayer:
	return _overlay_layer


func get_target_room() -> StringName:
	return _target_room


func _process(delta: float) -> void:
	if not _peek_active or _exiting or _peek_camera == null:
		return
	_elapsed += delta
	var move_dir := Vector2(
		Input.get_axis(&"left", &"right"),
		Input.get_axis(&"up", &"crouch")
	)
	if move_dir.length_squared() > 0.001:
		var next_pos := _peek_camera.global_position + move_dir.normalized() * pan_speed * delta
		_peek_camera.global_position = _clamp_camera_position(next_pos)


func _input(event: InputEvent) -> void:
	if not _peek_active or _exiting:
		return
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			if _exit_button != null and is_instance_valid(_exit_button) and _exit_button.visible:
				if _exit_button.get_global_rect().has_point(touch.position):
					if _elapsed >= EXIT_GRACE_SECONDS:
						get_viewport().set_input_as_handled()
						_request_exit_peek()
					return
			if _drag_touch_id < 0:
				_drag_touch_id = touch.index
				_drag_last_pos = touch.position
				get_viewport().set_input_as_handled()
		elif touch.index == _drag_touch_id:
			_drag_touch_id = -1
			get_viewport().set_input_as_handled()
		return
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _drag_touch_id and _peek_camera != null:
		var delta_screen := drag.position - _drag_last_pos
		_drag_last_pos = drag.position
		var world_delta := Vector2(
			-delta_screen.x / maxf(camera_zoom.x, 0.1),
			-delta_screen.y / maxf(camera_zoom.y, 0.1)
		)
		_peek_camera.global_position = _clamp_camera_position(_peek_camera.global_position + world_delta)
		get_viewport().set_input_as_handled()
		return
	if _elapsed < EXIT_GRACE_SECONDS:
		return
	if event.is_action_pressed(&"charm") or event.is_action_pressed(&"pause"):
		if event is InputEventKey and (event as InputEventKey).echo:
			return
		get_viewport().set_input_as_handled()
		_request_exit_peek()


func _request_exit_peek() -> void:
	if _exiting:
		return
	_exiting = true
	var runtime := get_node_or_null("/root/PlayerRuntime")
	if runtime != null and runtime.has_method("exit_window_peek"):
		runtime.call("exit_window_peek")


func _neutralize_player_and_indoor_triggers() -> void:
	var host := get_parent()
	if host == null:
		return

	var hud := get_node_or_null("/root/PlayerHud")
	if hud != null:
		_previous_hud_visible = hud.visible
		hud.visible = false

	var player := host.get_node_or_null("Player")
	if player != null:
		if player.is_in_group(&"player"):
			player.remove_from_group(&"player")
		if player is CanvasItem:
			(player as CanvasItem).visible = false
		if player is Node2D:
			(player as Node2D).global_position = Vector2(-99999.0, -99999.0)
		player.set_process(false)
		player.set_physics_process(false)
		player.set_process_input(false)
		player.set_process_unhandled_input(false)
		player.process_mode = Node.PROCESS_MODE_DISABLED
		var player_cam := player.get_node_or_null("Camera2D") as Camera2D
		if player_cam != null:
			player_cam.enabled = false

	for node_name in ["FirstBreakfast", "IntroBedArrival", "RoomVisibilityTriggers"]:
		var n := host.get_node_or_null(node_name)
		if n != null:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			if n is CanvasItem:
				(n as CanvasItem).visible = false


func _reveal_only_target_room() -> void:
	var host := get_parent()
	if host == null:
		return
	var blackouts := host.get_node_or_null("RoomBlackouts")
	if blackouts == null:
		return
	var target_name := String(ROOM_CONFIGS[_target_room]["blackout"])
	for child in blackouts.get_children():
		var poly := child as Polygon2D
		if poly != null:
			poly.visible = (poly.name != target_name)
	if blackouts.has_method("_sync_lit_room_uniforms"):
		blackouts.call("_sync_lit_room_uniforms", true)


func _setup_peek_camera() -> void:
	_peek_camera = Camera2D.new()
	_peek_camera.name = "WindowPeekCamera"
	_peek_camera.zoom = camera_zoom
	_peek_camera.position_smoothing_enabled = true
	_peek_camera.position_smoothing_speed = 8.0
	_peek_camera.global_position = _room_bounds.get_center()
	add_child(_peek_camera)
	_peek_camera.make_current()
	_peek_camera.global_position = _clamp_camera_position(_room_bounds.get_center())
	_peek_camera.reset_smoothing()
	_peek_camera.force_update_scroll()


func _clamp_camera_position(pos: Vector2) -> Vector2:
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp != null else Vector2(754.0, 496.0)
	var half_view := Vector2(
		vp_size.x / maxf(camera_zoom.x, 0.1) * 0.5,
		vp_size.y / maxf(camera_zoom.y, 0.1) * 0.5
	)
	var min_x := _room_bounds.position.x + half_view.x
	var max_x := _room_bounds.end.x - half_view.x
	var min_y := _room_bounds.position.y + half_view.y
	var max_y := _room_bounds.end.y - half_view.y

	var clamped_x := _room_bounds.get_center().x if min_x > max_x else clampf(pos.x, min_x, max_x)
	var clamped_y := _room_bounds.get_center().y if min_y > max_y else clampf(pos.y, min_y, max_y)
	return Vector2(clamped_x, clamped_y)


func _build_glass_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "WindowPeekGlassOverlay"
	_overlay_layer.layer = 50
	add_child(_overlay_layer)

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(root_ctrl)

	var glass_tint := ColorRect.new()
	glass_tint.name = "GlassTint"
	glass_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass_tint.color = glass_tint_color
	glass_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(glass_tint)

	var frame_draw := _WindowGlassFrameControl.new()
	frame_draw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_draw.frame_color = frame_color
	frame_draw.frame_thickness = frame_thickness
	root_ctrl.add_child(frame_draw)

	var is_mobile := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	var hint := Label.new()
	hint.name = "PeekHintLabel"
	if is_mobile:
		hint.text = "%s  •  Drag to look around" % String(ROOM_CONFIGS[_target_room]["label"])
	else:
		hint.text = "%s  •  Arrows: Look around  •  C / Esc: Step back" % String(ROOM_CONFIGS[_target_room]["label"])
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -34.0
	hint.offset_bottom = -10.0
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.95, 0.96, 0.92, 0.88))
	hint.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05, 0.9))
	hint.add_theme_constant_override("outline_size", 3)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(hint)

	if is_mobile:
		_exit_button = Button.new()
		_exit_button.name = "PeekExitButton"
		_exit_button.text = "Step Back"
		_exit_button.focus_mode = Control.FOCUS_NONE
		_exit_button.anchor_left = 1.0
		_exit_button.anchor_top = 1.0
		_exit_button.anchor_right = 1.0
		_exit_button.anchor_bottom = 1.0
		_exit_button.offset_left = -146.0
		_exit_button.offset_top = -66.0
		_exit_button.offset_right = -24.0
		_exit_button.offset_bottom = -22.0
		_exit_button.add_theme_font_size_override("font_size", 16)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.1, 0.14, 0.86)
		style.border_color = Color(0.75, 0.88, 0.95, 0.65)
		style.set_border_width_all(2)
		style.set_corner_radius_all(8)
		_exit_button.add_theme_stylebox_override("normal", style)
		_exit_button.add_theme_stylebox_override("hover", style)
		_exit_button.add_theme_stylebox_override("pressed", style)
		_exit_button.pressed.connect(func():
			if _elapsed >= EXIT_GRACE_SECONDS:
				_request_exit_peek()
		)
		root_ctrl.add_child(_exit_button)


class _WindowGlassFrameControl extends Control:
	var frame_color: Color = Color(0.05, 0.04, 0.04, 0.88)
	var frame_thickness: float = 14.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var t := frame_thickness
		# Subtle diagonal glass sheen streaks
		var sheen := Color(0.88, 0.96, 1.0, 0.065)
		draw_colored_polygon(PackedVector2Array([
			Vector2(w * 0.08, 0.0), Vector2(w * 0.22, 0.0),
			Vector2(w * 0.04, h), Vector2(0.0, h)
		]), sheen)
		draw_colored_polygon(PackedVector2Array([
			Vector2(w * 0.26, 0.0), Vector2(w * 0.31, 0.0),
			Vector2(w * 0.13, h), Vector2(w * 0.08, h)
		]), sheen)
		# Outer window frame border
		draw_rect(Rect2(0.0, 0.0, w, t), frame_color, true)
		draw_rect(Rect2(0.0, h - t, w, t), frame_color, true)
		draw_rect(Rect2(0.0, 0.0, t, h), frame_color, true)
		draw_rect(Rect2(w - t, 0.0, t, h), frame_color, true)
		# Inner sill highlight
		draw_rect(Rect2(t, t, w - t * 2.0, h - t * 2.0), Color(0.75, 0.88, 0.95, 0.18), false, 2.0)
