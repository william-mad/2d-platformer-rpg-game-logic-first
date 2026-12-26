class_name PlayerSpecialAttack extends PlayerState

const SPECIAL_ATTACK_PROJECTILE_SCRIPT := preload("res://player/scripts/special_attack_projectile.gd")
const SPECIAL_ATTACK_WALL_SCRIPT := preload("res://player/scripts/special_attack_wall.gd")
const SPECIAL_ATTACK_BURST_SCRIPT := preload("res://player/scripts/special_attack_burst.gd")
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

enum Tier3Phase {
	NONE,
	SLAM,
	WINDUP,
	RECOVERY
}

@export var attack_tier: int = 1
@export var attack_duration: float = 0.45
@export var hitbox_duration: float = 0.16
@export var move_speed_multiplier: float = 0.25
@export_group("Tier 1 Projectile")
@export var tier_1_windup: float = 0.27
@export var tier_1_damage: float = 15.0
@export var tier_1_knockout_damage: float = 0.0
@export var tier_1_projectile_speed: float = 560.0
@export var tier_1_projectile_lifetime: float = 1.1
@export var tier_1_projectile_radius: float = 17.0
@export var tier_1_projectile_collision_mask: int = 129
@export var tier_1_spawn_offset: Vector2 = Vector2(30.0, -34.0)
@export_group("Tier 2 Wall")
@export var tier_2_windup: float = 0.2
@export var tier_2_damage: float = 25.0
@export var tier_2_knockout_damage: float = 0.0
@export var tier_2_wall_speed: float = 320.0
@export var tier_2_wall_lifetime: float = 0.9
@export var tier_2_wall_grow_time: float = 0.35
@export var tier_2_wall_start_size: Vector2 = Vector2(17.0, 35.0)
@export var tier_2_wall_final_size: Vector2 = Vector2(68.0, 140.0)
@export var tier_2_wall_push_speed: float = 460.0
@export var tier_2_wall_collision_mask: int = 129
@export var tier_2_wall_spawn_offset: Vector2 = Vector2(28.0, 0.0)
@export var tier_2_fire_distance: float = 108.0
@export var tier_2_fire_lifetime: float = 1.05
@export var tier_2_fire_grow_time: float = 0.24
@export var tier_2_fire_start_size: Vector2 = Vector2(72.0, 20.0)
@export var tier_2_fire_final_size: Vector2 = Vector2(72.0, 168.0)
@export_group("Tier 3 Burst")
@export var tier_3_ground_windup: float = 0.24
@export var tier_3_recovery_time: float = 0.38
@export var tier_3_air_slam_speed: float = 1500.0
@export var tier_3_damage: float = 15.0
@export var tier_3_knockout_damage: float = 0.0
@export var tier_3_radius: float = 360.0
@export var tier_3_fire_radius: float = 470.0
@export var tier_3_pulse_count: int = 2
@export var tier_3_pulse_interval: float = 0.16
@export var tier_3_effect_lifetime: float = 0.58
@export var tier_3_collision_mask: int = 128
@export var tier_3_screen_shake_strength: float = 8.0
@export var tier_3_screen_shake_duration: float = 0.28

var cast_facing_x: float = 1.0
var cast_elapsed: float = 0.0
var active_cast_spell_id: StringName = &""
var active_cast_element: StringName = ProgressionIds.MAGIC_ELEMENT_EARTH

var attack_timer: float = 0.0
var windup_timer: float = 0.0
var special_effect_spawned: bool = false
var tier_3_phase: Tier3Phase = Tier3Phase.NONE
var tier_3_timer: float = 0.0


func init() -> void:
	pass


func get_equipped_spell_definition() -> AbilityDefinition:
	if player == null or not player.is_mana_awakened():
		return null
	if player.has_method("get_equipped_spell_for_tier"):
		return player.get_equipped_spell_for_tier(attack_tier)
	return null


func get_spell_ability_id() -> StringName:
	var equipped := get_equipped_spell_definition()
	if equipped != null:
		return equipped.id
	return &""


func get_active_spell_element() -> StringName:
	var equipped := get_equipped_spell_definition()
	if equipped != null:
		return GameProgressionSystem.get_spell_element_for_definition(equipped)
	return ProgressionIds.MAGIC_ELEMENT_EARTH


