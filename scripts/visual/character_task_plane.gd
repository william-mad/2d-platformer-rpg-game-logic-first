class_name CharacterTaskPlane extends RefCounted

## Applies and cleanly restores a subtle upward visual lift for characters
## performing non-aligned background tasks (e.g., kitchen work, table cleanup,
## outdoor work/recreation) so they clearly read on a second depth plane.

const DEFAULT_TASK_LIFT_PX: float = 3.0


static func apply_visual_lift(character: Node2D, lift_px: float, state_store: Dictionary) -> void:
	if character == null or not is_instance_valid(character) or lift_px <= 0.0:
		return
	var offset_map: Dictionary = state_store.get("offset_visuals", {})
	if not state_store.has("offset_visuals"):
		state_store["offset_visuals"] = offset_map
	for child in character.get_children():
		if not _is_character_body_visual(child):
			continue
		_apply_lift_recursive(child, lift_px, offset_map)


static func restore_visual_lift(state_store: Dictionary) -> void:
	var offset_map: Dictionary = state_store.get("offset_visuals", {})
	for entry in offset_map.values():
		var ref := entry.get("ref") as WeakRef
		var visual := ref.get_ref() as Node2D if ref != null else null
		if visual != null and is_instance_valid(visual):
			_set_visual_offset(visual, entry.get("original_offset", Vector2.ZERO))
	offset_map.clear()
	state_store.erase("offset_visuals")


static func _is_character_body_visual(node: Node) -> bool:
	return (
		node is Sprite2D
		or node is AnimatedSprite2D
		or (node is Polygon2D and node.name == &"BodyVisual")
	)


static func _apply_lift_recursive(node: Node, lift_px: float, offset_map: Dictionary) -> void:
	if node is Sprite2D or node is AnimatedSprite2D or node is Polygon2D:
		var visual := node as Node2D
		var vid := visual.get_instance_id()
		if not offset_map.has(vid):
			offset_map[vid] = {
				"ref": weakref(visual),
				"original_offset": _get_visual_offset(visual),
			}
		var orig_offset: Vector2 = offset_map[vid]["original_offset"]
		var scale_y := visual.global_scale.y
		var signed_scale_y := scale_y if absf(scale_y) > 0.001 else 1.0
		var desired_offset := Vector2(orig_offset.x, orig_offset.y - (lift_px / signed_scale_y))
		if not _get_visual_offset(visual).is_equal_approx(desired_offset):
			_set_visual_offset(visual, desired_offset)
	for nested in node.get_children():
		_apply_lift_recursive(nested, lift_px, offset_map)


static func _get_visual_offset(visual: Node2D) -> Vector2:
	if visual is Sprite2D:
		return (visual as Sprite2D).offset
	if visual is AnimatedSprite2D:
		return (visual as AnimatedSprite2D).offset
	if visual is Polygon2D:
		return (visual as Polygon2D).offset
	return Vector2.ZERO


static func _set_visual_offset(visual: Node2D, value: Vector2) -> void:
	if visual is Sprite2D:
		(visual as Sprite2D).offset = value
	elif visual is AnimatedSprite2D:
		(visual as AnimatedSprite2D).offset = value
	elif visual is Polygon2D:
		(visual as Polygon2D).offset = value
