class_name StaticWisp extends BeastMonster

## Erratic floating taser. Charges a crackling line toward its prey, then
## discharges a hitscan bolt along it. Getting hit makes it phase out briefly,
## so burst attempts must be timed between zaps. Its wander path is deliberately
## hard to read.

const Zap := &"zap"

@export var hover_height: float = 90.0
@export var drift_speed: float = 96.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var zap_range: float = 260.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var zap_windup_seconds: float = 0.55
@export var zap_damage: float = 1.5
@export var zap_knockout_damage: float = 16.0
@export_range(4.0, 40.0, 1.0, "suffix:px") var zap_line_half_width: float = 14.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var phase_seconds: float = 0.38
@export_range(0.0, 1.0, 0.05) var wander_flip_chance_per_decision: float = 0.35

var _phased_timer: float = 0.0
var _wander_direction: float = 1.0
var _zap_origin: Vector2 = Vector2.ZERO
var _zap_target: Vector2 = Vector2.ZERO
var _zap_fired: bool = false


func _beast_ready() -> void:
	max_hp = 6.0
	alert_radius = 600.0
	chase_radius = 420.0
	chase_walk_speed = 0.0
	gravity_enabled = false
	touch_damage_enabled = false


func _process_beast_movement(delta: float) -> void:
	_process_hover(delta)
	if beast_state == BeastState.IDLE:
		if is_on_wall():
			_wander_direction *= -1.0
		velocity.x = move_toward(velocity.x, _wander_direction * drift_speed * 0.5, walk_acceleration * delta)
		return
	if attack_phase == AttackPhase.WINDUP and attack_id == Zap:
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		return
	velocity.x = move_toward(velocity.x, _wander_direction * drift_speed * _current_speed_mult(), walk_acceleration * delta)


func _process_hover(delta: float) -> void:
	var floor_ray := get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0.0, 600.0), 1, [get_rid()])
	)
	var target_y := global_position.y - hover_height
	if not floor_ray.is_empty():
		target_y = floor_ray.position.y - hover_height
	velocity.y = clampf((target_y - global_position.y) * 2.0, -140.0, 140.0)
	if target_y - global_position.y > -2.0:
		velocity.y = move_toward(velocity.y, sin(Time.get_ticks_msec() / 300.0) * 22.0, 260.0 * delta)


func _beast_physics(delta: float) -> void:
	_phased_timer = maxf(_phased_timer - delta, 0.0)
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance != INF and distance <= zap_range and cooldown_ready(Zap):
		start_attack(Zap, zap_windup_seconds)
	if rng.randf() < wander_flip_chance_per_decision * delta * 2.0:
		_wander_direction *= -1.0


func _process_attack_windup(delta: float) -> void:
	if attack_id != Zap:
		return
	squash(1.2, 0.8 + 0.2 * sin(Time.get_ticks_msec() / 60.0))
	if focus_target != null and is_instance_valid(focus_target):
		_zap_origin = global_position
		_zap_target = focus_target.get_attack_aim_position() if focus_target.has_method("get_attack_aim_position") else focus_target.global_position
	else:
		_zap_target = _zap_origin + Vector2(idle_direction * zap_range, 0.0)
	if attack_phase_timer <= delta:
		_discharge_zap()


func _get_current_windup_seconds() -> float:
	return zap_windup_seconds


func _discharge_zap() -> void:
	var line := _zap_target - _zap_origin
	var line_length := line.length()
	if line_length > 1.0:
		var line_direction := line / line_length
		for group_name in target_groups:
			for candidate in get_tree().get_nodes_in_group(String(group_name)):
				var candidate_node := candidate as Node2D
				if not is_valid_combat_target(candidate_node):
					continue
				var to_candidate := candidate_node.global_position - _zap_origin
				var along := to_candidate.dot(line_direction)
				if along < 0.0 or along > line_length + 30.0:
					continue
				var perpendicular := absf(to_candidate.cross(line_direction))
				if perpendicular <= zap_line_half_width:
					candidate_node.call("take_damage", zap_damage, _zap_origin, self, zap_knockout_damage)
	set_cooldown(Zap, 2.4)
	enter_recover(0.35)
	_play_beast_animation(&"special", true)


func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	knockout_damage: float = 0.0
) -> void:
	if _phased_timer > 0.0:
		# Mid-flicker the arc simply passes through.
		return
	super.take_damage(amount, damage_source_position, damage_source, knockout_damage)


func _on_beast_damaged(_damage: float, _source_position: Vector2, _source: Node) -> void:
	_phased_timer = phase_seconds
