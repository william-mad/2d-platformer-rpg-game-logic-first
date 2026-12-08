class_name PlayerStateCrouch extends PlayerState

@export var deceleration_rate : float = 10

func init() -> void:
	
	pass



func enter() -> void:
	player.set_collider_disabled(player.ledgegrabcolider, true)
	# Recover from a low punch/landing without standing up to crouch again.
	var already_low := player.previous_state == crouch_attack or player.previous_state == fall or player.previous_state == roll
	player.animation_player.play(&"crouch_hold" if already_low else &"crouch")
	player.animation_player.advance(0.0)
	player.set_collider_disabled(player.colider_stand, true)
	player.set_collider_disabled(player.colider_crouch, false)
	pass



func exit() -> void:
	player.set_collider_disabled(player.colider_stand, false)
	player.set_collider_disabled(player.colider_crouch, true)
	pass


func handle_input(_event : InputEvent) -> PlayerState:
	if _event.is_action_released("attack"):
		return get_crouch_attack_release_state()
	
	if _event.is_action_released("crouch"):
		if player.is_on_floor():
			return idle
		else:
			return fall
	elif _event.is_action_pressed("jump"):
		if player.small_platform_detection.is_colliding() == false:
			player.position.y += 4
	return next_state


func process(_delta: float) -> PlayerState:
	if not player.is_on_floor():
		return fall

	return next_state
	

func physics_process(_delta: float) -> PlayerState:
	player.velocity.x -= player.velocity.x * deceleration_rate *_delta
	return next_state
	#player on the floor, is idle:
