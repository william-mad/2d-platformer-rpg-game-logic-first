class_name MomNpcFightState extends NpcStateFight

const FightDecisionCommitment = preload(
	"res://scenes/creatures/npc/states/fight_decision_commitment.gd"
)
const MOM_ATTACK_FRAMES: SpriteFrames = preload(
	"res://images/sprites/characters/mom/attacks/mom_attack_frames.tres"
)
# The first visible pixel cluster in each first-row frame is offset within its
# 64px cell. Compensate so the three effects share one visible strike origin.
const MELEE_VISUAL_ORIGIN_OFFSETS := {
	&"close_1": Vector2(-18.0, -24.5),
	&"close_2": Vector2(-15.5, 5.5),
	&"close_3": Vector2(-1.0, 18.0),
}

enum MomAttackMode {
	NONE,
	MELEE,
	MELEE_DASH,
	PROJECTILE,
	SCREAM,
	MELEE_STAGGER_PROJECTILE,
	RANGED_JUMP_PROJECTILE,
	STRAIGHT_HIT_MELEE,
}

enum ProjectileHitFollowup {
	NONE,
	RANGED_JUMP,
	SLOW_MELEE,
}

@export_group("Mom Melee")
@export var melee_damage: float = 4.0
@export var melee_knockout_damage: float = 35.0
@export var melee_range_hitbox_multiplier: float = 3.0
@export var melee_height_hitbox_multiplier: float = 1.25
@export var melee_windup_seconds: float = 0.18
@export var melee_cooldown_seconds: float = 0.85
@export var melee_collision_mask: int = 130
@export var melee_swing_interval_seconds: float = 0.12
@export var melee_swing_angles_degrees: PackedFloat32Array = PackedFloat32Array([-30.0, 30.0, 0.0])
@export var melee_swing_visual_seconds: float = 0.18
@export var melee_swing_visual_width: float = 7.0
@export var melee_swing_visual_color: Color = Color(1.0, 0.9, 0.35, 0.9)
@export_range(1.0, 4.0, 0.1) var melee_visual_speed_scale: float = 2.5
@export_range(0.0, 128.0, 1.0, "suffix:px") var melee_visual_origin_distance: float = 60.0

@export_group("Mom Fight Movement")
@export var match_target_move_speed: bool = false
@export var fallback_fight_move_speed: float = 161.0
@export_range(0.1, 2.0, 0.01) var fight_chase_speed_multiplier: float = 1.15

@export_group("Mom Melee Dash")
@export var melee_dash_enabled: bool = true
@export_range(0.1, 1.0, 0.01, "suffix:s") var melee_dash_windup_seconds: float = 0.55
@export_range(0.05, 0.5, 0.01, "suffix:s") var melee_dash_seconds: float = 0.28
@export_range(1.0, 5.0, 0.05) var melee_dash_speed_multiplier: float = 3.5
@export_range(0.05, 3.0, 0.05, "suffix:s") var melee_dash_cooldown_seconds: float = 0.95

# PC integration: retain desktop attack/facing timings while reusing cached
# hit queries and bounded decision work from the shared combat implementation.
@export_group("Mom Fight Stability")
@export_range(0.05, 0.5, 0.01, "suffix:s") var combat_decision_commitment_seconds: float = 0.15
@export_range(0.0, 0.5, 0.01, "suffix:s") var combat_facing_commitment_seconds: float = 0.12
@export_range(0.0, 64.0, 1.0, "suffix:px") var combat_facing_flip_deadzone: float = 12.0

@export_group("Mom Bystander Safety")
@export var avoid_bystanders_before_attack: bool = true
@export var allow_projectile_when_melee_blocked: bool = true
@export var bystander_melee_safe_padding: float = 24.0
@export var bystander_projectile_lane_width: float = 36.0

@export_group("Mom NPC Fight")
@export var npc_relationship_anger_drop_on_target_hit: float = 20.0

@export_group("Mom Scream")
@export var scream_enabled: bool = true
@export var scream_charge_seconds: float = 0.45
@export var scream_close_speed_multiplier: float = 0.16
@export var scream_radius: float = 420.0
@export var scream_flee_priority: int = 90
@export var scream_player_flee_seconds: float = 1.2
@export var scream_player_flee_speed: float = 700.0
@export var scream_attack_cooldown_seconds: float = 1.0
@export var scream_visual_seconds: float = 0.45
@export var scream_visual_start_scale: float = 0.03
@export var scream_visual_point_count: int = 48
@export var scream_visual_color: Color = Color(1.0, 0.25, 0.12, 0.8)
@export var scream_visual_width: float = 4.0
@export var scream_move_text: String = "move"
@export var scream_move_text_seconds: float = 0.75
@export var scream_move_text_offset: Vector2 = Vector2(-48.0, -112.0)
@export var scream_move_text_rise: float = 32.0
@export var scream_move_text_color: Color = Color(1.0, 0.95, 0.3, 1.0)

@export_group("Mom Projectile Aim")
@export var projectile_distance_threshold: float = 260.0
@export var projectile_aim_windup_seconds: float = 0.34
@export var projectile_cooldown_seconds: float = 1.35
@export var aim_indicator_enabled: bool = true
@export var aim_indicator_color: Color = Color(1.0, 0.38, 0.18, 0.82)
@export var aim_indicator_width: float = 2.0

@export_group("Mom Hit Followups")
@export var melee_hit_followup_enabled: bool = true
@export var melee_followup_backstep_seconds: float = 0.75
@export var melee_followup_backstep_speed_multiplier: float = 0.18
@export var melee_followup_projectile_cooldown_seconds: float = 0.95
@export var ranged_hit_followup_enabled: bool = true
@export var ranged_followup_delay_seconds: float = 0.16
@export var ranged_followup_jump_velocity: float = 560.0
@export var ranged_followup_jump_lunge_seconds: float = 0.45
@export_range(0.0, 1.0, 0.01) var ranged_followup_jump_target_fraction: float = 0.8
@export var ranged_followup_jump_max_horizontal_speed: float = 1100.0
@export var ranged_followup_flight_time: float = 0.34
@export var ranged_followup_cooldown_seconds: float = 0.8
@export var straight_hit_melee_followup_enabled: bool = true
@export var straight_hit_melee_walk_seconds: float = 1.0
@export var straight_hit_melee_speed_multiplier: float = 0.2
@export var straight_hit_melee_cooldown_seconds: float = 0.75

