class_name Thornhound extends BeastMonster

## Fast pack hunter. Circles its prey at speed and fights with two committed
## rushes: a ground dash that ends in a dizzy crash if it hits a wall, and a
## leaping pounce for distant or elevated targets. Both telegraph with a low
## crouch; dodging sideways is always faster than the dash.

const Dash := &"dash"
const Pounce := &"pounce"

@export var walk_speed: float = 185.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var dash_windup_seconds: float = 0.5
@export_range(200.0, 900.0, 10.0, "suffix:px/s") var dash_speed: float = 640.0
@export_range(0.1, 1.0, 0.05, "suffix:s") var dash_duration_seconds: float = 0.38
@export var dash_damage: float = 1.5
@export var dash_knockout_damage: float = 16.0
@export_range(24.0, 400.0, 1.0, "suffix:px") var pounce_min_distance: float = 150.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var pounce_max_distance: float = 340.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var pounce_windup_seconds: float = 0.45
@export var pounce_damage: float = 1.5
@export_range(24.0, 200.0, 1.0, "suffix:px") var pounce_land_radius: float = 70.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var dizzy_seconds: float = 1.0

var _dash_direction: float = 1.0
var _dash_time_left: float = 0.0
var _dizzy_timer: float = 0.0
var _pounce_airborne: bool = false


func _beast_ready() -> void:
	max_hp = 9.0
	alert_radius = 560.0
	chase_radius = 320.0
	chase_walk_speed = walk_speed
	progression_kill_reward_id = &"enemy_kill.pack"


func _process_beast_movement(delta: float) -> void:
	if _dizzy_timer > 0.0:
		_dizzy_timer = maxf(_dizzy_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		squash(1.08, 0.9)
		return
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 40.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	velocity.x = move_toward(velocity.x, direction_to_target() * chase_walk_speed * _current_speed_mult(), walk_acceleration * delta)


func _beast_physics(_delta: float) -> void:
	if _dizzy_timer > 0.0 or _pounce_airborne:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= 130.0 and cooldown_ready(Dash):
		start_attack(Dash, dash_windup_seconds)
	elif distance >= pounce_min_distance and distance <= pounce_max_distance and cooldown_ready(Pounce) and is_on_floor():
		start_attack(Pounce, pounce_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	# Low crouch telegraph for both rushes.
	velocity.x = 0.0
	squash(1.22, 0.72)


func _get_current_windup_seconds() -> float:
	return dash_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Dash:
			_dash_direction = idle_direction
			_dash_time_left = dash_duration_seconds
			enter_active(dash_duration_seconds)
		Pounce:
			var gap := absf(focus_target.global_position.x - global_position.x) if focus_target != null and is_instance_valid(focus_target) else 120.0
			var airtime := 0.72
			var horizontal := clampf(gap / airtime, 160.0, 520.0)
			velocity = Vector2(horizontal * idle_direction, -620.0)
			_pounce_airborne = true
			enter_active(1.4)


func _process_attack_active(delta: float) -> bool:
	match attack_id:
		Dash:
			return _process_dash(delta)
		Pounce:
			return _process_pounce()
	return true


func _process_dash(delta: float) -> bool:
	_dash_time_left = maxf(_dash_time_left - delta, 0.0)
	velocity.x = _dash_direction * dash_speed
	squash(0.82, 1.16)
	if focus_target != null and is_instance_valid(focus_target):
		var target := focus_target as CharacterBody2D
		if target != null and global_position.distance_to(target.global_position) <= 46.0:
			target.call("take_damage", dash_damage, global_position, self, dash_knockout_damage)
			set_cooldown(Dash, 1.8)
			enter_recover(0.35)
			return true
	if is_on_wall():
		_dizzy_timer = dizzy_seconds
		velocity.x = -_dash_direction * 120.0
		set_cooldown(Dash, 2.4)
		squash(0.85, 1.1)
		enter_recover(0.25)
		return true
	if _dash_time_left <= 0.0:
		set_cooldown(Dash, 1.6)
		enter_recover(0.3)
		return true
	return false


func _process_pounce() -> bool:
	if not _pounce_airborne:
		return true
	if is_on_floor() and velocity.y >= 0.0:
		_pounce_airborne = false
		_apply_pounce_landing()
		set_cooldown(Pounce, 2.2)
		enter_recover(0.4)
		return true
	return false


func _apply_pounce_landing() -> void:
	var _hit_any := false
	for group_name in target_groups:
		for candidate in get_tree().get_nodes_in_group(String(group_name)):
			var candidate_node := candidate as Node2D
			if not is_valid_combat_target(candidate_node):
				continue
			if global_position.distance_squared_to(candidate_node.global_position) > pounce_land_radius * pounce_land_radius:
				continue
			candidate_node.call("take_damage", pounce_damage, global_position, self, 14.0)
			_hit_any = true
	squash(1.3, 0.7)


func is_attack_committed() -> bool:
	return (attack_id == Dash or attack_id == Pounce) and attack_phase == AttackPhase.ACTIVE


func _on_beast_damaged(_damage: float, _source_position: Vector2, _source: Node) -> void:
	pass
