class_name Sporeling
extends Monster

## Night-blooming mushroom monster. Closes in with cautious hops and fights with
## two readable patterns: a jumping cap slam with a landing shockwave, and a
## mid-range spore puff that sprays a fan of slow projectiles. The long landing
## recovery after a slam and the fatigue after a puff are the punish windows.

enum State {
	IDLE,
	ALERT,
	CHASE,
	DEAD
}

enum Attack {
	NONE,
	SLAM,
	PUFF
}

enum AttackPhase {
	NONE,
	WINDUP,
	ACTIVE,
	CHARGE,
	RECOVER
}

@export_group("Senses")
@export_range(24.0, 1600.0, 1.0, "suffix:px") var alert_radius: float = 500.0
@export_range(24.0, 1600.0, 1.0, "suffix:px") var chase_radius: float = 300.0
@export_range(0.1, 30.0, 0.1, "suffix:s") var focus_refresh_seconds: float = 3.0

@export_group("Decision Timing")
@export_range(0.05, 5.0, 0.05, "suffix:s") var decision_interval_seconds: float = 0.45
@export_range(0.0, 5.0, 0.05, "suffix:s") var state_commit_seconds: float = 0.8
@export_range(0.0, 10.0, 0.1, "suffix:s") var minimum_state_seconds: float = 1.4
@export_range(0.0, 1.0, 0.01) var idle_turn_chance_per_decision: float = 0.1

@export_group("Movement")
@export var gravity: float = 1500.0
@export var idle_ground_speed: float = 6.0
@export var idle_ground_acceleration: float = 180.0
@export var idle_hop_horizontal_speed: float = 80.0
@export var idle_hop_vertical_speed: float = 200.0
@export var idle_hop_interval_seconds: float = 3.8
@export var alert_hop_horizontal_speed: float = 160.0
@export var alert_hop_vertical_speed: float = 320.0
@export var alert_hop_interval_seconds: float = 2.6
@export var chase_hop_horizontal_speed: float = 360.0
@export var chase_hop_vertical_speed: float = 480.0
@export var chase_hop_interval_seconds: float = 1.7

@export_group("Cap Slam")
@export_range(24.0, 400.0, 1.0, "suffix:px") var slam_trigger_distance: float = 105.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var slam_windup_seconds: float = 0.4
@export var slam_leap_minimum_horizontal_speed: float = 120.0
@export var slam_leap_maximum_horizontal_speed: float = 420.0
@export var slam_leap_vertical_speed: float = 440.0
@export_range(24.0, 400.0, 1.0, "suffix:px") var slam_shockwave_radius: float = 95.0
@export var slam_shockwave_damage: float = 1.5
@export var slam_shockwave_knockout_damage: float = 18.0
## After landing, the sporeling contracts toward the ground for this long as a
## warning before the shockwave bursts outward. Scales with size.
@export_range(0.05, 2.0, 0.05, "suffix:s") var slam_charge_seconds: float = 0.6
@export_range(0.05, 2.0, 0.05, "suffix:s") var slam_recovery_seconds: float = 0.55
## How long the burst wave takes to sweep out to the damage limit ring.
@export_range(0.05, 3.0, 0.05, "suffix:s") var slam_shockwave_visual_seconds: float = 0.7
@export_range(0.5, 10.0, 0.1, "suffix:s") var slam_cooldown_seconds: float = 2.4

@export_group("Spore Puff")
@export_range(24.0, 800.0, 1.0, "suffix:px") var puff_minimum_distance: float = 130.0
@export_range(24.0, 800.0, 1.0, "suffix:px") var puff_maximum_distance: float = 380.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var puff_windup_seconds: float = 0.44
@export_range(0.05, 2.0, 0.05, "suffix:s") var puff_recovery_seconds: float = 0.5
@export_range(0.5, 10.0, 0.1, "suffix:s") var puff_cooldown_seconds: float = 3.4
@export_range(1, 7, 1) var puff_projectile_count: int = 3
@export_range(0.0, 60.0, 1.0, "suffix:deg") var puff_fan_degrees: float = 26.0
@export var puff_projectile_scene: PackedScene = preload("res://scenes/monsters/spore_projectile.tscn")
@export var puff_projectile_speed: float = 280.0

