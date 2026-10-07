class_name PlayerStateWallSlide extends PlayerState

const ProgressionIds := preload("res://scripts/progression/progression_ids.gd")

# Optional, self-contained state: only Fall offers entry (see
# Fall.physics_update_after_move) and Jump only reads it for the reduced
# wall-jump strength. Deleting the WallSlide node from player.tscn disables the
# whole behaviour; every reference to this state stays null-safe without it.
@export_group("Wall Slide")
@export var enabled: bool = true
@export_range(0.0, 5.0, 0.05) var slide_gravity_multiplier: float = 0.4
@export_range(0.0, 2000.0, 5.0, "suffix:px/s") var max_slide_fall_speed: float = 150.0
@export_range(0.0, 500.0, 5.0, "suffix:px/s") var wall_press_speed: float = 60.0
@export_range(1.0, 32.0, 0.5, "suffix:px") var wall_probe_distance: float = 6.0
@export_range(0.0, 1.0, 0.01) var wall_slide_pose_time: float = 0.65

@export_group("Wall Jump")
@export var wall_jump_enabled: bool = true

var using_running_profile: bool = false
# Side the grabbed wall is on (-1 left / +1 right), captured at latch time so a
# neutral input keeps the slide instead of silently detaching.
var wall_side: float = 0.0


func init() -> void:
	pass


func enter() -> void:
	var previous_fall := player.previous_state as PlayerStateFall
	if previous_fall != null:
		using_running_profile = previous_fall.using_running_profile
	else:
		using_running_profile = not player.use_walk_locomotion
	wall_side = signf(player.direction.x)
	player.gravity_multiplier = slide_gravity_multiplier
	player.animation_player.play(&"jump")
	player.animation_player.pause()
	player.seek_animation_pose(wall_slide_pose_time)
	next_state = null


func exit() -> void:
	# Restore normal gravity unless a handler already set an explicit value
	# (crouch fast-fall transitioning into Fall must survive this exit).
	if is_equal_approx(player.gravity_multiplier, slide_gravity_multiplier):
		player.gravity_multiplier = 1.0


func handle_input(event: InputEvent) -> PlayerState:
	# Mirror Fall's aerial inputs so wall sliding never eats an action falling allowed.
	var requested_dash := get_dash_state_from_input(event)
	if requested_dash != null:
		return requested_dash

	if event.is_action_released("attack"):
		return get_attack_release_state()

	if event.is_action_pressed("jump") and _can_wall_jump():
		return jump

	if event.is_action_pressed("crouch"):
		# Fast-fall off the wall exactly like Fall's accelerated drop.
		player.gravity_multiplier = fall.fall_gravity_multiplier * 5.0
		player.ledgedetec.enabled = false
		return fall

	if event.is_action_released("crouch"):
		player.ledgedetec.enabled = true
		return fall

	return next_state


func physics_update_before_move(_delta: float) -> void:
	# Same ledge-grip maintenance as Fall so ledges at wall tops keep working.
	var disable_grip := not player.ledgedetec.is_colliding()
	if player.ledgegrabcolider.disabled != disable_grip:
		player.ledgegrabcolider.disabled = disable_grip
	if player.rope.active:
		# Rope swing control only drives Jump/Fall; hand control back instead of fighting it.
		return
	# Keep pressing toward the grabbed wall so the slide stays in real contact
	# with it, even while the player is not holding any movement input.
	if player.direction.x == -wall_side:
		player.velocity.x = 0.0
	else:
		player.velocity.x = wall_side * wall_press_speed
	player.velocity.y = minf(player.velocity.y, max_slide_fall_speed)


func physics_update_after_move(_delta: float) -> PlayerState:
	if player.is_on_floor():
		if (
			Input.is_action_pressed("crouch")
			and not player.is_rope_pay_out_control_active()
		):
			return crouch
		if not player.ongrounddetection.is_colliding():
			return ledge_grab
		return get_ground_movement_state_for_profile(using_running_profile)
	if player.rope.active or not _slide_still_valid():
		return fall
	return next_state


# Called by Fall while airborne; returns this state when the fall should latch on.
func try_enter_from_fall() -> PlayerState:
	if not enabled or player.rope.active:
		return null
	if player.is_on_floor() or player.velocity.y <= 0.0:
		return null
	var press := player.direction.x
	if press == 0.0:
		return null
	# Latch on real contact with the pressed side; the probe only keeps an
	# existing slide alive so margin quirks cannot make the state flicker.
	if not player.is_on_wall() or player.get_wall_normal().x * press >= 0.0:
		return null
	return self


func _slide_still_valid() -> bool:
	if not enabled:
		return false
	if player.velocity.y < 0.0:
		return false
	# Neutral input stays attached; only actively steering away lets go.
	if player.direction.x == -wall_side:
		return false
	return _wall_is_at(wall_side)


func _wall_is_at(side: float) -> bool:
	return player.test_move(
		player.global_transform,
		Vector2.RIGHT * side * wall_probe_distance
	)


func _can_wall_jump() -> bool:
	return wall_jump_enabled and player.is_player_ability_unlocked(ProgressionIds.ABILITY_WALL_JUMP)
