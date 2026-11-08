class_name StoneSentinel extends BeastMonster

## Rune-etched wall of rock. Creeps forward, lobs heavy boulders that burst on
## landing, stomps anything adjacent, and periodically hardens its stone until
## blows barely register. Patience and flanking boulder-spam win the day.

const Boulder := &"boulder"
const Stomp := &"stomp"
const Harden := &"harden"

@export var walk_speed: float = 32.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var boulder_min_range: float = 150.0
@export_range(24.0, 800.0, 1.0, "suffix:px") var boulder_max_range: float = 520.0
@export_range(0.05, 2.5, 0.05, "suffix:s") var boulder_windup_seconds: float = 0.7
@export var boulder_damage: float = 1.5
@export var boulder_burst_damage: float = 1.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var stomp_radius: float = 88.0
@export_range(0.05, 2.5, 0.05, "suffix:s") var stomp_windup_seconds: float = 0.7
@export var stomp_damage: float = 1.5
@export var stomp_knockout_damage: float = 18.0
@export_range(0.05, 2.5, 0.05, "suffix:s") var harden_windup_seconds: float = 0.4
@export_range(0.1, 5.0, 0.1, "suffix:s") var harden_duration_seconds: float = 2.2
@export_range(0.0, 1.0, 0.05) var harden_armor_multiplier: float = 0.2
@export_range(0.5, 10.0, 0.1, "suffix:s") var harden_cooldown_seconds: float = 7.0

var _hardened_timer: float = 0.0
var _stomp_center: Vector2 = Vector2.ZERO


func _beast_ready() -> void:
	max_hp = 20.0
	alert_radius = 560.0
	chase_radius = 340.0
	chase_walk_speed = walk_speed
	touch_damage = 0.75


func _process_beast_movement(delta: float) -> void:
	_hardened_timer = maxf(_hardened_timer - delta, 0.0)
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 12.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	velocity.x = move_toward(velocity.x, direction_to_target() * chase_walk_speed * _current_speed_mult(), walk_acceleration * 0.5 * delta)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= stomp_radius * 0.8 and cooldown_ready(Stomp):
		start_attack(Stomp, stomp_windup_seconds)
	elif distance <= 130.0 and not cooldown_ready(Harden):
		start_attack(Harden, harden_windup_seconds)
	elif distance >= boulder_min_range and distance <= boulder_max_range and cooldown_ready(Boulder):
		start_attack(Boulder, boulder_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.26)
	squash(lerpf(1.0, 1.12, pulse), lerpf(1.0, 0.88, pulse))


func _get_current_windup_seconds() -> float:
	match attack_id:
		Stomp:
			return stomp_windup_seconds
		Harden:
			return harden_windup_seconds
		_:
			return boulder_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Boulder:
			_fire_boulder()
		Stomp:
			_stomp_center = global_position
			enter_active(0.18)
		Harden:
			_hardened_timer = harden_duration_seconds
			set_cooldown(Harden, harden_cooldown_seconds)
			_play_beast_animation(&"special", true)
			enter_recover(0.2)


func _process_attack_active(_delta: float) -> bool:
	if attack_id != Stomp:
		return true
	var radius_squared := stomp_radius * stomp_radius
	for group_name in target_groups:
		for candidate in get_tree().get_nodes_in_group(String(group_name)):
			var candidate_node := candidate as Node2D
			if not is_valid_combat_target(candidate_node):
				continue
			var to_candidate := candidate_node.global_position - _stomp_center
			if to_candidate.length_squared() > radius_squared or absf(to_candidate.y) > 80.0:
				continue
			candidate_node.call("take_damage", stomp_damage, _stomp_center, self, stomp_knockout_damage)
	set_cooldown(Stomp, 3.2)
	enter_recover(0.5)
	return true


func _fire_boulder() -> void:
	var muzzle := global_position + Vector2(idle_direction * 14.0, -40.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 280.0, 0.0)
	var flight_time := clampf(absf(aim.x - muzzle.x) / 380.0, 0.55, 1.15)
	var bolt_velocity := solve_arc_velocity(muzzle, aim, flight_time, 1300.0)
	spawn_bolt(
		Vector2(idle_direction * 14.0, -40.0),
		bolt_velocity,
		boulder_damage,
		16.0,
		{
			"gravity": 1300.0,
			"color": Color(0.78, 0.78, 0.74, 1.0),
			"lifetime": 2.2,
			"scale": 1.8,
			"spin": 5.0,
			"burst_radius": 60.0,
			"burst_damage": boulder_burst_damage,
			"burst_knockout": 10.0,
			"burst_color": Color(0.7, 0.7, 0.65, 0.65),
		}
	)
	enter_recover(0.5)
	set_cooldown(Boulder, 2.6)


func _incoming_damage_multiplier(_amount: float, _damage_source_position: Vector2, _source: Node) -> float:
	if _hardened_timer > 0.0:
		return harden_armor_multiplier
	return 1.0
