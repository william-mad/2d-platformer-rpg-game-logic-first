@tool
class_name TutorialHighlight extends Control

## Reusable, input-transparent tutorial cue. Instance tutorial_highlight.tscn under
## a CanvasLayer, then choose Target Path in the Inspector. A Control uses its own
## rectangle; a world actor uses visible sprite/polygon art (not debug labels or
## collision sizes). Enable Explicit Bounds to author a rectangle in target-local
## coordinates. Camera movement/zoom and CanvasLayer transforms are respected.
## Preview When Unassigned displays a sample only in the editor, never in play.

@export_group("Target")
@export_node_path("CanvasItem") var target_path: NodePath
@export var enabled := true
@export var use_explicit_bounds := false
@export var target_local_bounds := Rect2(-28.0, -120.0, 56.0, 120.0)
@export_range(0.0, 48.0, 1.0, "suffix:px") var padding := 7.0

@export_group("Appearance")
@export var highlight_color := Color(1.0, 0.83, 0.36, 1.0)
@export_range(1.0, 8.0, 0.5, "suffix:px") var line_width := 2.0
@export var pulse_enabled := true
@export_range(0.2, 5.0, 0.1, "suffix:s") var pulse_period := 1.4
@export var show_arrow := true
@export_range(6.0, 32.0, 1.0, "suffix:px") var arrow_size := 10.0
@export var caption := ""

@export_group("Editor Preview")
@export var preview_when_unassigned := true
@export var preview_screen_bounds := Rect2(340.0, 240.0, 74.0, 110.0)

@onready var _caption_label: Label = $Caption

var _runtime_target: CanvasItem
var _has_runtime_override := false
var _target_rect := Rect2()
var _can_draw := false
var _pulse_time := 0.0


func _ready() -> void:
	# The cue must not consume mouse clicks or change keyboard focus on PC.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_update_target_rect()


func show_target(target: Node, text: String = "") -> void:
	_runtime_target = target as CanvasItem
	_has_runtime_override = true
	caption = text
	enabled = true
	_update_target_rect()
	queue_redraw()


func clear_target() -> void:
	_runtime_target = null
	_has_runtime_override = true
	enabled = false
	_can_draw = false
	if is_node_ready():
		_caption_label.hide()
	queue_redraw()


func get_highlight_rect() -> Rect2:
	## Rectangle in this overlay's local coordinates, useful for authoring/tests.
	return _target_rect if _can_draw else Rect2()


func _process(delta: float) -> void:
	_pulse_time = fmod(_pulse_time + delta, maxf(pulse_period, 0.2))
	_update_target_rect()
	queue_redraw()


func _resolve_target() -> CanvasItem:
	if _has_runtime_override:
		return _runtime_target if is_instance_valid(_runtime_target) else null
	if not target_path.is_empty():
		return get_node_or_null(target_path) as CanvasItem
	return null


func _update_target_rect() -> void:
	if not is_node_ready():
		return
	_can_draw = false
	var target := _resolve_target()
	if enabled and target != null and target.is_inside_tree() and target.is_visible_in_tree():
		if use_explicit_bounds:
			_target_rect = _rect_in_overlay(target, target_local_bounds)
		elif target is Control:
			_target_rect = _rect_in_overlay(target, Rect2(Vector2.ZERO, target.size))
		else:
			var bounds: Array[Rect2] = []
			_collect_art_bounds(target, bounds)
			if bounds.is_empty():
				_target_rect = _rect_in_overlay(target, target_local_bounds)
			else:
				_target_rect = bounds[0]
				for rect in bounds.slice(1):
					_target_rect = _target_rect.merge(rect)
		_target_rect = _target_rect.grow(padding)
		_can_draw = _target_rect.has_area()
	elif enabled and Engine.is_editor_hint() and preview_when_unassigned and target_path.is_empty():
		_target_rect = preview_screen_bounds.grow(padding)
		_can_draw = true
	_caption_label.visible = _can_draw and not caption.is_empty()
	_caption_label.text = caption
	if _caption_label.visible:
		_layout_caption()


func _collect_art_bounds(item: CanvasItem, bounds: Array[Rect2]) -> void:
	if not item.is_visible_in_tree():
		return
	if item is Sprite2D and item.texture != null:
		bounds.append(_rect_in_overlay(item, item.get_rect()))
	elif item is AnimatedSprite2D and item.sprite_frames != null:
		var texture: Texture2D = item.sprite_frames.get_frame_texture(item.animation, item.frame)
		if texture != null:
			var origin: Vector2 = item.offset
			if item.centered:
				origin -= texture.get_size() * 0.5
			bounds.append(_rect_in_overlay(item, Rect2(origin, texture.get_size())))
	elif item is Polygon2D and not item.polygon.is_empty():
		var polygon_rect := Rect2(item.polygon[0] + item.offset, Vector2.ZERO)
		for point in item.polygon:
			polygon_rect = polygon_rect.expand(point + item.offset)
		bounds.append(_rect_in_overlay(item, polygon_rect))
	# World NPC labels and bars are not body art: excluding Controls preserves a
	# focused outline even when debug stats, names or relationship bars are shown.
	for child in item.get_children():
		if child is CanvasItem and not child is Control:
			_collect_art_bounds(child, bounds)


func _rect_in_overlay(item: CanvasItem, local_rect: Rect2) -> Rect2:
	# get_global_transform() alone omits the Camera2D and CanvasLayer transforms.
	# Convert both surfaces through viewport space, then back to our draw space.
	var conversion := get_global_transform_with_canvas().affine_inverse() * item.get_global_transform_with_canvas()
	var result := Rect2(conversion * local_rect.position, Vector2.ZERO)
	for corner in [
		local_rect.position + Vector2(local_rect.size.x, 0.0),
		local_rect.end,
		local_rect.position + Vector2(0.0, local_rect.size.y),
	]:
		result = result.expand(conversion * corner)
	return result


func _layout_caption() -> void:
	var safe := get_viewport_rect().grow(-12.0)
	var width := minf(240.0, safe.size.x)
	_caption_label.size = Vector2(width, 34.0)
	var arrow_gap := arrow_size * 2.0 + 12.0 if show_arrow else 8.0
	_caption_label.position = Vector2(
		clampf(_target_rect.get_center().x - width * 0.5, safe.position.x, safe.end.x - width),
		clampf(_target_rect.position.y - arrow_gap - 34.0, safe.position.y, safe.end.y - 34.0)
	)
	_caption_label.add_theme_color_override("font_color", highlight_color)


func _draw() -> void:
	if not _can_draw:
		return
	var wave := 0.5 + 0.5 * sin(TAU * _pulse_time / maxf(pulse_period, 0.2)) if pulse_enabled else 1.0
	var color := highlight_color
	color.a *= lerpf(0.55, 1.0, wave)
	draw_rect(_target_rect, Color(0.06, 0.04, 0.02, color.a * 0.85), false, line_width + 3.0)
	draw_rect(_target_rect, color, false, line_width)
	if show_arrow:
		var tip := Vector2(_target_rect.get_center().x, _target_rect.position.y - 5.0 - wave * 3.0)
		var points := PackedVector2Array([
			tip,
			tip + Vector2(-arrow_size, -arrow_size * 1.4),
			tip + Vector2(arrow_size, -arrow_size * 1.4),
		])
		draw_colored_polygon(points, color)
