class_name PlayerStateSit extends PlayerState

@export var seated_z_index: int = -7

var bench_seat: NpcBenchRestSeat = null
var bench_spot: NpcBenchRestSpot = null
var bench_sprite_center_y: float = NAN
var _has_saved_z_index: bool = false
var _saved_player_z_index: int = 1


func _exit_tree() -> void:
	_restore_seated_z_index()


func _apply_seated_z_index() -> void:
	if player == null or not is_instance_valid(player):
		return
	if not _has_saved_z_index:
		_saved_player_z_index = player.z_index
		_has_saved_z_index = true
	if player.z_index != seated_z_index:
		player.z_index = seated_z_index


func _restore_seated_z_index() -> void:
	if _has_saved_z_index and player != null and is_instance_valid(player):
		player.z_index = _saved_player_z_index
	_has_saved_z_index = false
	_saved_player_z_index = 1


func _sync_sit_sprite_position() -> void:
	if player == null or player.sit_sprite == null:
		return
	var seat_x := bench_seat.global_position.x if is_instance_valid(bench_seat) else player.global_position.x
	if is_finite(bench_sprite_center_y):
		# Align top-left of the 21x60 sit pose onto integer bench pixels (offset (-10, -21) from seat_x, bench center).
		player.sit_sprite.global_position = Vector2(
			roundf(seat_x - 10.0),
			roundf(bench_sprite_center_y - 21.0)
		)
	else:
		player.sit_sprite.position = Vector2(-10.0, -71.0)


func enter() -> void:
	player.velocity = Vector2.ZERO
	player.direction = Vector2.ZERO
	player.set_collider_disabled(player.ledgegrabcolider, true)
	player.set_collider_disabled(player.colider_stand, false)
	player.set_collider_disabled(player.colider_crouch, true)

	if player.has_method("set_camera_smoothing_speed"):
		player.set_camera_smoothing_speed(player.camera_settle_smoothing_speed)

	if is_instance_valid(bench_seat):
		player.global_position.x = roundf(bench_seat.global_position.x)
	_apply_seated_z_index()
	if player.sit_sprite != null:
		player.sit_sprite.centered = false
		_sync_sit_sprite_position()
		player.sit_sprite.flip_h = false

	if player.animation_player != null and player.animation_player.has_animation(&"sit"):
		player.animation_player.play(&"sit")
		player.animation_player.advance(0.0)

	if is_instance_valid(bench_seat):
		player.begin_spot_action(bench_seat, &"rest")


func exit() -> void:
	var released_seat := bench_seat
	bench_seat = null
	bench_spot = null
	bench_sprite_center_y = NAN

	_restore_seated_z_index()

	if player != null and player.has_method("restore_default_camera_smoothing"):
		player.restore_default_camera_smoothing()

	if player != null and player.sit_sprite != null:
		player.sit_sprite.position = Vector2(-10.0, -71.0)

	if released_seat != null and is_instance_valid(released_seat):
		released_seat.release_player(player)
		player.end_spot_action(released_seat, &"rest", true)


func handle_input(_event: InputEvent) -> PlayerState:
	if _event.is_action_pressed(&"jump"):
		return jump
	if _event.is_action_pressed(&"charm") or _event.is_action_pressed(&"crouch"):
		return idle
	if _event.is_action_pressed(&"left") or _event.is_action_pressed(&"right"):
		var move_dir := Input.get_axis(&"left", &"right")
		if not is_zero_approx(move_dir):
			player.apply_facing_left(move_dir < 0.0)
			if not player.use_walk_locomotion:
				return run
			return walk
	if _event.is_action_released(&"attack"):
		player.clear_mana_charge()
		return idle
	return next_state


func process(delta: float) -> PlayerState:
	if bench_seat == null or not is_instance_valid(bench_seat) or not bench_seat.is_occupied_by_player():
		return idle
	if not player.is_on_floor():
		return fall

	if (
		bench_spot != null
		and is_instance_valid(bench_spot)
		and not player._is_world_progression_locked()
		and player.player_needs_enabled
	):
		var game_hours := player._get_game_hours_for_real_seconds(delta)
		if game_hours > 0.0 and player.sleep_need > bench_spot.rest_sleep_need_floor:
			var drop := minf(
				bench_spot.rest_sleep_need_recovery_per_game_hour * game_hours,
				player.sleep_need - bench_spot.rest_sleep_need_floor
			)
			if drop > 0.0:
				player.apply_sleep_need_delta(-drop)

	return next_state


func physics_process(_delta: float) -> PlayerState:
	player.velocity.x = 0.0
	if is_instance_valid(bench_seat):
		player.global_position.x = roundf(bench_seat.global_position.x)
	_sync_sit_sprite_position()
	return next_state
