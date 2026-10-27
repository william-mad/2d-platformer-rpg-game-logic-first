class_name VenomSprig extends BeastMonster

## Skittish archer. Keeps its distance: walks away when prey closes in, plants
## its roots for a heavy piercing volley, and fires quick three-bolt fans while
## repositioning. Cornering it is the whole fight.

const Fan := &"fan"
const RootedVolley := &"volley"

@export var walk_speed: float = 120.0
@export_range(24.0, 500.0, 1.0, "suffix:px") var retreat_distance: float = 130.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var advance_distance: float = 320.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var fan_windup_seconds: float = 0.4
@export_range(1, 5, 1) var fan_bolt_count: int = 3
@export var fan_bolt_speed: float = 430.0
@export var fan_bolt_damage: float = 0.75
@export_range(0.05, 2.0, 0.05, "suffix:s") var volley_windup_seconds: float = 0.7
@export_range(1, 4, 1) var volley_salvos: int = 2
@export_range(1, 6, 1) var volley_bolt_count: int = 5
@export var volley_bolt_damage: float = 0.6

var _volley_salvos_left: int = 0
var _volley_release_timer: float = 0.0


func _beast_ready() -> void:
	max_hp = 8.0
	alert_radius = 620.0
	chase_radius = 340.0
	chase_walk_speed = walk_speed
	touch_damage_enabled = false


func _process_beast_movement(delta: float) -> void:
	if attack_phase == AttackPhase.ACTIVE and attack_id == RootedVolley:
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		return
	if beast_state != BeastState.CHASE and beast_state != BeastState.ALERT:
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		return
	face_towards(direction_to_target())
	var distance := distance_to_target()
	var desired := 0.0
	if distance < retreat_distance:
		desired = -1.0
	elif distance > advance_distance:
		desired = 1.0
	velocity.x = move_toward(
		velocity.x,
		desired * direction_to_target() * chase_walk_speed * _current_speed_mult(),
		walk_acceleration * delta
	)
	if is_on_wall():
		velocity.x = 0.0


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance < retreat_distance + 30.0 and cooldown_ready(RootedVolley):
		# Cornered: plant and unload the big volley.
		start_attack(RootedVolley, volley_windup_seconds)
	elif distance >= retreat_distance and distance <= advance_distance and cooldown_ready(Fan):
		start_attack(Fan, fan_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.2)
	squash(lerpf(1.0, 0.9, pulse), lerpf(1.0, 1.14, pulse))


func _get_current_windup_seconds() -> float:
	return volley_windup_seconds if attack_id == RootedVolley else fan_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Fan:
			_fire_fan(fan_bolt_count, fan_bolt_damage, 26.0)
			set_cooldown(Fan, 1.7)
			enter_recover(0.35)
		RootedVolley:
			_volley_salvos_left = volley_salvos
			_fire_fan(volley_bolt_count, volley_bolt_damage, 34.0)
			_volley_salvos_left -= 1
			_volley_release_timer = 0.55
			enter_active(0.55 * float(_volley_salvos_left))


func _process_attack_active(delta: float) -> bool:
	if attack_id != RootedVolley:
		return true
	_volley_release_timer -= delta
	if _volley_salvos_left > 0 and _volley_release_timer <= 0.0:
		_fire_fan(volley_bolt_count, volley_bolt_damage, 34.0)
		_volley_salvos_left -= 1
		_volley_release_timer = 0.55
	return _volley_salvos_left <= 0


func _fire_fan(bolt_count: int, damage: float, spread_degrees: float) -> void:
	var muzzle := global_position + Vector2(idle_direction * 10.0, -24.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 240.0, -14.0)
	var base_angle := (aim - muzzle).angle()
	var total := maxi(bolt_count, 1)
	for index in range(total):
		var spread_ratio := 0.0
		if total > 1:
			spread_ratio = -1.0 + 2.0 * float(index) / float(total - 1)
		var angle := base_angle + deg_to_rad(spread_degrees * 0.5) * spread_ratio
		spawn_bolt(
			Vector2(idle_direction * 10.0, -24.0),
			Vector2.from_angle(angle) * fan_bolt_speed,
			damage,
			6.0,
			{
				"color": Color(0.62, 0.9, 0.4, 1.0),
				"lifetime": 1.3,
				"spin": 9.0,
			}
		)
