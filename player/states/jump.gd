class_name PlayerStateJump extends PlayerState

@export_group("Jump Profiles")
@export var maximum_jump_velocity: float = 850.0
@export var minimum_jump_velocity: float = 300.0
@export var ledge_jump_velocity: float = 600.0

@export_group("Wall Jump")
@export_range(0.0, 2000.0, 5.0, "suffix:px/s") var wall_jump_vertical_velocity: float = 620.0
@export_range(0.0, 2000.0, 5.0, "suffix:px/s") var wall_jump_horizontal_speed: float = 380.0
@export_range(0.0, 20000.0, 50.0, "suffix:px/s^2") var wall_jump_forward_accel: float = 2800.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var wall_jump_control_lock_time: float = 0.16
@export_range(0.0, 1.0, 0.01, "suffix:s") var wall_jump_air_control_blend_time: float = 0.14
@export_range(0.0, 0.5, 0.01, "suffix:s") var wall_jump_relatch_cooldown: float = 0.10

var active_jump_velocity: float = 300.0
var air_movement_speed: float = 120.0
var using_running_profile: bool = false

func init() -> void:
	
	pass



func enter() -> void:
	_capture_jump_profile()
	player.ledgedetec.enabled = true
	player.animation_player.play("jump")
	player.animation_player.pause()
	if player.previous_state is PlayerStateWallSlide:
		_begin_wall_jump(player.previous_state as PlayerStateWallSlide)
	elif player.previous_state == ledge_grab:
		player.clear_wall_jump_momentum()
		active_jump_velocity = ledge_jump_velocity
		player.velocity.y = -active_jump_velocity
	else:
		player.clear_wall_jump_momentum()
		player.velocity.y = -active_jump_velocity
	set_jump_frame()
	pass



func exit() -> void:
	player.ledgedetec.enabled = false
	player.set_collider_disabled(player.ledgegrabcolider, true)
	pass


func handle_input(_event : InputEvent) -> PlayerState:
	var requested_dash := get_dash_state_from_input(_event)

	if requested_dash != null:
		return requested_dash
	
	if _event.is_action_pressed("charm") and can_hide_airborne():
		return hidden

	if _event.is_action_released("attack"):
		return get_attack_release_state()
		
	if _event.is_action_released("jump"):
		player.velocity.y *= 0.5
		
	return next_state


func process(_delta: float) -> PlayerState:
	return next_state

func physics_update_before_move(delta: float) -> void:
	update_ledge_grab_collider()
	air_movement_speed = player.get_run_speed()
	player.apply_air_horizontal_velocity(delta, air_movement_speed)


func physics_update_after_move(_delta: float) -> PlayerState:
	#player on the floor, is idle:
	if player.is_on_floor():
		if can_enter_ledge_grab():
			return ledge_grab
		return get_ground_movement_state_for_profile(using_running_profile)
	#player going down is falling:
	if player.velocity.y >= 0:
		return fall

	set_jump_frame()
	return next_state


func _begin_wall_jump(wall_slide_state: PlayerStateWallSlide) -> void:
	var wall_jump_dir := -signf(wall_slide_state.wall_side)
	if is_zero_approx(wall_jump_dir):
		wall_jump_dir = 1.0 if player.sprite_2d.flip_h else -1.0
	var launch_horizontal_speed := maxf(wall_jump_horizontal_speed, player.get_run_speed() * 1.15)
	active_jump_velocity = wall_jump_vertical_velocity
	player.velocity.y = -wall_jump_vertical_velocity
	player.velocity.x = wall_jump_dir * launch_horizontal_speed
	player.apply_facing_left(wall_jump_dir < 0.0)
	player.start_wall_jump_momentum(
		wall_jump_dir,
		launch_horizontal_speed,
		wall_jump_forward_accel,
		wall_jump_control_lock_time,
		wall_jump_air_control_blend_time
	)
	wall_slide_state.start_relatch_cooldown(wall_jump_relatch_cooldown)


#func to decide the frame while in the air (responsive to velocity)

func set_jump_frame() -> void:
	# PC integration: sample new art after physics, with the original desktop
	# jump velocity, variable-height input and rope-constrained motion.
	# Keep the existing velocity-to-timeline mapping: launch 0.0, apex 0.5.
	var frame_time := remap(player.velocity.y, -active_jump_velocity, 0.0, 0.0, 0.5)
	player.seek_animation_pose(clampf(frame_time, 0.0, 0.5))


func get_air_movement_speed() -> float:
	return player.get_run_speed()


func is_using_running_profile() -> bool:
	return using_running_profile


func _capture_jump_profile() -> void:
	if player.previous_state == fall:
		using_running_profile = fall.is_using_running_profile()
	elif player.previous_state == walk:
		# Preserve an explicitly selected scene-only Walk state on landing.
		using_running_profile = false
	else:
		using_running_profile = not player.use_walk_locomotion

	air_movement_speed = get_profile_movement_speed(using_running_profile)
	active_jump_velocity = _get_run_jump_velocity()


func _get_run_jump_velocity() -> float:
	var maximum_speed := maxf(player.move_speed, 0.001)
	# Jump height is a single run-profile value again. Walk/run history may still
	# choose horizontal air control, but it cannot create two vertical arcs.
	var speed_ratio := clampf(player.get_run_speed() / maximum_speed, 0.0, 1.0)
	# Ballistic jump height is proportional to vertical velocity squared.
	var proportional_velocity := maximum_jump_velocity * sqrt(speed_ratio)
	return clampf(proportional_velocity, minimum_jump_velocity, maximum_jump_velocity)
