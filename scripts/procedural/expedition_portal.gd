class_name ExpeditionPortal
extends Area2D

## Interactive portal inside procedural expedition chunks (e.g., END shrine).
## Supports either advancing to the Next Depth / Reroll Seed in-place or
## returning to a target scene via SceneLoader.

signal portal_activated(portal_mode: StringName, actor: Node)

enum PortalMode {
	NEXT_DEPTH = 0,
	RETURN_TO_SCENE = 1,
}

@export var portal_mode: PortalMode = PortalMode.NEXT_DEPTH
@export_file("*.tscn") var return_scene_path: String = "res://scenes/testscenes/path_to_jungle.tscn"
@export var return_spawn_id: StringName = &"from_jungle"
@export var player_group: StringName = &"player"
@export var interaction_action: StringName = &"charm"
@export var interaction_priority: int = 88
@export var interaction_prompt: String = "Descend Deeper (New Seed)"
@export var prompt_offset: Vector2 = Vector2(0.0, -108.0)

var nearby_players: Array[Node2D] = []
var _pulse_elapsed: float = 0.0
var _activating: bool = false


func _ready() -> void:
	add_to_group(&"expedition_portal")
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _exit_tree() -> void:
	for player in nearby_players:
		if player != null and is_instance_valid(player) and player.has_method("unregister_interaction_candidate"):
			player.call("unregister_interaction_candidate", self)
	nearby_players.clear()


func _process(delta: float) -> void:
	_pulse_elapsed += maxf(delta, 0.0)
	var core := get_node_or_null("PortalVisual/PortalCore") as CanvasItem
	if core != null:
		var pulse := 0.84 + 0.16 * sin(_pulse_elapsed * 3.2)
		core.modulate.a = pulse


func can_interact(actor: Node) -> bool:
	if _activating:
		return false
	var player := actor as Node2D
	if player == null or not is_instance_valid(player) or not player.is_in_group(player_group):
		return false
	if not nearby_players.is_empty() and not nearby_players.has(player):
		return false
	return true


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	return activate(actor)


func activate(actor: Node = null) -> bool:
	if _activating:
		return false
	_activating = true
	var mode_name: StringName = &"next_depth" if portal_mode == PortalMode.NEXT_DEPTH else &"return_to_scene"
	portal_activated.emit(mode_name, actor)

	if portal_mode == PortalMode.NEXT_DEPTH:
		var generator := _find_chunk_generator()
		if generator != null and generator.has_method("reroll_seed"):
			generator.call_deferred("reroll_seed", true)
			_activating = false
			return true
		_activating = false
		return false

	# RETURN_TO_SCENE
	var resolved_player: Node = actor if actor != null else _resolve_player()
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if (
		scene_loader != null
		and resolved_player != null
		and scene_loader.has_method("request_player_scene_transition")
	):
		var result: Dictionary = scene_loader.call(
			"request_player_scene_transition",
			resolved_player,
			return_scene_path,
			return_spawn_id,
			&"expedition_portal"
		)
		var accepted := bool(result.get("accepted", false))
		if not accepted:
			_activating = false
		return accepted

	if get_tree() != null:
		var err := get_tree().change_scene_to_file(return_scene_path)
		if err != OK:
			_activating = false
		return err == OK

	_activating = false
	return false


func get_interaction_action(_actor: Node) -> StringName:
	return interaction_action


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(_actor: Node) -> String:
	return interaction_prompt


func get_interaction_prompt_position(_actor: Node) -> Vector2:
	return global_position + prompt_offset


func _on_body_entered(body: Node) -> void:
	if body == null or not is_instance_valid(body) or not body.is_in_group(player_group):
		return
	var player := body as Node2D
	if player != null and not nearby_players.has(player):
		nearby_players.append(player)
	if body.has_method("register_interaction_candidate"):
		body.call("register_interaction_candidate", self)


func _on_body_exited(body: Node) -> void:
	var player := body as Node2D
	if player != null:
		nearby_players.erase(player)
	if body != null and body.has_method("unregister_interaction_candidate"):
		body.call("unregister_interaction_candidate", self)


func _find_chunk_generator() -> Node:
	if not is_inside_tree():
		return null
	var tagged := get_tree().get_first_node_in_group(&"chunk_level_generator")
	if tagged != null:
		return tagged
	var current := get_tree().current_scene
	if current != null:
		return current.get_node_or_null("ChunkLevelGenerator")
	return null


func _resolve_player() -> Node2D:
	if not nearby_players.is_empty() and is_instance_valid(nearby_players[0]):
		return nearby_players[0]
	if is_inside_tree():
		return get_tree().get_first_node_in_group(player_group) as Node2D
	return null