var active_attack_mode: MomAttackMode = MomAttackMode.NONE
var attack_windup_timer: float = 0.0
var melee_sequence_active: bool = false
var melee_hit_followup_queued: bool = false
var melee_swing_index: int = 0
var melee_swing_timer: float = 0.0
var ranged_followup_air_lunge_timer: float = 0.0
var melee_dash_direction: float = 0.0
var melee_dash_cooldown_timer: float = 0.0
var current_aim_position: Vector2 = Vector2.ZERO
var aim_indicator: Line2D
var aim_indicator_refresh_timer: float = 0.0
var combat_decision := FightDecisionCommitment.new()
var melee_query := PhysicsShapeQueryParameters2D.new()
var melee_query_shape := RectangleShape2D.new()


func enter() -> void:
	active_attack_mode = MomAttackMode.NONE
	attack_windup_timer = 0.0
	melee_sequence_active = false
	melee_hit_followup_queued = false
	melee_swing_index = 0
	melee_swing_timer = 0.0
	ranged_followup_air_lunge_timer = 0.0
	melee_dash_direction = 0.0
	melee_dash_cooldown_timer = 0.0
	_configure_combat_decision_commitment()
	combat_decision.reset()
	super.enter()
	_refresh_combat_decision()
	_ensure_aim_indicator()
	_set_aim_indicator_visible(false)


func exit() -> void:
	active_attack_mode = MomAttackMode.NONE
	melee_sequence_active = false
	melee_hit_followup_queued = false
	ranged_followup_air_lunge_timer = 0.0
	melee_dash_direction = 0.0
	melee_dash_cooldown_timer = 0.0
	combat_decision.reset()
	_set_aim_indicator_visible(false)
	super.exit()


func _get_combat_update_interval() -> float:
	return maxf(super._get_combat_update_interval(), combat_decision_commitment_seconds)


func _prepare_combat_update() -> void:
	if not _is_winding_up_attack():
		_refresh_combat_decision()


func _continue_attack_movement() -> void:
	if _is_winding_up_attack():
		_update_chase()


func _update_chase() -> void:
	if _is_winding_up_attack():
		if active_attack_mode == MomAttackMode.MELEE_DASH:
			_update_melee_dash_movement()
			return

		if active_attack_mode == MomAttackMode.SCREAM:
			_move_toward_scream_target()
			return

		if active_attack_mode == MomAttackMode.MELEE_STAGGER_PROJECTILE:
			_move_back_during_melee_followup()
			return

		if active_attack_mode == MomAttackMode.RANGED_JUMP_PROJECTILE:
			_tilt_jump_toward_target()
			return

		if active_attack_mode == MomAttackMode.STRAIGHT_HIT_MELEE:
			_walk_toward_straight_hit_melee()
			return

		stop_horizontal()
		return

	if npc == null or fight_target == null:
		return

	_ensure_combat_decision()
	match combat_decision.movement_mode:
		FightDecisionCommitment.MovementMode.HOLD:
			stop_horizontal()
		FightDecisionCommitment.MovementMode.CLOSE_FOR_SCREAM:
			_move_toward_scream_target()
		_:
			var chase_stop_distance := maxf(
				combat_decision.melee_reach * 0.9,
				machine.stop_distance
			)
			move_toward_position(
				fight_target.global_position,
				combat_decision.move_speed,
				chase_stop_distance
			)
			_face_fight_target()


func _update_attack(delta: float) -> void:
	_advance_combat_decision_commitment(delta)
	if _is_winding_up_attack():
		_update_attack_windup(delta)
		return

	if ranged_followup_air_lunge_timer > 0.0:
		_continue_ranged_followup_air_lunge(delta)

	melee_dash_cooldown_timer = maxf(melee_dash_cooldown_timer - delta, 0.0)
	attack_cooldown_timer -= delta
	if not combat_update_due:
		return
	if fight_target == null or not is_instance_valid(fight_target):
		return
	if (
		combat_decision.attack_mode == MomAttackMode.MELEE_DASH
		and melee_dash_cooldown_timer <= 0.0
	):
		_start_melee_dash()
		return
	if attack_cooldown_timer > 0.0:
		return

	match combat_decision.attack_mode:
		MomAttackMode.MELEE:
			_start_melee_attack()
		MomAttackMode.PROJECTILE:
			_start_projectile_attack()
		MomAttackMode.SCREAM:
			_start_scream_attack()


func _start_melee_attack() -> void:
	active_attack_mode = MomAttackMode.MELEE
	attack_windup_timer = maxf(melee_windup_seconds, 0.0)
	melee_sequence_active = false
	melee_hit_followup_queued = false
	melee_swing_index = 0
	melee_swing_timer = 0.0
	_set_aim_indicator_visible(false)
	_face_fight_target(true)
	stop_horizontal()


func _start_melee_dash() -> void:
	active_attack_mode = MomAttackMode.MELEE_DASH
	attack_windup_timer = (
		maxf(melee_dash_windup_seconds, 0.0)
		+ maxf(melee_dash_seconds, 0.05)
		+ maxf(melee_windup_seconds, 0.0)
	)
	melee_sequence_active = false
	melee_hit_followup_queued = false
	melee_swing_index = 0
	_set_aim_indicator_visible(false)
	_face_fight_target(true)
	melee_dash_direction = _get_direction_to_target()
	stop_horizontal()


func _update_melee_dash_movement() -> void:
	if npc == null:
		return
	var strike_windup := maxf(melee_windup_seconds, 0.0)
	var dash_duration := maxf(melee_dash_seconds, 0.05)
	if (
		attack_windup_timer > dash_duration + strike_windup
		or attack_windup_timer <= strike_windup
	):
		stop_horizontal()
		return

	face_x_direction(melee_dash_direction)
	npc.velocity.x = (
		melee_dash_direction
		* combat_decision.move_speed
		* maxf(melee_dash_speed_multiplier, 1.0)
	)


func _start_projectile_attack() -> void:
	active_attack_mode = MomAttackMode.PROJECTILE
	attack_windup_timer = maxf(projectile_aim_windup_seconds, 0.0)
	_face_fight_target(true)
	stop_horizontal()
	_update_projectile_aim()
	_set_aim_indicator_visible(true)


