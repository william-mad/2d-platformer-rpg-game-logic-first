class_name PlayerStateDash extends PlayerState

@export_group("Dash Feel")
@export var dash_speed: float = 1650.0
@export var dash_duration: float = 0.16
@export var dash_exit_speed_multiplier: float = 0.75
@export var dash_ease_power: float = 1.85
@export var air_vertical_velocity_multiplier: float = 0.22
@export var dash_gravity_multiplier: float = 0.0
@export_range(0.0, 0.5, 0.01, "suffix:s") var dash_invulnerability_duration: float = 0.16
@export_group("Mobile Dash")
@export_range(1.0, 2.0, 0.05) var mobile_dash_speed_multiplier: float = 1.15
@export_range(1.0, 2.0, 0.05) var mobile_dash_duration_multiplier: float = 1.2

@export_group("Input")
@export var cooldown_time: float = 0.28
@export_range(0.0, 0.5, 0.01, "suffix:s") var roll_input_grace_time: float = 0.14

@export_group("Visuals")
@export var afterimage_enabled: bool = true
@export var afterimage_interval: float = 0.026
@export var afterimage_lifetime: float = 0.18
@export var afterimage_color: Color = Color(0.45, 0.8, 1.0, 0.42)
@export var streak_enabled: bool = true
@export var streak_length: float = 86.0
@export var streak_lifetime: float = 0.11
@export var streak_width: float = 6.0
@export var streak_color: Color = Color(0.7, 0.95, 1.0, 0.55)

var dash_timer: float = 0.0
var dash_elapsed: float = 0.0
var active_dash_duration: float = 0.0
var dash_direction: float = 1.0
var cooldown_end_msec: int = 0
var previous_gravity_multiplier: float = 1.0
var afterimage_timer: float = 0.0
var roll_grace_timer: float = 0.0
var dash_motion_active: bool = false

@onready var roll_state: PlayerStateRoll = %Roll


func init() -> void:
	pass


func enter() -> void:
	player.start_damage_invulnerability(dash_invulnerability_duration)
	run.enable_running()
	active_dash_duration = get_effective_dash_duration()
	dash_timer = active_dash_duration
	dash_elapsed = 0.0
	afterimage_timer = 0.0
	roll_grace_timer = roll_input_grace_time
	dash_motion_active = true
	previous_gravity_multiplier = player.gravity_multiplier
	player.gravity_multiplier = dash_gravity_multiplier
	cooldown_end_msec = Time.get_ticks_msec() + int(cooldown_time * 1000.0)
	player.animation_player.play("run")
	player.velocity.x = dash_direction * get_current_dash_speed()
	if player.is_on_floor():
		player.velocity.y = minf(player.velocity.y, 0.0)
	else:
		player.velocity.y *= clampf(air_vertical_velocity_multiplier, 0.0, 1.0)
	player.ledgegrabcolider.disabled = true
	_spawn_dash_streak()
	_spawn_afterimage()
	next_state = null


func exit() -> void:
	_finish_dash_motion()


func _finish_dash_motion() -> void:
	if not dash_motion_active:
		return

	dash_motion_active = false
	player.gravity_multiplier = previous_gravity_multiplier
	var run_speed := player.get_run_speed()
	if player.direction.x == 0.0:
		player.velocity.x = dash_direction * run_speed * dash_exit_speed_multiplier
	else:
		player.velocity.x = player.direction.x * run_speed * dash_exit_speed_multiplier


func handle_input(_event: InputEvent) -> PlayerState:
	if _event.is_action_pressed("crouch"):
		roll_state.prepare_from_dash(dash_direction, player.velocity.x)
		return roll_state

	if _event.is_action_released("attack"):
		clear_attack_charge()

	return null


func process(delta: float) -> PlayerState:
	var grace_delta := delta
	if dash_motion_active:
		var active_delta := minf(delta, maxf(dash_timer, 0.0))
		dash_timer -= delta
		dash_elapsed += active_delta
		update_dash_visuals(active_delta)

		if dash_timer > 0.0:
			return null

		grace_delta = maxf(-dash_timer, 0.0)
		_finish_dash_motion()

	roll_grace_timer = maxf(roll_grace_timer - grace_delta, 0.0)
	if roll_grace_timer > 0.0:
		return null

	if player.is_on_floor():
		if player.direction.x != 0:
			return run

		return idle

	return fall


