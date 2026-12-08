class_name NpcStatePinkGirlFight
extends NpcStateFight

@export_group("Jump Strike")
@export var melee_damage: float = 3.0
@export var melee_knockout_damage: float = 18.0
@export_range(24.0, 220.0, 1.0, "suffix:px") var melee_reach: float = 108.0
@export_range(24.0, 180.0, 1.0, "suffix:px") var melee_hitbox_height: float = 68.0
@export_range(0.05, 1.5, 0.01, "suffix:s") var attack_animation_duration_seconds: float = 0.72
@export_range(0.05, 1.0, 0.01, "suffix:s") var attack_windup_seconds: float = 0.38
@export_range(0.0, 1.0, 0.01, "suffix:s") var jump_lunge_duration_seconds: float = 0.2
@export var jump_lunge_speed: float = 110.0
@export var jump_velocity: float = -250.0
@export_range(0.0, 300.0, 1.0, "suffix:px") var attack_vertical_tolerance: float = 78.0
@export_range(0, 1024, 1, "or_greater") var melee_collision_mask: int = 130
@export var attack_animation_name: StringName = &"attack"

var _attack_active: bool = false
var _attack_elapsed: float = 0.0
var _attack_hit_applied: bool = false
var _attack_cooldown_timer: float = 0.0
var _attack_direction: float = 1.0
var _melee_shape: RectangleShape2D
var _melee_query := PhysicsShapeQueryParameters2D.new()


func enter() -> void:
	_attack_active = false
	_attack_elapsed = 0.0
	_attack_hit_applied = false
	_attack_cooldown_timer = 0.0
	super.enter()


func exit() -> void:
	_attack_active = false
	_attack_elapsed = 0.0
	_attack_hit_applied = false
	super.exit()


func _update_chase() -> void:
	if _attack_active:
		if fight_target != null and is_instance_valid(fight_target):
			face_x_direction(fight_target.global_position.x - npc.global_position.x)
		stop_horizontal()
		return
	super._update_chase()


func _continue_attack_movement() -> void:
	if not _attack_active or npc == null:
		return
	if _attack_elapsed < maxf(jump_lunge_duration_seconds, 0.0):
		npc.velocity.x = _attack_direction * maxf(jump_lunge_speed, 0.0)
	else:
		npc.velocity.x = 0.0


func _update_attack(delta: float) -> void:
	_attack_cooldown_timer = maxf(_attack_cooldown_timer - maxf(delta, 0.0), 0.0)
	if _attack_active:
		_attack_elapsed += maxf(delta, 0.0)
		if not _attack_hit_applied and _attack_elapsed >= maxf(attack_windup_seconds, 0.0):
			_attack_hit_applied = true
			_apply_jump_strike()
		if _attack_elapsed >= maxf(attack_animation_duration_seconds, 0.05):
			_attack_active = false
			stop_horizontal()
			play_animation(&"run")
		return
	if _attack_cooldown_timer > 0.0 or not combat_update_due or not npc.is_on_floor():
		return
	if not _can_target_for_fight(fight_target):
		return

	var offset := fight_target.global_position - npc.global_position
	if absf(offset.x) > maxf(attack_range, melee_reach) or absf(offset.y) > attack_vertical_tolerance:
		return

	_begin_jump_strike(signf(offset.x))


func _begin_jump_strike(direction_x: float) -> void:
	_attack_direction = signf(direction_x) if not is_zero_approx(direction_x) else 1.0
	_attack_active = true
	_attack_elapsed = 0.0
	_attack_hit_applied = false
	_attack_cooldown_timer = maxf(attack_cooldown_seconds, 0.05)
	face_x_direction(_attack_direction)
	stop_horizontal()
	npc.velocity.y = jump_velocity
	play_animation(attack_animation_name)


func _apply_jump_strike() -> void:
	if npc == null or not npc.is_inside_tree():
		return
	_ensure_melee_query()
	_melee_shape.size = Vector2(maxf(melee_reach, 1.0), maxf(melee_hitbox_height, 1.0))

	var body_shape := npc.get_node_or_null("CollisionShape2D") as CollisionShape2D
	var body_center := body_shape.global_position if body_shape != null else npc.global_position - Vector2(0.0, 34.0)
	var body_half_width := 11.0
	if body_shape != null and body_shape.shape is CapsuleShape2D:
		body_half_width = (body_shape.shape as CapsuleShape2D).radius
	elif body_shape != null and body_shape.shape is RectangleShape2D:
		body_half_width = (body_shape.shape as RectangleShape2D).size.x * 0.5

	var attack_center := body_center + Vector2(
		_attack_direction * (body_half_width + _melee_shape.size.x * 0.5),
		0.0
	)
	_melee_query.transform = Transform2D(0.0, attack_center)
	_melee_query.collision_mask = melee_collision_mask
	_melee_query.collide_with_areas = true
	_melee_query.collide_with_bodies = true
	_melee_query.exclude.clear()
	_melee_query.exclude.append(npc.get_rid())

	var damaged_victims: Array[Node2D] = []
	var results := npc.get_world_2d().direct_space_state.intersect_shape(_melee_query, 32)
	for result in results:
		var victim := _resolve_attack_victim(result.get("collider") as Node)
		if victim == null or damaged_victims.has(victim) or not _target_group_is_allowed(victim):
			continue
		if CombatLayers.is_combat_immune_pair(npc, victim):
			continue
		damaged_victims.append(victim)
		victim.call(
			"take_damage",
			melee_damage,
			npc.global_position,
			npc,
			melee_knockout_damage
		)


func _ensure_melee_query() -> void:
	if _melee_shape == null:
		_melee_shape = RectangleShape2D.new()
	_melee_query.shape = _melee_shape


func _resolve_attack_victim(collider: Node) -> Node2D:
	if collider == null or collider == npc:
		return null
	var victim := collider as Node2D
	if collider is Area2D:
		var area_owner := collider.get_parent() as Node2D
		if area_owner == npc:
			return null
		if area_owner != null and area_owner.has_method("take_damage"):
			victim = area_owner
	if victim == null or not victim.has_method("take_damage"):
		return null
	return victim