func _start_scream_attack() -> void:
	if not scream_enabled:
		return

	active_attack_mode = MomAttackMode.SCREAM
	attack_windup_timer = maxf(scream_charge_seconds, 0.0)
	melee_sequence_active = false
	_set_aim_indicator_visible(false)
	_face_fight_target(true)
	_move_toward_scream_target()


func _can_start_melee_hit_followup() -> bool:
	return (
		melee_hit_followup_enabled
		and fight_target != null
		and is_instance_valid(fight_target)
		and npc != null
		and npc.is_inside_tree()
	)


func _start_melee_hit_followup() -> void:
	active_attack_mode = MomAttackMode.MELEE_STAGGER_PROJECTILE
	attack_windup_timer = maxf(melee_followup_backstep_seconds, 0.0)
	melee_sequence_active = false
	_set_aim_indicator_visible(true)
	_face_fight_target(true)
	_update_projectile_aim()
	_move_back_during_melee_followup()


func _start_ranged_hit_followup() -> void:
	if (
		not ranged_hit_followup_enabled
		or active_attack_mode != MomAttackMode.NONE
		or fight_target == null
		or not is_instance_valid(fight_target)
		or npc == null
		or not npc.is_inside_tree()
	):
		return

	active_attack_mode = MomAttackMode.RANGED_JUMP_PROJECTILE
	attack_windup_timer = maxf(ranged_followup_delay_seconds, 0.0)
	melee_sequence_active = false
	melee_hit_followup_queued = false
	_set_aim_indicator_visible(true)
	_face_fight_target(true)
	npc.velocity.y = minf(npc.velocity.y, -absf(ranged_followup_jump_velocity))
	ranged_followup_air_lunge_timer = maxf(ranged_followup_jump_lunge_seconds, ranged_followup_delay_seconds)
	_tilt_jump_toward_target()
	_update_projectile_aim()


func _start_straight_hit_melee_followup() -> void:
	if (
		not straight_hit_melee_followup_enabled
		or active_attack_mode != MomAttackMode.NONE
		or fight_target == null
		or not is_instance_valid(fight_target)
		or npc == null
		or not npc.is_inside_tree()
	):
		return

	active_attack_mode = MomAttackMode.STRAIGHT_HIT_MELEE
	attack_windup_timer = maxf(straight_hit_melee_walk_seconds, 0.0)
	melee_sequence_active = false
	melee_hit_followup_queued = false
	_set_aim_indicator_visible(false)
	_face_fight_target(true)
	_walk_toward_straight_hit_melee()


func _update_attack_windup(delta: float) -> void:
	if aim_indicator != null and aim_indicator.visible:
		aim_indicator_refresh_timer -= delta
		if aim_indicator_refresh_timer <= 0.0:
			_update_aim_indicator()
	if active_attack_mode == MomAttackMode.MELEE and melee_sequence_active:
		_update_melee_sequence(delta)
		return

	attack_windup_timer -= delta
	if attack_windup_timer > 0.0:
		return
	# Aim is committed at windup start. Recheck eligibility and bystanders only
	# at release; the decision pass already checked the lane before committing.
	if not _can_target_for_fight(fight_target):
		_cancel_pending_attack()
		return
	if (
		active_attack_mode in [MomAttackMode.MELEE, MomAttackMode.PROJECTILE]
		and _get_attack_blocking_bystander_for_mode(active_attack_mode) != null
	):
		_cancel_pending_attack()
		return

	match active_attack_mode:
		MomAttackMode.MELEE:
			_begin_melee_sequence()
		MomAttackMode.MELEE_DASH:
			stop_horizontal()
			if _get_attack_blocking_bystander_for_mode(MomAttackMode.MELEE) == null:
				# A one-off melee strike uses the second close-range effect, matching
				# the longer reach of Mom's solo attack.
				melee_swing_index = 1
				_do_melee_attack(0.0, false)
				melee_swing_index = 0
			attack_cooldown_timer = maxf(melee_dash_cooldown_seconds, 0.05)
			melee_dash_cooldown_timer = maxf(melee_dash_cooldown_seconds, 0.05)
			active_attack_mode = MomAttackMode.NONE
			melee_dash_direction = 0.0
		MomAttackMode.PROJECTILE:
			# Keep Mom's long-range spell straight for now; the arc remains available
			# in the shared projectile for later attacks that need it.
			_throw_aimed_projectile(true, ProjectileHitFollowup.RANGED_JUMP)
			attack_cooldown_timer = maxf(projectile_cooldown_seconds, 0.05)
			active_attack_mode = MomAttackMode.NONE
			_set_aim_indicator_visible(false)
		MomAttackMode.SCREAM:
			_do_scream_attack()
			attack_cooldown_timer = maxf(scream_attack_cooldown_seconds, 0.05)
			active_attack_mode = MomAttackMode.NONE
		MomAttackMode.MELEE_STAGGER_PROJECTILE:
			_throw_aimed_projectile(true, ProjectileHitFollowup.RANGED_JUMP)
			attack_cooldown_timer = maxf(melee_followup_projectile_cooldown_seconds, 0.05)
			active_attack_mode = MomAttackMode.NONE
			_set_aim_indicator_visible(false)
		MomAttackMode.RANGED_JUMP_PROJECTILE:
			_throw_aimed_projectile(true, ProjectileHitFollowup.SLOW_MELEE)
			attack_cooldown_timer = maxf(ranged_followup_cooldown_seconds, 0.05)
			active_attack_mode = MomAttackMode.NONE
			_set_aim_indicator_visible(false)
		MomAttackMode.STRAIGHT_HIT_MELEE:
			melee_hit_followup_queued = false
			# The advance follow-up uses the longer close-2 reach twice in quick
			# succession, matching the visual range without changing one hitbox into
			# two damage events.
			melee_swing_index = 1
			_do_melee_attack(0.0, true)
			melee_swing_index = 0
			if _try_start_melee_hit_followup():
				return

			attack_cooldown_timer = maxf(straight_hit_melee_cooldown_seconds, 0.05)
			active_attack_mode = MomAttackMode.NONE
			melee_hit_followup_queued = false
			_set_aim_indicator_visible(false)


func _begin_melee_sequence() -> void:
	melee_sequence_active = true
	melee_swing_index = 0
	melee_swing_timer = 0.0
	stop_horizontal()
	_update_melee_sequence(0.0)


