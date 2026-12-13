class_name Puffshroom
extends Monster

## The poisonous kamikaze mushroom: a fragile puffball that rushes its target
## and detonates. The fight is a race — it waddle-rushes, then plants and
## INFLATES as its fuse (bigger and paler = closer to blowing) while creeping
## toward you. Damage knocks the air out of it and halves the fuse progress,
## so aggressive play defuses it. Kill it before the fuse ends and it pops
## harmlessly with loot; let it finish and it bursts into a poison cloud that
## lingers and denies the ground. It never hurts other monsters.

enum State {
	IDLE,
	ALERT,
	FUSE,
	DEAD
}

@export_group("Senses")
@export_range(24.0, 1600.0, 1.0, "suffix:px") var alert_radius: float = 480.0
@export_range(24.0, 400.0, 1.0, "suffix:px") var fuse_trigger_distance: float = 78.0
## Puffshrooms re-scan frequently: a kamikaze that stands blind for seconds
## next to its target is useless.
@export_range(0.1, 30.0, 0.1, "suffix:s") var focus_refresh_seconds: float = 0.4

@export_group("Decision Timing")
@export_range(0.05, 5.0, 0.05, "suffix:s") var decision_interval_seconds: float = 0.3
@export_range(0.0, 5.0, 0.05, "suffix:s") var state_commit_seconds: float = 0.5
@export_range(0.0, 10.0, 0.1, "suffix:s") var minimum_state_seconds: float = 0.6
@export_range(0.0, 1.0, 0.01) var idle_turn_chance_per_decision: float = 0.15

@export_group("Movement")
@export var gravity: float = 1500.0
@export var idle_ground_speed: float = 8.0
@export var idle_ground_acceleration: float = 220.0
## Sustained waddle-rush: constant ground speed with a surge/ease sway, unlike
## the slime's big windup hops.
@export var alert_ground_speed: float = 165.0
@export var alert_sway_amplitude: float = 45.0
@export_range(0.2, 6.0, 0.1, "suffix:s") var alert_sway_period_seconds: float = 1.6
@export var alert_ground_acceleration: float = 700.0
@export var charm_hop_vertical_speed: float = 180.0
@export_range(0.2, 6.0, 0.1, "suffix:s") var charm_hop_interval_seconds: float = 1.4
@export_range(0.0, 1.0, 0.01, "suffix:s") var charm_hop_windup_seconds: float = 0.08

@export_group("Fuse")
## Once lit it creeps after its target while inflating: kiting it is possible,
## ignoring it is not.
@export var fuse_creep_speed: float = 70.0
@export var fuse_creep_acceleration: float = 400.0
@export var fuse_creep_hop_vertical_speed: float = 160.0
@export_range(0.2, 6.0, 0.1, "suffix:s") var fuse_creep_hop_interval_seconds: float = 1.3
@export_range(0.2, 6.0, 0.05, "suffix:s") var fuse_seconds: float = 0.8
@export_range(1.0, 3.0, 0.05) var fuse_inflate_scale: float = 1.7
## A hit during the fuse deflates it and keeps only this share of the progress.
@export_range(0.0, 1.0, 0.05) var fuse_progress_retention: float = 0.5

@export_group("Blast")
@export_range(24.0, 400.0, 1.0, "suffix:px") var blast_radius: float = 110.0
@export var blast_damage: float = 2.0
@export var blast_knockout_damage: float = 25.0

@export_group("Poison Cloud")
@export var poison_cloud_scene: PackedScene
## A detonation lights every other live puffshroom within the blast radius,
## rippling into one big explosion. Chained ones keep their own blast.
@export_range(0.0, 2.0, 0.05, "suffix:s") var chain_detonation_delay_seconds: float = 0.18

@export_group("Hurt")
@export_range(0.0, 2.0, 0.01, "suffix:s") var hurt_stagger_seconds: float = 0.28
@export var hurt_stagger_deceleration: float = 900.0

@export_group("Visual Indicator")
@export var idle_color: Color = Color(0.87, 0.78, 0.6, 1.0)
@export var alert_color: Color = Color(0.9, 0.62, 0.42, 1.0)
@export var fuse_color: Color = Color(0.62, 0.82, 0.3, 1.0)
@export var pulse_color: Color = Color(0.95, 0.4, 0.3, 1.0)
@export var hurt_color: Color = Color(0.98, 0.98, 1.0, 1.0)
@export var dead_color: Color = Color(0.42, 0.38, 0.32, 0.8)
@export var damage_flash_color: Color = Color(1.0, 0.6, 0.55, 1.0)