func physics_process(_delta: float) -> PlayerState:
	if dash_motion_active:
		player.velocity.x = dash_direction * get_current_dash_speed()
	elif player.direction.x != 0.0:
		player.velocity.x = player.direction.x * player.get_run_speed()
	else:
		var recovery_time := maxf(roll_input_grace_time, 0.001)
		player.velocity.x = move_toward(
			player.velocity.x,
			0.0,
			player.get_run_speed() * _delta / recovery_time
		)

	return null


func get_dash_state_from_input(_event: InputEvent, apply_facing: bool = true) -> PlayerState:
	if _event is InputEventKey and (_event as InputEventKey).echo:
		return null
	if not _event.is_action_pressed("dash"):
		return null

	var now := Time.get_ticks_msec()
	if now < cooldown_end_msec:
		return null
	if not player.is_player_ability_unlocked(ProgressionIds.ABILITY_DASH):
		return null

	dash_direction = _resolve_dash_direction()
	# Attack recovery may buffer a dash without turning the still-active fist/blade.
	if apply_facing:
		player.apply_facing_left(dash_direction < 0.0)
	run.enable_running()
	return self


func _resolve_dash_direction() -> float:
	# Touch drags and a dash tap can arrive before Player._process updates
	# direction. Prefer the current input over last frame's cached direction.
	var input_x := Input.get_axis(&"left", &"right")
	if not is_zero_approx(input_x):
		return signf(input_x)
	if player.direction.x < 0.0:
		return -1.0
	if player.direction.x > 0.0:
		return 1.0
	return -1.0 if player.sprite_2d.flip_h else 1.0


func get_effective_dash_speed() -> float:
	if player.uses_mobile_run_profile():
		return dash_speed * maxf(mobile_dash_speed_multiplier, 1.0)
	return dash_speed


func get_effective_dash_duration() -> float:
	if player.uses_mobile_run_profile():
		return dash_duration * maxf(mobile_dash_duration_multiplier, 1.0)
	return dash_duration


func get_current_dash_speed() -> float:
	var duration := maxf(active_dash_duration, 0.001)
	var progress := clampf(dash_elapsed / duration, 0.0, 1.0)
	var eased_progress := pow(progress, maxf(dash_ease_power, 0.01))
	var exit_speed := player.get_run_speed() * maxf(dash_exit_speed_multiplier, 0.0)
	return lerpf(get_effective_dash_speed(), exit_speed, eased_progress)


func update_dash_visuals(delta: float) -> void:
	if not afterimage_enabled:
		return

	afterimage_timer -= delta
	if afterimage_timer > 0.0:
		return

	afterimage_timer = maxf(afterimage_interval, 0.001)
	_spawn_afterimage()


func _spawn_afterimage() -> void:
	if not afterimage_enabled:
		return

	var source := player.get_active_visual_sprite()
	if source == null or source.texture == null:
		return

	var ghost := Sprite2D.new()
	ghost.texture = source.texture
	ghost.hframes = source.hframes
	ghost.vframes = source.vframes
	ghost.frame = source.frame
	ghost.flip_h = source.flip_h
	ghost.flip_v = source.flip_v
	ghost.centered = source.centered
	ghost.offset = source.offset
	ghost.modulate = afterimage_color
	ghost.z_index = source.z_index - 1
	ghost.top_level = true
	ghost.global_transform = source.global_transform

	var parent := get_dash_visual_parent()
	parent.add_child(ghost)

	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, maxf(afterimage_lifetime, 0.01))
	tween.tween_callback(Callable(ghost, "queue_free"))


func _spawn_dash_streak() -> void:
	if not streak_enabled:
		return

	var parent := get_dash_visual_parent()
	var streak := Line2D.new()
	streak.default_color = streak_color
	streak.width = maxf(streak_width, 1.0)
	streak.z_index = 30
	streak.top_level = true

	var active_sprite := player.get_active_visual_sprite()
	var center := active_sprite.global_position if active_sprite != null else player.global_position
	var start := center - Vector2(dash_direction * absf(streak_length), 0.0)
	var end := center + Vector2(dash_direction * 12.0, 0.0)
	streak.add_point(start)
	streak.add_point(end)
	parent.add_child(streak)

	var tween := streak.create_tween()
	tween.tween_property(streak, "width", 1.0, maxf(streak_lifetime, 0.01))
	tween.parallel().tween_property(streak, "modulate:a", 0.0, maxf(streak_lifetime, 0.01))
	tween.tween_callback(Callable(streak, "queue_free"))


func get_dash_visual_parent() -> Node:
	if player.get_parent() != null:
		return player.get_parent()

	return player