func _update_melee_sequence(delta: float) -> void:
	# Hold position throughout the committed combo so the hits and their effects
	# don't fire while Mom is still chasing the target.
	stop_horizontal()
	melee_swing_timer -= delta
	if melee_swing_timer > 0.0:
		return

	var swing_count := maxi(melee_swing_angles_degrees.size(), 1)
	if melee_swing_index >= swing_count:
		_finish_melee_sequence()
		return

	_do_melee_attack(_get_melee_swing_angle_degrees(melee_swing_index))
	melee_swing_index += 1

	if melee_swing_index >= swing_count:
		_finish_melee_sequence()
	else:
		melee_swing_timer = maxf(melee_swing_interval_seconds, 0.01)


func _finish_melee_sequence() -> void:
	melee_sequence_active = false

	if _try_start_melee_hit_followup():
		return

	melee_hit_followup_queued = false
	active_attack_mode = MomAttackMode.NONE
	attack_cooldown_timer = maxf(melee_cooldown_seconds, 0.05)
	_set_aim_indicator_visible(false)


func _try_start_melee_hit_followup() -> bool:
	if not melee_hit_followup_queued:
		return false

	melee_hit_followup_queued = false
	if not _can_start_melee_hit_followup():
		return false

	_start_melee_hit_followup()
	return true


func _get_melee_swing_angle_degrees(index: int) -> float:
	if melee_swing_angles_degrees.is_empty():
		return 0.0

	return melee_swing_angles_degrees[clampi(index, 0, melee_swing_angles_degrees.size() - 1)]


func _do_melee_attack(swing_angle_degrees: float, can_queue_hit_followup: bool = true) -> void:
	if npc == null or not npc.is_inside_tree():
		return
	if not _can_target_for_fight(fight_target):
		return

	var body_shape := _get_body_collision_shape()
	var hitbox_size := _get_body_hitbox_size(body_shape)
	var direction_x := _get_direction_to_target()
	var swing_direction := _get_melee_swing_direction(direction_x, swing_angle_degrees)
	var melee_range := maxf(hitbox_size.x * melee_range_hitbox_multiplier, 1.0)
	var melee_height := maxf(hitbox_size.y * melee_height_hitbox_multiplier, hitbox_size.y)
	var body_center := body_shape.global_position if body_shape != null else npc.global_position - Vector2(0.0, hitbox_size.y * 0.5)
	var attack_center := body_center + swing_direction * ((hitbox_size.x * 0.5) + (melee_range * 0.5))

	melee_query_shape.size = Vector2(melee_range, melee_height)
	melee_query.shape = melee_query_shape
	melee_query.transform = Transform2D(swing_direction.angle(), attack_center)
	melee_query.collision_mask = melee_collision_mask
	melee_query.collide_with_areas = true
	melee_query.collide_with_bodies = true

	_spawn_melee_swing_visual(
		body_center,
		swing_direction,
		hitbox_size.x * 0.5,
		melee_range,
		melee_swing_index
	)

	var damaged_victims: Array[Node] = []
	var results := npc.get_world_2d().direct_space_state.intersect_shape(melee_query, 32)
	for result in results:
		var collider := result.get("collider") as Node
		var victim := _get_attack_victim(collider)
		if victim == null or victim == npc or damaged_victims.has(victim):
			continue

		if not _target_group_is_allowed(victim):
			continue
		if CombatLayers.is_combat_immune_pair(npc, victim):
			continue
		if _should_ignore_person_bystander(victim):
			continue

		damaged_victims.append(victim)
		victim.call("take_damage", melee_damage, npc.global_position, npc, melee_knockout_damage)
		_apply_melee_anger_hit_relief(victim)
		if can_queue_hit_followup and _victim_is_current_target(victim):
			melee_hit_followup_queued = true


func _get_melee_swing_direction(direction_x: float, swing_angle_degrees: float) -> Vector2:
	var base_direction := Vector2(signf(direction_x), 0.0)
	if base_direction.x == 0.0:
		base_direction = Vector2.RIGHT

	return base_direction.rotated(deg_to_rad(swing_angle_degrees * base_direction.x)).normalized()


func _spawn_melee_swing_visual(
	body_center: Vector2,
	swing_direction: Vector2,
	body_half_width: float,
	melee_range: float,
	visual_index: int
) -> void:
	if npc == null:
		return

	var close_animation_names: Array[StringName] = [&"close_1", &"close_2", &"close_3"]
	var animation_index := clampi(visual_index, 0, close_animation_names.size() - 1)
	var visual_direction := Vector2(signf(swing_direction.x), 0.0)
	if is_zero_approx(visual_direction.x):
		visual_direction = Vector2.RIGHT
	var close_anim_name := close_animation_names[animation_index]
	var strike_origin := body_center + visual_direction * maxf(melee_visual_origin_distance, 0.0)
	strike_origin.y -= 4.0
	var pixel_origin_offset: Vector2 = MELEE_VISUAL_ORIGIN_OFFSETS.get(
		close_anim_name,
		Vector2.ZERO
	)
	# Correct each sheet's transparent padding so the visible first-frame pixels
	# begin together at Mom's forward center, not merely at equal cell centers.
	var visual_anchor := strike_origin - Vector2(
		pixel_origin_offset.x * visual_direction.x,
		pixel_origin_offset.y
	)
	if MOM_ATTACK_FRAMES.has_animation(close_anim_name):
		# Spawn each effect with its damage swing. Faster playback keeps the three
		# staggered hits readable without trailing behind the actual fight.
		_spawn_mom_attack_sprite(
			close_anim_name,
			visual_anchor,
			visual_direction.x < 0.0,
			"MomCloseAttack_%d" % (animation_index + 1)
		)
		if (
			active_attack_mode == MomAttackMode.STRAIGHT_HIT_MELEE
			and close_anim_name == &"close_2"
		):
			# Reuse the exact same anchor for the second close-2 pass so the pair
			# reads as -> -> with a quick beat between the two passes.
			var followup_timer := npc.get_tree().create_timer(
				maxf(melee_swing_interval_seconds, 0.05)
			)
			followup_timer.timeout.connect(
				Callable(self, "_spawn_mom_attack_sprite").bind(
					&"close_2",
					visual_anchor,
					visual_direction.x < 0.0,
					"MomCloseAttack_2_followup"
				),
				CONNECT_ONE_SHOT
			)
		return

	var slash := Line2D.new()
	slash.name = "MomMeleeSwing"
	slash.default_color = melee_swing_visual_color
	slash.width = maxf(melee_swing_visual_width, 1.0)
	slash.z_index = 20

	var start_position := body_center + swing_direction * body_half_width
	var end_position := start_position + swing_direction * melee_range
	slash.add_point(npc.to_local(start_position))
	slash.add_point(npc.to_local(end_position))
	npc.add_child(slash)

	var tween := slash.create_tween()
	tween.tween_property(slash, "width", maxf(melee_swing_visual_width * 0.35, 1.0), melee_swing_visual_seconds)
	tween.parallel().tween_property(slash, "modulate:a", 0.0, melee_swing_visual_seconds)
	tween.tween_callback(slash.queue_free)


