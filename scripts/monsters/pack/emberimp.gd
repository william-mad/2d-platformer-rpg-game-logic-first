class_name EmberImp extends BeastMonster

## Floating artillerist. Hangs above the fray lobbing fireballs that scorch on
## impact, and blinks away the moment anything gets close. Its low health makes
## it a priority target; its altitude makes that easier said than done.

const Fireball := &"fireball"
const BlinkAway := &"blink"

@export var hover_height: float = 96.0
@export var hover_speed: float = 70.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var fireball_min_range: float = 120.0
@export_range(24.0, 800.0, 1.0, "suffix:px") var fireball_max_range: float = 460.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var fireball_windup_seconds: float = 0.55
@export var fireball_damage: float = 1.0
@export var fireball_burst_damage: float = 0.75
@export_range(24.0, 200.0, 5.0, "suffix:px") var fireball_burst_radius: float = 62.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var blink_windup_seconds: float = 0.3
@export_range(24.0, 400.0, 1.0, "suffix:px") var blink_retreat_distance: float = 60.0
@export_range(24.0, 400.0, 1.0, "suffix:px") var blink_distance: float = 200.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var death_burst_radius: float = 90.0
@export var death_burst_damage: float = 1.0

var _blink_reposition_timer: float = 0.0


func _beast_ready() -> void:
	max_hp = 7.0
	alert_radius = 640.0
	chase_radius = 420.0
	chase_walk_speed = 0.0
	gravity_enabled = false
	touch_damage_enabled = false


func _process_beast_movement(delta: float) -> void:
	_process_hover(delta)
	if _blink_reposition_timer > 0.0:
		_blink_reposition_timer = maxf(_blink_reposition_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		return
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 24.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	var distance := distance_to_target()
	var desired := 0.0
	if distance < fireball_min_range:
		desired = -0.7
	elif distance > fireball_max_range:
		desired = 0.5
	velocity.x = move_toward(
		velocity.x,
		desired * direction_to_target() * hover_speed * _current_speed_mult(),
		walk_acceleration * delta
	)


## Hovering drift: keeps a floaty altitude above whatever is below.
func _process_hover(delta: float) -> void:
	var floor_ray := get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(
			global_position,
			global_position + Vector2(0.0, 600.0),
			1,
			[get_rid()]
		)
	)
	var target_y := global_position.y - hover_height
	if not floor_ray.is_empty():
		target_y = floor_ray.position.y - hover_height
	var delta_y := target_y - global_position.y
	velocity.y = clampf(delta_y * 2.4, -hover_speed * 2.0, hover_speed * 2.0)
	if delta_y < 2.0:
		velocity.y = move_toward(velocity.y, sin(Time.get_ticks_msec() / 420.0) * 14.0, 200.0 * delta)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE or _blink_reposition_timer > 0.0:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= blink_retreat_distance and cooldown_ready(BlinkAway):
		start_attack(BlinkAway, blink_windup_seconds)
		return
	if distance >= fireball_min_range and distance <= fireball_max_range and cooldown_ready(Fireball):
		start_attack(Fireball, fireball_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.2)
	squash(lerpf(1.0, 0.86, pulse), lerpf(1.0, 1.16, pulse))


func _get_current_windup_seconds() -> float:
	return blink_windup_seconds if attack_id == BlinkAway else fireball_windup_seconds


func _release_attack() -> void:
	match attack_id:
		BlinkAway:
			_blink()
		Fireball:
			_fire_fireball()


func _blink() -> void:
	_play_beast_animation(&"special", true)
	var retreat := Vector2(-direction_to_target() * blink_distance, 0.0)
	global_position += retreat
	_blink_reposition_timer = 0.3
	set_cooldown(BlinkAway, 2.8)
	enter_recover(0.2)


func _fire_fireball() -> void:
	var muzzle := global_position + Vector2(idle_direction * 12.0, -6.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 240.0, 40.0)
	var flight_time := clampf(absf(aim.x - muzzle.x) / 330.0, 0.5, 1.0)
	var bolt_velocity := solve_arc_velocity(muzzle, aim, flight_time, 900.0)
	spawn_bolt(
		Vector2(idle_direction * 12.0, -6.0),
		bolt_velocity,
		fireball_damage,
		10.0,
		{
			"gravity": 900.0,
			"color": Color(1.0, 0.55, 0.25, 1.0),
			"lifetime": 2.0,
			"spin": 6.0,
			"scale": 1.5,
			"burst_radius": fireball_burst_radius,
			"burst_damage": fireball_burst_damage,
			"burst_knockout": 10.0,
			"burst_color": Color(1.0, 0.5, 0.15, 0.75),
		}
	)
	enter_recover(0.4)
	set_cooldown(Fireball, 2.2)


func _on_died() -> void:
	# Death throes pop every ember the imp was holding.
	if is_inside_tree():
		var center := global_position
		for group_name in target_groups:
			for candidate in get_tree().get_nodes_in_group(String(group_name)):
				var candidate_node := candidate as Node2D
				if not is_instance_valid(candidate_node) or not candidate_node.has_method("take_damage"):
					continue
				if center.distance_squared_to(candidate_node.global_position) > death_burst_radius * death_burst_radius:
					continue
				candidate_node.call("take_damage", death_burst_damage, center, self, 12.0)
	super._on_died()
