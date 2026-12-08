class_name PlayerStateDowned extends PlayerState

@export var animation_name: StringName = &"player_fall"


func enter() -> void:
	next_state = null
	player.velocity.x = 0.0
	player.knockback_timer = 0.0
	player.set_collider_disabled(player.ledgegrabcolider, true)
	player.set_collider_disabled(player.colider_stand, true)
	player.set_collider_disabled(player.colider_crouch, true)
	player.set_collider_disabled(player.colider_downed, false)
	if animation_name != &"" and player.animation_player.has_animation(animation_name):
		player.animation_player.play(animation_name)
		player.animation_player.advance(0.0)
	elif player.animation_player.has_animation("idle"):
		player.animation_player.play("idle")


func exit() -> void:
	player.set_collider_disabled(player.colider_downed, true)
	player.set_collider_disabled(player.colider_stand, false)


func handle_input(_event: InputEvent) -> PlayerState:
	return null


func process(_delta: float) -> PlayerState:
	if player.is_downed:
		return null

	if player.is_on_floor():
		return idle

	return fall


func physics_process(_delta: float) -> PlayerState:
	player.velocity.x = 0.0
	return null