func _spawn_mom_attack_sprite(
	attack_animation_name: StringName,
	global_anchor: Vector2,
	flip_h: bool,
	sprite_name: String
) -> void:
	if npc == null or not is_instance_valid(npc) or not MOM_ATTACK_FRAMES.has_animation(attack_animation_name):
		return
	var attack_sprite := AnimatedSprite2D.new()
	attack_sprite.name = sprite_name
	attack_sprite.sprite_frames = MOM_ATTACK_FRAMES
	attack_sprite.animation = attack_animation_name
	attack_sprite.centered = true
	attack_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	attack_sprite.z_index = 20
	attack_sprite.speed_scale = maxf(melee_visual_speed_scale, 1.0)
	attack_sprite.position = npc.to_local(global_anchor)
	attack_sprite.flip_h = flip_h
	npc.add_child(attack_sprite)
	attack_sprite.animation_finished.connect(attack_sprite.queue_free, CONNECT_ONE_SHOT)
	attack_sprite.play()


func _throw_aimed_projectile(
	straight_shot: bool = false,
	projectile_hit_followup: int = ProjectileHitFollowup.RANGED_JUMP
) -> void:
	if fight_target == null or not is_instance_valid(fight_target):
		return

	var projectile := _create_projectile()
	if projectile == null:
		return

	var target_position := current_aim_position
	var spawn_position := _get_projectile_spawn_position(target_position)
	var parent := _get_projectile_parent()
	parent.add_child(projectile)
	if projectile.has_method("configure_animated_visual"):
		var initial_direction := target_position - spawn_position
		projectile.call(
			"configure_animated_visual",
			MOM_ATTACK_FRAMES,
			&"long_range",
			not straight_shot,
			initial_direction.angle() if initial_direction.length_squared() > 0.001 else 0.0
		)

	if projectile.has_signal("victim_hit"):
		projectile.connect(
			"victim_hit",
			Callable(self, "_on_projectile_victim_hit").bind(projectile_hit_followup),
			CONNECT_ONE_SHOT
		)

	var attack_flight_time := ranged_followup_flight_time if straight_shot else projectile_flight_time
	var attack_arc_height := 0.0 if straight_shot else projectile_arc_height

	if projectile.has_method("launch"):
		projectile.call(
			"launch",
			spawn_position,
			target_position,
			npc,
			projectile_damage,
			attack_flight_time,
			attack_arc_height,
			projectile_lifetime,
			projectile_collision_mask,
			friendly_fire_favor_penalty,
			fight_target,
			_get_anger_drop_for_victim(fight_target),
			projectile_knockout_damage
		)
	else:
		projectile.global_position = spawn_position


func _on_projectile_victim_hit(
	victim: Node,
	intended_target_hit: bool,
	contact_position: Vector2,
	projectile_hit_followup: int
) -> void:
	# Mom's long-range projectile now gets an explicit contact burst at the
	# victim, while the existing follow-up logic remains unchanged.
	_spawn_contact_visual(contact_position)
	if projectile_hit_followup == ProjectileHitFollowup.NONE or not intended_target_hit:
		return
	if machine != null and machine.current_state != self:
		return
	if not _victim_is_current_target(victim):
		return

	match projectile_hit_followup:
		ProjectileHitFollowup.RANGED_JUMP:
			_start_ranged_hit_followup()
		ProjectileHitFollowup.SLOW_MELEE:
			_start_straight_hit_melee_followup()


func _spawn_contact_visual(contact_position: Vector2) -> void:
	var parent := _get_projectile_parent()
	if parent == null:
		return
	var contact_sprite := _spawn_mom_attack_sprite_on_parent(
		parent,
		&"contact",
		contact_position,
		false,
		"MomSpellContact"
	)
	if contact_sprite != null:
		contact_sprite.animation_finished.connect(contact_sprite.queue_free, CONNECT_ONE_SHOT)
		contact_sprite.play()


func _spawn_mom_attack_sprite_on_parent(
	parent: Node,
	attack_animation_name: StringName,
	global_anchor: Vector2,
	flip_h: bool,
	sprite_name: String
) -> AnimatedSprite2D:
	if parent == null or not MOM_ATTACK_FRAMES.has_animation(attack_animation_name):
		return null
	var attack_sprite := AnimatedSprite2D.new()
	attack_sprite.name = sprite_name
	attack_sprite.sprite_frames = MOM_ATTACK_FRAMES
	attack_sprite.animation = attack_animation_name
	attack_sprite.centered = true
	attack_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	attack_sprite.z_index = 21
	parent.add_child(attack_sprite)
	attack_sprite.global_position = global_anchor
	attack_sprite.flip_h = flip_h
	return attack_sprite


func _apply_melee_anger_hit_relief(victim: Node) -> void:
	if _victim_is_training_target(victim):
		return

	var anger_drop := _get_anger_drop_for_victim(victim)
	if anger_drop <= 0.0:
		return
	if npc == null or not is_instance_valid(npc):
		return
	if victim == null or not is_instance_valid(victim):
		return
	if fight_target != null and is_instance_valid(fight_target) and victim != fight_target:
		return

	var anger_delta := -absf(anger_drop)
	if (
		(victim.is_in_group("npc") or victim.is_in_group("player"))
		and npc.has_method("change_relationship_anger_for")
	):
		npc.call("change_relationship_anger_for", victim, anger_delta, "fight_melee_hit")
		return

	var victim_actor := victim as Node2D
	if machine != null:
		machine.apply_value_delta({"anger": anger_delta}, victim_actor, true)
		return

	if npc.has_method("apply_social_event"):
		npc.call("apply_social_event", {"anger": anger_delta}, victim_actor, false)


