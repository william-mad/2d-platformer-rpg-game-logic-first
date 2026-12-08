extends Node2D

## Syncs the merged bounds of all currently lit rooms to the shared feathering
## ShaderMaterial on RoomBlackouts. Uses a wider horizontal feather across
## wooden doorway columns and a tight vertical feather contained strictly inside
## the floor/ceiling wooden beam so light never bleeds between floors.

@export var feather_x: float = 34.0
@export var feather_y: float = 8.0

var _last_lit_rect: Vector4 = Vector4.ZERO
var _last_has_lit: bool = false


func _ready() -> void:
	_sync_lit_room_uniforms(true)


func _process(_delta: float) -> void:
	_sync_lit_room_uniforms(false)


func _sync_lit_room_uniforms(force: bool) -> void:
	var shader_mat := material as ShaderMaterial
	if shader_mat == null:
		return

	var has_lit := false
	var merged_bounds := Rect2()
	for child in get_children():
		var poly := child as Polygon2D
		if poly == null or poly.visible:
			continue
		var bounds := _polygon_world_bounds(poly)
		if not bounds.has_area():
			continue
		if not has_lit:
			merged_bounds = bounds
			has_lit = true
		else:
			merged_bounds = merged_bounds.merge(bounds)

	var lit_rect := Vector4.ZERO
	if has_lit:
		lit_rect = Vector4(
			merged_bounds.position.x,
			merged_bounds.position.y,
			merged_bounds.end.x,
			merged_bounds.end.y
		)

	if force or has_lit != _last_has_lit or lit_rect != _last_lit_rect:
		_last_has_lit = has_lit
		_last_lit_rect = lit_rect
		shader_mat.set_shader_parameter(&"has_lit_room", has_lit)
		shader_mat.set_shader_parameter(&"lit_rect", lit_rect)
		shader_mat.set_shader_parameter(&"feather_x", feather_x)
		shader_mat.set_shader_parameter(&"feather_y", feather_y)


func _polygon_world_bounds(poly: Polygon2D) -> Rect2:
	var pts := poly.polygon
	if pts.is_empty():
		return Rect2()
	var xform := poly.global_transform
	var first := xform * pts[0]
	var min_pt := first
	var max_pt := first
	for i in range(1, pts.size()):
		var p := xform * pts[i]
		min_pt.x = minf(min_pt.x, p.x)
		min_pt.y = minf(min_pt.y, p.y)
		max_pt.x = maxf(max_pt.x, p.x)
		max_pt.y = maxf(max_pt.y, p.y)
	return Rect2(min_pt, max_pt - min_pt)
