class_name BriarBeetle extends BeastMonster

## Armored roller. Faces threats head on: frontal hits are mostly turned by the
## shell unless it is charging or dizzy. Fights with a quick horn flick up close
## and a committed shell charge that crosses the arena — hitting a wall mid
## charge leaves it dizzy with its soft underside exposed. Curling up (special)
## trades mobility for near-immunity, so the counterplay is flanking.

const HornFlick := &"horn"
const ShellCharge := &"charge"
const CurlUp := &"curl"

@export var walk_speed: float = 55.0
@export_range(24.0, 400.0, 1.0, "suffix:px") var flick_trigger_distance: float = 58.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var flick_windup_seconds: float = 0.3
@export var flick_damage: float = 1.0
@export var flick_knockback: float = 260.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var charge_windup_seconds: float = 0.55
@export_range(200.0, 900.0, 10.0, "suffix:px/s") var charge_speed: float = 520.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var charge_duration_seconds: float = 0.62
@export var charge_damage: float = 1.5
@export var charge_knockout_damage: float = 14.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var dizzy_seconds: float = 1.2
@export_range(24.0, 400.0, 1.0, "suffix:px") var curl_trigger_distance: float = 46.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var curl_duration_seconds: float = 1.15
@export_range(0.0, 1.0, 0.05) var frontal_armor_multiplier: float = 0.25
@export_range(0.0, 1.0, 0.05) var curled_armor_multiplier: float = 0.15

var _charge_direction: float = 1.0
var _charge_time_left: float = 0.0
var _dizzy_timer: float = 0.0
var _curled: bool = false
var _curl_timer: float = 0.0
var _hit_registered_for_charge: bool = false


func _beast_ready() -> void:
	max_hp = 14.0
	touch_damage_enabled = true
	touch_damage = 1.0
	alert_radius = 480.0
	chase_radius = 300.0
	chase_walk_speed = walk_speed
	chase_hop_interval_seconds = 3.4


func _process_beast_movement(delta: float) -> void:
	if _dizzy_timer > 0.0:
		_dizzy_timer = maxf(_dizzy_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		squash(1.06, 0.94)
		return
	if _curled:
		_curl_timer = maxf(_curl_timer - delta, 0.0)
		if _curl_timer <= 0.0:
			_curled = false
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		squash(1.12, 0.88)
		return
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 18.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	velocity.x = move_toward(velocity.x, direction_to_target() * chase_walk_speed * _current_speed_mult(), walk_acceleration * delta)


func _beast_physics(_delta: float) -> void:
	if _dizzy_timer > 0.0 or _curled:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	# Close-range horn flick.
	if distance <= flick_trigger_distance and cooldown_ready(HornFlick):
		start_attack(HornFlick, flick_windup_seconds)
		return
	# Curl up when cornered at melee range and the charge is on cooldown.
	if (
		distance <= curl_trigger_distance
		and not cooldown_ready(ShellCharge)
		and cooldown_ready(CurlUp)
		and attack_phase == AttackPhase.NONE
	):
		start_attack(CurlUp, 0.2)
		return
	# Committed charge across the arena.
	if distance <= 260.0 and cooldown_ready(ShellCharge) and is_on_floor():
		start_attack(ShellCharge, charge_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	match attack_id:
		ShellCharge:
			velocity.x = 0.0
			squash(1.05, 0.95)
		CurlUp:
			squash(0.9, 0.9)
		_:
			var windup_total := _get_current_windup_seconds()
			var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
			var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.18)
			squash(lerpf(1.0, 0.88, pulse), lerpf(1.0, 1.12, pulse))


func _get_current_windup_seconds() -> float:
	return flick_windup_seconds


func _release_attack() -> void:
	match attack_id:
		HornFlick:
			face_towards(direction_to_target())
			velocity.x = direction_to_target() * 140.0
			if distance_to_target() <= flick_trigger_distance + 26.0 and focus_target != null and is_instance_valid(focus_target):
				focus_target.call("take_damage", flick_damage, global_position, self, 6.0)
			enter_active(0.16)
		ShellCharge:
			face_towards(direction_to_target())
			_charge_direction = idle_direction
			_charge_time_left = charge_duration_seconds
			_hit_registered_for_charge = false
			enter_active(charge_duration_seconds)
		CurlUp:
			_curled = true
			_curl_timer = curl_duration_seconds
			set_cooldown(CurlUp, curl_duration_seconds + 2.2)
			_finish_attack()


func _process_attack_active(_delta: float) -> bool:
	match attack_id:
		HornFlick:
			return true
		ShellCharge:
			return _process_charge(_delta)
	return true


func _process_charge(delta: float) -> bool:
	_charge_time_left = maxf(_charge_time_left - delta, 0.0)
	velocity.x = _charge_direction * charge_speed
	if is_on_wall():
		# The charge crashes into terrain: a long, punishable dizzy window.
		_dizzy_timer = dizzy_seconds
		velocity.x = -_charge_direction * 90.0
		set_cooldown(ShellCharge, 3.4)
		squash(0.86, 1.1)
		enter_recover(0.3)
		return true
	# Charge contact: one hit per charge, big knockout shove.
	if not _hit_registered_for_charge and distance_to_target() <= 52.0:
		_hit_registered_for_charge = true
		var target := focus_target
		if target != null and is_instance_valid(target) and target.has_method("take_damage"):
			target.call("take_damage", charge_damage, global_position, self, charge_knockout_damage)
	if _charge_time_left <= 0.0:
		set_cooldown(ShellCharge, 2.6)
		enter_recover(0.45)
		return true
	return false


func is_attack_committed() -> bool:
	return attack_id == ShellCharge and attack_phase != AttackPhase.WINDUP


func _on_beast_damaged(_damage: float, _source_position: Vector2, source: Node) -> void:
	if _curled:
		# The curl shakes off melee: shove the attacker away from the shell.
		var attacker := source as CharacterBody2D
		if attacker == null:
			return
		var shove := signf(attacker.global_position.x - global_position.x)
		if is_zero_approx(shove):
			shove = 1.0
		attacker.velocity = Vector2(shove * 220.0, -140.0)


func _incoming_damage_multiplier(_amount: float, damage_source_position: Vector2, _source: Node) -> float:
	if _curled:
		return curled_armor_multiplier
	if attack_id == ShellCharge and attack_phase != AttackPhase.NONE:
		return 0.6
	if _dizzy_timer > 0.0:
		return 1.0
	# Frontal armor: damage from the side the beetle faces is mostly shrugged off.
	var facing_x := -1.0 if beast_sprite.flip_h else 1.0
	var from_front := signf(damage_source_position.x - global_position.x) == facing_x
	if from_front:
		return frontal_armor_multiplier
	return 1.0


func _on_attack_finished() -> void:
	squash(1.0, 1.0)
