class_name CinderHopper extends BeastMonster

## Fire-fueled acrobat. Lives in the air: fast chase hops, wall-bounce kicks
## mid-flight, and a committed leap-kick that trails flame across the ground.
## Grounding it is nearly impossible — intercepting its arc is the play.

const LeapKick := &"leap"
const Flick := &"flick"

@export_range(0.05, 2.0, 0.05, "suffix:s") var leap_windup_seconds: float = 0.4
@export_range(200.0, 800.0, 10.0, "suffix:px/s") var leap_speed: float = 460.0
@export var leap_vertical_speed: float = 520.0
@export var leap_damage: float = 1.25
@export var leap_knockout_damage: float = 14.0
@export_range(24.0, 200.0, 1.0, "suffix:px") var flick_range: float = 58.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var flick_windup_seconds: float = 0.24
@export var flick_damage: float = 1.0
@export_range(0.0, 1.0, 0.05) var wall_bounce_retention: float = 0.85

var _leap_hit: bool = false


func _beast_ready() -> void:
	max_hp = 9.0
	alert_radius = 600.0
	chase_radius = 340.0
	chase_walk_speed = 0.0
	touch_damage = 0.5


func _process_beast_movement(delta: float) -> void:
	_process_hop_cycle(delta, 0.26)


func _get_hop_velocity() -> Vector2:
	match beast_state:
		BeastState.CHASE:
			return Vector2(330.0 * direction_to_target(), -460.0)
		BeastState.ALERT:
			return Vector2(200.0 * direction_to_target(), -380.0)
		_:
			if is_on_wall() or rng.randf() < 0.3:
				idle_direction *= -1.0
			return Vector2(90.0 * idle_direction, -260.0)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= flick_range and cooldown_ready(Flick) and is_on_floor():
		start_attack(Flick, flick_windup_seconds)
	elif distance >= 110.0 and distance <= 380.0 and cooldown_ready(LeapKick) and is_on_floor():
		start_attack(LeapKick, leap_windup_seconds)


## Wall impacts mid-hop turn into a spring: the hopper ricochets forward.
func _process_beast_motion(delta: float, velocity_after_gravity: Vector2) -> void:
	super._process_beast_motion(delta, velocity_after_gravity)
	if attack_id == LeapKick and attack_phase == AttackPhase.ACTIVE and is_on_wall():
		velocity.x = -velocity.x * wall_bounce_retention
		velocity.y = minf(velocity.y, -220.0)
		_leap_hit = false


func _process_attack_windup(_delta: float) -> void:
	velocity.x = 0.0
	squash(1.2, 0.78)


func _get_current_windup_seconds() -> float:
	return leap_windup_seconds if attack_id == LeapKick else flick_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		LeapKick:
			var gap := absf(focus_target.global_position.x - global_position.x) if focus_target != null and is_instance_valid(focus_target) else 150.0
			var airtime := (2.0 * leap_vertical_speed) / gravity
			var horizontal := clampf(gap / airtime, 140.0, leap_speed)
			velocity = Vector2(horizontal * idle_direction, -leap_vertical_speed)
			_leap_hit = false
			enter_active(1.3)
		Flick:
			velocity.x = direction_to_target() * 160.0
			enter_active(0.14)


func _process_attack_active(_delta: float) -> bool:
	if attack_id == LeapKick:
		if not _leap_hit and focus_target != null and is_instance_valid(focus_target):
			if global_position.distance_to(focus_target.global_position) <= 48.0:
				focus_target.call("take_damage", leap_damage, global_position, self, leap_knockout_damage)
				_leap_hit = true
				set_cooldown(LeapKick, 2.0)
				enter_recover(0.25)
				return true
		if is_on_floor() and velocity.y >= 0.0:
			set_cooldown(LeapKick, 1.7)
			enter_recover(0.3)
			return true
		return false
	if attack_id == Flick and attack_phase_timer > 0.04 and focus_target != null and is_instance_valid(focus_target):
		if global_position.distance_to(focus_target.global_position) <= flick_range + 24.0:
			focus_target.call("take_damage", flick_damage, global_position, self, 8.0)
	return true


func is_attack_committed() -> bool:
	return attack_id == LeapKick and attack_phase == AttackPhase.ACTIVE
