class_name MossTitan extends BeastMonster

## Slow jungle guardian with deep roots. Three heavy attacks on independent
## cooldowns — a wide root sweep up close, a telegraphed stomp ring, and a
## lobbed boulder for distance. Below a third of its health it enrages: faster
## decisions, heavier steps. Its bulk shrugs off chip damage while winding up.

const Sweep := &"sweep"
const Stomp := &"stomp"
const Boulder := &"boulder"

@export var walk_speed: float = 42.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var sweep_range: float = 96.0
@export_range(0.05, 2.5, 0.05, "suffix:s") var sweep_windup_seconds: float = 0.8
@export var sweep_damage: float = 2.0
@export_range(0.05, 2.5, 0.05, "suffix:s") var stomp_windup_seconds: float = 0.95
@export_range(24.0, 300.0, 1.0, "suffix:px") var stomp_radius: float = 132.0
@export var stomp_damage: float = 2.5
@export var stomp_knockout_damage: float = 22.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var boulder_min_range: float = 170.0
@export_range(24.0, 900.0, 1.0, "suffix:px") var boulder_max_range: float = 520.0
@export_range(0.05, 2.5, 0.05, "suffix:s") var boulder_windup_seconds: float = 0.9
@export var boulder_damage: float = 1.5
@export var boulder_burst_damage: float = 1.0
@export_range(0.0, 1.0, 0.05) var windup_armor_multiplier: float = 0.55
@export_range(0.0, 1.0, 0.05) var enrage_health_ratio: float = 0.35

var _enraged: bool = false
var _stomp_radius: float = 0.0
var _stomp_center: Vector2 = Vector2.ZERO
var _stomp_progress: float = 0.0


func _beast_ready() -> void:
	max_hp = 40.0
	alert_radius = 620.0
	chase_radius = 360.0
	chase_walk_speed = walk_speed
	touch_damage = 1.0
	decision_interval_seconds = 0.55
	minimum_state_seconds = 1.6


func _process_beast_movement(delta: float) -> void:
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 14.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	var speed := walk_speed * (1.7 if _enraged else 1.0)
	velocity.x = move_toward(velocity.x, direction_to_target() * speed, walk_acceleration * 0.5 * delta)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	if not _enraged and hp <= max_hp * enrage_health_ratio:
		_enraged = true
		decision_interval_seconds = 0.32
		minimum_state_seconds = 0.9
		_play_beast_animation(&"walk", true)
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= sweep_range and cooldown_ready(Sweep):
		start_attack(Sweep, sweep_windup_seconds)
	elif distance <= stomp_radius * 0.85 and cooldown_ready(Stomp) and not cooldown_ready(Sweep):
		start_attack(Stomp, stomp_windup_seconds)
	elif distance >= boulder_min_range and distance <= boulder_max_range and cooldown_ready(Boulder):
		start_attack(Boulder, boulder_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.3)
	if attack_id == Stomp:
		squash(lerpf(1.0, 1.14, pulse), lerpf(1.0, 0.8, pulse))
	else:
		squash(lerpf(1.0, 0.92, pulse), lerpf(1.0, 1.1, pulse))


func _get_current_windup_seconds() -> float:
	match attack_id:
		Sweep:
			return sweep_windup_seconds
		Stomp:
			return stomp_windup_seconds
		_:
			return boulder_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Sweep:
			enter_active(0.25)
		Stomp:
			_stomp_center = global_position
			_stomp_radius = 0.0
			_stomp_progress = 0.0
			enter_active(0.55)
		Boulder:
			_fire_boulder()


func _process_attack_active(delta: float) -> bool:
	match attack_id:
		Sweep:
			if attack_phase_timer > 0.18 and focus_target != null and is_instance_valid(focus_target):
				var to_target := focus_target.global_position - global_position
				if absf(to_target.x) <= sweep_range + 20.0 and absf(to_target.y) <= 60.0 and signf(to_target.x) == idle_direction:
					focus_target.call("take_damage", sweep_damage, global_position, self, 16.0)
			return true
		Stomp:
			return _process_stomp(delta)
		_:
			return true


func _process_stomp(delta: float) -> bool:
	_stomp_progress = clampf(_stomp_progress + delta / 0.55, 0.0, 1.0)
	_stomp_radius = stomp_radius * (1.0 - pow(1.0 - _stomp_progress, 2.0))
	squash(1.2, 0.8)
	# The wave front is the damage line, exactly like the sporeling's slam.
	var _radius_squared := _stomp_radius * _stomp_radius
	for group_name in target_groups:
		for candidate in get_tree().get_nodes_in_group(String(group_name)):
			var candidate_node := candidate as Node2D
			if not is_valid_combat_target(candidate_node):
				continue
			var flat_distance := absf(candidate_node.global_position.x - _stomp_center.x)
			if flat_distance <= _stomp_radius and absf(candidate_node.global_position.y - _stomp_center.y) <= 70.0:
				candidate_node.call("take_damage", stomp_damage, _stomp_center, self, stomp_knockout_damage)
	if _stomp_progress >= 1.0:
		set_cooldown(Stomp, 3.6)
		enter_recover(0.6)
		return true
	return false


func _fire_boulder() -> void:
	var muzzle := global_position + Vector2(idle_direction * 16.0, -46.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 260.0, 0.0)
	var flight_time := clampf(absf(aim.x - muzzle.x) / 420.0, 0.55, 1.2)
	var bolt_velocity := solve_arc_velocity(muzzle, aim, flight_time, 1300.0)
	spawn_bolt(
		Vector2(idle_direction * 16.0, -46.0),
		bolt_velocity,
		boulder_damage,
		18.0,
		{
			"gravity": 1300.0,
			"color": Color(0.75, 0.72, 0.62, 1.0),
			"lifetime": 2.2,
			"scale": 2.0,
			"spin": 4.0,
			"burst_radius": 70.0,
			"burst_damage": boulder_burst_damage,
			"burst_knockout": 12.0,
			"burst_color": Color(0.8, 0.76, 0.6, 0.7),
		}
	)
	enter_recover(0.55)
	set_cooldown(Boulder, 3.8)


func _incoming_damage_multiplier(_amount: float, _damage_source_position: Vector2, _source: Node) -> float:
	# Bulk resistances: less chip damage while coiling up for a hit.
	if attack_phase == AttackPhase.WINDUP:
		return windup_armor_multiplier
	return 1.0