@export_group("Timing")
@export_range(0.0, 1.0, 0.01, "suffix:s") var jump_windup_seconds: float = 0.34
@export_range(0.0, 1.0, 0.01, "suffix:s") var chase_jump_extra_windup_seconds: float = 0.12
@export_range(0.0, 1.0, 0.01, "suffix:s") var landing_recovery_seconds: float = 0.26
@export_range(0.0, 1.0, 0.01) var landing_horizontal_retention: float = 0.08
@export var landing_horizontal_deceleration: float = 1800.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var state_transition_windup_seconds: float = 0.35
@export_range(0.0, 1.0, 0.01) var hop_timing_jitter_ratio: float = 0.3

@export_group("Size")
@export var randomize_size: bool = true
@export_range(0.5, 3.0, 0.05) var minimum_size_scale: float = 1.0
@export_range(0.5, 3.0, 0.05) var maximum_size_scale: float = 3.0
## Final applied scale. 1.0 is the authored monster; HP grows with its square
## (2x size = 4x HP, 3x size = 9x HP) and kill XP grows linearly.
@export_range(0.5, 3.0, 0.05) var size_scale: float = 1.0

@export_group("Hurt")
@export_range(0.0, 2.0, 0.01, "suffix:s") var hurt_stagger_seconds: float = 0.3
@export var hurt_stagger_deceleration: float = 900.0

@export_group("Visual Indicator")
@export var idle_color: Color = Color(0.66, 0.34, 0.25, 1.0)
@export var alert_color: Color = Color(0.94, 0.75, 0.25, 1.0)
@export var chase_color: Color = Color(0.88, 0.3, 0.2, 1.0)
@export var windup_color: Color = Color(0.96, 0.9, 0.75, 1.0)
@export var hurt_color: Color = Color(0.98, 0.98, 1.0, 1.0)
@export var dead_color: Color = Color(0.4, 0.36, 0.3, 0.8)

