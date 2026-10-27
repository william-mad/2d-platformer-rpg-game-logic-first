class_name StormRooster extends BeastMonster

## Bravado brawler. Chains a three-hit peck combo that shoves harder each hit,
## struts out of range before firing a feather fan, and — its signature — crows
## to whip nearby allies into a speed frenzy. Killing it first pays off.

const Peck1 := &"peck1"
const Peck2 := &"peck2"
const Peck3 := &"peck3"
const Feathers := &"feathers"
const Crow := &"crow"

@export var walk_speed: float = 155.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var peck_range: float = 62.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var peck_windup_seconds: float = 0.22
@export var peck_damage: float = 0.75
@export var peck_push_growth: float = 130.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var feather_min_range: float = 130.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var feather_max_range: float = 420.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var feather_windup_seconds: float = 0.5
@export_range(1, 7, 1) var feather_count: int = 5
@export var feather_damage: float = 0.5
@export var feather_speed: float = 380.0
@export_range(24.0, 500.0, 1.0, "suffix:px") var crow_ally_radius: float = 320.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var crow_windup_seconds: float = 0.6
@export_range(0.1, 1.0, 0.05) var crow_speed_multiplier: float = 1.4
@export_range(0.1, 6.0, 0.1, "suffix:s") var crow_buff_seconds: float = 3.0
@export_range(0.0, 1.0, 0.05) var crow_chance_per_decision: float = 0.18

var _combo_step: int = 0


func _beast_ready() -> void:
	max_hp = 9.0
	alert_radius = 600.0
	chase_radius = 330.0
	chase_walk_speed = walk_speed
	touch_damage = 0.5


func _process_beast_movement(delta: float) -> void:
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 34.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	var desired := direction_to_target() * chase_walk_speed * _current_speed_mult()
	var distance := distance_to_target()
	# After the combo's third peck it struts out of melee range.
	if _combo_step >= 3 and distance < 90.0:
		desired *= -0.8
	velocity.x = move_toward(velocity.x, desired, walk_acceleration * delta)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= peck_range and cooldown_ready(Peck1) and _combo_step == 0:
		start_attack(Peck1, peck_windup_seconds)
		return
	if distance <= peck_range and _combo_step == 1 and cooldown_ready(Peck2):
		start_attack(Peck2, peck_windup_seconds * 0.8)
		return
	if distance <= peck_range and _combo_step == 2 and cooldown_ready(Peck3):
		start_attack(Peck3, peck_windup_seconds * 0.8)
		return
	if rng.randf() < crow_chance_per_decision and cooldown_ready(Crow):
		start_attack(Crow, crow_windup_seconds)
		return
	if distance >= feather_min_range and distance <= feather_max_range and cooldown_ready(Feathers):
		start_attack(Feathers, feather_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.18)
	squash(lerpf(1.0, 1.16, pulse), lerpf(1.0, 0.86, pulse))


func _get_current_windup_seconds() -> float:
	match attack_id:
		Feathers:
			return feather_windup_seconds
		Crow:
			return crow_windup_seconds
		_:
			return peck_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Crow:
			_crow_to_allies()
		Feathers:
			_fire_feathers()
		_:
			enter_active(0.12)


func _process_attack_active(_delta: float) -> bool:
	if not (attack_id in [Peck1, Peck2, Peck3]):
		return true
	if attack_phase_timer > 0.06 and focus_target != null and is_instance_valid(focus_target):
		var target := focus_target as CharacterBody2D
		if target != null and global_position.distance_to(target.global_position) <= peck_range + 28.0:
			var step := 1
			if attack_id == Peck2:
				step = 2
			elif attack_id == Peck3:
				step = 3
			target.call("take_damage", peck_damage, global_position, self, 6.0 + 3.0 * float(step))
			var push := signf(target.global_position.x - global_position.x)
			if is_zero_approx(push):
				push = idle_direction
			target.velocity = Vector2(push * (140.0 + peck_push_growth * float(step)), -140.0 - 40.0 * float(step))
			_combo_step = step
	return true


func _finish_attack() -> void:
	if _combo_step >= 3:
		_combo_step = 0
		set_cooldown(Peck1, 1.4)
	super._finish_attack()


func _crow_to_allies() -> void:
	squash(0.9, 1.24)
	_play_beast_animation(&"special", true)
	for node in get_tree().get_nodes_in_group(&"beast_pack"):
		var ally := node as BeastMonster
		if ally == null or ally == self or not is_instance_valid(ally):
			continue
		if global_position.distance_squared_to(ally.global_position) > crow_ally_radius * crow_ally_radius:
			continue
		ally.apply_speed_buff(crow_speed_multiplier, crow_buff_seconds)
	apply_speed_buff(crow_speed_multiplier, crow_buff_seconds)
	set_cooldown(Crow, 6.0)
	enter_recover(0.4)


func _fire_feathers() -> void:
	var muzzle := global_position + Vector2(idle_direction * 10.0, -26.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 260.0, -12.0)
	var base_angle := (aim - muzzle).angle()
	var total := maxi(feather_count, 1)
	for index in range(total):
		var spread_ratio := 0.0
		if total > 1:
			spread_ratio = -1.0 + 2.0 * float(index) / float(total - 1)
		var angle := base_angle + deg_to_rad(30.0 * 0.5) * spread_ratio
		spawn_bolt(
			Vector2(idle_direction * 10.0, -26.0),
			Vector2.from_angle(angle) * feather_speed,
			feather_damage,
			5.0,
			{
				"color": Color(0.96, 0.88, 0.6, 1.0),
				"lifetime": 1.2,
				"spin": 12.0,
			}
		)
	enter_recover(0.4)
	set_cooldown(Feathers, 2.6)
