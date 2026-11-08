class_name PuffToad extends BeastMonster

## Comedic disruptor. Barely hurts, constantly shoves: its tongue whip sends
## prey flying, its back is a trampoline that launches anyone who lands on it,
## and it inflates when hurt to bounce attackers away. Great at ruining positioning.

const Whip := &"whip"
const Foam := &"foam"

@export_range(24.0, 300.0, 1.0, "suffix:px") var whip_range: float = 108.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var whip_windup_seconds: float = 0.45
@export var whip_damage: float = 0.5
@export var whip_push_speed: float = 520.0
@export_range(100.0, 1200.0, 10.0, "suffix:px/s") var trampoline_bounce_speed: float = 780.0
@export_range(24.0, 500.0, 1.0, "suffix:px") var foam_min_range: float = 120.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var foam_max_range: float = 380.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var foam_windup_seconds: float = 0.55
@export var foam_damage: float = 0.5
@export_range(0.0, 1.0, 0.05) var inflate_armor_multiplier: float = 0.5
@export_range(0.05, 2.0, 0.05, "suffix:s") var inflate_seconds: float = 0.8

var _inflate_timer: float = 0.0


func _beast_ready() -> void:
	max_hp = 11.0
	alert_radius = 500.0
	chase_radius = 260.0
	chase_walk_speed = 0.0
	touch_damage = 0.5


func _process_beast_movement(delta: float) -> void:
	_process_hop_cycle(delta, 0.32)


func _get_hop_velocity() -> Vector2:
	match beast_state:
		BeastState.CHASE:
			return Vector2(230.0 * direction_to_target(), -430.0)
		BeastState.ALERT:
			return Vector2(140.0 * direction_to_target(), -330.0)
		_:
			if is_on_wall() or rng.randf() < 0.25:
				idle_direction *= -1.0
			return Vector2(70.0 * idle_direction, -240.0)


func _beast_physics(_delta: float) -> void:
	_inflate_timer = maxf(_inflate_timer - _delta, 0.0)
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= whip_range and cooldown_ready(Whip):
		start_attack(Whip, whip_windup_seconds)
	elif distance >= foam_min_range and distance <= foam_max_range and cooldown_ready(Foam):
		start_attack(Foam, foam_windup_seconds)


## Landing on the toad's back launches the player upward, no damage.
func bounce_player_from_cap(player: Node) -> bool:
	if player == null or not is_instance_valid(player) or not player.has_method("launch_from_trampoline"):
		return false
	var bounced := bool(player.call("launch_from_trampoline", trampoline_bounce_speed))
	if bounced:
		_inflate_timer = inflate_seconds
		squash(0.84, 1.2)
		_play_beast_animation(&"special", true)
	return bounced


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.2)
	squash(lerpf(1.0, 1.18, pulse), lerpf(1.0, 0.82, pulse))


func _get_current_windup_seconds() -> float:
	return whip_windup_seconds if attack_id == Whip else foam_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Whip:
			_enter_whip_active()
		Foam:
			_fire_foam()


func _enter_whip_active() -> void:
	enter_active(0.18)


func _process_attack_active(_delta: float) -> bool:
	if attack_id == Whip and attack_phase_timer > 0.1 and focus_target != null and is_instance_valid(focus_target):
		var target := focus_target as CharacterBody2D
		if target != null and global_position.distance_to(target.global_position) <= whip_range + 30.0:
			target.call("take_damage", whip_damage, global_position, self, 4.0)
			var push := signf(target.global_position.x - global_position.x)
			if is_zero_approx(push):
				push = idle_direction
			target.velocity = Vector2(push * whip_push_speed, -180.0)
	return true


func _fire_foam() -> void:
	var muzzle := global_position + Vector2(idle_direction * 10.0, -22.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 180.0, -10.0)
	var bolt_velocity := solve_arc_velocity(muzzle, aim, 0.55, 800.0)
	for index in range(2):
		spawn_bolt(
			Vector2(idle_direction * 10.0, -22.0),
			bolt_velocity + Vector2(float(index - 1) * 70.0, 0.0),
			foam_damage,
			4.0,
			{
				"gravity": 800.0,
				"color": Color(0.85, 0.95, 0.9, 0.95),
				"lifetime": 1.0,
				"scale": 1.2,
			}
		)
	enter_recover(0.4)
	set_cooldown(Foam, 2.6)


func _incoming_damage_multiplier(_amount: float, _damage_source_position: Vector2, _source: Node) -> float:
	return inflate_armor_multiplier if _inflate_timer > 0.0 else 1.0


func _on_beast_damaged(_damage: float, _source_position: Vector2, source: Node) -> void:
	# Inflating on every hit bounces melee attackers back and shrugs off damage.
	_inflate_timer = inflate_seconds
	squash(1.24, 0.78)
	var attacker := source as CharacterBody2D
	if attacker != null:
		var shove := signf(attacker.global_position.x - global_position.x)
		if not is_zero_approx(shove):
			attacker.velocity = Vector2(shove * 260.0, -160.0)
