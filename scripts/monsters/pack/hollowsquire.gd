class_name HollowSquire extends BeastMonster

## Stubborn armored duelist. Holds a shield that blunts most frontal damage,
## bashes to create space, and hurls its sword in an arc when snubbed at range.
## A landed bash leaves it recovering for a moment — the one clear opening.

const Bash := &"bash"
const SwordThrow := &"throw"

@export var walk_speed: float = 84.0
@export_range(0.0, 1.0, 0.05) var guard_frontal_multiplier: float = 0.3
@export_range(24.0, 300.0, 1.0, "suffix:px") var bash_range: float = 62.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var bash_windup_seconds: float = 0.45
@export var bash_damage: float = 1.0
@export var bash_push_speed: float = 420.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var bash_recovery_seconds: float = 0.9
@export_range(24.0, 700.0, 1.0, "suffix:px") var throw_min_range: float = 140.0
@export_range(24.0, 800.0, 1.0, "suffix:px") var throw_max_range: float = 480.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var throw_windup_seconds: float = 0.5
@export var throw_damage: float = 1.0
@export_range(0.5, 6.0, 0.1, "suffix:s") var guard_recover_after_bash: float = 1.2

var _guard_down_timer: float = 0.0


func _beast_ready() -> void:
	max_hp = 12.0
	alert_radius = 560.0
	chase_radius = 340.0
	chase_walk_speed = walk_speed
	touch_damage = 0.5


func _process_beast_movement(delta: float) -> void:
	_guard_down_timer = maxf(_guard_down_timer - delta, 0.0)
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 22.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	velocity.x = move_toward(velocity.x, direction_to_target() * chase_walk_speed * _current_speed_mult(), walk_acceleration * delta)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= bash_range and cooldown_ready(Bash):
		start_attack(Bash, bash_windup_seconds)
	elif distance >= throw_min_range and distance <= throw_max_range and cooldown_ready(SwordThrow):
		start_attack(SwordThrow, throw_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.22)
	if attack_id == Bash:
		velocity.x = 0.0
	squash(lerpf(1.0, 1.1, pulse), lerpf(1.0, 0.9, pulse))


func _get_current_windup_seconds() -> float:
	return bash_windup_seconds if attack_id == Bash else throw_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Bash:
			velocity.x = direction_to_target() * 260.0
			enter_active(0.18)
		SwordThrow:
			_throw_sword()


func _process_attack_active(_delta: float) -> bool:
	if attack_id == Bash and attack_phase_timer > 0.06 and focus_target != null and is_instance_valid(focus_target):
		var target := focus_target as CharacterBody2D
		if target != null and global_position.distance_to(target.global_position) <= bash_range + 32.0:
			target.call("take_damage", bash_damage, global_position, self, 18.0)
			var push := signf(target.global_position.x - global_position.x)
			if is_zero_approx(push):
				push = idle_direction
			target.velocity = Vector2(push * bash_push_speed, -160.0)
			# A landed bash costs the squire its guard: the punish window.
			_guard_down_timer = guard_recover_after_bash
	return true


func _throw_sword() -> void:
	var muzzle := global_position + Vector2(idle_direction * 10.0, -22.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 280.0, -10.0)
	var bolt_velocity := solve_arc_velocity(muzzle, aim, 0.55, 820.0)
	spawn_bolt(
		Vector2(idle_direction * 10.0, -22.0),
		bolt_velocity,
		throw_damage,
		12.0,
		{
			"gravity": 820.0,
			"color": Color(0.92, 0.94, 1.0, 1.0),
			"lifetime": 1.5,
			"spin": 14.0,
			"scale": 1.2,
		}
	)
	enter_recover(0.45)
	set_cooldown(SwordThrow, 2.8)


func _incoming_damage_multiplier(_amount: float, damage_source_position: Vector2, _source: Node) -> float:
	if _guard_down_timer > 0.0:
		return 1.0
	if attack_id == Bash and attack_phase != AttackPhase.NONE:
		return 0.6
	var facing_x := -1.0 if beast_sprite.flip_h else 1.0
	var from_front := signf(damage_source_position.x - global_position.x) == facing_x
	if from_front:
		return guard_frontal_multiplier
	return 1.0


func _on_attack_finished() -> void:
	squash(1.0, 1.0)