@export_group("Death Cleanup")
@export_range(0.0, 5.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.55
@export_range(0.05, 5.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.7
@export var death_sink_pixels: float = 14.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var cap_group: Node2D = get_node_or_null("BodyVisual/CapGroup") as Node2D
@onready var cap_polygon: Polygon2D = get_node_or_null("BodyVisual/CapGroup/Cap") as Polygon2D
@onready var shockwave_ring: Polygon2D = get_node_or_null("ShockwaveRing") as Polygon2D
@onready var shockwave_range_ring: Line2D = get_node_or_null("ShockwaveRangeRing") as Line2D
@onready var animation_player: AnimationPlayer = get_node_or_null("AnimationPlayer") as AnimationPlayer
@onready var state_label: Label = get_node_or_null("StateLabel") as Label
@onready var touch_damage_shape: CollisionShape2D = get_node_or_null("TouchDamageArea/CollisionShape2D") as CollisionShape2D
@onready var damage_area_shape: CollisionShape2D = get_node_or_null("Damage_Area/CollisionShape2D") as CollisionShape2D

var _cap_group_rest_position: Vector2 = Vector2.ZERO

var state: State = State.IDLE
var attack: Attack = Attack.NONE
var attack_phase: AttackPhase = AttackPhase.NONE
var focus_target: Node2D
var focus_refresh_timer: float = 0.0
var decision_timer: float = 0.0
var state_elapsed_seconds: float = 0.0
var pending_state: State = State.IDLE
var pending_state_timer: float = 0.0
var has_pending_state: bool = false
var hop_timer: float = 0.0
var windup_timer: float = 0.0
var landing_recovery_timer: float = 0.0
var state_transition_timer: float = 0.0
var hurt_stagger_timer: float = 0.0
var slam_cooldown_timer: float = 0.0
var puff_cooldown_timer: float = 0.0
var attack_phase_timer: float = 0.0
var pending_jump_velocity: Vector2 = Vector2.ZERO
var idle_direction: float = 1.0
var airborne_from_jump: bool = false
var airborne_from_slam: bool = false
var rng := RandomNumberGenerator.new()
var death_tween: Tween
var shockwave_tween: Tween


func _ready() -> void:
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	if randomize_size:
		size_scale = rng.randf_range(minimum_size_scale, maximum_size_scale)
	size_scale = clampf(size_scale, 0.5, 3.0)
	# Monster._ready() seeds hp from max_hp, so the size-scaled pool is applied first.
	max_hp = maxf(max_hp, 1.0) * _get_hp_multiplier()
	super._ready()
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.sporeling"
	add_to_group(&"sporeling")
	idle_direction = -1.0 if rng.randf() < 0.5 else 1.0
	_set_state(State.IDLE, true)
	decision_timer = rng.randf_range(0.0, maxf(decision_interval_seconds, 0.05))
	hop_timer = _jittered_interval(idle_hop_interval_seconds)
	if shockwave_ring != null:
		shockwave_ring.visible = false
	if cap_group != null:
		_cap_group_rest_position = cap_group.position
	_apply_size()


func _get_hp_multiplier() -> float:
	return size_scale * size_scale


func _get_progression_xp_scale() -> float:
	return size_scale


func _apply_size() -> void:
	var s := size_scale
	# The scene's shape sub-resources are shared between every instantiated
	# sporeling, so scaling them in place would silently resize (and ground-
	# misalign) all the others. Each monster gets its own shape instances.
	var capsule := CapsuleShape2D.new()
	capsule.radius = 18.0 * s
	capsule.height = 40.0 * s
	if body_collision != null:
		body_collision.shape = capsule
		body_collision.position = Vector2(0.0, -20.0 * s)
	if damage_area_shape != null:
		damage_area_shape.shape = capsule
	if damage_area != null:
		damage_area.position = Vector2(0.0, -20.0 * s)
	if touch_damage_shape != null:
		var circle := CircleShape2D.new()
		circle.radius = 30.0 * s
		touch_damage_shape.shape = circle
	if touch_damage_area != null:
		touch_damage_area.position = Vector2(0.0, -20.0 * s)
	if rope_attach_point != null:
		rope_attach_point.position = Vector2(0.0, -20.0 * s)
	if hp_bar != null:
		hp_bar.offset_left = -26.0 * s
		hp_bar.offset_right = 26.0 * s
		hp_bar.offset_top = -58.0 * s
		hp_bar.offset_bottom = -52.0 * s
	# A bigger mushroom reaches further with its lunge, but the slam must stay
	# reachable from the chase state or it would never fire.
	slam_trigger_distance = minf(slam_trigger_distance * s, chase_radius * 0.95)
	slam_shockwave_radius = slam_shockwave_radius * s
	# Bigger mushroom, slower and louder slam: every slam beat scales with size.
	slam_windup_seconds = slam_windup_seconds * s
	slam_charge_seconds = slam_charge_seconds * s
	slam_shockwave_visual_seconds = slam_shockwave_visual_seconds * s
	if shockwave_range_ring != null:
		shockwave_range_ring.points = _circle_points(slam_shockwave_radius, 48)
	# Damage grows linearly with size (runs once, from the authored values).
	touch_damage = touch_damage * s
	touch_knockout_damage = touch_knockout_damage * s
	slam_shockwave_damage = slam_shockwave_damage * s
	slam_shockwave_knockout_damage = slam_shockwave_knockout_damage * s


func _circle_points(radius: float, point_count: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in point_count:
		points.append(Vector2.RIGHT.rotated(TAU * float(index) / float(point_count)) * radius)
	return points


func _physics_process(delta: float) -> void:
	if dead or state == State.DEAD:
		return

	apply_gravity(delta, gravity)
	var velocity_after_gravity := velocity
	process_touch_damage(delta)
	_process_hurt_stagger(delta)
	slam_cooldown_timer = maxf(slam_cooldown_timer - delta, 0.0)
	puff_cooldown_timer = maxf(puff_cooldown_timer - delta, 0.0)

	if hurt_stagger_timer <= 0.0:
		_refresh_focus_target(delta)
		_process_behavior_decision(delta)
		_process_attack(delta)
		if attack == Attack.NONE:
			_process_hop_state(delta)

	_move_and_slide_with_rope(delta, velocity_after_gravity)


func _move_and_slide_with_rope(delta: float, velocity_after_gravity: Vector2) -> void:
	velocity = Rope.finalize_attached_body_velocity(
		self,
		velocity,
		velocity_after_gravity,
		delta
	)
	move_and_slide()


func _refresh_focus_target(delta: float) -> void:
	focus_refresh_timer = maxf(focus_refresh_timer - delta, 0.0)
	if focus_target != null and not _target_is_within_alert_space(focus_target):
		focus_target = null
		focus_refresh_timer = 0.0

	# A missed scan owns the same cooldown so idle sporelings do not query groups every frame.
	if focus_refresh_timer > 0.0:
		return

	focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
	focus_target = get_closest_target(alert_radius)


func _process_behavior_decision(delta: float) -> void:
	if attack != Attack.NONE:
		return

	state_elapsed_seconds += delta
	decision_timer = maxf(decision_timer - delta, 0.0)
	if has_pending_state:
		pending_state_timer = maxf(pending_state_timer - delta, 0.0)
	if decision_timer > 0.0:
		return

	decision_timer = maxf(decision_interval_seconds, 0.05)
	var desired_state := _get_desired_state_from_proximity()
	if desired_state == state:
		_clear_pending_state()
		_maybe_change_idle_direction()
		return

	if not has_pending_state or pending_state != desired_state:
		pending_state = desired_state
		pending_state_timer = maxf(state_commit_seconds, 0.0)
		has_pending_state = true
		return

	if pending_state_timer > 0.0 or state_elapsed_seconds < minimum_state_seconds:
		return

	_set_state(desired_state)


func _get_desired_state_from_proximity() -> State:
	if focus_target == null or not is_valid_target(focus_target):
		return State.IDLE

	var distance := global_position.distance_to(focus_target.global_position)
	if distance <= chase_radius:
		return State.CHASE
	if distance <= alert_radius:
		return State.ALERT
	return State.IDLE


func _clear_pending_state() -> void:
	has_pending_state = false
	pending_state = state
	pending_state_timer = 0.0


func _maybe_change_idle_direction() -> void:
	if state != State.IDLE:
		return
	if rng.randf() < clampf(idle_turn_chance_per_decision, 0.0, 1.0):
		idle_direction *= -1.0


# Attacks ---------------------------------------------------------------------
# The sporeling fights from CHASE with a cap slam (close) and from ALERT or
# CHASE with a spore puff (mid range). Windups squash and pale the cap so the
# player can read them, and both attacks end in a slow recovery the player can
# punish.

func _process_attack(delta: float) -> void:
	match attack_phase:
		AttackPhase.WINDUP:
			attack_phase_timer = maxf(attack_phase_timer - delta, 0.0)
			velocity.x = move_toward(velocity.x, 0.0, idle_ground_acceleration * delta)
			if attack == Attack.SLAM:
				_apply_visual_squish(1.16, 0.8, windup_color)
				if cap_group != null:
					cap_group.position.y = _cap_group_rest_position.y + 3.0
			else:
				_apply_visual_squish(0.86, 1.16, windup_color)
			if attack_phase_timer <= 0.0:
				_release_attack()
			return
		AttackPhase.ACTIVE:
			if attack == Attack.SLAM:
				_process_slam_active(delta)
			else:
				_process_puff_recovery(delta)
			return
		AttackPhase.CHARGE:
			_process_slam_charge(delta)
			return
		AttackPhase.RECOVER:
			attack_phase_timer = maxf(attack_phase_timer - delta, 0.0)
			velocity.x = move_toward(velocity.x, 0.0, landing_horizontal_deceleration * delta)
			_apply_visual_squish(1.1, 0.9, _get_state_color())
			if attack_phase_timer <= 0.0:
				_finish_attack()
			return
		_:
			pass

	if state != State.CHASE and state != State.ALERT:
		return
	if not is_on_floor():
		return

	var distance := _get_focus_distance()
	if distance < 0.0:
		return

	if state == State.CHASE and distance <= slam_trigger_distance and slam_cooldown_timer <= 0.0:
		_start_attack(Attack.SLAM)
	elif (
		distance >= puff_minimum_distance
		and distance <= puff_maximum_distance
		and puff_cooldown_timer <= 0.0
	):
		_start_attack(Attack.PUFF)


func _get_focus_distance() -> float:
	if focus_target == null or not is_instance_valid(focus_target):
		return -1.0
	return global_position.distance_to(focus_target.global_position)


func _start_attack(chosen_attack: Attack) -> void:
	attack = chosen_attack
	attack_phase = AttackPhase.WINDUP
	attack_phase_timer = (
		slam_windup_seconds if chosen_attack == Attack.SLAM else puff_windup_seconds
	)
	windup_timer = 0.0
	velocity.x = 0.0
	_play_state_animation(&"windup")


func _release_attack() -> void:
	if attack == Attack.SLAM:
		var direction := _get_target_direction()
		velocity = Vector2(_get_slam_leap_horizontal_speed(direction), -slam_leap_vertical_speed)
		airborne_from_slam = true
		attack_phase = AttackPhase.ACTIVE
		_apply_visual_squish(0.85, 1.18, windup_color)
		_play_state_animation(&"slam_leap")
	else:
		_fire_spore_fan()
		attack_phase = AttackPhase.RECOVER
		attack_phase_timer = maxf(puff_recovery_seconds, 0.0)
		puff_cooldown_timer = _jittered_interval(puff_cooldown_seconds)
		_apply_visual_squish(1.14, 0.86, _get_state_color())
		_play_state_animation(&"spore_puff")


func _get_slam_leap_horizontal_speed(direction: float) -> float:
	# Leap so the landing lands on where the target stands now: moving out of
	# the way mid-leap is the player's dodge. clamped so tiny and huge gaps
	# still read as a committed pounce.
	var horizontal_speed := slam_leap_maximum_horizontal_speed
	if focus_target != null and is_instance_valid(focus_target) and gravity > 0.0:
		var gap := absf(focus_target.global_position.x - global_position.x)
		var airtime := (2.0 * slam_leap_vertical_speed) / gravity
		horizontal_speed = clampf(gap / airtime, slam_leap_minimum_horizontal_speed, slam_leap_maximum_horizontal_speed)
	return horizontal_speed * direction


func _process_slam_active(delta: float) -> void:
	if not is_on_floor():
		_apply_visual_squish(0.85, 1.18, windup_color)
		return

	# Landing does NOT burst immediately: the sporeling contracts toward the
	# ground for the charge duration as a warning, then bursts outward.
	airborne_from_slam = false
	velocity.x *= clampf(landing_horizontal_retention, 0.0, 1.0)
	attack_phase = AttackPhase.CHARGE
	attack_phase_timer = maxf(slam_charge_seconds, 0.05)
	_play_state_animation(&"slam_land")


func _process_slam_charge(delta: float) -> void:
	attack_phase_timer = maxf(attack_phase_timer - delta, 0.0)
	velocity.x = move_toward(velocity.x, 0.0, landing_horizontal_deceleration * delta)
	var charge_duration := maxf(slam_charge_seconds, 0.05)
	var charge_ratio := clampf(1.0 - attack_phase_timer / charge_duration, 0.0, 1.0)
	# Coiling down toward the grounded base, paler the closer it gets to bursting.
	_apply_visual_squish(
		lerpf(1.0, 0.78, charge_ratio),
		lerpf(1.0, 0.52, charge_ratio),
		_get_state_color().lerp(windup_color, charge_ratio)
	)
	if cap_group != null:
		cap_group.position.y = _cap_group_rest_position.y + 7.0 * charge_ratio
	if shockwave_range_ring != null:
		# The damage limit ring fades in while it charges: everything inside
		# the line when it bursts gets hit.
		shockwave_range_ring.visible = true
		shockwave_range_ring.modulate.a = charge_ratio * 0.85
	if attack_phase_timer <= 0.0:
		_burst_shockwave()


func _burst_shockwave() -> void:
	_apply_shockwave_damage()
	_play_shockwave_visual()
	slam_cooldown_timer = _jittered_interval(slam_cooldown_seconds)
	attack_phase = AttackPhase.RECOVER
	attack_phase_timer = maxf(slam_recovery_seconds, 0.0)
	_apply_visual_squish(1.28, 1.08, _get_state_color())
	_play_state_animation(&"slam_land")


func _process_puff_recovery(_delta: float) -> void:
	# The ACTIVE puff phase is instantaneous; recover handles the fatigue window.
	attack_phase = AttackPhase.RECOVER


func _finish_attack() -> void:
	attack = Attack.NONE
	attack_phase = AttackPhase.NONE
	attack_phase_timer = 0.0
	if cap_group != null:
		cap_group.position = _cap_group_rest_position
	_restore_visual_shape()


func _cancel_windup() -> void:
	attack = Attack.NONE
	attack_phase = AttackPhase.NONE
	attack_phase_timer = 0.0
	airborne_from_slam = false
	if cap_group != null:
		cap_group.position = _cap_group_rest_position
	if shockwave_tween != null and shockwave_tween.is_valid():
		shockwave_tween.kill()
	if shockwave_ring != null:
		shockwave_ring.visible = false
	if shockwave_range_ring != null:
		shockwave_range_ring.visible = false
	_restore_visual_shape()


func _fire_spore_fan() -> void:
	if focus_target == null or not is_instance_valid(focus_target):
		return
	if puff_projectile_scene == null:
		return

	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target.has_method("get_attack_aim_position") else focus_target.global_position
	var muzzle := global_position + Vector2(0.0, -14.0)
	# Aim a little above the target's origin (its feet) and never steeply down,
	# so spores fly level across the yard instead of ploughing into the ground
	# just short of the player.
	aim += Vector2(0.0, -16.0)
	aim.y = minf(aim.y, muzzle.y + 6.0)
	var base_angle: float = (aim - muzzle).angle()
	var half_fan := deg_to_rad(maxf(puff_fan_degrees, 0.0)) * 0.5
	var projectile_total := maxi(puff_projectile_count, 1)
	for index in projectile_total:
		var spread := 0.0
		if projectile_total > 1:
			spread = -half_fan + (2.0 * half_fan) * float(index) / float(projectile_total - 1)
		var projectile := puff_projectile_scene.instantiate() as SporeProjectile
		if projectile == null:
			continue
		projectile.damage = projectile.damage * size_scale
		projectile.knockout_damage = projectile.knockout_damage * size_scale
		var parent := _get_projectile_parent()
		parent.add_child(projectile)
		projectile.global_position = muzzle
		projectile.launch(Vector2.RIGHT.rotated(base_angle + spread) * puff_projectile_speed, self)


func _get_projectile_parent() -> Node:
	if get_tree() != null and get_tree().current_scene != null:
		return get_tree().current_scene
	return get_parent()


func _apply_shockwave_damage() -> void:
	if not is_inside_tree():
		return
	var radius_squared := slam_shockwave_radius * slam_shockwave_radius
	for group_name in target_groups:
		for candidate in get_tree().get_nodes_in_group(String(group_name)):
			var candidate_node := candidate as Node2D
			if not _is_valid_combat_target(candidate_node):
				continue
			if global_position.distance_squared_to(candidate_node.global_position) > radius_squared:
				continue
			candidate_node.call(
				"take_damage",
				slam_shockwave_damage,
				global_position,
				self,
				slam_shockwave_knockout_damage
			)


func _play_shockwave_visual() -> void:
	if shockwave_tween != null and shockwave_tween.is_valid():
		shockwave_tween.kill()
	var wave_seconds := maxf(slam_shockwave_visual_seconds, 0.05)
	shockwave_tween = create_tween()
	if shockwave_ring != null:
		# The wave disc sweeps slowly from the sporeling out to the limit ring.
		shockwave_ring.visible = true
		shockwave_ring.scale = Vector2.ONE * 0.25
		shockwave_ring.modulate = Color(0.96, 0.9, 0.75, 0.5)
		shockwave_tween.tween_property(shockwave_ring, "scale", Vector2.ONE * (slam_shockwave_radius / 24.0), wave_seconds)
		shockwave_tween.parallel().tween_property(shockwave_ring, "modulate", Color(0.96, 0.9, 0.75, 0.0), wave_seconds)
	if shockwave_range_ring != null:
		# The limit line flashes at burst, then fades as the wave reaches it.
		shockwave_range_ring.visible = true
		shockwave_range_ring.modulate.a = 1.0
		shockwave_tween.parallel().tween_property(shockwave_range_ring, "modulate:a", 0.0, wave_seconds)
	shockwave_tween.tween_callback(_hide_shockwave_visuals)


func _hide_shockwave_visuals() -> void:
	if shockwave_ring != null:
		shockwave_ring.visible = false
	if shockwave_range_ring != null:
		shockwave_range_ring.visible = false


# Hop movement ----------------------------------------------------------------

func _process_hop_state(delta: float) -> void:
	if state_transition_timer > 0.0:
		state_transition_timer = maxf(state_transition_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, idle_ground_acceleration * delta)
		_apply_visual_squish(1.08, 0.92, _get_state_color().lerp(windup_color, 0.35))
		return

	if not is_on_floor():
		airborne_from_jump = true
		_restore_visual_shape()
		return

	if airborne_from_jump:
		airborne_from_jump = false
		velocity.x *= clampf(landing_horizontal_retention, 0.0, 1.0)
		landing_recovery_timer = maxf(landing_recovery_seconds, 0.0)
		_play_state_animation(&"land")

	if landing_recovery_timer > 0.0:
		landing_recovery_timer = maxf(landing_recovery_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, landing_horizontal_deceleration * delta)
		_apply_visual_squish(1.1, 0.88, _get_state_color())
		return

	if windup_timer > 0.0:
		windup_timer = maxf(windup_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, idle_ground_acceleration * delta)
		_apply_visual_squish(1.16, 0.82, windup_color)
		if windup_timer <= 0.0:
			_release_pending_jump()
		return

	hop_timer = maxf(hop_timer - delta, 0.0)
	if hop_timer <= 0.0:
		_start_jump_windup()
		return

	_process_ground_idle(delta)


func _process_ground_idle(delta: float) -> void:
	if state != State.IDLE:
		velocity.x = move_toward(velocity.x, 0.0, idle_ground_acceleration * delta)
		_restore_visual_shape()
		return

	if is_on_wall():
		idle_direction *= -1.0

	velocity.x = move_toward(
		velocity.x,
		idle_ground_speed * idle_direction,
		idle_ground_acceleration * delta
	)
	_restore_visual_shape()


func _start_jump_windup() -> void:
	pending_jump_velocity = _get_jump_velocity_for_state()
	windup_timer = _get_windup_seconds_for_state()
	velocity.x = 0.0
	_play_state_animation(&"windup")


func _release_pending_jump() -> void:
	velocity = pending_jump_velocity
	airborne_from_jump = true
	hop_timer = _jittered_interval(_get_hop_interval_for_state())
	_face_jump_direction(pending_jump_velocity.x)
	_restore_visual_shape()
	_play_state_animation(_get_jump_animation_name_for_state())


func _get_jump_velocity_for_state() -> Vector2:
	var direction := _get_target_direction()
	match state:
		State.ALERT:
			return Vector2(alert_hop_horizontal_speed * direction, -alert_hop_vertical_speed)
		State.CHASE:
			return Vector2(chase_hop_horizontal_speed * direction, -chase_hop_vertical_speed)
		_:
			if is_on_wall() or rng.randf() < 0.2:
				idle_direction *= -1.0
			return Vector2(idle_hop_horizontal_speed * idle_direction, -idle_hop_vertical_speed)


func _get_target_direction() -> float:
	if focus_target == null or not is_instance_valid(focus_target):
		return idle_direction

	var direction := signf(focus_target.global_position.x - global_position.x)
	if is_zero_approx(direction):
		return idle_direction

	idle_direction = direction
	return direction


func _get_hop_interval_for_state() -> float:
	match state:
		State.ALERT:
			return alert_hop_interval_seconds
		State.CHASE:
			return chase_hop_interval_seconds
		_:
			return idle_hop_interval_seconds


func _get_windup_seconds_for_state() -> float:
	var windup := jump_windup_seconds
	if state == State.CHASE:
		windup += chase_jump_extra_windup_seconds

	return maxf(windup, 0.0)


func _jittered_interval(base_seconds: float) -> float:
	var safe_base := maxf(base_seconds, 0.05)
	var jitter := safe_base * clampf(hop_timing_jitter_ratio, 0.0, 1.0)
	return rng.randf_range(safe_base - jitter, safe_base + jitter)


func _set_state(new_state: State, force: bool = false) -> void:
	if not force and state == new_state:
		return

	state = new_state
	state_elapsed_seconds = 0.0
	_clear_pending_state()
	if state != State.DEAD:
		state_transition_timer = maxf(state_transition_windup_seconds, 0.0)
		hop_timer = minf(hop_timer, _jittered_interval(_get_hop_interval_for_state()))

	_apply_state_visual()
	_play_state_animation(_get_state_animation_name())


func _target_is_within_alert_space(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not is_valid_target(target):
		return false

	return global_position.distance_to(target.global_position) <= alert_radius


func _process_hurt_stagger(delta: float) -> void:
	if hurt_stagger_timer <= 0.0:
		return

	hurt_stagger_timer = maxf(hurt_stagger_timer - delta, 0.0)
	velocity.x = move_toward(velocity.x, 0.0, hurt_stagger_deceleration * delta)
	_apply_visual_squish(0.92, 1.06, hurt_color)

	if hurt_stagger_timer <= 0.0:
		_restore_visual_shape()


func _on_damaged(
	_damage_taken: float,
	damage_source_position: Vector2,
	_damage_source: Node,
	_knockout_damage: float
) -> void:
	hurt_stagger_timer = maxf(hurt_stagger_seconds, 0.0)
	apply_knockback_from(damage_source_position)
	if attack_phase == AttackPhase.WINDUP or attack_phase == AttackPhase.CHARGE:
		# Getting hit mid-telegraph - or mid-charge before the burst - cancels
		# the attack; the shared cooldowns keep the sporeling from immediately
		# re-winding the same pattern.
		_cancel_windup()
		slam_cooldown_timer = maxf(slam_cooldown_timer, 0.6)
		puff_cooldown_timer = maxf(puff_cooldown_timer, 0.6)
	_play_state_animation(&"hurt")


func _on_died() -> void:
	_cancel_windup()
	_set_state(State.DEAD, true)
	_apply_visual_squish(1.3, 0.4, dead_color)
	_play_state_animation(&"dead")
	set_physics_process(false)
	_start_death_cleanup()


func _on_touch_damage_dealt(target: Node2D) -> void:
	if target != null and is_instance_valid(target):
		focus_target = target
		focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)


func _start_death_cleanup() -> void:
	if death_tween != null and death_tween.is_valid():
		death_tween.kill()

	if not is_inside_tree():
		queue_free()
		return

	death_tween = create_tween()
	death_tween.tween_interval(maxf(death_fade_delay_seconds, 0.0))
	death_tween.tween_property(self, "modulate", Color(modulate.r, modulate.g, modulate.b, 0.0), maxf(death_fade_seconds, 0.05))
	death_tween.parallel().tween_property(self, "position:y", position.y + death_sink_pixels, maxf(death_fade_seconds, 0.05))
	if body_visual != null:
		death_tween.parallel().tween_property(body_visual, "scale", Vector2(1.35, 0.18) * size_scale, maxf(death_fade_seconds, 0.05))
	death_tween.tween_callback(Callable(self, "queue_free"))


func _face_jump_direction(direction_x: float) -> void:
	if is_zero_approx(direction_x):
		return

	idle_direction = signf(direction_x)


func _get_state_color() -> Color:
	match state:
		State.ALERT:
			return alert_color
		State.CHASE:
			return chase_color
		State.DEAD:
			return dead_color
		_:
			return idle_color


func _apply_state_visual() -> void:
	_restore_visual_shape()
	if state_label != null:
		state_label.text = _get_state_name()


func _restore_visual_shape() -> void:
	_apply_visual_squish(1.0, 1.0, _get_state_color())


func _apply_visual_squish(scale_x: float, scale_y: float, color: Color) -> void:
	if body_visual != null:
		# The visual pivots at the ground origin, so scaling contracts the body
		# downward toward its base instead of lifting it off the floor.
		body_visual.scale = Vector2(scale_x, scale_y) * size_scale
	if cap_polygon != null:
		cap_polygon.color = color


func _get_state_name() -> String:
	match state:
		State.ALERT:
			return "alert"
		State.CHASE:
			return "chase"
		State.DEAD:
			return "dead"
		_:
			return "idle"


func _get_state_animation_name() -> StringName:
	match state:
		State.ALERT:
			return &"alert"
		State.CHASE:
			return &"chase"
		State.DEAD:
			return &"dead"
		_:
			return &"idle"


func _get_jump_animation_name_for_state() -> StringName:
	return &"big_hop" if state == State.CHASE else &"small_hop"


func _play_state_animation(animation_name: StringName) -> void:
	if animation_player == null or animation_name == &"":
		return
	if not animation_player.has_animation(animation_name):
		return
	if animation_player.current_animation == animation_name:
		return

	animation_player.play(animation_name)
