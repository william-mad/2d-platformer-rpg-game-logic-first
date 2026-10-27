class_name DuskBat extends BeastMonster

## Aerial harasser. Circles above its prey where most swings cannot reach, then
## commits to a diving bite and climbs straight back up. Timing a swing, jump
## or ranged hit to its dive is the only reliable answer.

const Dive := &"dive"

@export var hover_height: float = 130.0
@export var circle_speed: float = 120.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var dive_windup_seconds: float = 0.5
@export_range(200.0, 900.0, 10.0, "suffix:px/s") var dive_speed: float = 560.0
@export_range(0.1, 1.0, 0.05, "suffix:s") var dive_duration_seconds: float = 0.55
@export var dive_damage: float = 1.25
@export var dive_knockout_damage: float = 14.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var dive_trigger_distance: float = 260.0
@export_range(0.5, 6.0, 0.1, "suffix:s") var dive_cooldown_seconds: float = 2.4

var _dive_direction: Vector2 = Vector2.ZERO
var _dive_time_left: float = 0.0
var _orbit_phase: float = 0.0


func _beast_ready() -> void:
	max_hp = 6.0
	alert_radius = 620.0
	chase_radius = 400.0
	chase_walk_speed = 0.0
	gravity_enabled = false
	touch_damage_enabled = false
	_orbit_phase = rng.randf() * TAU


func _process_beast_movement(delta: float) -> void:
	if beast_state != BeastState.CHASE and beast_state != BeastState.ALERT:
		velocity.x = move_toward(velocity.x, idle_direction * 30.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		_drift_to_altitude()
		return
	if focus_target == null or not is_instance_valid(focus_target):
		_drift_to_altitude()
		return
	# Orbit: circle around the target's head with a lazy sine wobble.
	_orbit_phase += delta * 1.6
	var anchor := focus_target.global_position + Vector2(0.0, -hover_height)
	var offset := Vector2(cos(_orbit_phase), sin(_orbit_phase) * 0.4) * 46.0
	var to_anchor := (anchor + offset) - global_position
	velocity = velocity.lerp(to_anchor.limit_length(circle_speed * _current_speed_mult() * 2.2), minf(3.0 * delta, 1.0))


func _drift_to_altitude() -> void:
	var floor_ray := get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0.0, 700.0), 1, [get_rid()])
	)
	var target_y := global_position.y - hover_height
	if not floor_ray.is_empty():
		target_y = floor_ray.position.y - hover_height
	velocity.y = clampf((target_y - global_position.y) * 1.8, -160.0, 160.0)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	if focus_target == null or not is_instance_valid(focus_target):
		return
	var distance := distance_to_target()
	if distance <= dive_trigger_distance and cooldown_ready(Dive):
		start_attack(Dive, dive_windup_seconds)


func _process_attack_windup(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
	velocity.y = move_toward(velocity.y, 0.0, walk_acceleration * delta)
	_play_beast_animation(&"special", true)


func _release_attack() -> void:
	if focus_target != null and is_instance_valid(focus_target):
		_dive_direction = (focus_target.global_position - global_position).normalized()
	else:
		_dive_direction = Vector2(idle_direction, 0.4).normalized()
	_dive_time_left = dive_duration_seconds
	enter_active(dive_duration_seconds)


func _process_attack_active(delta: float) -> bool:
	_dive_time_left = maxf(_dive_time_left - delta, 0.0)
	velocity = _dive_direction * dive_speed
	squash(0.82, 1.18)
	if focus_target != null and is_instance_valid(focus_target):
		var distance := global_position.distance_to(focus_target.global_position)
		if distance <= 40.0:
			focus_target.call("take_damage", dive_damage, global_position, self, dive_knockout_damage)
			set_cooldown(Dive, dive_cooldown_seconds)
			enter_recover(0.2)
			return true
	if _dive_time_left <= 0.0 or is_on_floor() or is_on_wall() or is_on_ceiling():
		set_cooldown(Dive, dive_cooldown_seconds)
		enter_recover(0.25)
		return true
	return false


func is_attack_committed() -> bool:
	return attack_id == Dive and attack_phase == AttackPhase.ACTIVE