func is_spell_unlocked() -> bool:
	if player == null or not player.is_mana_awakened():
		return false
	return get_equipped_spell_definition() != null


func enter() -> void:
	# Spells share melee's combat-ready locomotion without interrupting their cast.
	run.enable_running()
	cast_facing_x = -1.0 if player.sprite_2d.flip_h else 1.0
	cast_elapsed = 0.0
	var equipped := get_equipped_spell_definition()
	active_cast_spell_id = equipped.spell_id if equipped != null else &""
	active_cast_element = (
		GameProgressionSystem.get_spell_element_for_definition(equipped)
		if equipped != null
		else ProgressionIds.MAGIC_ELEMENT_EARTH
	)
	tier_3_phase = Tier3Phase.NONE
	tier_3_timer = 0.0
	if player != null and player.has_method("trigger_spell_cast_fx"):
		player.call("trigger_spell_cast_fx", active_cast_element, attack_tier, false)
	if attack_tier == 3:
		setup_tier_3_attack()
		next_state = null
		return

	attack_timer = attack_duration
	var current_windup := get_current_windup()
	if attack_tier == 1 or attack_tier == 2:
		attack_timer = maxf(attack_timer, current_windup + 0.08)

	windup_timer = current_windup
	special_effect_spawned = false
	next_state = null
	do_special_attack()


func exit() -> void:
	player.animation_player.stop()


func handle_input(_event: InputEvent) -> PlayerState:
	return null


func process(delta: float) -> PlayerState:
	if attack_tier == 3:
		return process_tier_3(delta)

	cast_elapsed += delta
	var windup := get_current_windup()
	var pose_time := minf(cast_elapsed, windup) if not special_effect_spawned else cast_elapsed
	_seek_cast_pose(pose_time, windup, maxf(attack_duration, windup + 0.08))
	if (attack_tier == 1 or attack_tier == 2) and not special_effect_spawned:
		windup_timer -= delta
		if windup_timer <= 0.0:
			spawn_special_effect()

	attack_timer -= delta

	if attack_timer > 0.0:
		return null

	if player.is_on_floor():
		return get_ground_movement_state()

	return fall


func physics_process(_delta: float) -> PlayerState:
	if attack_tier == 3:
		return physics_process_tier_3()

	player.velocity.x = player.direction.x * player.get_run_speed() * move_speed_multiplier
	return null


func do_special_attack() -> void:
	var animation_name: StringName = [&"player_special1", &"cast_wall", &"cast_quake"][clampi(attack_tier - 1, 0, 2)]
	player.animation_player.play(animation_name)
	player.animation_player.advance(0.0)
	player.animation_player.pause()


func _seek_cast_pose(time: float, windup: float, total: float) -> void:
	# Damage/release and the contact pose share this state's clock, including slow frames.
	var contact_time: float = [0.27, 0.20, 0.24][clampi(attack_tier - 1, 0, 2)]
	var animation_length := 0.54 if attack_tier == 1 else (0.62 if attack_tier == 3 else 0.45)
	var position_in_animation: float
	if time < windup:
		position_in_animation = contact_time * time / maxf(windup, 0.001)
	else:
		position_in_animation = lerpf(contact_time, animation_length,
			clampf((time - windup) / maxf(total - windup, 0.001), 0.0, 1.0))
	player.seek_animation_pose(position_in_animation)


func get_current_windup() -> float:
	match attack_tier:
		1:
			return maxf(tier_1_windup, 0.0)
		2:
			return maxf(tier_2_windup, 0.0)
		_:
			return 0.0


func spawn_special_effect() -> void:
	special_effect_spawned = true
	if player != null and player.has_method("trigger_spell_cast_fx"):
		player.call("trigger_spell_cast_fx", active_cast_element, attack_tier, true)
	match attack_tier:
		1:
			spawn_tier_1_projectile()
		2:
			spawn_tier_2_wall()


