class_name MomRelaxRadius
extends Area2D

## Player- and Mana-Clone-detecting proximity radius attached to MomNpc.
## Placed on collision_layer = 0, collision_mask = 2 | 4096 (Layer 2 = "player",
## Layer 13 = "player clone"), monitorable = false so it detects the player and
## live Mana Clone cleanly without interfering with terrain, combat hitboxes,
## ropes, or NPC sight cones.

signal player_entered_relax_radius(player: Node2D)
signal player_exited_relax_radius(player: Node2D)

const MOTHER_CARE_PATH: String = "/root/MotherCareSystem"
const PLAYER_COLLISION_LAYER_MASK: int = 2
const PLAYER_CLONE_COLLISION_LAYER_MASK: int = 4096

@export var player_group: StringName = &"player"
@export var clone_group: StringName = &"player_clone"
@export_range(32.0, 512.0, 4.0, "suffix:px") var relax_radius: float = 220.0

var _overlapping_players: Array[Node2D] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_COLLISION_LAYER_MASK | PLAYER_CLONE_COLLISION_LAYER_MASK
	monitoring = true
	monitorable = false
	_sync_shape_radius()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)
	call_deferred("_sync_initial_overlaps")


func _exit_tree() -> void:
	var mom := get_parent() as Node2D
	var mother_care := get_node_or_null(MOTHER_CARE_PATH)
	for player in _overlapping_players:
		if mother_care != null and mother_care.has_method("notify_player_exited_mom_relax_radius"):
			mother_care.call("notify_player_exited_mom_relax_radius", mom, player)
	_overlapping_players.clear()


func has_player_inside() -> bool:
	_prune_invalid_players()
	return not _overlapping_players.is_empty()


func has_real_player_inside() -> bool:
	_prune_invalid_players()
	for actor in _overlapping_players:
		if actor.is_in_group(String(player_group)):
			return true
	return false


func has_clone_inside() -> bool:
	_prune_invalid_players()
	for actor in _overlapping_players:
		if actor.is_in_group(String(clone_group)):
			return true
	return false


func get_overlapping_players() -> Array[Node2D]:
	_prune_invalid_players()
	return _overlapping_players.duplicate()


func _sync_shape_radius() -> void:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		return
	var circle := shape_node.shape as CircleShape2D
	if circle != null:
		circle.radius = maxf(relax_radius, 32.0)


func _sync_initial_overlaps() -> void:
	if not is_inside_tree():
		return
	for body in get_overlapping_bodies():
		_on_body_entered(body)


func _is_calming_actor(body: Node2D) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	return body.is_in_group(String(player_group)) or body.is_in_group(String(clone_group))


func _on_body_entered(body: Node2D) -> void:
	if not _is_calming_actor(body):
		return
	if _overlapping_players.has(body):
		return
	_overlapping_players.append(body)
	player_entered_relax_radius.emit(body)
	var mother_care := get_node_or_null(MOTHER_CARE_PATH)
	if mother_care != null and mother_care.has_method("notify_player_entered_mom_relax_radius"):
		mother_care.call("notify_player_entered_mom_relax_radius", get_parent() as Node2D, body)


func _on_body_exited(body: Node2D) -> void:
	if body == null or not _overlapping_players.has(body):
		return
	_overlapping_players.erase(body)
	player_exited_relax_radius.emit(body)
	_prune_invalid_players()
	if _overlapping_players.is_empty():
		var mother_care := get_node_or_null(MOTHER_CARE_PATH)
		if mother_care != null and mother_care.has_method("notify_player_exited_mom_relax_radius"):
			mother_care.call("notify_player_exited_mom_relax_radius", get_parent() as Node2D, body)


func _prune_invalid_players() -> void:
	var valid_players: Array[Node2D] = []
	for player in _overlapping_players:
		if player != null and is_instance_valid(player) and not player.is_queued_for_deletion():
			valid_players.append(player)
	_overlapping_players = valid_players