func _get_anger_drop_for_victim(victim: Node) -> float:
	if _victim_is_training_target(victim):
		return 0.0

	if victim != null and is_instance_valid(victim) and victim.is_in_group("npc"):
		return maxf(npc_relationship_anger_drop_on_target_hit, 0.0)

	return maxf(anger_drop_on_target_hit, 0.0)


func _victim_is_training_target(victim: Node) -> bool:
	var victim_node := victim as Node2D
	return _target_is_training_target(victim_node)


func _update_projectile_aim() -> void:
	if fight_target == null or not is_instance_valid(fight_target):
		_set_aim_indicator_visible(false)
		return

	current_aim_position = _get_attack_aim_position(fight_target)
	_face_fight_target()
	_update_aim_indicator()


func _update_aim_indicator() -> void:
	if not aim_indicator_enabled or aim_indicator == null or npc == null:
		return

	var spawn_position := _get_projectile_spawn_position(current_aim_position)
	aim_indicator_refresh_timer = 0.2
	aim_indicator.points = PackedVector2Array([
		npc.to_local(spawn_position), npc.to_local(current_aim_position)
	])


func _ensure_aim_indicator() -> void:
	if not aim_indicator_enabled or npc == null:
		return

	if aim_indicator != null and is_instance_valid(aim_indicator):
		return

	aim_indicator = Line2D.new()
	aim_indicator.name = "MomAimIndicator"
	aim_indicator.default_color = aim_indicator_color
	aim_indicator.width = maxf(aim_indicator_width, 1.0)
	aim_indicator.visible = false
	npc.add_child(aim_indicator)


func _set_aim_indicator_visible(is_visible: bool) -> void:
	if aim_indicator != null and is_instance_valid(aim_indicator):
		aim_indicator.visible = is_visible and aim_indicator_enabled


func _is_winding_up_attack() -> bool:
	return active_attack_mode != MomAttackMode.NONE


func _configure_combat_decision_commitment() -> void:
	combat_decision.configure(
		combat_decision_commitment_seconds,
		combat_facing_commitment_seconds,
		combat_facing_flip_deadzone
	)


func _advance_combat_decision_commitment(delta: float) -> void:
	combat_decision.advance(delta)


func _ensure_combat_decision() -> void:
	if combat_decision.needs_decision(fight_target):
		_refresh_combat_decision()


func _refresh_combat_decision() -> void:
	var melee_reach := _get_melee_reach_distance()
	var move_speed := _get_fight_move_speed()
	# Make the stable body metrics available to safety checks performed while the
	# rest of this snapshot is being assembled.
	combat_decision.melee_reach = melee_reach
	combat_decision.move_speed = move_speed
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		combat_decision.commit_decision(
			fight_target,
			FightDecisionCommitment.MovementMode.CHASE,
			MomAttackMode.NONE,
			melee_reach,
			move_speed
		)
		return

	var distance := _get_target_distance()
	var melee_ready := distance <= melee_reach
	var projectile_reachable := distance >= attack_min_range and distance <= attack_range
	var projectile_ready := (
		distance >= projectile_distance_threshold
		and distance <= attack_range
	)
	var melee_blocker: Node2D
	if melee_ready:
		melee_blocker = _get_attack_blocking_bystander_for_mode(MomAttackMode.MELEE)

	var attack_decision: int = MomAttackMode.NONE
	if melee_ready and melee_blocker == null:
		attack_decision = MomAttackMode.MELEE
	elif (
		melee_dash_enabled
		and not melee_ready
		and melee_dash_cooldown_timer <= 0.0
		and distance < projectile_distance_threshold
		and distance <= attack_range
	):
		attack_decision = MomAttackMode.MELEE_DASH

	var projectile_blocker: Node2D
	if projectile_reachable and attack_decision == MomAttackMode.NONE:
		projectile_blocker = _get_attack_blocking_bystander_for_mode(
			MomAttackMode.PROJECTILE
		)
		if (
			(projectile_ready or (allow_projectile_when_melee_blocked and melee_ready))
			and projectile_blocker == null
		):
			attack_decision = MomAttackMode.PROJECTILE

	var movement_blocked := (
		(melee_ready and melee_blocker != null)
		or (projectile_reachable and projectile_blocker != null)
	)
	var movement_decision := FightDecisionCommitment.MovementMode.CHASE
	if attack_decision != MomAttackMode.NONE:
		movement_decision = FightDecisionCommitment.MovementMode.HOLD
	elif movement_blocked:
		movement_decision = FightDecisionCommitment.MovementMode.CLOSE_FOR_SCREAM
	elif melee_ready or projectile_ready:
		movement_decision = FightDecisionCommitment.MovementMode.HOLD
	var committed_attack_decision := attack_decision
	if committed_attack_decision == MomAttackMode.NONE and movement_blocked:
		committed_attack_decision = MomAttackMode.SCREAM
	combat_decision.commit_decision(
		fight_target,
		movement_decision,
		committed_attack_decision,
		melee_reach,
		move_speed
	)


func _face_fight_target(force: bool = false) -> void:
	var horizontal_distance := _get_target_horizontal_distance()
	var direction_x := combat_decision.commit_facing(
		signf(horizontal_distance),
		horizontal_distance,
		force
	)
	face_x_direction(direction_x)


func _get_direction_to_target() -> float:
	var raw_direction := signf(_get_target_horizontal_distance())
	return combat_decision.get_facing_direction(
		raw_direction if raw_direction != 0.0 else 1.0
	)


func _get_target_horizontal_distance() -> float:
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		return 0.0
	return fight_target.global_position.x - npc.global_position.x


func _victim_is_current_target(victim: Node) -> bool:
	return (
		victim != null
		and is_instance_valid(victim)
		and fight_target != null
		and is_instance_valid(fight_target)
		and victim == fight_target
	)


func _should_ignore_person_bystander(victim: Node) -> bool:
	# Mom can still intentionally hit a Player or NPC, but a Fight swing does not
	# turn another nearby person into an accidental combatant.
	if (
		npc == null
		or not is_instance_valid(npc)
		or not npc.is_in_group("npc")
		or victim == null
		or not is_instance_valid(victim)
		or not (victim.is_in_group("npc") or victim.is_in_group("player"))
	):
		return false
	return (
		fight_target == null
		or not is_instance_valid(fight_target)
		or victim != fight_target
	)


