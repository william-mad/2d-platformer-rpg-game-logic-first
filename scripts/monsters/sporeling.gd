class_name Sporeling
extends Monster

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const MUSHROOM_ELASTIC_SHADER: Shader = preload("res://shaders/mushroom_elastic.gdshader")

## Night-blooming mushroom monster. Closes in with cautious hops and fights with
## three readable patterns: a jumping cap slam with a landing shockwave, a
## mid-range spore fan, and a rarer upward spore rain. Recovery windows let the
## player punish each committed attack.

enum State {
	IDLE,
	ALERT,
	CHASE,
	DEAD
}

enum Attack {
	NONE,
	SLAM,
	PUFF,
	SPORE_RAIN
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

@export_group("Cap Trampoline")
@export_range(100.0, 1200.0, 10.0, "suffix:px/s") var trampoline_base_bounce_speed: float = 760.0
@export_range(0.0, 300.0, 10.0, "suffix:px/s per size") var trampoline_bounce_per_size: float = 180.0

@export_group("Player Separation")
@export_range(80.0, 600.0, 10.0, "suffix:px/s") var player_separation_speed: float = 240.0
@export_range(0.05, 0.6, 0.05, "suffix:s") var player_separation_duration: float = 0.2
@export_range(0.0, 1.5, 0.05, "suffix:s") var player_separation_cooldown: float = 0.45

@export_group("Spore Puff")
@export_range(24.0, 800.0, 1.0, "suffix:px") var puff_minimum_distance: float = 130.0
@export_range(24.0, 800.0, 1.0, "suffix:px") var puff_maximum_distance: float = 380.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var puff_windup_seconds: float = 0.65
@export_range(0.05, 2.0, 0.05, "suffix:s") var puff_release_duration_seconds: float = 1.0
@export_range(0.08, 1.0, 0.02, "suffix:s") var puff_release_interval_seconds: float = 0.32
@export_range(0.05, 2.0, 0.05, "suffix:s") var puff_recovery_seconds: float = 0.5
@export_range(0.5, 10.0, 0.1, "suffix:s") var puff_cooldown_seconds: float = 2.5
@export_range(1, 12, 1) var puff_projectile_count: int = 3
@export_range(0.0, 60.0, 1.0, "suffix:deg") var puff_fan_degrees: float = 30.0
@export var puff_projectile_scene: PackedScene
@export_range(80.0, 900.0, 10.0, "suffix:px/s") var puff_projectile_speed: float = 380.0
@export_range(0.0, 900.0, 10.0, "suffix:px/s") var puff_minimum_upward_speed: float = 280.0
@export_range(100.0, 1800.0, 25.0, "suffix:px/s²") var puff_projectile_gravity: float = 900.0

@export_group("Spore Rain")
@export_range(0.0, 1.0, 0.05) var spore_rain_chance: float = 0.28
@export_range(0.05, 2.0, 0.05, "suffix:s") var spore_rain_windup_seconds: float = 0.72
@export_range(3, 24, 1) var spore_rain_base_count: int = 10
@export_range(0.05, 0.5, 0.01, "suffix:s") var spore_rain_release_interval_seconds: float = 0.12
@export_range(200.0, 900.0, 10.0, "suffix:px/s") var spore_rain_upward_speed: float = 560.0
@export_range(0.0, 180.0, 5.0, "suffix:px/s") var spore_rain_horizontal_spread_speed: float = 75.0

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
@export_range(0.05, 0.5, 0.01, "suffix:s") var damage_flash_seconds: float = 0.11
@export_range(0.1, 1.0, 0.01, "suffix:s") var damage_flash_cooldown_seconds: float = 0.32
@export var damage_flash_color: Color = Color(1.0, 0.12, 0.1, 1.0)

@export_group("Visual Indicator")
@export var idle_color: Color = Color(0.66, 0.34, 0.25, 1.0)
@export var alert_color: Color = Color(0.94, 0.75, 0.25, 1.0)
@export var chase_color: Color = Color(0.88, 0.3, 0.2, 1.0)
@export var windup_color: Color = Color(0.96, 0.9, 0.75, 1.0)
@export var hurt_color: Color = Color(1.0, 0.12, 0.1, 1.0)
@export var dead_color: Color = Color(0.4, 0.36, 0.3, 0.8)

@export_group("Death Cleanup")
@export_range(0.0, 5.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.55
@export_range(0.05, 5.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.7
@export var death_sink_pixels: float = 14.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var mushroom_sprite: AnimatedSprite2D = get_node_or_null("BodyVisual/MushroomSprite") as AnimatedSprite2D
@onready var shockwave_ring: Polygon2D = get_node_or_null("ShockwaveRing") as Polygon2D
@onready var shockwave_range_ring: Line2D = get_node_or_null("ShockwaveRangeRing") as Line2D
@onready var state_label: Label = get_node_or_null("StateLabel") as Label
@onready var touch_damage_shape: CollisionShape2D = get_node_or_null("TouchDamageArea/CollisionShape2D") as CollisionShape2D
@onready var damage_area_shape: CollisionShape2D = get_node_or_null("Damage_Area/CollisionShape2D") as CollisionShape2D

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
var damage_flash_timer: float = 0.0
var damage_flash_cooldown_timer: float = 0.0
var player_separation_timer: float = 0.0
var player_separation_cooldown_timer: float = 0.0
var player_separation_direction: float = 1.0
var slam_cooldown_timer: float = 0.0
var puff_cooldown_timer: float = 0.0
var puff_release_timer: float = 0.0
var spore_rain_shots_remaining: int = 0
var attack_phase_timer: float = 0.0
var pending_jump_velocity: Vector2 = Vector2.ZERO
var idle_direction: float = 1.0
var airborne_from_jump: bool = false
var airborne_from_slam: bool = false
var rng := RandomNumberGenerator.new()
var death_tween: Tween
var shockwave_tween: Tween
var shockwave_origin: Vector2 = Vector2.ZERO
var shockwave_targets: Array[Node2D] = []
var shockwave_hit_target_ids: Dictionary = {}

var _elastic_material: ShaderMaterial
var _breath_phase: float = 0.0
var _jiggle_phase: float = 0.0
var _jiggle_amp: float = 0.0
var _current_bend_x: float = 0.0
var _spore_glow_level: float = 0.0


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
	if mushroom_sprite != null:
		mushroom_sprite.animation_finished.connect(_on_mushroom_animation_finished)
		mushroom_sprite.play(&"idle")
		_setup_elastic_shader()
	_breath_phase = rng.randf_range(0.0, TAU)
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_set_state(State.IDLE, true)
	decision_timer = rng.randf_range(0.0, maxf(decision_interval_seconds, 0.05))
	hop_timer = _jittered_interval(idle_hop_interval_seconds)
	if shockwave_ring != null:
		shockwave_ring.visible = false
	if shockwave_range_ring != null:
		shockwave_range_ring.z_index = 1
	_apply_size()


func _get_hp_multiplier() -> float:
	return size_scale * size_scale


func _get_progression_xp_scale() -> float:
	return size_scale


func get_rope_weight() -> float:
	# Mushrooms resist rope pulls more than their generic monster weight, and
	# their rope mass grows with cap/body area so large ones are harder to lift.
	var mass_scale := maxf(size_scale, 1.0)
	return rope_weight * 3.0 * mass_scale * mass_scale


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
		shockwave_range_ring.width = 3.0 * s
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
	damage_flash_timer = maxf(damage_flash_timer - delta, 0.0)
	damage_flash_cooldown_timer = maxf(damage_flash_cooldown_timer - delta, 0.0)
	_update_sprite_modulate()
	player_separation_timer = maxf(player_separation_timer - delta, 0.0)
	player_separation_cooldown_timer = maxf(player_separation_cooldown_timer - delta, 0.0)
	slam_cooldown_timer = maxf(slam_cooldown_timer - delta, 0.0)
	puff_cooldown_timer = maxf(puff_cooldown_timer - delta, 0.0)

	var committed_slam := _is_slam_committed()
	if player_separation_timer > 0.0 and not committed_slam:
		# A brief, non-damaging side shove keeps the mushroom from being carried
		# on the player's head, without shoving it straight off a lethal ledge.
		if is_on_floor() and not has_safe_floor_ahead(player_separation_direction, 8.0):
			if has_safe_floor_ahead(-player_separation_direction, 8.0):
				player_separation_direction *= -1.0
			else:
				velocity.x = 0.0
				player_separation_timer = 0.0
		if player_separation_timer > 0.0:
			velocity.x = player_separation_direction * _get_player_separation_speed()
	elif hurt_stagger_timer <= 0.0:
		# Once the slam leap commits, keep its landing warning and burst running
		# through melee hits and player-overlap separation; pre-release telegraphs
		# remain interruptible as a fair counterplay window.
		if not committed_slam:
			_refresh_focus_target(delta)
			_process_behavior_decision(delta)
		_process_attack(delta)
		if attack == Attack.NONE:
			_process_hop_state(delta)

	_move_and_slide_with_rope(delta, velocity_after_gravity)
	_update_elastic_visuals(delta)


func _move_and_slide_with_rope(delta: float, velocity_after_gravity: Vector2) -> void:
	velocity = Rope.finalize_attached_body_velocity(
		self,
		velocity,
		velocity_after_gravity,
		delta
	)
	move_and_slide()
	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(collision_index)
		if collision.get_normal().y > -0.65:
			continue
		var collider := collision.get_collider() as Node
		if collider != null and collider.is_in_group("player"):
			_start_player_separation(collider)
			return


func bounce_player_from_cap(player: Node) -> bool:
	if (
		player == null
		or not is_instance_valid(player)
		or not player.has_method("launch_from_trampoline")
	):
		return false
	# Give every cap a satisfying launch and scale it further with mushroom size;
	# the player-side landing normal ensures this is only called from above.
	var bounce_speed := (
		trampoline_base_bounce_speed
		+ maxf(size_scale - 1.0, 0.0) * trampoline_bounce_per_size
	)
	var bounced := bool(player.call("launch_from_trampoline", bounce_speed))
	if bounced:
		# Snap bend straight and play a springy vertical jelly jiggle so the
		# trampoline cap always looks level and bouncy underfoot.
		_current_bend_x = 0.0
		_jiggle_amp = 0.16
		_jiggle_phase = 0.0
		_spawn_dust_puff(global_position + Vector2(0.0, -34.0 * size_scale), 0.36 * size_scale, Color(1.0, 0.94, 0.8, 0.72))
		_play_state_animation(&"cap_bounce")
	return bounced


func bump_away_from_player(player: Node) -> void:
	# Called when the player jumps into the mushroom from below. The mirrored
	# landing check above handles a mushroom that drops onto the player's head.
	_start_player_separation(player)


func _start_player_separation(player: Node) -> void:
	if (
		dead
		or player == null
		or not is_instance_valid(player)
		or not player.is_in_group("player")
		or player_separation_timer > 0.0
		or player_separation_cooldown_timer > 0.0
	):
		return
	var player_node := player as Node2D
	if player_node == null:
		return
	var offset_x := global_position.x - player_node.global_position.x
	if not is_zero_approx(offset_x):
		player_separation_direction = signf(offset_x)
	else:
		var player_body := player as CharacterBody2D
		if player_body != null and not is_zero_approx(player_body.velocity.x):
			player_separation_direction = -signf(player_body.velocity.x)
		else:
			player_separation_direction = idle_direction
	player_separation_timer = maxf(player_separation_duration, 0.05)
	player_separation_cooldown_timer = maxf(player_separation_cooldown, 0.0)
	# Move laterally off the player and fall away instead of riding their jump.
	velocity.x = player_separation_direction * _get_player_separation_speed()
	velocity.y = maxf(velocity.y, 100.0)


func _get_player_separation_speed() -> float:
	return maxf(player_separation_speed, 0.0) * sqrt(maxf(size_scale, 0.5))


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
			else:
				# Pulsing cap and repeated squash provide a clear warning for both
				# spore attacks, even without an animation asset.
				var windup_seconds := (
					puff_windup_seconds if attack == Attack.PUFF else spore_rain_windup_seconds
				)
				var windup_elapsed := maxf(windup_seconds - attack_phase_timer, 0.0)
				var pulse := 0.5 + 0.5 * sin(windup_elapsed * TAU / 0.24)
				var warning := lerpf(0.45, 1.0, pulse)
				_apply_visual_squish(
					lerpf(0.9, 0.78, pulse),
					lerpf(1.08, 1.24, pulse),
					_get_state_color().lerp(windup_color, warning)
				)
			if attack_phase_timer <= 0.0:
				_release_attack()
			return
		AttackPhase.ACTIVE:
			if attack == Attack.SLAM:
				_process_slam_active(delta)
			elif attack == Attack.PUFF:
				_process_puff_attack(delta)
			else:
				_process_spore_rain_attack(delta)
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
		var chosen_spore_attack := Attack.PUFF
		if rng.randf() < clampf(spore_rain_chance, 0.0, 1.0):
			chosen_spore_attack = Attack.SPORE_RAIN
		_start_attack(chosen_spore_attack)


func _get_focus_distance() -> float:
	if focus_target == null or not is_instance_valid(focus_target):
		return -1.0
	return global_position.distance_to(focus_target.global_position)


func _start_attack(chosen_attack: Attack) -> void:
	attack = chosen_attack
	attack_phase = AttackPhase.WINDUP
	match chosen_attack:
		Attack.SLAM:
			attack_phase_timer = slam_windup_seconds
		Attack.PUFF:
			attack_phase_timer = puff_windup_seconds
		Attack.SPORE_RAIN:
			attack_phase_timer = spore_rain_windup_seconds
	windup_timer = 0.0
	velocity.x = 0.0
	_play_state_animation(&"windup")


func _release_attack() -> void:
	if attack == Attack.SLAM:
		var direction := _get_target_direction()
		var raw_slam := Vector2(_get_slam_leap_horizontal_speed(direction), -slam_leap_vertical_speed)
		var safe_slam := find_safe_jump_velocity(raw_slam, gravity, true)
		if safe_slam == Vector2.ZERO:
			safe_slam = Vector2(0.0, -slam_leap_vertical_speed * 0.75)
		velocity = safe_slam
		airborne_from_slam = true
		attack_phase = AttackPhase.ACTIVE
		_apply_visual_squish(0.85, 1.18, windup_color)
		_play_state_animation(&"slam_leap")
	elif attack == Attack.PUFF:
		# Release one volley immediately, then keep the cap glowing as spores
		# continue in clearly spaced pulses during the active phase.
		_fire_spore_fan()
		_jiggle_amp = maxf(_jiggle_amp, 0.1)
		_spawn_spore_crown_fx()
		puff_release_timer = maxf(puff_release_interval_seconds, 0.08)
		attack_phase = AttackPhase.ACTIVE
		attack_phase_timer = maxf(puff_release_duration_seconds, 0.05)
		puff_cooldown_timer = _jittered_interval(puff_cooldown_seconds)
		_apply_visual_squish(1.14, 0.86, windup_color)
		_play_state_animation(&"spore_puff")
	else:
		# The rarer rain attack announces itself, then sends single upward shots.
		# Gravity turns each one back into a spaced falling hazard.
		spore_rain_shots_remaining = _get_spore_rain_shot_count()
		_fire_spore_rain_spore()
		_jiggle_amp = maxf(_jiggle_amp, 0.11)
		_spawn_spore_crown_fx()
		spore_rain_shots_remaining -= 1
		puff_release_timer = maxf(spore_rain_release_interval_seconds, 0.05)
		attack_phase = AttackPhase.ACTIVE
		attack_phase_timer = puff_release_timer * float(spore_rain_shots_remaining)
		puff_cooldown_timer = _jittered_interval(puff_cooldown_seconds)
		_apply_visual_squish(1.14, 0.86, windup_color)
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


func _process_slam_active(_delta: float) -> void:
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
	if shockwave_range_ring != null:
		# The damage limit ring fades in while it charges: everything inside
		# the line when it bursts gets hit.
		shockwave_range_ring.visible = true
		shockwave_range_ring.modulate.a = charge_ratio * 0.85
	if attack_phase_timer <= 0.0:
		_burst_shockwave()


func _burst_shockwave() -> void:
	_collect_shockwave_targets()
	_play_shockwave_visual()
	_jiggle_amp = 0.15
	_spawn_ground_slam_fx()
	slam_cooldown_timer = _jittered_interval(slam_cooldown_seconds)
	attack_phase = AttackPhase.RECOVER
	attack_phase_timer = maxf(slam_recovery_seconds, 0.0)
	_apply_visual_squish(1.28, 1.08, _get_state_color())
	_play_state_animation(_get_state_animation_name())


func _process_puff_attack(delta: float) -> void:
	attack_phase_timer = maxf(attack_phase_timer - delta, 0.0)
	puff_release_timer -= delta
	if puff_release_timer <= 0.0 and attack_phase_timer > 0.0:
		_fire_spore_fan()
		puff_release_timer = maxf(puff_release_interval_seconds, 0.08)
	var pulse := 0.5 + 0.5 * sin((puff_release_duration_seconds - attack_phase_timer) * TAU / 0.24)
	_apply_visual_squish(lerpf(1.08, 1.18, pulse), lerpf(0.92, 0.78, pulse), windup_color)
	if attack_phase_timer <= 0.0:
		attack_phase = AttackPhase.RECOVER
		attack_phase_timer = maxf(puff_recovery_seconds, 0.0)
		_restore_visual_shape()
		_play_state_animation(_get_state_animation_name())


func _process_spore_rain_attack(delta: float) -> void:
	attack_phase_timer = maxf(attack_phase_timer - delta, 0.0)
	puff_release_timer -= delta
	if spore_rain_shots_remaining > 0 and puff_release_timer <= 0.0:
		_fire_spore_rain_spore()
		spore_rain_shots_remaining -= 1
		puff_release_timer = maxf(spore_rain_release_interval_seconds, 0.05)
	var elapsed := spore_rain_windup_seconds + attack_phase_timer
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.18)
	_apply_visual_squish(lerpf(1.08, 1.2, pulse), lerpf(0.92, 0.76, pulse), windup_color)
	if spore_rain_shots_remaining <= 0:
		attack_phase = AttackPhase.RECOVER
		attack_phase_timer = maxf(puff_recovery_seconds, 0.0)
		_restore_visual_shape()
		_play_state_animation(_get_state_animation_name())


func _finish_attack() -> void:
	attack = Attack.NONE
	attack_phase = AttackPhase.NONE
	attack_phase_timer = 0.0
	puff_release_timer = 0.0
	spore_rain_shots_remaining = 0
	_restore_visual_shape()
	_play_state_animation(_get_state_animation_name())


func _cancel_windup() -> void:
	attack = Attack.NONE
	attack_phase = AttackPhase.NONE
	attack_phase_timer = 0.0
	puff_release_timer = 0.0
	spore_rain_shots_remaining = 0
	airborne_from_slam = false
	if shockwave_tween != null and shockwave_tween.is_valid():
		shockwave_tween.kill()
	_hide_shockwave_visuals()
	_restore_visual_shape()


func _fire_spore_fan() -> void:
	if focus_target == null or not is_instance_valid(focus_target):
		return
	if puff_projectile_scene == null:
		return

	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target.has_method("get_attack_aim_position") else focus_target.global_position
	var muzzle := global_position + Vector2(0.0, -30.0 * size_scale)
	# Each spore gets a predictable spring arc. Its flight time and initial
	# velocity are solved toward a spaced point in the fan, then gravity carries
	# it over the apex and back down instead of letting it travel in a flat line.
	aim += Vector2(0.0, -16.0)
	var half_fan := tan(deg_to_rad(maxf(puff_fan_degrees, 0.0)) * 0.5)
	var projectile_total := clampi(
	int(ceil(float(puff_projectile_count) * clampf(size_scale, 1.0, 3.0))),
	1,
	12
	)
	for index in projectile_total:
		var spread_ratio := 0.0
		if projectile_total > 1:
			spread_ratio = -1.0 + 2.0 * float(index) / float(projectile_total - 1)
		var target_x := aim.x + absf(aim.x - muzzle.x) * half_fan * spread_ratio
		var target_delta_x := target_x - muzzle.x
		var flight_time := clampf(
			absf(target_delta_x) / maxf(puff_projectile_speed, 1.0), 0.5, 1.15
		)
		var velocity_x := target_delta_x / flight_time
		var velocity_y := (
			aim.y - muzzle.y - 0.5 * puff_projectile_gravity * flight_time * flight_time
		) / flight_time
		velocity_y = minf(velocity_y, -puff_minimum_upward_speed)
		_spawn_spore_projectile(muzzle, Vector2(velocity_x, velocity_y))


func _get_spore_rain_shot_count() -> int:
	return clampi(int(ceil(float(spore_rain_base_count) * size_scale)), 3, 24)


func _fire_spore_rain_spore() -> void:
	if puff_projectile_scene == null:
		return
	var muzzle := global_position + Vector2(0.0, -30.0 * size_scale)
	# A small horizontal drift fans the falling spores across the ground while
	# keeping the launch unmistakably vertical.
	var velocity_x := rng.randf_range(
		-puff_projectile_speed * 0.18,
		puff_projectile_speed * 0.18
	)
	velocity_x += rng.randf_range(
		-spore_rain_horizontal_spread_speed,
		spore_rain_horizontal_spread_speed
	)
	var velocity_y := -spore_rain_upward_speed * rng.randf_range(0.92, 1.08)
	_spawn_spore_projectile(muzzle, Vector2(velocity_x, velocity_y))


func _spawn_spore_projectile(muzzle: Vector2, spawn_velocity: Vector2) -> void:
	var projectile := puff_projectile_scene.instantiate() as SporeProjectile
	if projectile == null:
		return
	projectile.gravity_acceleration = puff_projectile_gravity
	projectile.damage *= size_scale
	projectile.knockout_damage *= size_scale
	var parent := _get_projectile_parent()
	parent.add_child(projectile)
	projectile.global_position = muzzle
	projectile.launch(spawn_velocity, self)


func _get_projectile_parent() -> Node:
	if get_tree() != null and get_tree().current_scene != null:
		return get_tree().current_scene
	return get_parent()


func _collect_shockwave_targets() -> void:
	if not is_inside_tree():
		return
	shockwave_origin = global_position
	shockwave_targets.clear()
	shockwave_hit_target_ids.clear()
	var radius_squared := slam_shockwave_radius * slam_shockwave_radius
	var seen_target_ids: Dictionary = {}
	for group_name in target_groups:
		for candidate in get_tree().get_nodes_in_group(String(group_name)):
			var candidate_node := candidate as Node2D
			if candidate_node == null or not is_instance_valid(candidate_node):
				continue
			var target_id := candidate_node.get_instance_id()
			if seen_target_ids.has(target_id):
				continue
			seen_target_ids[target_id] = true
			if not _is_valid_combat_target(candidate_node):
				continue
			if shockwave_origin.distance_squared_to(candidate_node.global_position) > radius_squared:
				continue
			shockwave_targets.append(candidate_node)


func _play_shockwave_visual() -> void:
	if shockwave_tween != null and shockwave_tween.is_valid():
		shockwave_tween.kill()
	var wave_seconds := maxf(slam_shockwave_visual_seconds, 0.05)
	shockwave_tween = create_tween()
	if shockwave_ring != null:
		# Keep the expanding disc and outline anchored to the landing point; this
		# same eased progress drives damage so the visible front is the real one.
		shockwave_ring.global_position = shockwave_origin
		shockwave_ring.visible = true
		shockwave_ring.scale = Vector2.ONE * 0.08
		shockwave_ring.modulate = Color(0.96, 0.9, 0.75, 0.5)
	if shockwave_range_ring != null:
		shockwave_range_ring.global_position = shockwave_origin
		shockwave_range_ring.visible = true
		shockwave_range_ring.modulate.a = 1.0
		shockwave_range_ring.scale = Vector2.ONE * 0.08
	shockwave_tween.tween_method(
		Callable(self, "_update_shockwave_progress"),
		0.0,
		1.0,
		wave_seconds
	)
	shockwave_tween.tween_callback(_hide_shockwave_visuals)


func _update_shockwave_progress(progress: float) -> void:
	var normalized_progress := clampf(progress, 0.0, 1.0)
	var eased_progress := 1.0 - pow(1.0 - normalized_progress, 2.0)
	var current_radius := slam_shockwave_radius * eased_progress
	var current_radius_squared := current_radius * current_radius
	if shockwave_ring != null:
		shockwave_ring.scale = Vector2.ONE * (current_radius / 24.0)
		shockwave_ring.modulate.a = 0.5 * (1.0 - eased_progress)
	if shockwave_range_ring != null:
		shockwave_range_ring.scale = Vector2.ONE * eased_progress
		shockwave_range_ring.modulate.a = 1.0 - eased_progress
	for candidate in shockwave_targets:
		if not is_instance_valid(candidate):
			continue
		var target_id := candidate.get_instance_id()
		if shockwave_hit_target_ids.has(target_id):
			continue
		if not _is_valid_combat_target(candidate):
			shockwave_hit_target_ids[target_id] = true
			continue
		if shockwave_origin.distance_squared_to(candidate.global_position) > current_radius_squared:
			continue
		shockwave_hit_target_ids[target_id] = true
		candidate.call(
			"take_damage",
			slam_shockwave_damage,
			shockwave_origin,
			self,
			slam_shockwave_knockout_damage
		)


func _hide_shockwave_visuals() -> void:
	if shockwave_ring != null:
		shockwave_ring.visible = false
		shockwave_ring.position = Vector2.ZERO
		shockwave_ring.scale = Vector2.ONE
	if shockwave_range_ring != null:
		shockwave_range_ring.visible = false
		shockwave_range_ring.position = Vector2.ZERO
		shockwave_range_ring.scale = Vector2.ONE
	shockwave_targets.clear()
	shockwave_hit_target_ids.clear()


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
		_jiggle_amp = maxf(_jiggle_amp, 0.11)
		_spawn_dust_puff(global_position + Vector2(0.0, 2.0), 0.34 * size_scale, Color(0.92, 0.88, 0.8, 0.55))
		_play_state_animation(&"land")

	if landing_recovery_timer > 0.0:
		landing_recovery_timer = maxf(landing_recovery_timer - delta, 0.0)
		if absf(velocity.x) > 1.0 and not has_safe_floor_ahead(signf(velocity.x), 8.0):
			velocity.x = 0.0
		else:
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
	hop_timer = _jittered_interval(_get_hop_interval_for_state())
	_face_jump_direction(safe_jump.x)
	_jiggle_amp = maxf(_jiggle_amp, 0.08)
	_spawn_dust_puff(global_position + Vector2(0.0, 2.0), 0.28 * size_scale, Color(0.92, 0.88, 0.8, 0.45))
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
	_flash_red_on_damage()
	if _is_slam_committed():
		# The released slam is a committed melee counter: damage still reduces HP,
		# but hit-stun/knockback cannot suppress its telegraphed shockwave.
		return

	hurt_stagger_timer = maxf(hurt_stagger_seconds, 0.0)
	apply_knockback_from(damage_source_position)
	if attack_phase == AttackPhase.WINDUP:
		# A hit before the attack releases cancels its telegraph. After release,
		# the slam's committed leap/charge/recovery resolve without interruption.
		_cancel_windup()
		slam_cooldown_timer = maxf(slam_cooldown_timer, 0.6)
		puff_cooldown_timer = maxf(puff_cooldown_timer, 0.6)
	_play_state_animation(&"hurt")


func _flash_red_on_damage() -> void:
	# One short red flash per hit window replaces the old continuous state-color
	# cycling and coalesces rapid multi-hit attacks into calmer feedback.
	if damage_flash_cooldown_timer > 0.0:
		return
	damage_flash_timer = maxf(damage_flash_seconds, 0.05)
	damage_flash_cooldown_timer = maxf(damage_flash_cooldown_seconds, damage_flash_timer)
	_update_sprite_modulate()


func _is_slam_committed() -> bool:
	return (
		attack == Attack.SLAM
		and (
			attack_phase == AttackPhase.ACTIVE
			or attack_phase == AttackPhase.CHARGE
			or attack_phase == AttackPhase.RECOVER
		)
	)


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


func _init() -> void:
	if puff_projectile_scene == null:
		puff_projectile_scene = load("res://scenes/monsters/spore_projectile.tscn") as PackedScene


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)
	puff_projectile_scene = null


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_apply_state_visual()


func _apply_state_visual() -> void:
	_restore_visual_shape()
	if state_label != null:
		state_label.visible = not CleanModeSystem.is_clean_active(self)
		state_label.text = _get_state_name()


func _restore_visual_shape() -> void:
	_apply_visual_squish(1.0, 1.0, _get_state_color())


func _apply_visual_squish(scale_x: float, scale_y: float, _color: Color) -> void:
	if body_visual != null:
		# The visual pivots at the ground origin, so scaling contracts the body
		# downward toward its base instead of lifting it off the floor.
		body_visual.scale = Vector2(scale_x, scale_y) * size_scale
	# Keep the authored mushroom palette stable through idle/chase/windup states.
	# Damage feedback is the only brief sprite tint; squash/rings signal the other
	# states without repeatedly recoloring the pixel art.
	_update_sprite_modulate()


func _update_sprite_modulate() -> void:
	if mushroom_sprite == null:
		return
	var flash_ratio := clampf(damage_flash_timer / maxf(damage_flash_seconds, 0.05), 0.0, 1.0)
	if _elastic_material != null:
		_elastic_material.set_shader_parameter(&"flash_amount", flash_ratio)
		_elastic_material.set_shader_parameter(&"flash_color", damage_flash_color)
		mushroom_sprite.modulate = Color.WHITE
	else:
		mushroom_sprite.modulate = damage_flash_color if damage_flash_timer > 0.0 else Color.WHITE


func _setup_elastic_shader() -> void:
	if mushroom_sprite == null or MUSHROOM_ELASTIC_SHADER == null:
		return
	_elastic_material = ShaderMaterial.new()
	_elastic_material.shader = MUSHROOM_ELASTIC_SHADER
	_elastic_material.set_shader_parameter(&"atlas_grid", Vector2(4.0, 4.0))
	_elastic_material.set_shader_parameter(&"breath_amp", 0.032)
	_elastic_material.set_shader_parameter(&"spore_glow_color", Color(1.0, 0.88, 0.54, 1.0))
	mushroom_sprite.material = _elastic_material


func _update_elastic_visuals(delta: float) -> void:
	if _elastic_material == null:
		return

