class_name Slime
extends Monster

enum State {
	IDLE,
	ALERT,
	CHASE,
	DEAD
}

@export_group("Senses")
@export_range(24.0, 1600.0, 1.0, "suffix:px") var alert_radius: float = 520.0
@export_range(24.0, 1600.0, 1.0, "suffix:px") var chase_radius: float = 260.0
@export_range(0.1, 30.0, 0.1, "suffix:s") var focus_refresh_seconds: float = 3.0

@export_group("Decision Timing")
@export_range(0.05, 5.0, 0.05, "suffix:s") var decision_interval_seconds: float = 0.5
@export_range(0.0, 5.0, 0.05, "suffix:s") var state_commit_seconds: float = 0.9
@export_range(0.0, 10.0, 0.1, "suffix:s") var minimum_state_seconds: float = 1.5
@export_range(0.0, 1.0, 0.01) var idle_turn_chance_per_decision: float = 0.12

@export_group("Movement")
@export var gravity: float = 1500.0
@export var idle_ground_speed: float = 5.0
@export var idle_ground_acceleration: float = 180.0
@export var idle_hop_horizontal_speed: float = 90.0
@export var idle_hop_vertical_speed: float = 220.0
@export var idle_hop_interval_seconds: float = 3.4
@export var alert_hop_horizontal_speed: float = 220.0
@export var alert_hop_vertical_speed: float = 380.0
@export var alert_hop_interval_seconds: float = 2.25
@export var chase_hop_horizontal_speed: float = 420.0
@export var chase_hop_vertical_speed: float = 560.0
@export var chase_hop_interval_seconds: float = 1.55

@export_group("Timing")
@export_range(0.0, 1.0, 0.01, "suffix:s") var jump_windup_seconds: float = 0.42
@export_range(0.0, 1.0, 0.01, "suffix:s") var chase_jump_extra_windup_seconds: float = 0.18
@export_range(0.0, 1.0, 0.01, "suffix:s") var landing_recovery_seconds: float = 0.28
@export_range(0.0, 1.0, 0.01) var landing_horizontal_retention: float = 0.08
@export var landing_horizontal_deceleration: float = 1800.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var state_transition_windup_seconds: float = 0.4
@export_range(0.0, 1.0, 0.01) var hop_timing_jitter_ratio: float = 0.3

@export_group("Hurt")
@export_range(0.0, 2.0, 0.01, "suffix:s") var hurt_stagger_seconds: float = 0.3
@export var hurt_stagger_deceleration: float = 900.0

@export_group("Visual Indicator")
@export var idle_color: Color = Color(0.32, 0.82, 0.46, 1.0)
@export var alert_color: Color = Color(0.96, 0.82, 0.22, 1.0)
@export var chase_color: Color = Color(1.0, 0.36, 0.24, 1.0)
@export var windup_color: Color = Color(0.7, 1.0, 0.7, 1.0)
@export var hurt_color: Color = Color(0.95, 0.95, 1.0, 1.0)
@export var dead_color: Color = Color(0.32, 0.36, 0.34, 0.8)

@export_group("Blob Feel")
@export var show_eyes: bool = true:
	set(value):
		show_eyes = value
		_sync_show_eyes_uniform()
@export_range(20.0, 800.0, 1.0) var spring_stiffness: float = 210.0
@export_range(1.0, 60.0, 0.5) var spring_damping: float = 12.0
@export_range(0.0, 0.8, 0.01) var landing_squish_strength: float = 0.34
@export_range(0.0, 0.8, 0.01) var jump_stretch_strength: float = 0.28
@export_range(0.0, 0.6, 0.01) var max_velocity_lean: float = 0.22
@export_range(0.0, 1.5, 0.01) var hurt_wobble_impulse: float = 0.9
@export_range(0.5, 30.0, 0.5) var color_blend_speed: float = 8.0

@export_group("Bounce Physics")
@export var player_bounce_enabled: bool = true
@export_range(120.0, 900.0, 10.0, "suffix:px/s") var player_bounce_speed: float = 380.0
@export_range(0.0, 0.6, 0.01, "suffix:s") var player_bounce_touch_grace_seconds: float = 0.22
## When false (default), landing on the player's head bounces the slime back up
## and off instead of standing on them. Enable for intentional head-perch variants.
@export var allow_head_perch: bool = false
@export_range(120.0, 800.0, 10.0, "suffix:px/s") var head_bounce_up_speed: float = 340.0
@export_range(0.0, 450.0, 10.0, "suffix:px/s") var head_bounce_horizontal_speed: float = 175.0
@export_range(80.0, 500.0, 10.0, "suffix:px/s") var player_rebound_horizontal_speed: float = 200.0
@export_range(60.0, 500.0, 10.0, "suffix:px/s") var player_rebound_up_speed: float = 210.0
@export_range(0.05, 1.0, 0.01, "suffix:s") var player_rebound_cooldown_seconds: float = 0.24

