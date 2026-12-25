class_name VineRopeHandle extends CharacterBody2D

## Rope-only attachment body mounted at a SwingingVine's top anchor (Layer 9 only, mask 0).
## Hosts the live Verlet segment CollisionShape2D capsules so RopeDetector and in-reach
## grabs detect the vine wherever it swings, without ever blocking player or NPC walking.
## When latched, the SwingingVine itself acts AS the rope (hiding Rope's own Line2D).

@export var vine_path: NodePath = ^".."


func _ready() -> void:
	collision_layer = 256
	collision_mask = 0
	if not is_in_group(&"rope_attachable"):
		add_to_group(&"rope_attachable")
	if not is_in_group(&"rope_anchor_only"):
		add_to_group(&"rope_anchor_only")
	if get_node_or_null("RopeAttachPoint") == null:
		var marker := Marker2D.new()
		marker.name = "RopeAttachPoint"
		add_child(marker)


func get_vine() -> Node2D:
	return get_node_or_null(vine_path) as Node2D


func get_rope_attach_point() -> Node2D:
	var marker := get_node_or_null("RopeAttachPoint") as Node2D
	return marker if marker != null else self


func can_rope_attach_from(origin: Vector2) -> bool:
	var vine := get_vine()
	if vine != null and vine.has_method("can_rope_attach_from"):
		return bool(vine.call("can_rope_attach_from", origin))
	return true


func resolve_rope_attach_world_position(origin: Vector2) -> Vector2:
	var vine := get_vine()
	if vine != null and vine.has_method("resolve_rope_attach_world_position"):
		return vine.call("resolve_rope_attach_world_position", origin)
	return global_position


func prepare_rope_attachment(
	rope: Node,
	end_id: StringName,
	world_position: Vector2
) -> Node2D:
	var vine := get_vine()
	if vine != null and vine.has_method("prepare_rope_attachment"):
		var resolved = vine.call(
			"prepare_rope_attachment",
			rope,
			end_id,
			world_position
		)
		if resolved is Node2D and is_instance_valid(resolved):
			return resolved as Node2D
	return get_rope_attach_point()


func get_rope_initial_rest_length(
	rope: Node,
	end_id: StringName,
	origin_world: Vector2
) -> float:
	var vine := get_vine()
	if vine != null and vine.has_method("get_rope_initial_rest_length"):
		return float(vine.call(
			"get_rope_initial_rest_length",
			rope,
			end_id,
			origin_world
		))
	return -1.0


func get_rope_max_length() -> float:
	var vine := get_vine()
	if vine != null and vine.has_method("get_rope_max_length"):
		return float(vine.call("get_rope_max_length"))
	return 128.0


func get_rope_elasticity() -> float:
	# Firm, woody jungle vine give — non-stretchy and crisp.
	return 3.5


func get_rope_elastic_return_speed() -> float:
	# Catch weight cleanly without springy rubber-band bounce.
	return 8.0


func get_rope_overstretch_recovery_speed() -> float:
	return 240.0


func prefers_instant_rope_grab() -> bool:
	return true


func replaces_rope_visual() -> bool:
	return true


func on_rope_attached(rope: Node = null) -> void:
	var vine := get_vine()
	if vine != null and vine.has_method("on_rope_attached"):
		vine.call("on_rope_attached", rope)


func receive_rope_state(rope: Node, reason: StringName) -> void:
	var vine := get_vine()
	if vine != null and vine.has_method("receive_rope_state"):
		vine.call("receive_rope_state", rope, reason)


func accepts_rope_throw_from(end_id: StringName, throw_origin: Vector2) -> bool:
	var vine := get_vine()
	if vine != null and vine.has_method("accepts_rope_throw_from"):
		return bool(vine.call("accepts_rope_throw_from", end_id, throw_origin))
	return false


func accepts_rope_throw_end(end_id: StringName) -> bool:
	return end_id == Rope.END_X or end_id == Rope.END_S


func supports_rope_anchored_swing() -> bool:
	return true


func is_rope_immovable() -> bool:
	return true


func get_attached_segment_index() -> int:
	var vine := get_vine()
	if vine != null and vine.has_method("get_attached_segment_index"):
		return int(vine.call("get_attached_segment_index"))
	return -1