func _get_target_distance() -> float:
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		return INF

	return npc.global_position.distance_to(fight_target.global_position)


func _get_attack_blocking_bystander_for_mode(attack_mode: int) -> Node2D:
	if not avoid_bystanders_before_attack:
		return null
	if npc == null or not npc.is_inside_tree():
		return null
	if fight_target == null or not is_instance_valid(fight_target):
		return null
	if attack_mode == MomAttackMode.MELEE and not _target_is_melee_attack_ready():
		return null
	if attack_mode == MomAttackMode.PROJECTILE and not _target_is_projectile_reachable():
		return null

	var bystander_group := _get_bystander_group_for_target()
	if bystander_group == &"":
		return null

	# The caller needs any blocker, not the nearest one. Build shared geometry
	# once, and reject distant candidates before doing the lane calculation.
	var origin := npc.global_position
	var melee_safe_distance := _get_bystander_melee_safe_distance()
	var shot_vector := Vector2.ZERO
	var shot_length_squared := 0.0
	if attack_mode == MomAttackMode.PROJECTILE:
		if bystander_projectile_lane_width <= 0.0:
			return null
		var aim_position := (
			current_aim_position
			if active_attack_mode == MomAttackMode.PROJECTILE
			else _get_attack_aim_position(fight_target)
		)
		shot_vector = aim_position - origin
		shot_length_squared = shot_vector.length_squared()
		if shot_length_squared <= 0.001:
			return null
	for candidate in npc.get_tree().get_nodes_in_group(bystander_group):
		var candidate_node := candidate as Node2D
		if not _is_valid_bystander(candidate_node):
			continue
		if attack_mode == MomAttackMode.MELEE:
			if origin.distance_squared_to(candidate_node.global_position) <= melee_safe_distance * melee_safe_distance:
				return candidate_node
		elif attack_mode == MomAttackMode.PROJECTILE:
			var offset := candidate_node.global_position - origin
			var progress := offset.dot(shot_vector) / shot_length_squared
			if progress <= 0.0 or progress >= 1.0:
				continue
			if offset.distance_squared_to(shot_vector * progress) <= bystander_projectile_lane_width * bystander_projectile_lane_width:
				return candidate_node

	return null


func _get_bystander_group_for_target() -> StringName:
	if fight_target == null or not is_instance_valid(fight_target):
		return &""
	if fight_target.is_in_group("player"):
		return &"npc"
	if fight_target.is_in_group("npc"):
		return &"player"

	return &""


func _is_valid_bystander(candidate: Node2D) -> bool:
	if candidate == null or not is_instance_valid(candidate):
		return false
	if candidate == npc or candidate == fight_target:
		return false
	if candidate.is_queued_for_deletion():
		return false

	return true


func _get_bystander_melee_safe_distance() -> float:
	var melee_reach := combat_decision.melee_reach
	if melee_reach <= 0.0:
		melee_reach = _get_melee_reach_distance()
	return melee_reach + maxf(bystander_melee_safe_padding, 0.0)


func _target_is_melee_attack_ready() -> bool:
	var melee_reach := combat_decision.melee_reach
	if melee_reach <= 0.0:
		melee_reach = _get_melee_reach_distance()
	return _get_target_distance() <= melee_reach


func _target_is_projectile_reachable() -> bool:
	var distance := _get_target_distance()
	return distance >= attack_min_range and distance <= attack_range


func _move_toward_scream_target() -> void:
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		return

	var close_speed := combat_decision.move_speed * clampf(
		scream_close_speed_multiplier, 0.0, 1.0
	)
	var close_distance := maxf(combat_decision.melee_reach * 0.8, machine.stop_distance)
	move_toward_position(fight_target.global_position, close_speed, close_distance)
	_face_fight_target()


func _move_back_during_melee_followup() -> void:
	chase_destination_active = false
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		stop_horizontal()
		return

	_face_fight_target()
	var away_direction := signf(npc.global_position.x - fight_target.global_position.x)
	if away_direction == 0.0:
		away_direction = -_get_direction_to_target()

	var backstep_speed := combat_decision.move_speed * clampf(
		melee_followup_backstep_speed_multiplier, 0.0, 1.0
	)
	npc.velocity.x = away_direction * backstep_speed


func _tilt_jump_toward_target() -> void:
	chase_destination_active = false
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		stop_horizontal()
		return

	_face_fight_target()
	npc.velocity.x = _get_direction_to_target() * _get_ranged_followup_lunge_speed()


func _continue_ranged_followup_air_lunge(delta: float) -> void:
	ranged_followup_air_lunge_timer = maxf(ranged_followup_air_lunge_timer - delta, 0.0)
	if ranged_followup_air_lunge_timer <= 0.0:
		# Chase decisions are slower now, so end lunge motion explicitly.
		stop_horizontal()
		combat_update_timer = 0.0
		return

	_tilt_jump_toward_target()


func _get_ranged_followup_lunge_speed() -> float:
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		return 0.0

	var lunge_seconds := maxf(ranged_followup_jump_lunge_seconds, 0.001)
	var target_distance := absf(fight_target.global_position.x - npc.global_position.x)
	var desired_speed := (
		target_distance
		* clampf(ranged_followup_jump_target_fraction, 0.0, 1.0)
		/ lunge_seconds
	)
	return minf(desired_speed, maxf(ranged_followup_jump_max_horizontal_speed, 0.0))


func _walk_toward_straight_hit_melee() -> void:
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		stop_horizontal()
		return

	var walk_speed := combat_decision.move_speed * clampf(
		straight_hit_melee_speed_multiplier, 0.0, 1.0
	)
	var stop_distance := maxf(combat_decision.melee_reach * 0.85, machine.stop_distance)
	move_toward_position(fight_target.global_position, walk_speed, stop_distance)
	_face_fight_target()


func _do_scream_attack() -> void:
	if npc == null or not npc.is_inside_tree():
		return

	stop_horizontal()
	_spawn_scream_visual()
	_spawn_scream_move_text()
	for target in _get_scream_targets():
		_apply_scream_flee(target)


func _get_scream_targets() -> Array[Node2D]:
	var targets: Array[Node2D] = []
	if npc == null or not npc.is_inside_tree():
		return targets

	for group_name in [&"npc", &"player"]:
		for candidate in npc.get_tree().get_nodes_in_group(group_name):
			var candidate_node := candidate as Node2D
			if not _is_valid_scream_target(candidate_node):
				continue
			if npc.global_position.distance_to(candidate_node.global_position) > scream_radius:
				continue

			targets.append(candidate_node)

	return targets