	var breath_speed := 2.8 if state == State.IDLE else 4.6
	_breath_phase += delta * breath_speed
	_jiggle_phase += delta * 26.0
	_jiggle_amp = move_toward(_jiggle_amp, 0.0, delta * 0.42)

	# Keep the lean subtle (capped at ±0.085) so the mushroom expresses direction
	# when moving/charging without pulling the trampoline cap off its hitbox.
	var target_bend := 0.0
	if attack == Attack.SLAM and attack_phase == AttackPhase.CHARGE:
		target_bend = 0.0
	elif not is_on_floor() and absf(velocity.x) > 25.0:
		target_bend = clampf(velocity.x / 520.0, -0.085, 0.085)
	elif absf(velocity.x) > 10.0:
		target_bend = clampf(velocity.x / 360.0, -0.06, 0.06)
	elif state == State.IDLE:
		target_bend = sin(_breath_phase * 0.5) * 0.022
	elif focus_target != null and is_instance_valid(focus_target):
		target_bend = signf(focus_target.global_position.x - global_position.x) * 0.035

	_current_bend_x = lerpf(_current_bend_x, target_bend, clampf(delta * 12.0, 0.0, 1.0))

	var target_glow := 0.0
	if attack == Attack.PUFF or attack == Attack.SPORE_RAIN:
		if attack_phase == AttackPhase.WINDUP or attack_phase == AttackPhase.ACTIVE:
			target_glow = 0.55 + 0.35 * (0.5 + 0.5 * sin(_breath_phase * 4.0))
	elif attack == Attack.SLAM and attack_phase == AttackPhase.CHARGE:
		target_glow = 0.65
	_spore_glow_level = move_toward(_spore_glow_level, target_glow, delta * 3.5)

