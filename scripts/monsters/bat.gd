class_name Bat
extends Monster

## Terraria-inspired flying cave bat with continuous inertial flight, rhythmic
## wingbeat bobbing, subtle boids flocking with sibling bats, fluid dive-lunge
## & rebound arcs (no rigid midair freezes), wall/ceiling bouncing, nocturnal
## under-platform roosting, Hidden stealth respect, and rope attachability.

const DamageFlash := preload("res://scripts/visual/character_damage_flash.gd")
const SHADOW_FRAMES: SpriteFrames = preload("res://images/sprites/monsters/bat_shadow_frames.tres")
const DUSK_FRAMES: SpriteFrames = preload("res://images/sprites/monsters/bat_dusk_frames.tres")

enum Variant {
	SHADOW,
	DUSK,
}

enum State {
	ROOST,
	PATROL,
	CHASE,
	SWOOP,
	HURT,
	DEAD,
}

@export_group("Appearance")
@export var variant: Variant = Variant.SHADOW:
	set = set_variant
@export var start_roosted: bool = false
## When true, world-placed bats roost under platforms at night and stay
## completely hidden/inactive during daytime hours.
@export var nocturnal_only: bool = false
@export var damage_flash_peak_color: Color = Color(1.0, 0.96, 0.92, 1.0)
@export var damage_flash_fade_color: Color = Color(1.0, 0.24, 0.16, 1.0)
@export_range(0.01, 0.5, 0.01, "suffix:s") var damage_flash_peak_seconds: float = 0.06
@export_range(0.01, 0.8, 0.01, "suffix:s") var damage_flash_fade_seconds: float = 0.18

@export_group("Senses")
@export_range(32.0, 1200.0, 1.0, "suffix:px") var detection_radius: float = 310.0
@export_range(48.0, 1600.0, 1.0, "suffix:px") var aggro_leash_radius: float = 520.0
@export_range(0.05, 5.0, 0.05, "suffix:s") var focus_refresh_seconds: float = 0.25

@export_group("Roost & Patrol")
@export var roost_drop_speed: float = 125.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var roost_wake_drop_seconds: float = 0.14
@export_range(0.0, 3.0, 0.05, "suffix:s") var roost_return_delay_seconds: float = 0.55
@export_range(4.0, 64.0, 1.0, "suffix:px") var roost_return_tolerance: float = 16.0
@export var patrol_wander_radius: float = 105.0
@export var patrol_speed: float = 95.0
@export var patrol_steering_accel: float = 210.0

@export_group("Terraria Flight & Attack")
@export var chase_speed: float = 158.0
@export var chase_steering_accel: float = 340.0
@export var swoop_lunge_speed: float = 248.0
@export var swoop_steering_accel: float = 520.0
@export_range(48.0, 320.0, 1.0, "suffix:px") var swoop_engage_radius: float = 155.0
@export_range(0.15, 2.0, 0.05, "suffix:s") var swoop_max_duration: float = 0.65
@export_range(0.15, 2.0, 0.05, "suffix:s") var rebound_duration_seconds: float = 0.58
@export var rebound_speed: float = 185.0
@export var flap_bob_amplitude: float = 34.0
@export var flap_bob_frequency: float = 7.2
@export_range(0.2, 1.0, 0.05) var wall_bounce_retention: float = 0.72
@export var chirp_sound_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var chirp_volume: float = 0.1

@export_group("Flocking")
@export_range(24.0, 320.0, 1.0, "suffix:px") var flock_neighbor_radius: float = 155.0
@export_range(16.0, 120.0, 1.0, "suffix:px") var flock_separation_radius: float = 50.0
@export var flock_separation_weight: float = 165.0
@export var flock_alignment_weight: float = 0.28
@export var flock_cohesion_weight: float = 32.0

@export_group("Hurt")
@export_range(0.0, 2.0, 0.01, "suffix:s") var hurt_stagger_seconds: float = 0.22
@export var hurt_air_drag: float = 420.0