func _is_valid_scream_target(candidate: Node2D) -> bool:
	if candidate == null or not is_instance_valid(candidate):
		return false
	if candidate == npc or candidate == fight_target:
		return false
	if candidate.is_queued_for_deletion():
		return false
	if CombatLayers.is_combat_immune_pair(npc, candidate):
		return false
	if not candidate.is_in_group("npc") and not candidate.is_in_group("player"):
		return false

	return true


func _apply_scream_flee(target: Node2D) -> void:
	if target == null or not is_instance_valid(target):
		return
	if CombatLayers.is_combat_immune_pair(npc, target):
		return

	if target.is_in_group("npc"):
		var target_machine := target.get_node_or_null("NpcStateMachine")
		if target_machine != null and target_machine.has_method("request_state"):
			target_machine.call("request_state", &"Flee", npc, "mom_scream", scream_flee_priority)
		return

	if target.has_method("force_flee_from"):
		target.call("force_flee_from", npc, scream_player_flee_seconds, scream_player_flee_speed)
	elif target.has_method("apply_knockback"):
		target.call("apply_knockback", npc.global_position)


func _spawn_scream_visual() -> void:
	if scream_visual_seconds <= 0.0 or scream_radius <= 0.0:
		return

	var ring := Line2D.new()
	ring.name = "MomScreamRadius"
	ring.default_color = scream_visual_color
	ring.width = maxf(scream_visual_width, 1.0)
	ring.closed = true
	ring.z_index = 30
	ring.position = Vector2.ZERO
	var start_scale := clampf(scream_visual_start_scale, 0.0, 1.0)
	ring.scale = Vector2(start_scale, start_scale)

	var point_count := maxi(scream_visual_point_count, 12)
	for point_index in point_count:
		var angle := (TAU * float(point_index)) / float(point_count)
		ring.add_point(Vector2(cos(angle), sin(angle)) * scream_radius)

	npc.add_child(ring)

	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector2(1.08, 1.08), scream_visual_seconds).from(ring.scale)
	tween.parallel().tween_property(ring, "modulate:a", 0.0, scream_visual_seconds)
	tween.tween_callback(ring.queue_free)


func _spawn_scream_move_text() -> void:
	if npc == null or scream_move_text_seconds <= 0.0 or scream_move_text.is_empty():
		return

	var label := Label.new()
	label.name = "MomScreamMoveText"
	label.text = scream_move_text
	label.modulate = scream_move_text_color
	label.z_index = 31
	label.size = Vector2(96.0, 28.0)
	label.position = scream_move_text_offset
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	npc.add_child(label)

	var tween := label.create_tween()
	tween.tween_property(
		label,
		"position",
		scream_move_text_offset + Vector2(0.0, -absf(scream_move_text_rise)),
		scream_move_text_seconds
	)
	tween.parallel().tween_property(label, "modulate:a", 0.0, scream_move_text_seconds)
	tween.tween_callback(label.queue_free)


func _cancel_pending_attack() -> void:
	active_attack_mode = MomAttackMode.NONE
	melee_sequence_active = false
	melee_hit_followup_queued = false
	ranged_followup_air_lunge_timer = 0.0
	melee_dash_direction = 0.0
	attack_windup_timer = 0.0
	attack_cooldown_timer = maxf(attack_cooldown_timer, combat_update_seconds)
	stop_horizontal()
	_set_aim_indicator_visible(false)


func _get_fight_move_speed() -> float:
	var base_speed := maxf(fallback_fight_move_speed, 0.0)
	if machine != null:
		var npc_run_speed := machine.get_effective_run_speed()
		if npc_run_speed > 0.0:
			base_speed = npc_run_speed
	if match_target_move_speed:
		var target_move_speed := _get_float_property(fight_target, &"move_speed", -1.0)
		if target_move_speed > 0.0:
			base_speed = target_move_speed

	return base_speed * clampf(fight_chase_speed_multiplier, 0.1, 2.0)


func _get_float_property(node: Node, property_name: StringName, fallback: float) -> float:
	if node == null or not is_instance_valid(node):
		return fallback

	for property in node.get_property_list():
		if String(property.get("name", "")) == String(property_name):
			return float(node.get(property_name))

	return fallback


func _get_melee_reach_distance() -> float:
	var body_shape := _get_body_collision_shape()
	var hitbox_size := _get_body_hitbox_size(body_shape)
	return (hitbox_size.x * 0.5) + maxf(hitbox_size.x * melee_range_hitbox_multiplier, 1.0)


func _get_body_collision_shape() -> CollisionShape2D:
	if npc == null:
		return null

	var named_shape := npc.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if named_shape != null and not named_shape.disabled:
		return named_shape

	for child in npc.get_children():
		var collision_shape := child as CollisionShape2D
		if collision_shape != null and not collision_shape.disabled:
			return collision_shape

	return null


func _get_body_hitbox_size(body_shape: CollisionShape2D) -> Vector2:
	if body_shape == null or body_shape.shape == null:
		return Vector2(48.0, 64.0)

	var size := Vector2(48.0, 64.0)
	if body_shape.shape is RectangleShape2D:
		size = (body_shape.shape as RectangleShape2D).size
	elif body_shape.shape is CapsuleShape2D:
		var capsule := body_shape.shape as CapsuleShape2D
		size = Vector2(capsule.radius * 2.0, capsule.height)
	elif body_shape.shape is CircleShape2D:
		var diameter := (body_shape.shape as CircleShape2D).radius * 2.0
		size = Vector2(diameter, diameter)

	return Vector2(
		maxf(absf(size.x * body_shape.global_scale.x), 1.0),
		maxf(absf(size.y * body_shape.global_scale.y), 1.0)
	)


func _get_attack_victim(collider: Node) -> Node:
	if collider == null or not is_instance_valid(collider):
		return null

	if collider == npc:
		return null

	if collider is Damage_Area:
		var victim_owner := collider.get_parent()
		if victim_owner == npc:
			return null
		if victim_owner != null and victim_owner.has_method("take_damage"):
			return victim_owner

	if collider.has_method("take_damage"):
		if collider == npc:
			return null
		return collider

	return null
