class_name Bombshroom extends BeastMonster

## Living landmine. Waddles toward prey and, once close, commits to a swelling
## fuse that ends in a radial blast — then dies. Killing it early also pops a
## smaller blast. The counterplay is reading the swell and walking away, and
## making sure it dies NOWHERE near you.

const Fuse := &"fuse"

@export var walk_speed: float = 46.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var fuse_trigger_distance: float = 62.0
@export_range(0.05, 3.0, 0.05, "suffix:s") var fuse_seconds: float = 1.1
@export_range(24.0, 300.0, 1.0, "suffix:px") var blast_radius: float = 100.0
@export var blast_damage: float = 2.5
@export var blast_knockout_damage: float = 26.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var death_blast_radius: float = 62.0
@export var death_blast_damage: float = 1.25
@export var death_blast_knockout_damage: float = 14.0

var _fusing: bool = false
var _death_blasted: bool = false


func _beast_ready() -> void:
	max_hp = 5.0
	alert_radius = 460.0
	chase_radius = 340.0
	chase_walk_speed = walk_speed
	touch_damage = 0.5
	touch_knockout_damage = 10.0


func _process_beast_movement(delta: float) -> void:
	if _fusing:
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		return
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 16.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	velocity.x = move_toward(velocity.x, direction_to_target() * chase_walk_speed * _current_speed_mult(), walk_acceleration * delta)


func _beast_physics(_delta: float) -> void:
	if _fusing or attack_phase != AttackPhase.NONE:
		return
	if distance_to_target() <= fuse_trigger_distance:
		_fusing = true
		start_attack(Fuse, fuse_seconds)


func _process_attack_windup(delta: float) -> void:
	# Swelling fuse: the longer it holds, the bigger it gets, the louder it hisses.
	var ratio := clampf(1.0 - attack_phase_timer / maxf(fuse_seconds, 0.05), 0.0, 1.0)
	var swell := 1.0 + ratio * 0.5
	squash(swell, swell)
	if focus_target != null and is_instance_valid(focus_target):
		# Prey escaped: the fuse sputters out rather than chasing forever.
		if global_position.distance_to(focus_target.global_position) > fuse_trigger_distance * 2.2:
			_fusing = false
			cancel_windup()
			set_cooldown(Fuse, 1.2)
			return
	velocity.x = 0.0
	if attack_phase_timer <= delta:
		_detonate(blast_radius, blast_damage, blast_knockout_damage)


func _get_current_windup_seconds() -> float:
	return fuse_seconds


func _detonate(radius: float, damage: float, knockout_damage: float) -> void:
	var center := global_position
	for group_name in target_groups:
		for candidate in get_tree().get_nodes_in_group(String(group_name)):
			var candidate_node := candidate as Node2D
			if not is_valid_combat_target(candidate_node):
				continue
			if center.distance_squared_to(candidate_node.global_position) > radius * radius:
				continue
			candidate_node.call("take_damage", damage, center, self, knockout_damage)
	_die_from_blast()


func _die_from_blast() -> void:
	_death_blasted = true
	squash(1.5, 1.5)
	die()


func die() -> void:
	if dead:
		return
	if not _death_blasted:
		_death_blasted = true
		_pop_death_blast()
	super.die()


func _pop_death_blast() -> void:
	var center := global_position
	for group_name in target_groups:
		for candidate in get_tree().get_nodes_in_group(String(group_name)):
			var candidate_node := candidate as Node2D
			if not is_instance_valid(candidate_node) or not candidate_node.has_method("take_damage"):
				continue
			if candidate == self:
				continue
			if center.distance_squared_to(candidate_node.global_position) > death_blast_radius * death_blast_radius:
				continue
			candidate_node.call("take_damage", death_blast_damage, center, self, death_blast_knockout_damage)


func is_attack_committed() -> bool:
	return _fusing
