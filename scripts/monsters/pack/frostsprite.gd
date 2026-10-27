class_name FrostSprite extends BeastMonster

## Cruel little zone mage. Rains fast icicle volleys and breathes out a frost
## puff that chills everything near it, all while drifting out of reach like
## the imp — only colder, and harder to corner.

const Icicles := &"icicles"
const FrostPuff := &"puff"

@export var hover_height: float = 104.0
@export var hover_speed: float = 84.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var attack_min_range: float = 110.0
@export_range(24.0, 800.0, 1.0, "suffix:px") var attack_max_range: float = 430.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var icicle_windup_seconds: float = 0.45
@export_range(1, 5, 1) var icicle_count: int = 3
@export var icicle_damage: float = 0.6
@export var icicle_speed: float = 520.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var puff_windup_seconds: float = 0.65
@export_range(24.0, 250.0, 5.0, "suffix:px") var puff_radius: float = 92.0
@export var puff_damage: float = 0.75
@export_range(24.0, 400.0, 1.0, "suffix:px") var puff_retreat_distance: float = 90.0
@export_range(24.0, 500.0, 1.0, "suffix:px") var puff_retreat_distance_travel: float = 170.0

var _retreat_timer: float = 0.0
var _retreat_direction: float = 1.0


func _beast_ready() -> void:
	max_hp = 7.0
	alert_radius = 640.0
	chase_radius = 430.0
	chase_walk_speed = 0.0
	gravity_enabled = false
	touch_damage_enabled = false


func _process_beast_movement(delta: float) -> void:
	_process_hover(delta)
	if _retreat_timer > 0.0:
		_retreat_timer = maxf(_retreat_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, _retreat_direction * hover_speed * 2.4, walk_acceleration * delta)
		return
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 26.0, walk_acceleration * delta)
		return
	face_towards(direction_to_target())
	var distance := distance_to_target()
	var desired := 0.0
	if distance < attack_min_range:
		desired = -0.9
	elif distance > attack_max_range:
		desired = 0.6
	velocity.x = move_toward(
		velocity.x,
		desired * direction_to_target() * hover_speed * _current_speed_mult(),
		walk_acceleration * delta
	)


func _process_hover(delta: float) -> void:
	var floor_ray := get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0.0, 600.0), 1, [get_rid()])
	)
	var target_y := global_position.y - hover_height
	if not floor_ray.is_empty():
		target_y = floor_ray.position.y - hover_height
	var delta_y := target_y - global_position.y
	velocity.y = clampf(delta_y * 2.6, -hover_speed * 2.0, hover_speed * 2.0)
	if delta_y < 2.0:
		velocity.y = move_toward(velocity.y, sin(Time.get_ticks_msec() / 380.0) * 16.0, 220.0 * delta)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE or _retreat_timer > 0.0:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= puff_retreat_distance and cooldown_ready(FrostPuff):
		start_attack(FrostPuff, puff_windup_seconds)
		return
	if distance >= attack_min_range and distance <= attack_max_range and cooldown_ready(Icicles):
		start_attack(Icicles, icicle_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.2)
	squash(lerpf(1.0, 0.84, pulse), lerpf(1.0, 1.18, pulse))


func _get_current_windup_seconds() -> float:
	return puff_windup_seconds if attack_id == FrostPuff else icicle_windup_seconds


func _release_attack() -> void:
	match attack_id:
		Icicles:
			_fire_icicles()
		FrostPuff:
			_release_frost_puff()


func _fire_icicles() -> void:
	var muzzle := global_position + Vector2(idle_direction * 8.0, -4.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 260.0, 10.0)
	var base_angle := (aim - muzzle).angle()
	var total := maxi(icicle_count, 1)
	for index in range(total):
		var spread_ratio := 0.0
		if total > 1:
			spread_ratio = -1.0 + 2.0 * float(index) / float(total - 1)
		var angle := base_angle + deg_to_rad(18.0 * 0.5) * spread_ratio
		spawn_bolt(
			Vector2(idle_direction * 8.0, -4.0),
			Vector2.from_angle(angle) * icicle_speed,
			icicle_damage,
			6.0,
			{
				"color": Color(0.65, 0.88, 1.0, 1.0),
				"lifetime": 1.2,
				"spin": 5.0,
			}
		)
	enter_recover(0.3)
	set_cooldown(Icicles, 1.9)


func _release_frost_puff() -> void:
	# Chill everything nearby, then glide away through the mist.
	var center := global_position
	for group_name in target_groups:
		for candidate in get_tree().get_nodes_in_group(String(group_name)):
			var candidate_node := candidate as Node2D
			if not is_valid_combat_target(candidate_node):
				continue
			if center.distance_squared_to(candidate_node.global_position) > puff_radius * puff_radius:
				continue
			candidate_node.call("take_damage", puff_damage, center, self, 8.0)
	_play_beast_animation(&"special", true)
	_retreat_direction = -direction_to_target()
	_retreat_timer = 0.5
	enter_recover(0.3)
	set_cooldown(FrostPuff, 3.4)
