extends Sprite2D

const SHEET_PATH := "res://images/sprites/effects/earth/impact.png"
const FRAME_ENDS := [0.04, 0.09, 0.14, 0.20, 0.26]
var elapsed: float = 0.0


static func spawn(parent: Node, point: Vector2, travel_direction: Vector2, size: float = 1.0, debris_only: bool = false) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var effect := new()
	parent.add_child(effect)
	effect.global_position = point.round()
	if debris_only:
		effect.frame = 3
		effect.elapsed = FRAME_ENDS[2]
	# Horizontal hits mirror exactly; earthquake hits rotate by an exact quarter turn.
	if absf(travel_direction.y) > absf(travel_direction.x):
		effect.rotation = -PI * 0.5 if travel_direction.y < 0.0 else PI * 0.5
	elif travel_direction.x < 0.0:
		effect.scale.x = -1.0
	effect.scale *= size


static func contact_point(hit_node: Node, origin: Vector2) -> Vector2:
	if not is_instance_valid(hit_node) or not hit_node is Node2D:
		return origin
	for child in hit_node.get_children():
		if child is CollisionShape2D and child.shape != null and not child.disabled:
			var rect: Rect2 = child.shape.get_rect()
			var local: Vector2 = child.to_local(origin)
			return child.to_global(local.clamp(rect.position, rect.end))
	return (hit_node as Node2D).global_position


static func request_stop(effect: Node, source: Node, seconds: float) -> void:
	if not is_instance_valid(source) or not effect.is_inside_tree():
		return
	var pause_system := effect.get_node_or_null("/root/PauseSystem")
	if pause_system != null:
		pause_system.request_hit_stop(seconds, source)


func _ready() -> void:
	texture = load(SHEET_PATH) as Texture2D
	hframes = 5
	centered = false
	offset = Vector2(-24, -32)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_mode = Node.PROCESS_MODE_PAUSABLE
	z_index = 20


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= FRAME_ENDS[-1]:
		queue_free()
		return
	while frame < hframes - 1 and elapsed >= FRAME_ENDS[frame]:
		frame += 1
