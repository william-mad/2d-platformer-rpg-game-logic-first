class_name HiddenSpot extends Area2D

@export var move_with_player_while_hidden: bool = true
@export var visual_bush_path: NodePath = ^"FloweringBush"

var _is_occupied: bool = false


func should_move_with_player_while_hidden() -> bool:
	return move_with_player_while_hidden


func start_hidden_control(_hider: Node2D = null) -> void:
	_is_occupied = true
	var bush := get_visual_bush()
	if bush != null:
		bush.play_hide_enter()


func stop_hidden_control() -> void:
	_is_occupied = false
	var bush := get_visual_bush()
	if bush != null:
		bush.play_hide_exit()


func is_occupied() -> bool:
	return _is_occupied


func get_visual_bush() -> FloweringBush:
	if not visual_bush_path.is_empty():
		var bush := get_node_or_null(visual_bush_path) as FloweringBush
		if bush != null:
			return bush
	for child in get_children():
		if child is FloweringBush:
			return child as FloweringBush
	return null