func setup_tier_3_attack() -> void:
	attack_timer = 0.0
	windup_timer = 0.0
	special_effect_spawned = false
	if player.is_on_floor():
		begin_tier_3_ground_windup()
		return

	tier_3_phase = Tier3Phase.SLAM
	player.velocity.x = 0.0
	player.velocity.y = maxf(player.velocity.y, tier_3_air_slam_speed)
	do_special_attack()
	player.seek_animation_pose(0.12)


func begin_tier_3_ground_windup() -> void:
	tier_3_phase = Tier3Phase.WINDUP
	tier_3_timer = maxf(tier_3_ground_windup, 0.0)
	player.velocity.x = 0.0
	cast_elapsed = 0.0
	do_special_attack()


func process_tier_3(delta: float) -> PlayerState:
	match tier_3_phase:
		Tier3Phase.SLAM:
			if player.is_on_floor():
				PIXEL_FX_SCRIPT.spawn(get_projectile_parent(), &"impacts/heavy-landing", player.global_position, {
					"scale": 1.0,
					"speed_scale": 1.3,
					"loop": false,
					"auto_free": true,
					"unshaded": true,
					"z_index": 12,
				})
				begin_tier_3_ground_windup()
			return null
		Tier3Phase.WINDUP:
			cast_elapsed += delta
			_seek_cast_pose(
				minf(cast_elapsed, tier_3_ground_windup), tier_3_ground_windup,
				tier_3_ground_windup + tier_3_recovery_time
			)
			tier_3_timer -= delta
			if tier_3_timer <= 0.0 and not special_effect_spawned:
				spawn_tier_3_burst()
				tier_3_phase = Tier3Phase.RECOVERY
				tier_3_timer = maxf(tier_3_recovery_time, 0.0)
			return null
		Tier3Phase.RECOVERY:
			tier_3_timer -= delta
			_seek_cast_pose(
				tier_3_ground_windup + tier_3_recovery_time - tier_3_timer,
				tier_3_ground_windup, tier_3_ground_windup + tier_3_recovery_time
			)
			if tier_3_timer > 0.0:
				return null

			if player.is_on_floor():
				return get_ground_movement_state()

			return fall

	return null


func physics_process_tier_3() -> PlayerState:
	match tier_3_phase:
		Tier3Phase.SLAM:
			player.velocity.x = 0.0
			if not player.is_on_floor():
				player.velocity.y = maxf(player.velocity.y, tier_3_air_slam_speed)
		Tier3Phase.WINDUP, Tier3Phase.RECOVERY:
			player.velocity.x = 0.0

	return null


func spawn_tier_1_projectile() -> void:
	if player == null or not player.is_inside_tree():
		return

	if active_cast_spell_id == &"mana_clone":
		player.try_cast_or_dismiss_mana_clone(false)
		return

	var facing_x := get_facing_x()
	var projectile := SPECIAL_ATTACK_PROJECTILE_SCRIPT.new()
	var parent := get_projectile_parent()
	parent.add_child(projectile)
	var is_fire := active_cast_element == ProgressionIds.MAGIC_ELEMENT_FIRE
	var proj_speed := tier_1_projectile_speed * (1.15 if is_fire else 1.0)
	var proj_damage := tier_1_damage * (1.10 if is_fire else 1.0)
	projectile.set_element(active_cast_element, active_cast_spell_id)
	projectile.launch(
		player.global_position + Vector2(tier_1_spawn_offset.x * facing_x, tier_1_spawn_offset.y),
		Vector2(facing_x, 0.0),
		player,
		player.get_scaled_attack_damage(proj_damage),
		proj_speed,
		tier_1_projectile_lifetime,
		tier_1_projectile_radius,
		tier_1_projectile_collision_mask,
		tier_1_knockout_damage
	)


