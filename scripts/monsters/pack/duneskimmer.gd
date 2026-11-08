class_name DuneSkimmer extends BeastMonster

## Low serpentine glider that surfs the ground in fast straight runs. While
## gliding it is hard to hurt (half damage); it only rises to bite or spit.
## Jumps clear its sweep, so the fight is about timing jumps around its passes.

const Glide := &"glide"
const Bite := &"bite"
const Spit := &"spit"

@export var glide_speed: float = 240.0
@export_range(0.0, 1.0, 0.05) var glide_armor_multiplier: float = 0.5
@export_range(24.0, 300.0, 1.0, "suffix:px") var bite_range: float = 70.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var bite_windup_seconds: float = 0.35
@export var bite_damage: float = 1.5
@export var bite_knockout_damage: float = 14.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var spit_min_range: float = 140.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var spit_max_range: float = 420.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var spit_windup_seconds: float = 0.45
@export var spit_damage: float = 0.75

var _glide_direction: float = 1.0


func _beast_ready() -> void:
	max_hp = 10.0
	alert_radius = 620.0
	chase_radius = 380.0
	chase_walk_speed = glide_speed
	touch_damage = 0.75


func _process_beast_movement(delta: float) -> void:
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 60.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	# Chase = surf past the target and slingshot around, not glue to it.
	if is_on_wall():
		_glide_direction *= -1.0
	velocity.x = move_toward(
		velocity.x,
		_glide_direction * chase_walk_speed * _current_speed_mult(),
		walk_acceleration * delta
	)


func _beast_physics(_delta: float) -> void:
	var distance := distance_to_target()
	if distance == INF:
		return
	# Turn around when the glide runs past the prey.
	if focus_target != null and is_instance_valid(focus_target) and attack_phase == AttackPhase.NONE:
		var overshoot := signf(focus_target.global_position.x - global_position.x)
		if not is_zero_approx(overshoot) and overshoot != _glide_direction:
			_glide_direction = overshoot
	if attack_phase != AttackPhase.NONE:
		return
	if distance <= bite_range and cooldown_ready(Bite):
		start_attack(Bite, bite_windup_seconds)
	elif distance >= spit_min_range and distance <= spit_max_range and cooldown_ready(Spit):
		start_attack(Spit, spit_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.18)
	squash(lerpf(1.0, 1.14, pulse), lerpf(1.0, 0.86, pulse))


func _get_current_windup_seconds() -> float:
	return bite_windup_seconds if attack_id == Bite else spit_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Bite:
			velocity.x = direction_to_target() * 320.0
			enter_active(0.22)
		Spit:
			_fire_sand_bolt()


func _process_attack_active(_delta: float) -> bool:
	if attack_id == Bite and attack_phase_timer > 0.08 and focus_target != null and is_instance_valid(focus_target):
		if global_position.distance_to(focus_target.global_position) <= bite_range + 26.0:
			focus_target.call("take_damage", bite_damage, global_position, self, bite_knockout_damage)
	return true


func _fire_sand_bolt() -> void:
	var muzzle := global_position + Vector2(idle_direction * 18.0, -18.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 260.0, -10.0)
	var bolt_velocity := solve_arc_velocity(muzzle, aim, 0.5, 700.0)
	spawn_bolt(
		Vector2(idle_direction * 18.0, -18.0),
		bolt_velocity,
		spit_damage,
		6.0,
		{
			"gravity": 700.0,
			"color": Color(0.9, 0.78, 0.55, 1.0),
			"lifetime": 1.2,
			"spin": 8.0,
		}
	)
	enter_recover(0.35)
	set_cooldown(Spit, 2.2)


func _incoming_damage_multiplier(_amount: float, _damage_source_position: Vector2, _source: Node) -> float:
	# Surfing low: the body is a moving target and mostly skims under blows.
	if attack_phase == AttackPhase.NONE and absf(velocity.x) > glide_speed * 0.5:
		return glide_armor_multiplier
	return 1.0