@export_group("Death Cleanup")
@export_range(0.0, 5.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.55
@export_range(0.05, 5.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.7
@export var death_sink_pixels: float = 14.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var body_polygon: Polygon2D = get_node_or_null("BodyVisual/Body") as Polygon2D
@onready var blob_sprite: CanvasItem = get_node_or_null("BodyVisual/BlobSprite") as CanvasItem
@onready var shadow_polygon: Polygon2D = get_node_or_null("BodyVisual/Shadow") as Polygon2D
@onready var animation_player: AnimationPlayer = get_node_or_null("AnimationPlayer") as AnimationPlayer
@onready var state_label: Label = get_node_or_null("StateLabel") as Label

const SLIME_BLOB_SHADER_PATH := "res://shaders/slime_blob.gdshader"
const BLOB_GEL_ALPHA := 0.89

var state: State = State.IDLE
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
var pending_jump_velocity: Vector2 = Vector2.ZERO
var idle_direction: float = 1.0
var airborne_from_jump: bool = false
var rng := RandomNumberGenerator.new()
var death_tween: Tween

var _blob_material: ShaderMaterial
var _squish_y: float = 1.0
var _squish_velocity: float = 0.0
var _target_squish_y: float = 1.0
var _wobble_amplitude: float = 0.0
var _wobble_phase: float = 0.0
var _lean_x: float = 0.0
var _facing_dir: float = 1.0
var _eye_squint: float = 0.0
var _impact_dir: float = 0.0
var _melt_amount: float = 0.0
var _last_airborne_vy: float = 0.0
var _last_floor_y: float = 0.0
var _has_floor_reference: bool = false
var _windup_total_seconds: float = 0.0
var _breath_time: float = 0.0
var _current_blob_color: Color = Color(0.32, 0.82, 0.46, 0.89)
var _target_blob_color: Color = Color(0.32, 0.82, 0.46, 0.89)
var _shadow_base_alpha: float = 0.22
var _airborne_amount: float = 0.0
var _flight_dir: Vector2 = Vector2.RIGHT
var _air_wave_strength: float = 0.0
var _air_wave_phase: float = 0.0
var _player_bounce_grace_timer: float = 0.0
var _player_rebound_cooldown_timer: float = 0.0


func _ready() -> void:
	super._ready()
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.slime"
	add_to_group(&"slime")
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	idle_direction = -1.0 if rng.randf() < 0.5 else 1.0
	_facing_dir = idle_direction
	_last_floor_y = global_position.y
	if shadow_polygon != null:
		_shadow_base_alpha = shadow_polygon.color.a
	_init_blob_material()
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_set_state(State.IDLE, true)
	_current_blob_color = _with_blob_alpha(_get_state_color())
	_target_blob_color = _current_blob_color
	_push_blob_uniforms()
	decision_timer = rng.randf_range(0.0, maxf(decision_interval_seconds, 0.05))
	hop_timer = _jittered_interval(idle_hop_interval_seconds)


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_apply_state_visual()


func _physics_process(delta: float) -> void:
	if dead or state == State.DEAD:
		return

	_player_bounce_grace_timer = maxf(_player_bounce_grace_timer - delta, 0.0)
	_player_rebound_cooldown_timer = maxf(_player_rebound_cooldown_timer - delta, 0.0)

	apply_gravity(delta, gravity)
	var velocity_after_gravity := velocity
	process_touch_damage(delta)
	_process_hurt_stagger(delta)

	if hurt_stagger_timer <= 0.0:
		_refresh_focus_target(delta)
		_process_behavior_decision(delta)
		_process_hop_state(delta)

	if not is_on_floor():
		_last_airborne_vy = maxf(_last_airborne_vy, velocity.y)

	_move_and_slide_with_rope(delta, velocity_after_gravity)
	_update_blob_visuals(delta)


func _move_and_slide_with_rope(
	delta: float,
	velocity_after_gravity: Vector2
) -> void:
	velocity = Rope.finalize_attached_body_velocity(
		self,
		velocity,
		velocity_after_gravity,
		delta
	)
	move_and_slide()
	_handle_player_body_collisions()


func bounce_player_from_cap(player: Node) -> bool:
	if (
		dead
		or not player_bounce_enabled
		or player == null
		or not is_instance_valid(player)
		or not player.has_method("launch_from_trampoline")
	):
		return false

	var bounced := bool(player.call("launch_from_trampoline", player_bounce_speed))
	if bounced:
		_player_bounce_grace_timer = maxf(player_bounce_touch_grace_seconds, 0.0)
		var player_id := player.get_instance_id()
		_touch_damage_cooldowns[player_id] = maxf(
			float(_touch_damage_cooldowns.get(player_id, 0.0)),
			maxf(player_bounce_touch_grace_seconds, 0.15)
		)
		if not is_on_floor():
			velocity.y = maxf(velocity.y, 130.0)
		_trigger_stomped_squish_impulse()
	return bounced


func bump_away_from_player(player: Node) -> void:
	if dead or allow_head_perch:
		return
	_bounce_off_player_head(player)


func _try_touch_damage(hit_node: Node) -> void:
	var target := _resolve_touch_damage_target(hit_node)
	if _is_target_stomp_bouncing_above(target):
		return
	super._try_touch_damage(hit_node)


func _is_target_stomp_bouncing_above(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or not player_bounce_enabled:
		return false
	if not target.is_in_group("player") and not target.has_method("launch_from_trampoline"):
		return false
	if _player_bounce_grace_timer > 0.0:
		return true
	var target_body := target as CharacterBody2D
	if target_body == null:
		return false
	return (
		target_body.velocity.y > 0.0
		and target_body.global_position.y <= global_position.y - 26.0
		and absf(target_body.global_position.x - global_position.x) <= 30.0
	)


func _handle_player_body_collisions() -> void:
	if dead or _player_rebound_cooldown_timer > 0.0:
		return
	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(collision_index)
		var collider := collision.get_collider() as Node
		if collider == null or not is_instance_valid(collider) or not collider.is_in_group("player"):
			continue
		var normal := collision.get_normal()
		if normal.y <= -0.55:
			if not allow_head_perch:
				_bounce_off_player_head(collider)
			return
		if absf(normal.x) >= 0.25 or normal.y >= 0.45:
			_bounce_back_from_player(collider, normal.x)
			return


func _bounce_off_player_head(player: Node) -> void:
	if dead or allow_head_perch or _player_rebound_cooldown_timer > 0.0:
		return
	var away_dir := _resolve_away_direction_from_node(player, 0.0)
	var up_speed := maxf(head_bounce_up_speed, 120.0)
	var horiz_speed := maxf(head_bounce_horizontal_speed, 0.0)
	var rebound := Vector2(away_dir * horiz_speed, -up_speed)
	if avoid_lethal_ledges and not is_jump_landing_safe(rebound, gravity):
		var opposite := Vector2(-away_dir * horiz_speed, -up_speed)
		if is_jump_landing_safe(opposite, gravity):
			rebound = opposite
			away_dir = -away_dir
		else:
			var safe_arc := find_safe_jump_velocity(rebound, gravity, true)
			rebound = safe_arc if safe_arc != Vector2.ZERO else Vector2(0.0, -up_speed)
			if rebound.y > -up_speed * 0.7:
				rebound.y = -up_speed

	velocity = rebound
	airborne_from_jump = true
	_last_airborne_vy = 0.0
	windup_timer = 0.0
	landing_recovery_timer = 0.0
	_player_rebound_cooldown_timer = maxf(player_rebound_cooldown_seconds, 0.12)
	_face_jump_direction(rebound.x)
	_trigger_jump_stretch_impulse()
	_air_wave_strength = maxf(_air_wave_strength, 0.95)
	_flight_dir = velocity.normalized()
	_push_blob_uniforms()


func _bounce_back_from_player(player: Node, preferred_normal_x: float = 0.0) -> void:
	if dead or _player_rebound_cooldown_timer > 0.0:
		return
	var away_dir := _resolve_away_direction_from_node(player, preferred_normal_x)
	var horiz_speed := maxf(player_rebound_horizontal_speed, 60.0)
	var up_speed := maxf(player_rebound_up_speed, 60.0)
	var desired := Vector2(away_dir * horiz_speed, minf(velocity.y, -up_speed))
	var rebound := find_safe_jump_velocity(desired, gravity, true)
	if rebound == Vector2.ZERO:
		rebound = Vector2(0.0, -up_speed * 0.75)

	velocity = rebound
	airborne_from_jump = true
	_last_airborne_vy = 0.0
	windup_timer = 0.0
	landing_recovery_timer = 0.0
	_player_rebound_cooldown_timer = maxf(player_rebound_cooldown_seconds, 0.12)
	_impact_dir = away_dir
	_squish_y = clampf(_squish_y - 0.12, 0.65, 1.25)
	_squish_velocity += 3.2
	_wobble_amplitude = maxf(_wobble_amplitude, 0.68)
	_air_wave_strength = maxf(_air_wave_strength, 0.88)
	if velocity.length_squared() > 1.0:
		_flight_dir = velocity.normalized()
	_push_blob_uniforms()


func _resolve_away_direction_from_node(node: Node, preferred_normal_x: float) -> float:
	if absf(preferred_normal_x) > 0.15:
		return signf(preferred_normal_x)
	var node_2d := node as Node2D
	if node_2d != null and is_instance_valid(node_2d):
		var dx := global_position.x - node_2d.global_position.x
		if absf(dx) > 2.0:
			return signf(dx)
	var body := node as CharacterBody2D
	if body != null and is_instance_valid(body) and absf(body.velocity.x) > 8.0:
		return -signf(body.velocity.x)
	return -idle_direction if not is_zero_approx(idle_direction) else 1.0


func _refresh_focus_target(delta: float) -> void:
	focus_refresh_timer = maxf(focus_refresh_timer - delta, 0.0)
	if focus_target != null and not _target_is_within_alert_space(focus_target):
		focus_target = null
		focus_refresh_timer = 0.0

	# A missed scan owns the same cooldown so idle slimes do not query groups every frame.
	if focus_refresh_timer > 0.0:
		return

	focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
	focus_target = get_closest_target(alert_radius)


func _process_behavior_decision(delta: float) -> void:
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


func _process_hop_state(delta: float) -> void:
	if state_transition_timer > 0.0:
		state_transition_timer = maxf(state_transition_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, idle_ground_acceleration * delta)
		_apply_visual_squish(1.08, 0.92, _get_state_color().lerp(windup_color, 0.35))
		return

	if not is_on_floor() or velocity.y < -10.0:
		airborne_from_jump = true
		_last_airborne_vy = maxf(_last_airborne_vy, velocity.y)
		_restore_visual_shape()
		return

	_last_floor_y = global_position.y
	_has_floor_reference = true

	if airborne_from_jump:
		airborne_from_jump = false
		_trigger_landing_squish_impulse(_last_airborne_vy)
		_last_airborne_vy = 0.0
		velocity.x *= clampf(landing_horizontal_retention, 0.0, 1.0)
		landing_recovery_timer = maxf(landing_recovery_seconds, 0.0)
		_play_state_animation(&"land")

	if landing_recovery_timer > 0.0:
		landing_recovery_timer = maxf(landing_recovery_timer - delta, 0.0)
		if absf(velocity.x) > 1.0 and not has_safe_floor_ahead(signf(velocity.x), 8.0):
			velocity.x = 0.0
		else:
			velocity.x = move_toward(velocity.x, 0.0, landing_horizontal_deceleration * delta)
		_apply_visual_squish(1.06, 0.95, _get_state_color())
		return

	if windup_timer > 0.0:
		windup_timer = maxf(windup_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, idle_ground_acceleration * delta)
		var windup_progress := 1.0 - (windup_timer / maxf(_windup_total_seconds, 0.05))
		windup_progress = clampf(windup_progress, 0.0, 1.0)
		var target_y := lerpf(0.94, 0.72, windup_progress)
		var target_x := _volume_preserving_x(target_y)
		_apply_visual_squish(target_x, target_y, _get_state_color().lerp(windup_color, 0.45 + 0.55 * windup_progress))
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

	if is_on_wall() or not has_safe_floor_ahead(idle_direction):
		idle_direction *= -1.0
		if not has_safe_floor_ahead(idle_direction):
			velocity.x = move_toward(velocity.x, 0.0, idle_ground_acceleration * delta)
			_restore_visual_shape()
			return

	velocity.x = move_toward(
		velocity.x,
		idle_ground_speed * idle_direction,
		idle_ground_acceleration * delta
	)
	_restore_visual_shape()


func _start_jump_windup() -> void:
	pending_jump_velocity = _get_jump_velocity_for_state()
	windup_timer = _get_windup_seconds_for_state()
	_windup_total_seconds = maxf(windup_timer, 0.05)
	velocity.x = 0.0
	_play_state_animation(&"windup")


func _release_pending_jump() -> void:
	var safe_jump := find_safe_jump_velocity(pending_jump_velocity, gravity, true)
	if safe_jump == Vector2.ZERO:
		hop_timer = _jittered_interval(_get_hop_interval_for_state())
		_restore_visual_shape()
		return
	velocity = safe_jump
	airborne_from_jump = true
	_last_airborne_vy = 0.0
	hop_timer = _jittered_interval(_get_hop_interval_for_state())
	_face_jump_direction(safe_jump.x)
	_trigger_jump_stretch_impulse()
	_restore_visual_shape()
	_play_state_animation(_get_jump_animation_name_for_state())


func _get_jump_velocity_for_state() -> Vector2:
	var direction := _get_target_direction()
	match state:
		State.ALERT:
			return find_safe_jump_velocity(
				Vector2(alert_hop_horizontal_speed * direction, -alert_hop_vertical_speed),
				gravity,
				true
			)
		State.CHASE:
			return find_safe_jump_velocity(
				Vector2(chase_hop_horizontal_speed * direction, -chase_hop_vertical_speed),
				gravity,
				true
			)
		_:
			if is_on_wall() or not has_safe_floor_ahead(idle_direction) or rng.randf() < 0.2:
				idle_direction *= -1.0
			var forward_hop := Vector2(idle_hop_horizontal_speed * idle_direction, -idle_hop_vertical_speed)
			if is_jump_landing_safe(forward_hop, gravity):
				return forward_hop
			idle_direction *= -1.0
			var reverse_hop := Vector2(idle_hop_horizontal_speed * idle_direction, -idle_hop_vertical_speed)
			return find_safe_jump_velocity(reverse_hop, gravity, true)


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
	_trigger_hurt_impulse(damage_source_position)
	_play_state_animation(&"hurt")


func _on_died() -> void:
	_set_state(State.DEAD, true)
	_apply_visual_squish(1.25, 0.45, dead_color)
	_eye_squint = 1.0
	_wobble_amplitude = maxf(_wobble_amplitude, 0.55)
	_squish_velocity -= 4.5
	_push_blob_uniforms()
	_play_state_animation(&"dead")
	set_physics_process(false)
	_start_death_cleanup()


func _on_touch_damage_dealt(target: Node2D) -> void:
	if target != null and is_instance_valid(target):
		focus_target = target
		focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
		if target.is_in_group("player") and _player_rebound_cooldown_timer <= 0.0:
			if not allow_head_perch and global_position.y <= target.global_position.y - 36.0:
				_bounce_off_player_head(target)
			elif not is_on_floor() or (target.global_position.x - global_position.x) * velocity.x > 10.0:
				_bounce_back_from_player(target, signf(global_position.x - target.global_position.x))


func _start_death_cleanup() -> void:
	if death_tween != null and death_tween.is_valid():
		death_tween.kill()

	if not is_inside_tree():
		queue_free()
		return

	var melt_delay := maxf(death_fade_delay_seconds, 0.0)
	var fade_secs := maxf(death_fade_seconds, 0.05)
	death_tween = create_tween()
	if _blob_material != null:
		var melt_lead := maxf(melt_delay, 0.12)
		death_tween.tween_method(
			Callable(self, "_set_death_melt_progress"),
			_melt_amount,
			0.78,
			melt_lead
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		death_tween.tween_method(
			Callable(self, "_set_death_melt_progress"),
			0.78,
			1.0,
			fade_secs
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		death_tween.parallel().tween_property(
			self,
			"modulate",
			Color(modulate.r, modulate.g, modulate.b, 0.0),
			fade_secs
		)
	else:
		death_tween.tween_interval(melt_delay)
		death_tween.tween_property(self, "modulate", Color(modulate.r, modulate.g, modulate.b, 0.0), fade_secs)
		death_tween.parallel().tween_property(self, "position:y", position.y + death_sink_pixels, fade_secs)
		if body_visual != null:
			death_tween.parallel().tween_property(body_visual, "scale", Vector2(1.35, 0.18), fade_secs)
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
		state_label.visible = not CleanModeSystem.is_clean_active(self)
		state_label.text = _get_state_name()


func _restore_visual_shape() -> void:
	_apply_visual_squish(1.0, 1.0, _get_state_color())


func _apply_visual_squish(scale_x: float, scale_y: float, color: Color) -> void:
	_target_squish_y = clampf(scale_y, 0.55, 1.45)
	_target_blob_color = _with_blob_alpha(color)
	if _blob_material == null:
		if body_visual != null:
			body_visual.scale = Vector2(scale_x, scale_y)
	elif body_visual != null and body_visual.scale != Vector2.ONE:
		body_visual.scale = Vector2.ONE
	if body_polygon != null:
		body_polygon.color = color


func _init_blob_material() -> void:
	if blob_sprite == null:
		return
	var existing_mat := blob_sprite.material as ShaderMaterial
	if existing_mat != null:
		_blob_material = existing_mat.duplicate() as ShaderMaterial
	else:
		var shader := ResourceLoader.load(SLIME_BLOB_SHADER_PATH, "Shader") as Shader
		if shader == null:
			return
		_blob_material = ShaderMaterial.new()
		_blob_material.shader = shader
	_blob_material.resource_local_to_scene = true
	blob_sprite.material = _blob_material
	_blob_material.set_shader_parameter(&"time_offset", rng.randf_range(0.0, 60.0))
	_sync_show_eyes_uniform()


func _sync_show_eyes_uniform() -> void:
	if _blob_material != null:
		_blob_material.set_shader_parameter(&"show_eyes", show_eyes)


func _with_blob_alpha(color: Color) -> Color:
	return Color(color.r, color.g, color.b, minf(color.a, BLOB_GEL_ALPHA))


func _derive_outline_color(fill_color: Color) -> Color:
	return Color(
		clampf(fill_color.r * 0.24, 0.02, 0.35),
		clampf(fill_color.g * 0.26, 0.02, 0.35),
		clampf(fill_color.b * 0.32 + 0.03, 0.03, 0.40),
		1.0
	)


func _volume_preserving_x(scale_y: float) -> float:
	return clampf(1.0 / pow(maxf(scale_y, 0.35), 0.75), 0.68, 1.45)


func _trigger_jump_stretch_impulse() -> void:
	var stretch := maxf(jump_stretch_strength, 0.0)
	_squish_y = maxf(_squish_y, 1.0 + stretch * 0.45)
	_squish_velocity += stretch * 14.0
	_wobble_amplitude = maxf(_wobble_amplitude, clampf(0.36 + stretch * 0.65, 0.0, 1.2))
	_air_wave_strength = maxf(_air_wave_strength, 0.92 if state == State.CHASE else 0.72)
	if velocity.length_squared() > 1.0:
		_flight_dir = velocity.normalized()
	_impact_dir = 0.0
	_push_blob_uniforms()


func _trigger_stomped_squish_impulse() -> void:
	_squish_y = minf(_squish_y, 0.66)
	_squish_velocity -= 5.8
	_wobble_amplitude = maxf(_wobble_amplitude, 0.85)
	_air_wave_strength = maxf(_air_wave_strength, 0.78)
	_eye_squint = maxf(_eye_squint, 0.85)
	_impact_dir = 0.0
	_push_blob_uniforms()


func _trigger_landing_squish_impulse(pre_landing_vy: float) -> void:
	var ref_vy := maxf(chase_hop_vertical_speed, 180.0)
	var impact_ratio := clampf(pre_landing_vy / ref_vy, 0.35, 1.35)
	var splat := maxf(landing_squish_strength, 0.0) * impact_ratio
	_squish_y = minf(_squish_y, clampf(1.0 - splat * 0.70, 0.56, 0.94))
	_squish_velocity -= splat * 15.0
	_wobble_amplitude = maxf(_wobble_amplitude, clampf(0.28 + splat * 1.15, 0.0, 1.2))
	_impact_dir = 0.0
	_push_blob_uniforms()


func _trigger_hurt_impulse(damage_source_position: Vector2) -> void:
	var away_dir := signf(global_position.x - damage_source_position.x)
	if is_zero_approx(away_dir):
		away_dir = -_facing_dir if not is_zero_approx(_facing_dir) else -1.0
	_impact_dir = clampf(away_dir, -1.0, 1.0)
	_squish_y = clampf(_squish_y - 0.16, 0.60, 1.25)
	_squish_velocity -= 3.8
	_lean_x = clampf(
		_lean_x + _impact_dir * max_velocity_lean * 0.95,
		-maxf(max_velocity_lean, 0.1) * 1.35,
		maxf(max_velocity_lean, 0.1) * 1.35
	)
	_wobble_amplitude = maxf(_wobble_amplitude, clampf(hurt_wobble_impulse, 0.0, 1.4))
	_eye_squint = 1.0
	_target_blob_color = _with_blob_alpha(hurt_color)
	_current_blob_color = _current_blob_color.lerp(_target_blob_color, 0.65)
	_push_blob_uniforms()


func _set_death_melt_progress(value: float) -> void:
	_melt_amount = clampf(value, 0.0, 1.0)
	_airborne_amount = lerpf(_airborne_amount, 0.0, 0.35)
	_air_wave_strength = lerpf(_air_wave_strength, 0.0, 0.35)
	_wobble_amplitude = lerpf(_wobble_amplitude, 0.0, 0.15)
	_lean_x = lerpf(_lean_x, 0.0, 0.2)
	_squish_y = lerpf(_squish_y, 1.0, 0.15)
	_current_blob_color = _current_blob_color.lerp(_with_blob_alpha(dead_color), 0.22)
	if shadow_polygon != null:
		shadow_polygon.scale = Vector2(lerpf(1.0, 1.32, _melt_amount), lerpf(1.0, 0.72, _melt_amount))
		shadow_polygon.color.a = _shadow_base_alpha * (1.0 - _melt_amount * 0.45)
	_push_blob_uniforms()


func _update_blob_visuals(delta: float) -> void:
	if _blob_material == null:
		return

	var safe_dt := clampf(delta, 0.0, 0.05)
	_breath_time += safe_dt

	var grounded := is_on_floor() and velocity.y >= -10.0
	var effective_target_y := _target_squish_y
	var target_squint := 0.0
	var desired_lean := 0.0
	var target_air_wave := 0.0

	if hurt_stagger_timer > 0.0:
		target_squint = 0.92
		target_air_wave = 0.55
		desired_lean = clampf(
			velocity.x / maxf(chase_hop_horizontal_speed, 120.0),
			-1.0,
			1.0
		) * max_velocity_lean
	elif not grounded:
		var vy_ratio := clampf(absf(velocity.y) / maxf(chase_hop_vertical_speed, 180.0), 0.0, 1.0)
		var speed_ratio := clampf(velocity.length() / maxf(chase_hop_vertical_speed, 220.0), 0.0, 1.0)
		# Keep the mid-air silhouette rounder and more circular with passing ((CCc jelly waves.
		if absf(velocity.y) < 85.0:
			effective_target_y = 0.99
		else:
			effective_target_y = 1.0 + vy_ratio * jump_stretch_strength * 0.52
		desired_lean = clampf(
			velocity.x / maxf(chase_hop_horizontal_speed, 120.0),
			-1.0,
			1.0
		) * max_velocity_lean
		target_squint = 0.18 if state == State.CHASE else 0.0
		target_air_wave = clampf(
			(0.68 if state == State.CHASE else 0.48) + speed_ratio * 0.35,
			0.0,
			1.0
		)
	elif windup_timer > 0.0:
		var windup_p := clampf(1.0 - (windup_timer / maxf(_windup_total_seconds, 0.05)), 0.0, 1.0)
		target_squint = lerpf(0.25, 0.65, windup_p)
		_wobble_amplitude = maxf(_wobble_amplitude, lerpf(0.05, 0.22, windup_p))
		_wobble_phase += safe_dt * 12.0
		target_air_wave = lerpf(0.12, 0.36, windup_p) if state == State.CHASE else 0.0
	else:
		# Gentle idle breathing when settled on the floor.
		var breath := sin(_breath_time * 3.1) * 0.035
		effective_target_y = clampf(effective_target_y + breath, 0.55, 1.45)
		desired_lean = clampf(
			velocity.x / maxf(chase_hop_horizontal_speed, 120.0),
			-1.0,
			1.0
		) * max_velocity_lean * 0.65
		if state == State.CHASE:
			target_squint = 0.22

	# Smooth morph into circular airborne blob while jumping/attacking in air,
	# snapping cleanly back to flat-bottomed dome when grounded.
	if grounded:
		_airborne_amount = move_toward(_airborne_amount, 0.0, safe_dt * 16.0)
	else:
		_airborne_amount = move_toward(_airborne_amount, 1.0, safe_dt * 11.0)

	# Track flight/lunge direction so ((CCc ripples flow opposite motion.
	if velocity.length_squared() > 900.0:
		var target_dir := velocity.normalized()
		_flight_dir = _flight_dir.lerp(target_dir, clampf(safe_dt * 14.0, 0.0, 1.0))
		if _flight_dir.length_squared() > 0.0001:
			_flight_dir = _flight_dir.normalized()
	else:
		var idle_vec := Vector2(_facing_dir if absf(_facing_dir) > 0.05 else idle_direction, 0.0).normalized()
		_flight_dir = _flight_dir.lerp(idle_vec, clampf(safe_dt * 6.0, 0.0, 1.0)).normalized()

	var wave_rate := 8.0 if target_air_wave >= _air_wave_strength else 4.2
	_air_wave_strength = move_toward(_air_wave_strength, target_air_wave, safe_dt * wave_rate)
	_air_wave_phase += safe_dt * (12.0 + 10.0 * _air_wave_strength)

	# 2nd-order spring-damper integration (2 substeps for rock-solid stability).
	var sub_dt := safe_dt * 0.5
	for _i in range(2):
		var accel := (effective_target_y - _squish_y) * spring_stiffness - _squish_velocity * spring_damping
		_squish_velocity += accel * sub_dt
		_squish_y = clampf(_squish_y + _squish_velocity * sub_dt, 0.48, 1.52)

	# Wobble ripple decay & phase advance.
	_wobble_phase += safe_dt * 17.5
	_wobble_amplitude = maxf(_wobble_amplitude - safe_dt * 1.9, 0.0)
	if _wobble_amplitude <= 0.01:
		_impact_dir = move_toward(_impact_dir, 0.0, safe_dt * 4.0)

	# Smooth horizontal lean, facing direction, squint, and color blending.
	_lean_x = lerpf(_lean_x, desired_lean, clampf(safe_dt * 12.0, 0.0, 1.0))

	var desired_facing := idle_direction
	if focus_target != null and is_instance_valid(focus_target):
		var dx := focus_target.global_position.x - global_position.x
		if absf(dx) > 4.0:
			desired_facing = signf(dx)
	elif absf(velocity.x) > 12.0:
		desired_facing = signf(velocity.x)
	_facing_dir = move_toward(_facing_dir, clampf(desired_facing, -1.0, 1.0), safe_dt * 6.5)

	_eye_squint = move_toward(_eye_squint, target_squint, safe_dt * 7.5)
	_current_blob_color = _current_blob_color.lerp(
		_target_blob_color,
		clampf(safe_dt * color_blend_speed, 0.0, 1.0)
	)

	_update_shadow_visual(grounded)
	_push_blob_uniforms()


func _update_shadow_visual(grounded: bool) -> void:
	if shadow_polygon == null:
		return
	var sx := _volume_preserving_x(_squish_y)
	if grounded:
		shadow_polygon.scale = Vector2(clampf(sx, 0.72, 1.38), 1.0)
		shadow_polygon.color.a = _shadow_base_alpha
	else:
		var air_height := maxf(_last_floor_y - global_position.y, 0.0) if _has_floor_reference else 32.0
		var air_t := clampf(air_height / 140.0, 0.0, 1.0)
		shadow_polygon.scale = Vector2(
			clampf(sx * lerpf(0.92, 0.52, air_t), 0.42, 1.2),
			lerpf(0.95, 0.58, air_t)
		)
		shadow_polygon.color.a = _shadow_base_alpha * lerpf(0.85, 0.32, air_t)


func _push_blob_uniforms() -> void:
	if _blob_material == null:
		return
	var sx := _volume_preserving_x(_squish_y)
	_blob_material.set_shader_parameter(&"squash_stretch", Vector2(sx, _squish_y))
	_blob_material.set_shader_parameter(&"lean_x", _lean_x)
	_blob_material.set_shader_parameter(&"wobble_amplitude", _wobble_amplitude)
	_blob_material.set_shader_parameter(&"wobble_phase", _wobble_phase)
	_blob_material.set_shader_parameter(&"impact_dir", _impact_dir)
	_blob_material.set_shader_parameter(&"melt_amount", _melt_amount)
	_blob_material.set_shader_parameter(&"airborne_amount", _airborne_amount)
	_blob_material.set_shader_parameter(&"flight_dir", _flight_dir)
	_blob_material.set_shader_parameter(&"air_wave_strength", _air_wave_strength)
	_blob_material.set_shader_parameter(&"air_wave_phase", _air_wave_phase)
	_blob_material.set_shader_parameter(&"facing_dir", _facing_dir)
	_blob_material.set_shader_parameter(&"eye_squint", _eye_squint)
	_blob_material.set_shader_parameter(&"base_color", _current_blob_color)
	_blob_material.set_shader_parameter(&"outline_color", _derive_outline_color(_current_blob_color))
	_blob_material.set_shader_parameter(&"show_eyes", show_eyes)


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
