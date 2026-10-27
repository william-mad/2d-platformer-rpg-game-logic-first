class_name GloomShade extends BeastMonster

## Elusive dusk stalker. Blinks behind its prey and cuts once with a short
## backslash; taking two hits in quick succession forces it to dissolve and
## reposition, trading safety for tempo. Chasing it down right after a blink is
## the punish window.

const Blink := &"blink"
const Backslash := &"slash"

@export var walk_speed: float = 130.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var slash_range: float = 64.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var slash_windup_seconds: float = 0.28
@export var slash_damage: float = 1.5
@export var slash_knockout_damage: float = 18.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var blink_windup_seconds: float = 0.4
@export_range(24.0, 400.0, 1.0, "suffix:px") var blink_distance: float = 190.0
@export_range(0.0, 2.0, 0.05, "suffix:s") var blink_combo_window: float = 0.8
@export_range(1, 6, 1) var hits_before_forced_blink: int = 2

var _recent_hit_times: Array[float] = []
var _blink_reposition_timer: float = 0.0
var _blink_destination: Vector2 = Vector2.ZERO


func _beast_ready() -> void:
	max_hp = 8.0
	alert_radius = 560.0
	chase_radius = 320.0
	chase_walk_speed = walk_speed
	touch_damage = 0.5


func _process_beast_movement(delta: float) -> void:
	if _blink_reposition_timer > 0.0:
		# Materializing from a blink: briefly intangible-feeling drift.
		_blink_reposition_timer = maxf(_blink_reposition_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		return
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 30.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	velocity.x = move_toward(velocity.x, direction_to_target() * chase_walk_speed * _current_speed_mult(), walk_acceleration * delta)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE or _blink_reposition_timer > 0.0:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= slash_range and cooldown_ready(Backslash):
		start_attack(Backslash, slash_windup_seconds)
	elif distance >= 220.0 and cooldown_ready(Blink):
		start_attack(Blink, blink_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	if attack_id == Blink:
		velocity.x = 0.0
		squash(0.8, 1.2)
		return
	var windup_total := slash_windup_seconds
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.16)
	squash(lerpf(1.0, 0.84, pulse), lerpf(1.0, 1.18, pulse))


func _release_attack() -> void:
	match attack_id:
		Backslash:
			face_towards(direction_to_target())
			velocity.x = direction_to_target() * 240.0
			enter_active(0.18)
		Blink:
			_perform_blink()


func _perform_blink() -> void:
	# Reappear behind the target, facing its back.
	var spawn_position := global_position
	if focus_target != null and is_instance_valid(focus_target):
		var target := focus_target as CharacterBody2D
		var behind := signf(target.velocity.x) if target != null and not is_zero_approx(target.velocity.x) else idle_direction
		spawn_position = target.global_position + Vector2(-behind * 46.0, 0.0)
	else:
		spawn_position = global_position + Vector2(idle_direction * blink_distance, 0.0)
	_play_beast_animation(&"special", true)
	global_position = spawn_position
	face_towards(direction_to_target() * -1.0)
	set_cooldown(Blink, 3.2)
	_blink_reposition_timer = 0.35
	enter_recover(0.25)


func _process_attack_active(_delta: float) -> bool:
	if attack_id == Backslash and attack_phase_timer > 0.08 and focus_target != null and is_instance_valid(focus_target):
		if global_position.distance_to(focus_target.global_position) <= slash_range + 30.0:
			focus_target.call("take_damage", slash_damage, global_position, self, slash_knockout_damage)
	return true


func is_attack_committed() -> bool:
	return attack_id == Blink and attack_phase != AttackPhase.NONE


func _on_beast_damaged(_damage: float, _source_position: Vector2, _source: Node) -> void:
	# Rapid hits force a defensive blink: poofs out before the third can land.
	var now := Time.get_ticks_msec() / 1000.0
	_recent_hit_times = _recent_hit_times.filter(func(t): return now - t < blink_combo_window)
	_recent_hit_times.append(now)
	if _recent_hit_times.size() >= hits_before_forced_blink and cooldown_ready(Blink) and attack_phase != AttackPhase.ACTIVE:
		_recent_hit_times.clear()
		start_attack(Blink, blink_windup_seconds * 0.6)
