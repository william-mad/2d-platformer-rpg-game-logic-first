class_name IndoorViewportCamera
extends Node

const DEFAULT_BASE_VIEWPORT_SIZE := Vector2i(754, 496)
const DESIGNATED_INDOOR_SCENE_PATHS: PackedStringArray = [
	"res://scenes/testscenes/realhometest.tscn",
]
const ACTIVE_GROUP := &"_active_indoor_viewport_cameras"

@export var enabled: bool = true
@export var designate_parent_scene: bool = true
@export var camera_path: NodePath = NodePath("../Player/Camera2D")
@export var camera_zoom: Vector2 = Vector2(2.0, 2.0)
@export var camera_offset: Vector2 = Vector2(0.0, -110.0)
@export var override_camera_limits: bool = true
@export var camera_limit_left: int = -991
@export var camera_limit_top: int = -97
@export var camera_limit_right: int = 922
@export var camera_limit_bottom: int = 388
@export var expand_sideways: bool = true
@export var base_viewport_size: Vector2i = DEFAULT_BASE_VIEWPORT_SIZE

var _active: bool = false
var _bound_window: Window
var _saved_window_valid: bool = false
var _saved_scale_size: Vector2i = DEFAULT_BASE_VIEWPORT_SIZE
var _saved_scale_mode: Window.ContentScaleMode = Window.CONTENT_SCALE_MODE_VIEWPORT
var _saved_scale_aspect: Window.ContentScaleAspect = Window.CONTENT_SCALE_ASPECT_KEEP
var _saved_scale_stretch: Window.ContentScaleStretch = Window.CONTENT_SCALE_STRETCH_INTEGER
var _saved_camera: Camera2D
var _saved_camera_zoom: Vector2 = Vector2.ONE
var _saved_camera_position: Vector2 = Vector2.ZERO
var _saved_camera_limits: Array[int] = []


static func is_designated_indoor_scene_path(scene_path: String) -> bool:
	var normalized := scene_path.strip_edges()
	return not normalized.is_empty() and DESIGNATED_INDOOR_SCENE_PATHS.has(normalized)


func is_active_for_scene() -> bool:
	if not enabled:
		return false
	var host := get_parent()
	if host == null:
		return false
	var scene_path := String(host.scene_file_path).strip_edges()
	if is_designated_indoor_scene_path(scene_path):
		return true
	return designate_parent_scene and scene_path.is_empty()


func compute_expanded_viewport_size(window_size: Vector2i) -> Vector2i:
	var safe_base := Vector2i(
		maxi(base_viewport_size.x, 1),
		maxi(base_viewport_size.y, 1)
	)
	if not expand_sideways or window_size.x <= 0 or window_size.y <= 0:
		return safe_base
	var integer_scale := maxi(
		1,
		mini(
			floori(float(window_size.x) / float(safe_base.x)),
			floori(float(window_size.y) / float(safe_base.y))
		)
	)
	var expanded_width := maxi(
		safe_base.x,
		floori(float(window_size.x) / float(integer_scale))
	)
	if override_camera_limits and camera_limit_right > camera_limit_left and camera_zoom.x > 0.0:
		var max_world_fit_width := floori(float(camera_limit_right - camera_limit_left) * camera_zoom.x)
		if max_world_fit_width >= safe_base.x:
			expanded_width = mini(expanded_width, max_world_fit_width)
	return Vector2i(expanded_width, safe_base.y)


func _ready() -> void:
	if not is_active_for_scene():
		return
	_active = true
	add_to_group(ACTIVE_GROUP)
	_apply_camera_settings()
	_bind_and_apply_window_settings()


func _exit_tree() -> void:
	if not _active:
		return
	_active = false
	if is_in_group(ACTIVE_GROUP):
		remove_from_group(ACTIVE_GROUP)
	if _bound_window != null and is_instance_valid(_bound_window):
		if _bound_window.size_changed.is_connected(_sync_viewport_to_window):
			_bound_window.size_changed.disconnect(_sync_viewport_to_window)
		if not _has_other_active_controller():
			_restore_window_settings(_bound_window)
	_bound_window = null
	_restore_camera_settings()


func _has_other_active_controller() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group(ACTIVE_GROUP):
		if node != self and is_instance_valid(node):
			return true
	return false


func _resolve_camera() -> Camera2D:
	if camera_path != NodePath(""):
		var explicit := get_node_or_null(camera_path) as Camera2D
		if explicit != null:
			return explicit
	var viewport := get_viewport()
	if viewport != null:
		var current := viewport.get_camera_2d()
		if current != null:
			return current
	return null


func _apply_camera_settings() -> void:
	var camera := _resolve_camera()
	if camera == null:
		return
	_saved_camera = camera
	_saved_camera_zoom = camera.zoom
	_saved_camera_position = camera.position
	_saved_camera_limits = [
		camera.limit_left,
		camera.limit_top,
		camera.limit_right,
		camera.limit_bottom,
	]
	camera.zoom = camera_zoom
	camera.position = camera_offset
	if override_camera_limits:
		camera.limit_left = camera_limit_left
		camera.limit_top = camera_limit_top
		camera.limit_right = camera_limit_right
		camera.limit_bottom = camera_limit_bottom
	camera.reset_smoothing()
	camera.force_update_scroll()
	var cam_parent := camera.get_parent()
	if cam_parent != null and cam_parent.has_method("reset_camera_smoothing"):
		cam_parent.call("reset_camera_smoothing")


func _restore_camera_settings() -> void:
	if _saved_camera == null or not is_instance_valid(_saved_camera):
		_saved_camera = null
		return
	_saved_camera.zoom = _saved_camera_zoom
	_saved_camera.position = _saved_camera_position
	if _saved_camera_limits.size() == 4:
		_saved_camera.limit_left = _saved_camera_limits[0]
		_saved_camera.limit_top = _saved_camera_limits[1]
		_saved_camera.limit_right = _saved_camera_limits[2]
		_saved_camera.limit_bottom = _saved_camera_limits[3]
	_saved_camera.force_update_scroll()
	var cam_parent := _saved_camera.get_parent()
	if cam_parent != null and cam_parent.has_method("reset_camera_smoothing"):
		cam_parent.call("reset_camera_smoothing")
	_saved_camera = null


func _bind_and_apply_window_settings() -> void:
	if OS.has_feature("mobile"):
		return
	var window := get_window()
	if window == null:
		return
	_bound_window = window
	if not _saved_window_valid:
		_saved_scale_size = window.content_scale_size
		_saved_scale_mode = window.content_scale_mode
		_saved_scale_aspect = window.content_scale_aspect
		_saved_scale_stretch = window.content_scale_stretch
		_saved_window_valid = true
	if not window.size_changed.is_connected(_sync_viewport_to_window):
		window.size_changed.connect(_sync_viewport_to_window)
	_sync_viewport_to_window()


func _sync_viewport_to_window() -> void:
	if not _active or _bound_window == null or not is_instance_valid(_bound_window):
		return
	_bound_window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_bound_window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	_bound_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_bound_window.content_scale_size = compute_expanded_viewport_size(_bound_window.size)


func _restore_window_settings(window: Window) -> void:
	if window == null or not is_instance_valid(window):
		return
	if _saved_window_valid:
		window.content_scale_mode = _saved_scale_mode
		window.content_scale_stretch = _saved_scale_stretch
		window.content_scale_aspect = _saved_scale_aspect
		window.content_scale_size = _saved_scale_size
	else:
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		window.content_scale_size = base_viewport_size
