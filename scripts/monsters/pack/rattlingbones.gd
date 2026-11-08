class_name RattlingBones extends BeastMonster

## Stubborn skeleton skirmisher. Skips backward out of melee, hurls a bone
## boomerang that circles back for a second hit, and — once — knits itself
## back together after falling apart, returning angrier and faster. Only the
## second death sticks.

const Boomerang := &"boomerang"
const DodgeHop := &"dodge"

@export var walk_speed: float = 96.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var boomerang_min_range: float = 120.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var boomerang_max_range: float = 440.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var boomerang_windup_seconds: float = 0.5
@export var boomerang_damage: float = 1.0
@export var boomerang_speed: float = 420.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var boomerang_return_delay: float = 0.6
@export_range(24.0, 200.0, 1.0, "suffix:px") var dodge_trigger_distance: float = 58.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var dodge_windup_seconds: float = 0.2
@export var reassemble_hp_ratio: float = 0.5
@export_range(0.5, 4.0, 0.1, "suffix:s") var reassemble_invuln_seconds: float = 1.6
@export_range(0.0, 1.0, 0.05) var enraged_speed_multiplier: float = 1.35

var has_reassembled: bool = false
var _reassembling: bool = false
var _reassemble_timer: float = 0.0


func _beast_ready() -> void:
	max_hp = 10.0
	alert_radius = 600.0
	chase_radius = 360.0
	chase_walk_speed = walk_speed
	touch_damage = 0.5


func _current_speed_mult() -> float:
	return super._current_speed_mult() * (enraged_speed_multiplier if has_reassembled else 1.0)


func _process_beast_movement(delta: float) -> void:
	if _reassembling:
		_reassemble_timer = maxf(_reassemble_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		if _reassemble_timer <= 0.0:
			_reassembling = false
			if beast_sprite != null:
				beast_sprite.modulate = Color.WHITE
			_play_beast_animation(&"idle", true)
		return
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 30.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	velocity.x = move_toward(velocity.x, direction_to_target() * chase_walk_speed * _current_speed_mult(), walk_acceleration * delta)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE or _reassembling:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance >= boomerang_min_range and distance <= boomerang_max_range and cooldown_ready(Boomerang):
		start_attack(Boomerang, boomerang_windup_seconds)
	elif distance <= dodge_trigger_distance and cooldown_ready(DodgeHop) and is_on_floor():
		start_attack(DodgeHop, dodge_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.18)
	if attack_id == DodgeHop:
		squash(0.9, 1.1)
	else:
		squash(lerpf(1.0, 0.88, pulse), lerpf(1.0, 1.14, pulse))


func _get_current_windup_seconds() -> float:
	return boomerang_windup_seconds if attack_id == Boomerang else dodge_windup_seconds


func _release_attack() -> void:
	match attack_id:
		Boomerang:
			_throw_boomerang()
		DodgeHop:
			face_towards(direction_to_target())
			velocity = Vector2(-direction_to_target() * 260.0, -300.0)
			set_cooldown(DodgeHop, 1.4)
			_finish_attack()


func _throw_boomerang() -> void:
	face_towards(direction_to_target())
	var muzzle := global_position + Vector2(idle_direction * 10.0, -22.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 260.0, -8.0)
	var bolt_velocity := (aim - muzzle).normalized() * boomerang_speed
	spawn_bolt(
		Vector2(idle_direction * 10.0, -22.0),
		bolt_velocity,
		boomerang_damage,
		10.0,
		{
			"color": Color(0.94, 0.9, 0.78, 1.0),
			"lifetime": 2.2,
			"spin": 16.0,
			"boomerang_delay": boomerang_return_delay,
		}
	)
	enter_recover(0.35)
	set_cooldown(Boomerang, 2.2)


func die() -> void:
	if dead:
		return
	if not has_reassembled and not _reassembling:
		# First "death": collapse, then knit back together at half strength.
		has_reassembled = true
		_reassembling = true
		_reassemble_timer = reassemble_invuln_seconds
		hp = maxf(max_hp * reassemble_hp_ratio, 1.0)
		dead = false
		velocity = Vector2.ZERO
		squash(1.1, 0.5)
		_play_beast_animation(&"special", true)
		return
	super.die()


func _beast_immune_to_damage() -> bool:
	return _reassembling


func is_attack_committed() -> bool:
	return false
