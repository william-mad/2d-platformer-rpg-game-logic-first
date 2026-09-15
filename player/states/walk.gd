class_name PlayerStateWalk extends PlayerState

## Ground walking stays just below the player's current, level-scaled run speed.
## Read the live value each movement step so progression/tuning cannot leave it stale.
@export_range(0.1, 0.99, 0.01) var walk_run_speed_ratio: float = 0.9
## Preserve separate horizontal walk air control. Vertical launch height is owned
## by Jump's single run profile, so changing this does not create a second arc.
@export var air_profile_speed: float = 120.0
@export var walk_animation: StringName = &"walk"

var walk_speed: float:
	get:
		return player.get_run_speed() * clampf(walk_run_speed_ratio, 0.1, 0.99)


func enter() -> void:
	run.clear_running()
	player.animation_player.play(walk_animation)
	player.ledgegrabcolider.disabled = true


func handle_input(event: InputEvent) -> PlayerState:
	var requested_dash := get_dash_state_from_input(event)
	if requested_dash != null:
		return requested_dash

	if event.is_action_pressed("charm") and can_hide():
		return hidden

	if event.is_action_released("attack"):
		return get_attack_release_state()

	if event.is_action_pressed("jump"):
		return jump

	if event.is_action_pressed("crouch"):
		return crouch

	return next_state


func process(_delta: float) -> PlayerState:
	if is_zero_approx(player.direction.x):
		return idle
	return next_state


func physics_update_before_move(_delta: float) -> void:
	player.velocity.x = player.direction.x * walk_speed


func physics_update_after_move(_delta: float) -> PlayerState:
	if player.velocity.y > 0.5:
		return fall
	return next_state