@export_group("Death Cleanup")
@export_range(0.0, 3.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.05
@export_range(0.05, 3.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.34
@export var death_sink_pixels: float = 28.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var bat_sprite: AnimatedSprite2D = get_node_or_null("BodyVisual/BatSprite") as AnimatedSprite2D

var state: State = State.PATROL
var focus_target: Node2D
var focus_refresh_timer: float = 0.0
var home_anchor: Vector2 = Vector2.ZERO
var _home_anchor_initialized: bool = false
var _returning_to_roost: bool = false
var _roost_return_delay_timer: float = 0.0
var _daytime_dormant: bool = false
var _saved_collision_layer: int = 4
var _saved_collision_mask: int = 161

var wing_phase: float = 0.0
var _bob_freq_jitter: float = 1.0
var _wander_angle: float = 0.0
var _wander_turn_timer: float = 0.0
var state_elapsed_seconds: float = 0.0
var roost_wake_timer: float = 0.0
var rebound_timer: float = 0.0
var _rebound_dir: Vector2 = Vector2(0.7, -0.7)
var swoop_elapsed: float = 0.0
var _swoop_dir: Vector2 = Vector2.LEFT
var hurt_stagger_timer: float = 0.0
var facing_x: float = -1.0

var rng := RandomNumberGenerator.new()
var death_tween: Tween
var chirp_audio_player: AudioStreamPlayer2D
var _damage_flash := DamageFlash.new()


func _ready() -> void:
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_saved_collision_layer = collision_layer
	_saved_collision_mask = collision_mask
	super._ready()
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.bat"
	add_to_group(&"bat")
	_setup_chirp_audio()
	_apply_variant_visuals()
	wing_phase = rng.randf_range(0.0, TAU)
	_bob_freq_jitter = rng.randf_range(0.88, 1.14)
	_wander_angle = rng.randf_range(0.0, TAU)
	_wander_turn_timer = rng.randf_range(0.5, 1.6)
	facing_x = -1.0 if rng.randf() < 0.5 else 1.0
	if start_roosted:
		_set_state(State.ROOST, true)
	else:
		_set_state(State.PATROL, true)
	_sync_nocturnal_availability(true)


func _exit_tree() -> void:
	_damage_flash.stop()
	if death_tween != null and death_tween.is_valid():
		death_tween.kill()


func set_variant(new_variant: Variant) -> void:
	variant = new_variant
	_apply_variant_visuals()


func set_home_anchor(anchor_position: Vector2) -> void:
	home_anchor = anchor_position
	_home_anchor_initialized = true


func get_active_frames() -> SpriteFrames:
	return DUSK_FRAMES if variant == Variant.DUSK else SHADOW_FRAMES


func is_daytime_dormant() -> bool:
	return _daytime_dormant


func _physics_process(delta: float) -> void:
	if not _home_anchor_initialized:
		home_anchor = global_position
		_home_anchor_initialized = true

	if dead or state == State.DEAD:
		return

	if nocturnal_only:
		_sync_nocturnal_availability(false)
		if _daytime_dormant:
			return

	state_elapsed_seconds += delta
	wing_phase += delta * flap_bob_frequency * _bob_freq_jitter
	rebound_timer = maxf(rebound_timer - delta, 0.0)
	_tick_touch_damage_cooldowns(delta)

	_refresh_focus_target(delta)
	var velocity_before_ai := velocity

	match state:
		State.ROOST:
			_process_roost()
		State.PATROL:
			_process_patrol(delta)
		State.CHASE:
			_process_chase(delta)
		State.SWOOP:
			_process_swoop(delta)
		State.HURT:
			_process_hurt(delta)

	# Active flying bats deal contact damage (roosted, hurt, and dead bats do not).
	if state != State.ROOST and state != State.HURT and state != State.DEAD:
		_scan_contact_damage()

	_update_sprite_facing()
	velocity = Rope.finalize_attached_body_velocity(
		self,
		velocity,
		velocity_before_ai,
		delta
	)
	var pre_slide_velocity := velocity
	move_and_slide()
	_handle_wall_bounce(pre_slide_velocity)


func _handle_wall_bounce(pre_slide_velocity: Vector2) -> void:
	if state == State.ROOST or state == State.DEAD or get_slide_collision_count() <= 0:
		return
	var col := get_slide_collision(0)
	if col == null:
		return
	var normal := col.get_normal()
	if normal.length_squared() < 0.01:
		return
	# Terraria-style soft bounce off walls, floors, and ceilings so bats never snag.
	var reflected := pre_slide_velocity.bounce(normal) * wall_bounce_retention
	if reflected.length() < 55.0:
		reflected = normal * 65.0
	velocity = reflected
	if state == State.PATROL:
		_wander_angle = velocity.angle()
	elif state == State.SWOOP:
		_start_rebound(normal)


func _refresh_focus_target(delta: float) -> void:
	if focus_target != null:
		if (
			not is_instance_valid(focus_target)
			or not is_valid_target(focus_target)
			or global_position.distance_to(focus_target.global_position) > aggro_leash_radius
		):
			focus_target = null
			focus_refresh_timer = 0.0
			if state == State.CHASE or state == State.SWOOP:
				_lose_aggro()
			return

	focus_refresh_timer = maxf(focus_refresh_timer - delta, 0.0)
	if focus_refresh_timer > 0.0:
		return

	focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
	var scan_radius := aggro_leash_radius if focus_target != null else detection_radius
	var closest := get_closest_target(scan_radius)
	if closest != null:
		focus_target = closest
	elif focus_target != null:
		focus_target = null
		if state == State.CHASE or state == State.SWOOP:
			_lose_aggro()


func _lose_aggro() -> void:
	focus_target = null
	rebound_timer = 0.0
	_returning_to_roost = start_roosted
	_roost_return_delay_timer = maxf(roost_return_delay_seconds, 0.0)
	if state != State.HURT and state != State.DEAD and state != State.ROOST:
		_set_state(State.PATROL)


func _process_roost() -> void:
	velocity = Vector2.ZERO
	if focus_target != null and is_valid_target(focus_target):
		if global_position.distance_to(focus_target.global_position) <= detection_radius:
			_wake_from_roost()


func _wake_from_roost() -> void:
	_returning_to_roost = false
	roost_wake_timer = maxf(roost_wake_drop_seconds, 0.0)
	var side := _direction_toward_target(focus_target) if focus_target != null else facing_x
	velocity = Vector2(side * 45.0, roost_drop_speed)
	_play_chirp()
	_set_state(State.CHASE, true)


func _process_patrol(delta: float) -> void:
	if focus_target != null and is_valid_target(focus_target):
		if global_position.distance_to(focus_target.global_position) <= detection_radius:
			_returning_to_roost = false
			_set_state(State.CHASE)
			return

	if _returning_to_roost:
		if _roost_return_delay_timer > 0.0:
			_roost_return_delay_timer = maxf(_roost_return_delay_timer - delta, 0.0)
		else:
			var to_home := home_anchor - global_position
			if to_home.length() <= roost_return_tolerance:
				global_position = home_anchor
				velocity = Vector2.ZERO
				_returning_to_roost = false
				_set_state(State.ROOST)
				return
			var return_vel := to_home.normalized() * patrol_speed
			velocity = velocity.move_toward(return_vel, patrol_steering_accel * delta)
			if absf(velocity.x) > 5.0:
				facing_x = signf(velocity.x)
			return

	# Loose organic wander around home_anchor + gentle flocking with nearby bats.
	_wander_turn_timer -= delta
	if _wander_turn_timer <= 0.0:
		_wander_turn_timer = rng.randf_range(0.45, 1.35)
		_wander_angle += rng.randf_range(-1.1, 1.1)

	var desired_vel := Vector2.from_angle(_wander_angle) * patrol_speed
	desired_vel.y *= 0.55
	desired_vel.y += sin(wing_phase) * (flap_bob_amplitude * 0.65)

	var offset_from_home := home_anchor - global_position
	var home_dist := offset_from_home.length()
	if home_dist > patrol_wander_radius:
		var pull := clampf((home_dist - patrol_wander_radius) / 80.0, 0.25, 1.4)
		desired_vel += offset_from_home.normalized() * (patrol_speed * pull)

	desired_vel += _compute_flock_steering(true)
	if desired_vel.length() > patrol_speed * 1.25:
		desired_vel = desired_vel.normalized() * (patrol_speed * 1.25)

	velocity = velocity.move_toward(desired_vel, patrol_steering_accel * delta)
	if absf(velocity.x) > 6.0:
		facing_x = signf(velocity.x)


func _process_chase(delta: float) -> void:
	if focus_target == null or not is_valid_target(focus_target):
		_lose_aggro()
		return

	if roost_wake_timer > 0.0:
		roost_wake_timer = maxf(roost_wake_timer - delta, 0.0)
		velocity.y = move_toward(velocity.y, 0.0, chase_steering_accel * delta)
		facing_x = _direction_toward_target(focus_target)
		return

	var target_pos := _get_target_aim_position(focus_target)
	var flock_steer := _compute_flock_steering(false)

	# Post-attack / pass-through upward bank arc (fluid Terraria bat rebound).
	if rebound_timer > 0.0:
		var bank_vel := _rebound_dir * rebound_speed
		bank_vel.y += sin(wing_phase * 1.25) * (flap_bob_amplitude * 0.5)
		bank_vel += flock_steer
		velocity = velocity.move_toward(bank_vel, chase_steering_accel * 1.25 * delta)
		if absf(velocity.x) > 8.0:
			facing_x = signf(velocity.x)
		return

	var to_target := target_pos - global_position
	var dist := to_target.length()

	# Smoothly transition into a fluid Terraria dive-lunge once close enough (no midair freeze).
	if dist <= swoop_engage_radius and dist > 20.0:
		_start_swoop(target_pos)
		return

	# Continuous inertial pursuit with natural flapping bob and gentle upward bias
	# so the bat curves down at the player instead of scraping the floor.
	var approach_point := target_pos + Vector2(0.0, -24.0)
	var desired_dir := (approach_point - global_position).normalized()
	var desired_vel := desired_dir * chase_speed
	desired_vel.y += sin(wing_phase) * flap_bob_amplitude
	desired_vel += flock_steer
	if desired_vel.length() > chase_speed * 1.2:
		desired_vel = desired_vel.normalized() * (chase_speed * 1.2)

	velocity = velocity.move_toward(desired_vel, chase_steering_accel * delta)
	if absf(velocity.x) > 8.0:
		facing_x = signf(velocity.x)
	else:
		facing_x = _direction_toward_target(focus_target)


func _start_swoop(target_pos: Vector2) -> void:
	swoop_elapsed = 0.0
	var to_target := target_pos - global_position
	_swoop_dir = to_target.normalized() if to_target.length_squared() > 1.0 else Vector2(facing_x, 0.2).normalized()
	if absf(_swoop_dir.x) > 0.05:
		facing_x = signf(_swoop_dir.x)
	_play_chirp()
	_set_state(State.SWOOP, true)


func _process_swoop(delta: float) -> void:
	if focus_target == null or not is_valid_target(focus_target):
		_lose_aggro()
		return

	swoop_elapsed += delta
	var target_pos := _get_target_aim_position(focus_target)
	var to_target := target_pos - global_position
	var dist := to_target.length()

	# Keep light homing during the first half of the lunge, then carry momentum
	# smoothly past the player so dodging feels crisp and fair.
	if swoop_elapsed < swoop_max_duration * 0.55 and dist > 16.0:
		_swoop_dir = _swoop_dir.lerp(to_target.normalized(), clampf(delta * 5.2, 0.0, 1.0)).normalized()

	var desired_vel := _swoop_dir * swoop_lunge_speed
	desired_vel += _compute_flock_steering(false) * 0.55
	velocity = velocity.move_toward(desired_vel, swoop_steering_accel * delta)
	if absf(velocity.x) > 8.0:
		facing_x = signf(velocity.x)

	# If the bat passed cleanly through/past the player or timed out, bank smoothly upward.
	var passed_target := swoop_elapsed > 0.22 and to_target.dot(_swoop_dir) < -18.0
	if swoop_elapsed >= swoop_max_duration or passed_target:
		var exit_x := facing_x if not is_zero_approx(facing_x) else 1.0
		_start_rebound(Vector2(exit_x * 0.72, -0.7).normalized())


func _start_rebound(preferred_dir: Vector2) -> void:
	var dir := preferred_dir
	if dir.length_squared() < 0.01:
		dir = Vector2(facing_x if not is_zero_approx(facing_x) else 1.0, -0.75)
	# Always bias rebound upward so bats peel back into the air cleanly.
	dir.y = minf(dir.y, -0.45)
	_rebound_dir = dir.normalized()
	rebound_timer = maxf(rebound_duration_seconds, 0.2)
	if focus_target != null and is_valid_target(focus_target):
		_set_state(State.CHASE)
	else:
		_lose_aggro()


func _compute_flock_steering(include_cohesion: bool) -> Vector2:
	if not is_inside_tree() or flock_neighbor_radius <= 0.0:
		return Vector2.ZERO

	var radius_sq := flock_neighbor_radius * flock_neighbor_radius
	var sep_sq := flock_separation_radius * flock_separation_radius
	var separation := Vector2.ZERO
	var avg_velocity := Vector2.ZERO
	var center_sum := Vector2.ZERO
	var neighbor_count := 0

	for candidate in get_tree().get_nodes_in_group("bat"):
		var sibling := candidate as Bat
		if sibling == null or sibling == self or not is_instance_valid(sibling):
			continue
		if sibling.dead or sibling._daytime_dormant or sibling.state == State.ROOST or sibling.state == State.DEAD:
			continue
		var diff := global_position - sibling.global_position
		var dist_sq := diff.length_squared()
		if dist_sq <= 0.001 or dist_sq > radius_sq:
			continue

		neighbor_count += 1
		avg_velocity += sibling.velocity
		center_sum += sibling.global_position

		if dist_sq < sep_sq:
			var dist := sqrt(dist_sq)
			var push_strength := (1.0 - dist / maxf(flock_separation_radius, 1.0))
			separation += (diff / dist) * (flock_separation_weight * push_strength)

	if neighbor_count == 0:
		return Vector2.ZERO

	var steer := separation
	var mean_vel := avg_velocity / float(neighbor_count)
	steer += (mean_vel - velocity) * flock_alignment_weight

	if include_cohesion:
		var flock_center := center_sum / float(neighbor_count)
		var to_center := flock_center - global_position
		if to_center.length() > flock_separation_radius * 1.1:
			steer += to_center.normalized() * flock_cohesion_weight

	return steer


func _process_hurt(delta: float) -> void:
	hurt_stagger_timer = maxf(hurt_stagger_timer - delta, 0.0)
	velocity = velocity.move_toward(Vector2.ZERO, hurt_air_drag * delta)
	if hurt_stagger_timer > 0.0:
		return

	if focus_target != null and is_valid_target(focus_target):
		_set_state(State.CHASE)
	else:
		_returning_to_roost = start_roosted
		_set_state(State.PATROL)


func _scan_contact_damage() -> void:
	if dead or not touch_damage_enabled or touch_damage <= 0.0:
		return
	if touch_damage_area == null or not touch_damage_area.monitoring:
		return

	for body in touch_damage_area.get_overlapping_bodies():
		_try_touch_damage(body)
	for area in touch_damage_area.get_overlapping_areas():
		_try_touch_damage(area)


func _on_touch_damage_dealt(target: Node2D) -> void:
	if target != null and is_instance_valid(target):
		focus_target = target
		focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
	# Immediately peel away and upward like a Terraria bat after biting!
	var away_x := signf(global_position.x - target.global_position.x) if target != null else -facing_x
	if is_zero_approx(away_x):
		away_x = -facing_x if not is_zero_approx(facing_x) else 1.0
	velocity = Vector2(away_x * rebound_speed * 0.85, -rebound_speed * 0.72)
	_start_rebound(Vector2(away_x * 0.75, -0.75).normalized())


func _on_damaged(
	_damage_taken: float,
	damage_source_position: Vector2,
	damage_source: Node,
	_knockout_damage: float
) -> void:
	hurt_stagger_timer = maxf(hurt_stagger_seconds, 0.0)
	_returning_to_roost = false
	rebound_timer = 0.0
	apply_knockback_from(damage_source_position)
	if damage_source is Node2D and is_valid_target(damage_source as Node2D):
		focus_target = damage_source as Node2D
		focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
	_play_damage_flash()
	_set_state(State.HURT, true)


func _on_died() -> void:
	_set_state(State.DEAD, true)
	set_physics_process(false)
	_play_damage_flash()
	_start_death_cleanup()


func _play_damage_flash() -> void:
	if bat_sprite == null:
		return
	var visuals: Array[CanvasItem] = [bat_sprite]
	_damage_flash.play(
		self,
		visuals,
		damage_flash_peak_color,
		damage_flash_fade_color,
		damage_flash_peak_seconds,
		damage_flash_fade_seconds
	)


func _start_death_cleanup() -> void:
	if death_tween != null and death_tween.is_valid():
		death_tween.kill()
	if not is_inside_tree():
		queue_free()
		return

	death_tween = create_tween()
	death_tween.tween_interval(maxf(death_fade_delay_seconds, 0.0))
	death_tween.tween_property(
		self,
		"modulate",
		Color(modulate.r, modulate.g, modulate.b, 0.0),
		maxf(death_fade_seconds, 0.05)
	)
	death_tween.parallel().tween_property(
		self,
		"position:y",
		position.y + death_sink_pixels,
		maxf(death_fade_seconds, 0.05)
	)
	if body_visual != null:
		death_tween.parallel().tween_property(
			body_visual,
			"rotation",
			PI * 0.45 * (1.0 if facing_x >= 0.0 else -1.0),
			maxf(death_fade_seconds, 0.05)
		)
	death_tween.tween_callback(Callable(self, "queue_free"))


func _set_state(new_state: State, force: bool = false) -> void:
	if not force and state == new_state:
		return

	state = new_state
	state_elapsed_seconds = 0.0
	_apply_state_visual()


func _apply_variant_visuals() -> void:
	if bat_sprite == null:
		return
	var target_frames := get_active_frames()
	if bat_sprite.sprite_frames != target_frames:
		bat_sprite.sprite_frames = target_frames
	bat_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_state_visual()


func _apply_state_visual() -> void:
	if bat_sprite == null:
		return
	bat_sprite.modulate = Color.WHITE
	if body_visual != null:
		body_visual.scale = Vector2.ONE
		body_visual.rotation = 0.0

	match state:
		State.ROOST:
			bat_sprite.flip_v = true
			bat_sprite.flip_h = false
			bat_sprite.speed_scale = 1.0
			if bat_sprite.sprite_frames != null and bat_sprite.sprite_frames.has_animation(&"roost"):
				bat_sprite.play(&"roost")
		State.SWOOP:
			bat_sprite.flip_v = false
			bat_sprite.speed_scale = 1.45
			if bat_sprite.sprite_frames != null and bat_sprite.sprite_frames.has_animation(&"fly"):
				bat_sprite.play(&"fly")
		State.HURT:
			bat_sprite.flip_v = false
			bat_sprite.speed_scale = 0.65
			if body_visual != null:
				body_visual.scale = Vector2(0.88, 1.12)
		State.DEAD:
			bat_sprite.flip_v = true
			bat_sprite.speed_scale = 0.0
			bat_sprite.pause()
		_:
			bat_sprite.flip_v = false
			bat_sprite.speed_scale = 1.05
			if bat_sprite.sprite_frames != null and bat_sprite.sprite_frames.has_animation(&"fly"):
				if bat_sprite.animation != &"fly" or not bat_sprite.is_playing():
					bat_sprite.play(&"fly")


func _update_sprite_facing() -> void:
	if bat_sprite == null or state == State.ROOST or state == State.DEAD:
		return
	# Bat flight frames (0..4) are drawn facing LEFT, so flip_h = true faces RIGHT.
	bat_sprite.flip_h = facing_x > 0.0
	# Subtle banking tilt into horizontal flight speed (feels fluid like a real bat).
	if body_visual != null and state != State.HURT:
		var tilt := clampf(velocity.x / 900.0, -0.22, 0.22)
		body_visual.rotation = lerpf(body_visual.rotation, tilt, 0.2)


func _direction_toward_target(target: Node2D) -> float:
	var dir := signf(target.global_position.x - global_position.x)
	return dir if not is_zero_approx(dir) else facing_x


func _get_target_aim_position(target: Node2D) -> Vector2:
	if target.has_method("get_attack_aim_position"):
		return target.call("get_attack_aim_position") as Vector2
	return target.global_position


func _setup_chirp_audio() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = 22050.0
	generator.buffer_length = 0.1
	chirp_audio_player = AudioStreamPlayer2D.new()
	chirp_audio_player.name = "ChirpAudio"
	chirp_audio_player.stream = generator
	chirp_audio_player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(chirp_audio_player)


func _play_chirp() -> void:
	if not chirp_sound_enabled or chirp_audio_player == null or not is_inside_tree():
		return
	chirp_audio_player.stop()
	chirp_audio_player.play()
	var playback := chirp_audio_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var duration := 0.065
	var frame_count := int(22050.0 * duration)
	for i in range(frame_count):
		var progress := float(i) / float(frame_count)
		var freq := lerpf(1700.0, 2550.0, progress)
		var envelope := sin(progress * PI)
		var sample := sin(progress * TAU * freq * duration) * envelope * chirp_volume
		playback.push_frame(Vector2(sample, sample))


func _is_nighttime_now() -> bool:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time != null and world_time.has_method("is_daylight"):
		return not bool(world_time.call("is_daylight"))
	return true


func _sync_nocturnal_availability(force: bool) -> void:
	if not nocturnal_only or dead or state == State.DEAD:
		return
	var should_sleep := not _is_nighttime_now()
	if not force and should_sleep == _daytime_dormant:
		return
	_daytime_dormant = should_sleep
	if _daytime_dormant:
		Rope.detach_all_from_body(self)
		focus_target = null
		velocity = Vector2.ZERO
		visible = false
		collision_layer = 0
		collision_mask = 0
		if body_collision != null:
			body_collision.set_deferred("disabled", true)
		_set_area_enabled(damage_area, false)
		_set_area_enabled(touch_damage_area, false)
		if _home_anchor_initialized:
			global_position = home_anchor
		_set_state(State.ROOST if start_roosted else State.PATROL, true)
	else:
		visible = true
		collision_layer = _saved_collision_layer
		collision_mask = _saved_collision_mask
		if body_collision != null:
			body_collision.set_deferred("disabled", false)
		_set_area_enabled(damage_area, true)
		if touch_damage_area != null:
			touch_damage_area.set_deferred("monitoring", true)
			touch_damage_area.set_deferred("monitorable", false)
			for child in touch_damage_area.get_children():
				var shape := child as CollisionShape2D
				if shape != null:
					shape.set_deferred("disabled", false)
		if _home_anchor_initialized:
			global_position = home_anchor
		_set_state(State.ROOST if start_roosted else State.PATROL, true)
