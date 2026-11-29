class_name HiddenSpot extends Area2D

@export var move_with_player_while_hidden: bool = true
@export var allow_airborne_hide: bool = false
@export var suspend_gravity_while_hidden: bool = false
@export var visual_bush_path: NodePath = ^"FloweringBush"
@export var hidden_player_anchor_path: NodePath = ^"HidePlayerAnchor"
@export var prompt_offset: Vector2 = Vector2(0.0, -64.0)

var _is_occupied: bool = false


func should_move_with_player_while_hidden() -> bool:
	return move_with_player_while_hidden


func allows_airborne_hide() -> bool:
	return allow_airborne_hide


func suspends_gravity_while_hidden() -> bool:
	return suspend_gravity_while_hidden


func get_hidden_player_position() -> Vector2:
	if not hidden_player_anchor_path.is_empty():
		var anchor := get_node_or_null(hidden_player_anchor_path) as Node2D
		if anchor != null:
			return anchor.global_position
	return global_position


func get_interaction_prompt_position(_actor: Node2D = null) -> Vector2:
	return global_position + prompt_offset


func start_hidden_control(_hider: Node2D = null) -> void:
	_is_occupied = true
	var controller := get_visual_controller()
	if controller != null and controller.has_method("play_hide_enter"):
		controller.call("play_hide_enter")


func stop_hidden_control() -> void:
	_is_occupied = false
	var controller := get_visual_controller()
	if controller != null and controller.has_method("play_hide_exit"):
		controller.call("play_hide_exit")


func is_occupied() -> bool:
	return _is_occupied


func get_visual_controller() -> Node:
	if not visual_bush_path.is_empty():
		var target := get_node_or_null(visual_bush_path)
		if target != null and target.has_method("play_hide_enter"):
			return target
	for child in get_children():
		if child.has_method("play_hide_enter"):
			return child
	return null


func get_visual_bush() -> FloweringBush:
	return get_visual_controller() as FloweringBush
