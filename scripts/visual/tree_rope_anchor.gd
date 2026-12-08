class_name TreeRopeAnchor extends StaticBody2D

## Rope-only immovable anchor mounted on a WindSwayTree (Layer 9 only, mask 0).
## Lets the rope quick-attach at the player's current height/position on the
## trunk or lower canopy (instead of the base of the tree), catches charged X
## throws without blocking player/NPC movement or S throws, and triggers wind.

@export var tree_path: NodePath = ^".."


func is_rope_immovable() -> bool:
	return true


func get_rope_attach_point() -> Node2D:
	var marker := get_node_or_null("RopeAttachPoint") as Node2D
	return marker if marker != null else self


func resolve_rope_attach_world_position(origin: Vector2) -> Vector2:
	var best_point := origin
	var best_dist_sq := INF
	var found_shape := false

	for child in get_children():
		var col := child as CollisionShape2D
		if col == null or col.disabled or col.shape == null:
			continue
		var candidate := _closest_point_on_shape(col, origin)
		var dist_sq := origin.distance_squared_to(candidate)
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_point = candidate
			found_shape = true

	return best_point if found_shape else origin


func on_rope_attached(_rope: Node = null) -> void:
	var tree := get_node_or_null(tree_path)
	if tree != null and tree.has_method("on_rope_attached"):
		tree.call("on_rope_attached")


func _closest_point_on_shape(col: CollisionShape2D, world_point: Vector2) -> Vector2:
	var local_point := col.to_local(world_point)
	var shape := col.shape
	if shape is RectangleShape2D:
		var half := (shape as RectangleShape2D).size * 0.5
		local_point = Vector2(
			clampf(local_point.x, -half.x, half.x),
			clampf(local_point.y, -half.y, half.y)
		)
	elif shape is CircleShape2D:
		var radius := (shape as CircleShape2D).radius
		if local_point.length() > radius:
			local_point = local_point.normalized() * radius
	elif shape is CapsuleShape2D:
		var cap := shape as CapsuleShape2D
		var half_seg := maxf(cap.height * 0.5 - cap.radius, 0.0)
		var spine_y := clampf(local_point.y, -half_seg, half_seg)
		var offset := local_point - Vector2(0.0, spine_y)
		if offset.length() > cap.radius:
			local_point = Vector2(0.0, spine_y) + offset.normalized() * cap.radius
	return col.to_global(local_point)
