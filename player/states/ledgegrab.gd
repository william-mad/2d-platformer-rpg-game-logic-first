class_name PlayerStateLedgeGrab extends PlayerState


func init() -> void:
	pass



func enter() -> void:
	player.animation_player.play(&"ledge_grab")
	player.animation_player.advance(0.0)
	player.set_collider_disabled(player.ledgegrabcolider, false)
	pass



func exit() -> void:
	player.set_collider_disabled(player.ledgegrabcolider, true)
	pass


func handle_input( _event : InputEvent) -> PlayerState:
	if _event.is_action_released("attack"):
		clear_attack_charge()
		return next_state
	
	if _event.is_action_pressed( "jump" ):
		return jump
	if _event.is_action_pressed("crouch"):
		player.position.y += 4
		return fall
	return next_state


func process(_delta: float) -> PlayerState:
	if player.ongrounddetection.is_colliding():
		return idle
	return next_state


func physics_update_before_move(_delta: float) -> void:
	player.velocity.x = 0


func physics_update_after_move(_delta: float) -> PlayerState:
	if player.ongrounddetection.is_colliding():
		return idle
	# Exit to Fall immediately if the supporting ledge disappears or is not valid terrain.
	if player.velocity.y > 0.5 or not player.is_on_floor() or not has_valid_ledge_floor_collision():
		return fall

	return next_state
