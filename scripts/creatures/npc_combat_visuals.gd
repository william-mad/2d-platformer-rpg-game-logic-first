class_name NpcCombatVisuals
extends Object

## Small helpers for placeholder NPC combat visuals (ghost afterimages).
## These are meant to be replaced with real pixel-art effects later.

static func spawn_sprite_ghost(
	source_sprite: Sprite2D,
	offset: Vector2,
	tint: Color,
	lifetime: float,
	parent: Node
) -> void:
	if source_sprite == null or parent == null or not is_instance_valid(parent):
		return
	var ghost := Sprite2D.new()
	ghost.name = "NpcCombatAfterimage"
	ghost.add_to_group(&"npc_combat_afterimage")
	ghost.texture = source_sprite.texture
	ghost.hframes = source_sprite.hframes
	ghost.vframes = source_sprite.vframes
	ghost.frame = source_sprite.frame
	ghost.flip_h = source_sprite.flip_h
	ghost.modulate = tint
	parent.add_child(ghost)
	# Ghosts must stay at sampled world positions when their source actor moves.
	ghost.global_transform = source_sprite.global_transform
	ghost.global_position += offset
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, maxf(lifetime, 0.05))
	tween.tween_callback(Callable(ghost, "queue_free"))


static func build_arc_line_points(half_angle_degrees: float, radius: float, arc_steps: int = 14) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in arc_steps + 1:
		var angle := deg_to_rad(lerpf(-half_angle_degrees, half_angle_degrees, float(index) / float(arc_steps)))
		points.append(Vector2.RIGHT.rotated(angle) * radius)
	return points


static func build_ellipse_points(radius_x: float, radius_y: float, point_count: int = 20) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in point_count:
		var angle := TAU * float(index) / float(point_count)
		points.append(Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	return points
