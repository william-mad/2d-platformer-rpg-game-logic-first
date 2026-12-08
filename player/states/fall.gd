class_name PlayerStateFall extends PlayerState

#accelerated fall:
@export var fall_gravity_multiplier : float = 1.25

#coyote time:
@export var coyote_time : float = 0.1
var coyote_timer: float = 0
var air_movement_speed: float = 220.0
var using_running_profile: bool = false
const MOBILE_JUMP_BUFFER_SECONDS := 0.14
var jump_buffer_timer: float = 0.0
var buffered_jump_released: bool = false


func init() -> void:
	pass



func enter() -> void:
	_clear_jump_buffer()
	_capture_air_profile()
	if player.previous_state != crouch:
		player.ledgedetec.enabled = true
	player.animation_player.play("fall")
	player.animation_player.pause()
	#fall faster
	if player.gravity_multiplier < fall_gravity_multiplier:
		player.gravity_multiplier = fall_gravity_multiplier
	
	# Keep coyote time for either grounded movement state.
	if player.previous_state == run or player.previous_state == walk:
		coyote_timer = coyote_time
	else:
		coyote_timer = 0
	set_jump_frame()
	
	
	pass



func exit() -> void:
	_clear_jump_buffer()
	player.ledgedetec.enabled = false
	player.gravity_multiplier = 1.0
	pass


func handle_input(_event : InputEvent) -> PlayerState:
	var requested_dash := get_dash_state_from_input(_event)

	if requested_dash != null:
		return requested_dash
	
	if _event.is_action_pressed("charm") and can_hide_airborne():
		return hidden

	if _event.is_action_released("attack"):
		return get_attack_release_state()
	
	if _event.is_action_pressed("jump"):
		if coyote_timer > 0:
			return jump
		if player.uses_mobile_run_profile():
			jump_buffer_timer = MOBILE_JUMP_BUFFER_SECONDS
			buffered_jump_released = false
	elif _event.is_action_released("jump") and jump_buffer_timer > 0.0:
		buffered_jump_released = true
	
	#if press down, go down 5x faster
	if _event.is_action_pressed("crouch"):
		player.gravity_multiplier = player.gravity_multiplier * 5
		player.ledgedetec.enabled = false
		return fall
	
	if _event.is_action_released("crouch"):
		player.gravity_multiplier = fall_gravity_multiplier
		player.ledgedetec.enabled = true
		return fall
		
	return next_state


func process(_delta: float) -> PlayerState:
	coyote_timer -= _delta 
	jump_buffer_timer = maxf(jump_buffer_timer - _delta, 0.0)
	return next_state

func physics_update_before_move(_delta: float) -> void:
	var disable_grip := not player.ledgedetec.is_colliding()
	if player.ledgegrabcolider.disabled != disable_grip:
		player.ledgegrabcolider.disabled = disable_grip
	air_movement_speed = player.get_run_speed()
	player.velocity.x = player.direction.x * air_movement_speed


func physics_update_after_move(_delta: float) -> PlayerState:
	#player on the floor, is idle:
	if (
		player.is_on_floor()
		and Input.is_action_pressed("crouch")
		and not player.is_rope_pay_out_control_active()
	):
		return crouch
	elif player.is_on_floor():
		if jump_buffer_timer > 0.0 and player.uses_mobile_run_profile():
			jump.cut_buffered_jump = buffered_jump_released
			_clear_jump_buffer()
			return jump
		if not player.ongrounddetection.is_colliding():
			return ledge_grab
		else:
			return get_ground_movement_state_for_profile(using_running_profile)
	# Optional wall slide (null-safe: absent without the WallSlide scene node).
	if wall_slide != null:
		var wall_slide_state := wall_slide.try_enter_from_fall()
		if wall_slide_state != null:
			return wall_slide_state
	set_jump_frame()
	return next_state




func _clear_jump_buffer() -> void:
	jump_buffer_timer = 0.0
	buffered_jump_released = false


func set_jump_frame() -> void:
	# Use the rising sheet while an interrupted jump still has upward velocity;
	# switch to the dedicated three-frame fall animation at the apex.
	if player.velocity.y < 0.0:
		if player.animation_player.assigned_animation != &"jump":
			player.animation_player.play("jump")
			player.animation_player.pause()
		jump.set_jump_frame()
		return

	if player.animation_player.assigned_animation != &"fall":
		player.animation_player.play("fall")
		player.animation_player.pause()
	var frame_time := remap(player.velocity.y, 0.0, 1000.0, 0.5, 1.0)
	player.seek_animation_pose(clampf(frame_time, 0.5, 0.999))


func get_air_movement_speed() -> float:
	return player.get_run_speed()


func is_using_running_profile() -> bool:
	return using_running_profile


func _capture_air_profile() -> void:
	if player.uses_mobile_run_profile():
		using_running_profile = true
		air_movement_speed = get_profile_movement_speed(true)
		return

	if player.previous_state == jump:
		using_running_profile = jump.is_using_running_profile()
		air_movement_speed = jump.get_air_movement_speed()
		return

	# Grounded gameplay states always resume as Run; preserve Walk only when a
	# scene explicitly selected its walk locomotion profile.
	using_running_profile = not player.use_walk_locomotion and player.previous_state != walk
	air_movement_speed = get_profile_movement_speed(using_running_profile)