@export_group("Death Cleanup")
@export_range(0.0, 5.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.05
@export_range(0.05, 5.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.3
@export var death_sink_pixels: float = 10.0
@export_range(0.0, 5.0, 0.05, "suffix:s") var explosion_final_frame_linger_seconds: float = 1.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var body_polygon: Polygon2D = get_node_or_null("BodyVisual/Placeholder/Body") as Polygon2D
@onready var puffshroom_sprite: AnimatedSprite2D = get_node_or_null("BodyVisual/PuffshroomSprite") as AnimatedSprite2D
@onready var placeholder_visual: Node2D = get_node_or_null("BodyVisual/Placeholder") as Node2D

var state: State = State.IDLE
var focus_target: Node2D
var focus_refresh_timer: float = 0.0
var decision_timer: float = 0.0
var state_elapsed_seconds: float = 0.0
var pending_state: State = State.IDLE
var pending_state_timer: float = 0.0
var has_pending_state: bool = false
var sway_phase: float = 0.0
var charm_hop_timer: float = 0.0
var charm_hop_windup_timer: float = 0.0
var hurt_stagger_timer: float = 0.0
var fuse_progress: float = 0.0
var fuse_elapsed_seconds: float = 0.0
var chain_blast_countdown: float = 0.0
var detonation_started: bool = false
var idle_direction: float = 1.0
var rng := RandomNumberGenerator.new()
var death_tween: Tween
var explosion_hold_tween: Tween
var death_cleanup_started: bool = false
var damage_flash_timer: float = 0.0


func _init() -> void:
	if poison_cloud_scene == null:
		poison_cloud_scene = load("res://scenes/monsters/poison_cloud.tscn") as PackedScene


func _exit_tree() -> void:
	poison_cloud_scene = null


func _ready() -> void:
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	# Monster._ready() seeds hp from max_hp.
	super._ready()
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.puffshroom"
	add_to_group(&"puffshroom")
	touch_damage_enabled = false
	if puffshroom_sprite != null:
		var finished_callable := Callable(self, "_on_puffshroom_animation_finished")
		if not puffshroom_sprite.animation_finished.is_connected(finished_callable):
			puffshroom_sprite.animation_finished.connect(finished_callable)
	_hide_placeholder_if_art_exists()
	_set_state(State.IDLE, true)
	decision_timer = rng.randf_range(0.0, maxf(decision_interval_seconds, 0.05))
	charm_hop_timer = _jittered_interval(charm_hop_interval_seconds)


func _hide_placeholder_if_art_exists() -> void:
	if puffshroom_sprite == null or puffshroom_sprite.sprite_frames == null:
		return
	for animation_name in puffshroom_sprite.sprite_frames.get_animation_names():
		if puffshroom_sprite.sprite_frames.get_frame_count(animation_name) > 0:
			if placeholder_visual != null:
				placeholder_visual.visible = false
			return


func _get_hp_multiplier() -> float:
	return 1.0


func _physics_process(delta: float) -> void:
	if chain_blast_countdown > 0.0 and not dead:
		# Lit by a sibling's blast: the ripple fires its own detonation.
		chain_blast_countdown = maxf(chain_blast_countdown - delta, 0.0)
		if chain_blast_countdown <= 0.0:
			_detonate()
			return

	if dead or state == State.DEAD:
		return

	apply_gravity(delta, gravity)
	var velocity_after_gravity := velocity
	_process_hurt_stagger(delta)
	damage_flash_timer = maxf(damage_flash_timer - delta, 0.0)
	charm_hop_timer = maxf(charm_hop_timer - delta, 0.0)

	if hurt_stagger_timer <= 0.0:
		_refresh_focus_target(delta)
		_process_behavior_decision(delta)
		match state:
			State.FUSE:
				_process_fuse(delta)
			_:
				_process_move_state(delta)

	_update_sprite_facing()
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

	# A missed scan owns the same cooldown so idle puffshrooms do not query
	# groups every frame.
	if focus_refresh_timer > 0.0:
		return

	focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
	focus_target = get_closest_target(alert_radius)


func _process_behavior_decision(delta: float) -> void:
	if state == State.FUSE:
		# Once lit, the fuse is not a decision anymore.
		return

	# Kamikaze commitment: the fuse is lit the instant its target is in range,
	# without waiting for the decision/commit cycle.
	if focus_target != null and is_instance_valid(focus_target) and is_valid_target(focus_target):
		if global_position.distance_to(focus_target.global_position) <= fuse_trigger_distance:
			_set_state(State.FUSE, true)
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
	if distance <= fuse_trigger_distance:
		return State.FUSE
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


func _get_target_direction() -> float:
	if focus_target == null or not is_instance_valid(focus_target):
		return idle_direction

	var direction := signf(focus_target.global_position.x - global_position.x)
	if is_zero_approx(direction):
		return idle_direction

	idle_direction = direction
	return direction


func _target_is_within_alert_space(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not is_valid_target(target):
		return false

	return global_position.distance_to(target.global_position) <= alert_radius


# Movement --------------------------------------------------------------------

func _process_move_state(delta: float) -> void:
	if not is_on_floor():
		_apply_bounce_squish()
		return

	match state:
		State.IDLE:
			_process_idle_waddle(delta)
		State.ALERT:
			_process_alert_rush(delta)
		_:
			velocity.x = move_toward(velocity.x, 0.0, idle_ground_acceleration * delta)
			_restore_visual_shape()


func _process_idle_waddle(delta: float) -> void:
	if is_on_wall():
		idle_direction *= -1.0
	velocity.x = move_toward(
		velocity.x,
		idle_ground_speed * idle_direction,
		idle_ground_acceleration * delta
	)
	_apply_breathing_visual(delta)
	_try_charm_hop()


func _process_alert_rush(delta: float) -> void:
	sway_phase += delta * TAU / maxf(alert_sway_period_seconds, 0.2)
	var direction := _get_target_direction()
	var surge := sin(sway_phase) * alert_sway_amplitude
	velocity.x = move_toward(
		velocity.x,
		(alert_ground_speed + surge) * direction,
		alert_ground_acceleration * delta
	)
	_apply_rush_visual(delta)
	_try_charm_hop()


func _try_charm_hop() -> void:
	if charm_hop_windup_timer > 0.0:
		charm_hop_windup_timer = maxf(charm_hop_windup_timer - get_physics_process_delta_time(), 0.0)
		if charm_hop_windup_timer <= 0.0:
			velocity.y = -charm_hop_vertical_speed
		return
	if charm_hop_timer > 0.0 or not is_on_floor():
		return

	charm_hop_timer = _jittered_interval(charm_hop_interval_seconds)
	charm_hop_windup_timer = maxf(charm_hop_windup_seconds, 0.0)


func _jittered_interval(base_seconds: float) -> float:
	var safe_base := maxf(base_seconds, 0.05)
	return rng.randf_range(safe_base, safe_base * 1.4)


# Fuse ------------------------------------------------------------------------

func _process_fuse(delta: float) -> void:
	fuse_elapsed_seconds += delta
	var direction := _get_target_direction()
	if is_on_floor():
		velocity.x = move_toward(
			velocity.x,
			fuse_creep_speed * direction,
			fuse_creep_acceleration * delta
		)
		if charm_hop_timer <= 0.0:
			charm_hop_timer = _jittered_interval(fuse_creep_hop_interval_seconds)
			velocity.y = -fuse_creep_hop_vertical_speed
	else:
		velocity.x = move_toward(velocity.x, fuse_creep_speed * direction, fuse_creep_acceleration * delta)

	fuse_progress = clampf(fuse_progress + delta / maxf(fuse_seconds, 0.05), 0.0, 1.0)
	if fuse_progress >= 1.0:
		_detonate()
		return

	_apply_fuse_visual()


func _apply_fuse_visual() -> void:
	# Inflates toward bursting: bigger, greener, and pulsing red faster the
	# closer the fuse is to blowing. Coils around the grounded base.
	var inflate := lerpf(1.0, fuse_inflate_scale, fuse_progress)
	var pulse_frequency := 4.0 + 14.0 * fuse_progress
	var pulse := 0.5 + 0.5 * sin(fuse_elapsed_seconds * pulse_frequency)
	var body_color := idle_color.lerp(fuse_color, fuse_progress).lerp(pulse_color, pulse * fuse_progress * 0.7)
	if body_visual != null:
		body_visual.scale = Vector2.ONE * inflate
		body_visual.position.x = rng.randf_range(-1.5, 1.5) * fuse_progress
	if body_polygon != null:
		body_polygon.color = body_color
	# Start the green pre-blast sequence once; let its final green pose hold until
	# the cloud-only explosion animation begins.
	if puffshroom_sprite != null and puffshroom_sprite.animation != &"fuse":
		_play_puffshroom_animation(&"fuse")


func _detonate() -> void:
	if detonation_started:
		return
	detonation_started = true
	apply_radial_damage(
		blast_radius,
		blast_damage,
		blast_knockout_damage,
		global_position,
		self
	)
	if poison_cloud_scene != null and is_inside_tree():
		var cloud := poison_cloud_scene.instantiate() as PoisonCloud
		if cloud != null:
			var parent := _get_cloud_parent()
			parent.add_child(cloud)
			cloud.global_position = global_position
	_chain_detonate_nearby()
	# A self-detonation leaves nothing behind: the loot only exists if the
	# player defuses it in time.
	get_inventory().apply_save_data(InventoryModel.get_empty_save_data())
	die()


func _chain_detonate_nearby() -> void:
	for candidate in get_tree().get_nodes_in_group("puffshroom"):
		var other := candidate as Puffshroom
		if other == null or other == self or not is_instance_valid(other):
			continue
		if other.detonation_started or other.dead:
			continue
		if global_position.distance_squared_to(other.global_position) > blast_radius * blast_radius:
			continue
		other._detonate_from_chain_blast()


func _detonate_from_chain_blast() -> void:
	if detonation_started or dead:
		return
	# Chained ones visibly light up for a beat, then pop — the ripples overlap
	# into one big blast. detonation_started is left for _detonate() to set.
	state = State.FUSE
	fuse_progress = 0.5
	fuse_elapsed_seconds = 0.0
	chain_blast_countdown = maxf(chain_detonation_delay_seconds, 0.02)


func _get_cloud_parent() -> Node:
	if get_tree() != null and get_tree().current_scene != null:
		return get_tree().current_scene
	return get_parent()


# Damage ----------------------------------------------------------------------

func _process_hurt_stagger(delta: float) -> void:
	if hurt_stagger_timer <= 0.0:
		if damage_flash_timer <= 0.0:
			if state != State.FUSE:
				_restore_visual_shape()
		return

	hurt_stagger_timer = maxf(hurt_stagger_timer - delta, 0.0)
	velocity.x = move_toward(velocity.x, 0.0, hurt_stagger_deceleration * delta)
	_apply_visual_squish(0.9, 1.08, hurt_color)

	if hurt_stagger_timer <= 0.0:
		_restore_visual_shape()


func _on_damaged(
	_damage_taken: float,
	damage_source_position: Vector2,
	_damage_source: Node,
	_knockout_damage: float
) -> void:
	hurt_stagger_timer = maxf(hurt_stagger_seconds, 0.0)
	damage_flash_timer = maxf(hurt_stagger_seconds, 0.0)
	apply_knockback_from(damage_source_position)
	if state == State.FUSE:
		# A hit knocks the air out of it: the fuse deflates and keeps only
		# part of its progress.
		fuse_progress *= clampf(fuse_progress_retention, 0.0, 1.0)
		fuse_elapsed_seconds = 0.0
	_play_puffshroom_animation(&"hurt")


func _on_died() -> void:
	_set_state(State.DEAD, true)
	set_physics_process(false)
	if detonation_started and _play_puffshroom_animation(&"explode"):
		# Play the authored burst once; its final cloud frame stays visible until
		# cleanup begins. Ordinary player kills remain harmless pops.
		return
	_apply_visual_squish(1.3, 0.45, dead_color)
	_start_death_cleanup()


func _on_puffshroom_animation_finished() -> void:
	if puffshroom_sprite == null:
		return
	match puffshroom_sprite.animation:
		&"alert":
			if state == State.ALERT and not dead:
				_play_puffshroom_animation(&"run")
		&"explode":
			if dead and detonation_started:
				# AnimatedSprite2D holds the last frame of a non-looping animation.
				# Keep that cloud image still; do not restart or loop the sheet.
				explosion_hold_tween = create_tween()
				explosion_hold_tween.tween_interval(maxf(explosion_final_frame_linger_seconds, 0.0))
				explosion_hold_tween.tween_callback(Callable(self, "_start_death_cleanup"))


func _start_death_cleanup() -> void:
	if death_cleanup_started:
		return
	death_cleanup_started = true
	if death_tween != null and death_tween.is_valid():
		death_tween.kill()

	if not is_inside_tree():
		queue_free()
		return

	death_tween = create_tween()
	death_tween.tween_interval(maxf(death_fade_delay_seconds, 0.0))
	death_tween.tween_property(self, "modulate", Color(modulate.r, modulate.g, modulate.b, 0.0), maxf(death_fade_seconds, 0.05))
	death_tween.parallel().tween_property(self, "position:y", position.y + death_sink_pixels, maxf(death_fade_seconds, 0.05))
	if body_visual != null and (
		puffshroom_sprite == null
		or puffshroom_sprite.sprite_frames == null
		or puffshroom_sprite.sprite_frames.get_animation_names().is_empty()
	):
		death_tween.parallel().tween_property(body_visual, "scale", Vector2(1.3, 0.4), maxf(death_fade_seconds, 0.05))
	death_tween.tween_callback(Callable(self, "queue_free"))


# Visuals ---------------------------------------------------------------------

func _set_state(new_state: State, force: bool = false) -> void:
	if not force and state == new_state:
		return

	state = new_state
	state_elapsed_seconds = 0.0
	_clear_pending_state()
	if state == State.FUSE:
		fuse_progress = 0.0
		fuse_elapsed_seconds = 0.0

	_apply_state_visual()
	_play_state_animation(_get_state_animation_name())


func _apply_state_visual() -> void:
	_restore_visual_shape()
	_play_state_animation(_get_state_animation_name())


func _restore_visual_shape() -> void:
	_apply_visual_squish(1.0, 1.0, _get_state_color())
	if body_visual != null:
		body_visual.position.x = 0.0


func _apply_visual_squish(scale_x: float, scale_y: float, color: Color) -> void:
	if body_visual != null:
		body_visual.scale = Vector2(scale_x, scale_y)
	if body_polygon != null:
		body_polygon.color = color


func _apply_breathing_visual(delta: float) -> void:
	sway_phase += delta
	var breath := 1.0 + 0.04 * sin(sway_phase * 3.0)
	_apply_visual_squish(2.0 - breath, breath, _get_state_color())


func _apply_bounce_squish() -> void:
	_apply_visual_squish(0.92, 1.1, _get_state_color())


func _apply_rush_visual(delta: float) -> void:
	sway_phase += delta * 2.0
	var wobble := 1.0 + 0.08 * sin(sway_phase * 6.0)
	_apply_visual_squish(2.0 - wobble, wobble, _get_state_color())


func _update_sprite_facing() -> void:
	if puffshroom_sprite == null:
		return

	# The run sheet is drawn facing right, so mirror it when actual travel is left.
	# When stationary (including the alert windup), keep facing the target.
	var direction := 0.0
	if absf(velocity.x) > 1.0:
		direction = signf(velocity.x)
	elif state == State.ALERT or state == State.FUSE:
		direction = _get_target_direction()
	else:
		direction = idle_direction
	if not is_zero_approx(direction):
		puffshroom_sprite.flip_h = direction < 0.0


func _get_state_color() -> Color:
	match state:
		State.ALERT:
			return alert_color
		State.FUSE:
			return fuse_color
		State.DEAD:
			return dead_color
		_:
			return idle_color


func _get_state_name() -> String:
	match state:
		State.ALERT:
			return "alert"
		State.FUSE:
			return "fuse"
		State.DEAD:
			return "dead"
		_:
			return "idle"


func _get_state_animation_name() -> StringName:
	match state:
		State.ALERT:
			return &"alert"
		State.FUSE:
			return &"fuse"
		State.DEAD:
			return &"explode" if detonation_started else &"idle"
		_:
			return &"idle"


func _play_state_animation(animation_name: StringName) -> void:
	_play_puffshroom_animation(animation_name)


func _play_puffshroom_animation(animation_name: StringName) -> bool:
	if (
		puffshroom_sprite == null
		or puffshroom_sprite.sprite_frames == null
		or not puffshroom_sprite.sprite_frames.has_animation(animation_name)
	):
		return false
	if puffshroom_sprite.animation == animation_name and puffshroom_sprite.is_playing():
		return true

	puffshroom_sprite.play(animation_name)
	return true