	_elastic_material.set_shader_parameter(&"bend_x", _current_bend_x)
	_elastic_material.set_shader_parameter(&"breath_phase", _breath_phase)
	_elastic_material.set_shader_parameter(&"jiggle_phase", _jiggle_phase)
	_elastic_material.set_shader_parameter(&"jiggle_amp", _jiggle_amp)
	_elastic_material.set_shader_parameter(&"spore_glow", _spore_glow_level)


func _spawn_dust_puff(world_pos: Vector2, fx_scale: float, tint: Color) -> void:
	if not is_inside_tree() or not PIXEL_FX_SCRIPT.has_effect(&"spawn/poof"):
		return
	var parent := _get_projectile_parent()
	if parent == null:
		return
	PIXEL_FX_SCRIPT.spawn(parent, &"spawn/poof", world_pos, {
		"loop": false,
		"auto_free": true,
		"scale": fx_scale,
		"speed_scale": 1.6,
		"unshaded": true,
		"z_index": 8,
		"modulate": tint,
	})


func _spawn_ground_slam_fx() -> void:
	if not is_inside_tree() or not PIXEL_FX_SCRIPT.has_effect(&"impacts/ground-slam"):
		return
	var parent := _get_projectile_parent()
	if parent == null:
		return
	PIXEL_FX_SCRIPT.spawn(parent, &"impacts/ground-slam", shockwave_origin + Vector2(0.0, 6.0), {
		"loop": false,
		"auto_free": true,
		"scale": 0.72 * size_scale,
		"speed_scale": 1.5,
		"unshaded": true,
		"z_index": 12,
		"modulate": Color(1.0, 0.94, 0.82, 0.9),
	})


func _spawn_spore_crown_fx() -> void:
	if not is_inside_tree():
		return
	var parent := _get_projectile_parent()
	if parent == null:
		return
	var crown_pos := global_position + Vector2(0.0, -34.0 * size_scale)
	# Soft cream-gold pollen puff straight from the cap vent (no extra mushroom sprite!).
	if PIXEL_FX_SCRIPT.has_effect(&"spawn/poof"):
		PIXEL_FX_SCRIPT.spawn(parent, &"spawn/poof", crown_pos, {
			"loop": false,
			"auto_free": true,
			"scale": 0.34 * size_scale,
			"speed_scale": 1.65,
			"unshaded": true,
			"z_index": 12,
			"modulate": Color(1.0, 0.92, 0.68, 0.72),
		})
	var pollen := CPUParticles2D.new()
	pollen.name = "SporeVentBurst"
	pollen.position = crown_pos
	pollen.z_index = 13
	pollen.one_shot = true
	pollen.explosiveness = 0.85
	pollen.amount = 10
	pollen.lifetime = 0.45
	pollen.direction = Vector2(0.0, -1.0)
	pollen.spread = 52.0
	pollen.gravity = Vector2(0.0, 120.0)
	pollen.initial_velocity_min = 45.0 * size_scale
	pollen.initial_velocity_max = 105.0 * size_scale
	pollen.scale_amount_min = 1.8 * size_scale
	pollen.scale_amount_max = 3.2 * size_scale
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.96, 0.72, 0.95),
		Color(0.98, 0.76, 0.68, 0.6),
		Color(0.92, 0.6, 0.65, 0.0),
	])
	pollen.color_ramp = ramp
	parent.add_child(pollen)
	pollen.emitting = true
	var cleanup := pollen.create_tween()
	cleanup.tween_interval(0.6)
	cleanup.tween_callback(Callable(pollen, "queue_free"))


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
	if mushroom_sprite == null or animation_name == &"":
		return
	match animation_name:
		&"spore_puff":
			_play_mushroom_animation(&"spores_intro")
		&"small_hop", &"big_hop", &"slam_leap":
			_play_mushroom_animation(&"jump_rise")
		&"land", &"slam_land":
			_play_mushroom_animation(&"jump_land")
		&"cap_bounce":
			_play_mushroom_animation(&"cap_bounce")
		_:
			_play_mushroom_animation(&"idle")


func _play_mushroom_animation(animation_name: StringName) -> void:
	if (
		mushroom_sprite == null
		or mushroom_sprite.sprite_frames == null
		or not mushroom_sprite.sprite_frames.has_animation(animation_name)
	):
		return
	if mushroom_sprite.animation == animation_name and mushroom_sprite.is_playing():
		return
	mushroom_sprite.play(animation_name)


func _on_mushroom_animation_finished() -> void:
	if mushroom_sprite == null or mushroom_sprite.animation != &"spores_intro":
		return
	if attack_phase == AttackPhase.ACTIVE and (attack == Attack.PUFF or attack == Attack.SPORE_RAIN):
		_play_mushroom_animation(&"spores_loop")
	else:
		_play_mushroom_animation(&"idle")
