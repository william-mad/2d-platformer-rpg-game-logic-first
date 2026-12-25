class_name MeadowGrassCutArea extends Area2D

## Non-blocking blade-cut and fire-ignition receiver mounted on a MeadowGrass patch
## (Layer 8 only, mask 0). Receives sword sweeps via try_cut_with_attack() and fire
## spells/attacks via try_ignite_with_fire() without triggering combat damage events,
## hit-stop freeze, or enemy aggro.

@export var grass_path: NodePath = ^".."


func _ready() -> void:
	collision_layer = 128
	collision_mask = 0
	monitoring = false
	monitorable = true


func try_cut_with_attack(
	definition: Resource,
	attack_rect: Rect2,
	facing_x: float,
	source: Node
) -> int:
	var grass := get_node_or_null(grass_path)
	if grass != null and grass.has_method("try_cut_with_attack"):
		return int(grass.call(
			"try_cut_with_attack",
			definition,
			attack_rect,
			facing_x,
			source
		))
	return 0


func try_ignite_with_fire(
	world_pos: Vector2,
	radius: float = 36.0,
	source: Node = null
) -> int:
	var grass := get_node_or_null(grass_path)
	if grass != null and grass.has_method("try_ignite_with_fire"):
		return int(grass.call(
			"try_ignite_with_fire",
			world_pos,
			radius,
			source
		))
	return 0