func spawn_tier_2_wall() -> void:
	if player == null or not player.is_inside_tree():
		return

	var facing_x := get_facing_x()
	var wall := SPECIAL_ATTACK_WALL_SCRIPT.new()
	var parent := get_projectile_parent()
	parent.add_child(wall)
	var is_fire := active_cast_element == ProgressionIds.MAGIC_ELEMENT_FIRE
	wall.set_element(active_cast_element, active_cast_spell_id)
	if is_fire:
		# Fire II: Flame Pillar erupts static & bottom-up from the ground at a distance ahead.
		var pillar_pos := _resolve_fire_pillar_ground_position(facing_x)
		wall.launch(
			pillar_pos,
			Vector2(facing_x, 0.0),
			player,
			player.get_scaled_attack_damage(tier_2_damage * 1.12),
			0.0,
			tier_2_fire_lifetime,
			tier_2_fire_grow_time,
			tier_2_fire_start_size,
			tier_2_fire_final_size,
			0.0,
			tier_2_wall_collision_mask,
			tier_2_knockout_damage
		)
		return
	wall.launch(
		player.global_position + Vector2(tier_2_wall_spawn_offset.x * facing_x, tier_2_wall_spawn_offset.y),
		Vector2(facing_x, 0.0),
		player,
		player.get_scaled_attack_damage(tier_2_damage),
		tier_2_wall_speed,
		tier_2_wall_lifetime,
		tier_2_wall_grow_time,
		tier_2_wall_start_size,
		tier_2_wall_final_size,
		tier_2_wall_push_speed,
		tier_2_wall_collision_mask,
		tier_2_knockout_damage
	)


func _resolve_fire_pillar_ground_position(facing_x: float) -> Vector2:
	var dir_x := -1.0 if facing_x < 0.0 else 1.0
	var desired_x := player.global_position.x + dir_x * tier_2_fire_distance
	var target_y := player.global_position.y
	if player.get_world_2d() == null:
		return Vector2(desired_x, target_y)

	var space := player.get_world_2d().direct_space_state
	if space == null:
		return Vector2(desired_x, target_y)

	# 1. Stop cleanly before solid terrain walls along the forward invocation line.
	var wall_from := player.global_position + Vector2(0.0, -24.0)
	var wall_to := Vector2(desired_x, wall_from.y)
	var wall_query := PhysicsRayQueryParameters2D.create(wall_from, wall_to, 1)
	wall_query.exclude = [player.get_rid()]
	var wall_hit := space.intersect_ray(wall_query)
	if not wall_hit.is_empty():
		var hit_pos: Vector2 = wall_hit.get("position", wall_to)
		var clamped_dist := maxf(absf(hit_pos.x - player.global_position.x) - 20.0, 28.0)
		desired_x = player.global_position.x + dir_x * clamped_dist

	# 2. Snap down onto solid ground or one-way platform (Layer 1 + Layer 10 = 513).
	var ground_from := Vector2(desired_x, player.global_position.y - 24.0)
	var ground_to := Vector2(desired_x, player.global_position.y + 180.0)
	var ground_query := PhysicsRayQueryParameters2D.create(ground_from, ground_to, 513)
	ground_query.exclude = [player.get_rid()]
	var ground_hit := space.intersect_ray(ground_query)
	if not ground_hit.is_empty():
		target_y = (ground_hit.get("position", Vector2(desired_x, target_y)) as Vector2).y

	return Vector2(desired_x, target_y)


func spawn_tier_3_burst() -> void:
	special_effect_spawned = true
	if player == null or not player.is_inside_tree():
		return
	if player.has_method("trigger_spell_cast_fx"):
		player.call("trigger_spell_cast_fx", active_cast_element, 3, true)

	var burst := SPECIAL_ATTACK_BURST_SCRIPT.new()
	var parent := get_projectile_parent()
	parent.add_child(burst)
	var is_fire := active_cast_element == ProgressionIds.MAGIC_ELEMENT_FIRE
	var burst_damage := tier_3_damage * (1.15 if is_fire else 1.0)
	var burst_radius := tier_3_fire_radius if is_fire else tier_3_radius
	burst.set_element(active_cast_element, active_cast_spell_id)
	burst.launch(
		player.global_position,
		player,
		player.get_scaled_attack_damage(burst_damage),
		burst_radius,
		tier_3_pulse_count,
		tier_3_pulse_interval,
		tier_3_effect_lifetime,
		tier_3_collision_mask,
		tier_3_screen_shake_strength,
		tier_3_screen_shake_duration,
		tier_3_knockout_damage
	)


func get_facing_x() -> float:
	return cast_facing_x


func get_projectile_parent() -> Node:
	if player.get_tree().current_scene != null:
		return player.get_tree().current_scene

	if player.get_parent() != null:
		return player.get_parent()

	return player
