class_name SlimeBoss
extends Monster

## Standalone uncanny apex Slime Boss.
## Extends Monster with:
## - Pixel-snapped gelatinous body shader + 2-layer SDF procedural limbs & tentacles
## - Extruded ballistic-aiming Slime Launcher cannon (spawns Slimes up to cap, else acid globs)
## - Procedural pixel-art Bite Maw with translucent fangs
## - Terrain-only wall/ceiling Spider-Slime Skittering with articulated 2-bone IK legs
## - Multicolor attack telegraphs & Phase 2 escalation below 50% HP

enum State {
	IDLE,
	STALK,
	SLIME_LAUNCHER,
	BITE_LUNGE,
	TENTACLE_ATTACK,
	SPIDER_SKITTER,
	STAGGER,
	DEAD,
}

enum AttackPhase {
	NONE,
	WINDUP,
	ACTIVE,
	RECOVER,
}

enum TentacleStyle {
	WHIP,
	OVERHEAD_SLAM,
}

const BODY_SHADER_PATH := "res://shaders/slime_boss_body.gdshader"
const APPENDAGES_SHADER_PATH := "res://shaders/slime_boss_appendages.gdshader"
const DEFAULT_MINION_SCENE: PackedScene = preload("res://scenes/monsters/slime.tscn")
const DEFAULT_GLOB_SCENE: PackedScene = preload("res://scenes/monsters/slime_boss_glob.tscn")
const BODY_RADIUS := 52.0
const BLOB_GEL_ALPHA := 0.90
const MAX_APPENDAGE_SEGMENTS := 12

@export_group("Senses & Director")
@export_range(120.0, 1800.0, 10.0, "suffix:px") var aggro_radius: float = 760.0
@export_range(60.0, 420.0, 5.0, "suffix:px") var close_range: float = 175.0
@export_range(160.0, 800.0, 5.0, "suffix:px") var mid_range: float = 400.0
@export_range(0.1, 10.0, 0.1, "suffix:s") var focus_refresh_seconds: float = 1.2
@export_range(0.3, 5.0, 0.05, "suffix:s") var base_attack_cooldown: float = 1.25
@export_range(0.1, 0.9, 0.05) var phase2_hp_ratio: float = 0.5
@export_range(0.35, 1.0, 0.02) var phase2_cooldown_scale: float = 0.68

@export_group("Movement & Surface Cling")
@export var gravity: float = 1500.0
@export var stalk_slide_speed: float = 96.0
@export var stalk_hop_horizontal_speed: float = 230.0
@export var stalk_hop_vertical_speed: float = 440.0
@export var spider_skitter_speed: float = 265.0
@export_range(0.6, 10.0, 0.1, "suffix:s") var spider_skitter_duration: float = 4.4
@export var spider_drop_slam_speed: float = 680.0
@export_flags_2d_physics var terrain_surface_mask: int = 1
@export_range(56.0, 160.0, 2.0, "suffix:px") var surface_probe_distance: float = 82.0
@export var surface_adhesion_speed: float = 115.0

@export_group("Slime Launcher")
@export var minion_scene: PackedScene = DEFAULT_MINION_SCENE
@export var glob_scene: PackedScene = DEFAULT_GLOB_SCENE
@export_range(0, 12, 1) var max_active_minions: int = 4
@export_range(1, 5, 1) var launcher_shots_phase1: int = 2
@export_range(1, 6, 1) var launcher_shots_phase2: int = 3
@export_range(0.2, 2.0, 0.02, "suffix:s") var launcher_windup_seconds: float = 0.68
@export_range(0.15, 1.5, 0.02, "suffix:s") var launcher_shot_interval_seconds: float = 0.40
@export_range(0.15, 1.5, 0.02, "suffix:s") var launcher_recover_seconds: float = 0.52
@export_range(180.0, 1200.0, 10.0, "suffix:px/s") var launcher_min_speed: float = 320.0
@export_range(300.0, 1600.0, 10.0, "suffix:px/s") var launcher_max_speed: float = 780.0
@export_range(0.0, 0.75, 0.05) var launcher_lead_factor: float = 0.25
@export_range(0.0, 20.0, 0.5, "suffix:deg") var launcher_angle_spread_deg: float = 5.5

@export_group("Bite Lunge")
@export var bite_damage: float = 2.5
@export var bite_knockout_damage: float = 24.0
@export_range(0.2, 1.5, 0.02, "suffix:s") var bite_windup_seconds: float = 0.52
@export var bite_lunge_speed: float = 470.0
@export_range(0.1, 0.8, 0.02, "suffix:s") var bite_active_seconds: float = 0.26
@export_range(0.15, 1.5, 0.02, "suffix:s") var bite_recover_seconds: float = 0.50

@export_group("Tentacle Attack")
@export var tentacle_damage: float = 2.0
@export var tentacle_knockout_damage: float = 22.0
@export_range(0.2, 1.5, 0.02, "suffix:s") var tentacle_windup_seconds: float = 0.56
@export_range(0.1, 0.8, 0.02, "suffix:s") var tentacle_active_seconds: float = 0.28
@export_range(0.15, 1.5, 0.02, "suffix:s") var tentacle_recover_seconds: float = 0.52
@export_range(80.0, 260.0, 4.0, "suffix:px") var tentacle_whip_reach: float = 172.0
@export_range(60.0, 220.0, 4.0, "suffix:px") var tentacle_slam_reach: float = 128.0

@export_group("Stagger & Death")
@export_range(4.0, 500.0, 1.0) var stagger_damage_threshold: float = 180.0
@export_range(0.2, 2.5, 0.05, "suffix:s") var stagger_duration_seconds: float = 0.80
@export_range(0.3, 3.0, 0.05, "suffix:s") var death_melt_seconds: float = 1.15
@export_range(0.2, 2.5, 0.05, "suffix:s") var death_fade_seconds: float = 0.65

@export_group("Multicolor Telegraphs")
@export var idle_color: Color = Color(0.22, 0.72, 0.44, 0.90)
@export var launcher_telegraph_color: Color = Color(0.40, 0.98, 0.26, 0.92)
@export var bite_telegraph_color: Color = Color(0.96, 0.18, 0.22, 0.92)
@export var tentacle_telegraph_color: Color = Color(1.0, 0.74, 0.14, 0.92)
@export var spider_telegraph_color: Color = Color(0.76, 0.26, 0.94, 0.92)
@export var phase2_tint_color: Color = Color(0.28, 0.68, 0.56, 0.90)
@export var dead_color: Color = Color(0.24, 0.30, 0.28, 0.86)

@export_group("Boss Jelly Feel")
@export_range(30.0, 400.0, 5.0) var spring_stiffness: float = 125.0
@export_range(1.0, 40.0, 0.5) var spring_damping: float = 8.5
@export_range(0.0, 0.8, 0.01) var landing_squish_strength: float = 0.38
@export_range(0.5, 20.0, 0.5) var color_blend_speed: float = 6.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var body_sprite: CanvasItem = get_node_or_null("BodyVisual/BodySprite") as CanvasItem
@onready var back_appendages: CanvasItem = get_node_or_null("BodyVisual/BackAppendages") as CanvasItem
@onready var front_appendages: CanvasItem = get_node_or_null("BodyVisual/FrontAppendages") as CanvasItem
@onready var shadow_polygon: Polygon2D = get_node_or_null("BodyVisual/Shadow") as Polygon2D
@onready var tentacle_hitbox: Area2D = get_node_or_null("TentacleHitbox") as Area2D
@onready var tentacle_hitbox_shape: CollisionShape2D = get_node_or_null("TentacleHitbox/CollisionShape2D") as CollisionShape2D
@onready var bite_hitbox: Area2D = get_node_or_null("BiteHitbox") as Area2D
@onready var bite_hitbox_shape: CollisionShape2D = get_node_or_null("BiteHitbox/CollisionShape2D") as CollisionShape2D

var state: State = State.IDLE
var attack_phase: AttackPhase = AttackPhase.NONE
var tentacle_style: TentacleStyle = TentacleStyle.WHIP
var focus_target: Node2D = null
var phase2_active: bool = false
var is_clinging_surface: bool = false
var surface_normal: Vector2 = Vector2.UP

var rng := RandomNumberGenerator.new()

var _focus_refresh_timer: float = 0.0
var _attack_cooldown_timer: float = 0.8
var _phase_timer: float = 0.0
var _phase_duration: float = 0.5
var _stalk_hop_timer: float = 1.6
var _stagger_damage_accum: float = 0.0
var _last_attack_state: State = State.IDLE
var _pending_combo_state: State = State.IDLE
var _facing_dir: float = 1.0
var _look_offset: Vector2 = Vector2.ZERO

# Launcher runtime state.
var _launcher_shots_remaining: int = 0
var _launcher_shot_timer: float = 0.0
var _launcher_from_cling: bool = false
var _spawned_minions: Array[Node] = []

# Spider-skitter runtime state.
var _spider_timer: float = 0.0
var _spider_tangent_sign: float = 1.0
var _spider_drop_slam_active: bool = false
var _spider_wall_time: float = 0.0
var _spider_retarget_timer: float = 0.0

# Active attack hitbox tracking (prevents multi-hits per strike & gates instantaneously).
var _attack_hit_ids: Dictionary = {}
var _tentacle_hitbox_active: bool = false
var _bite_hitbox_active: bool = false

# Seamless player-aimed gelatinous whip state (shader virtual-pixel coordinates: +Y UP, ground y = 0).
var _tentacle_aim_dir: Vector2 = Vector2.RIGHT
var _whip_active: float = 0.0
var _whip_wave_phase: float = 0.0
var _whip_pts_shader: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _whip_radii_shader: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _whip_bounds_shader: Vector4 = Vector4(-10.0, 0.0, 10.0, 10.0)
var _whip_drops_shader: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _whip_drop_r_shader: Array[float] = [0.0, 0.0, 0.0]
var _whip_recover_progress: float = 0.0

# Shader materials (isolated per instance).
var _body_mat: ShaderMaterial
var _back_mat: ShaderMaterial
var _front_mat: ShaderMaterial

# Visual spring-damper & procedural animation state.
var _squish_y: float = 1.0
var _squish_velocity: float = 0.0
var _target_squish_y: float = 1.0
var _lean_x: float = 0.0
var _wobble_amplitude: float = 0.0
var _wobble_phase: float = 0.0
var _impact_dir: float = 0.0
var _melt_amount: float = 0.0
var _airborne_amount: float = 0.0
var _spider_lift: float = 0.0
var _phase2_visual: float = 0.0
var _hurt_flash: float = 0.0
var _eye_squint: float = 0.0
var _cannon_extend: float = 0.0
var _cannon_angle: float = -0.6
var _cannon_charge: float = 0.0
var _cannon_recoil: float = 0.0
var _maw_open: float = 0.0
var _maw_chomp: float = 0.0
var _telegraph_glow: float = 0.0
var _target_telegraph_glow: float = 0.0
var _current_color: Color = Color(0.22, 0.72, 0.44, 0.90)
var _target_color: Color = Color(0.22, 0.72, 0.44, 0.90)
var _current_telegraph_color: Color = Color(0.40, 0.98, 0.26, 1.0)
var _target_telegraph_color: Color = Color(0.40, 0.98, 0.26, 1.0)
var _breath_time: float = 0.0
var _gait_phase: float = 0.0
var _spider_leg_extend: float = 0.0
var _tentacle_extend: float = 0.0
var _tentacle_strike_progress: float = 0.0
var _was_airborne: bool = false
var _last_airborne_vy: float = 0.0
var _shadow_base_alpha: float = 0.26
var _ooze_particles: CPUParticles2D

# Death drop & melt state (runs in _process so boss drops cleanly from ceiling/wall before melting).
var _death_phase: int = 0
var _death_fall_vy: float = 0.0
var _death_floor_y: float = 0.0
var _death_melt_timer: float = 0.0
var _death_fade_timer: float = 0.0
var _death_burst_done: bool = false

# 6 articulated spider legs: 4 back (indices 0, 1, 4, 5) + 2 front (indices 2, 3).
var _legs: Array[Dictionary] = []


func _ready() -> void:
	super._ready()
	add_to_group(&"boss")
	add_to_group(&"slime_boss")
	add_to_group(&"rope_attachable")
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.slime"
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	_facing_dir = -1.0 if rng.randf() < 0.5 else 1.0
	if shadow_polygon != null:
		_shadow_base_alpha = shadow_polygon.color.a
	_init_materials()
	_init_legs()
	_init_ooze_trail()
	_disable_attack_hitboxes()
	_current_color = _with_gel_alpha(idle_color)
	_target_color = _current_color
	_current_telegraph_color = launcher_telegraph_color
	_target_telegraph_color = launcher_telegraph_color
	_push_all_shader_uniforms()


func _init_materials() -> void:
	var t_off := rng.randf_range(0.0, 60.0)
	_body_mat = _ensure_unique_shader_material(body_sprite, BODY_SHADER_PATH)
	_back_mat = _ensure_unique_shader_material(back_appendages, APPENDAGES_SHADER_PATH)
	_front_mat = _ensure_unique_shader_material(front_appendages, APPENDAGES_SHADER_PATH)
	if _body_mat != null:
		_body_mat.set_shader_parameter(&"time_offset", t_off)
	if _back_mat != null:
		_back_mat.set_shader_parameter(&"time_offset", t_off)
		_back_mat.set_shader_parameter(&"depth_tint", 0.84)
	if _front_mat != null:
		_front_mat.set_shader_parameter(&"time_offset", t_off)
		_front_mat.set_shader_parameter(&"depth_tint", 1.0)


func _ensure_unique_shader_material(target_node: CanvasItem, shader_path: String) -> ShaderMaterial:
	if target_node == null:
		return null
	var mat: ShaderMaterial
	if target_node.material is ShaderMaterial:
		mat = (target_node.material as ShaderMaterial).duplicate() as ShaderMaterial
	else:
		var shader := ResourceLoader.load(shader_path, "Shader") as Shader
		if shader == null:
			return null
		mat = ShaderMaterial.new()
		mat.shader = shader
	mat.resource_local_to_scene = true
	target_node.material = mat
	return mat


func _init_legs() -> void:
	_legs.clear()
	# Layout in BodyVisual local coordinates (y = +52 is surface contact):
	# [0] far-left rear (back), [1] mid-left (back), [2] front-left (front),
	# [3] front-right (front), [4] mid-right (back), [5] far-right rear (back).
	var specs := [
		{"hip": Vector2(-42.0, 4.0),  "foot": Vector2(-118.0, 52.0), "bend": -1.0, "layer": 0, "phase": 0.0, "l1": 62.0, "l2": 72.0},
		{"hip": Vector2(-34.0, 10.0), "foot": Vector2(-88.0, 52.0),  "bend": -1.0, "layer": 0, "phase": PI,  "l1": 52.0, "l2": 60.0},
		{"hip": Vector2(-24.0, 18.0), "foot": Vector2(-58.0, 52.0),  "bend": -1.0, "layer": 1, "phase": 0.0, "l1": 44.0, "l2": 50.0},
		{"hip": Vector2(24.0, 18.0),  "foot": Vector2(58.0, 52.0),   "bend": 1.0,  "layer": 1, "phase": PI,  "l1": 44.0, "l2": 50.0},
		{"hip": Vector2(34.0, 10.0),  "foot": Vector2(88.0, 52.0),   "bend": 1.0,  "layer": 0, "phase": 0.0, "l1": 52.0, "l2": 60.0},
		{"hip": Vector2(42.0, 4.0),   "foot": Vector2(118.0, 52.0),  "bend": 1.0,  "layer": 0, "phase": PI,  "l1": 62.0, "l2": 72.0},
	]
	for spec in specs:
		_legs.append(spec)


func _init_ooze_trail() -> void:
	if body_visual == null:
		return
	_ooze_particles = CPUParticles2D.new()
	_ooze_particles.name = "OozeTrail"
	_ooze_particles.position = Vector2(0.0, 44.0)
	_ooze_particles.amount = 10
	_ooze_particles.lifetime = 0.55
	_ooze_particles.local_coords = false
	_ooze_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_ooze_particles.emission_rect_extents = Vector2(42.0, 4.0)
	_ooze_particles.direction = Vector2(0.0, -1.0)
	_ooze_particles.spread = 70.0
	_ooze_particles.gravity = Vector2(0.0, 160.0)
	_ooze_particles.initial_velocity_min = 6.0
	_ooze_particles.initial_velocity_max = 26.0
	_ooze_particles.scale_amount_min = 2.0
	_ooze_particles.scale_amount_max = 4.0
	_ooze_particles.emitting = false
	body_visual.add_child(_ooze_particles)


func get_body_center() -> Vector2:
	return global_position + Vector2(0.0, -BODY_RADIUS)


func get_active_minion_count() -> int:
	var alive_list: Array[Node] = []
	for minion in _spawned_minions:
		if minion != null and is_instance_valid(minion) and not bool(minion.get("dead")):
			alive_list.append(minion)
	_spawned_minions = alive_list
	return _spawned_minions.size()


func _physics_process(delta: float) -> void:
	if dead or state == State.DEAD:
		return

	_attack_cooldown_timer = maxf(_attack_cooldown_timer - delta, 0.0)
	_refresh_focus_target(delta)
	process_touch_damage(delta)

	if not is_clinging_surface:
		apply_gravity(delta, gravity)
	var velocity_after_gravity := velocity

	match state:
		State.IDLE:
			_process_idle(delta)
		State.STALK:
			_process_stalk(delta)
		State.SLIME_LAUNCHER:
			_process_slime_launcher(delta)
		State.BITE_LUNGE:
			_process_bite_lunge(delta)
		State.TENTACLE_ATTACK:
			_process_tentacle_attack(delta)
		State.SPIDER_SKITTER:
			_process_spider_skitter(delta)
		State.STAGGER:
			_process_stagger(delta)

	if not is_clinging_surface and not is_on_floor():
		_was_airborne = true
		_last_airborne_vy = maxf(_last_airborne_vy, velocity.y)

	_move_with_rope(delta, velocity_after_gravity)
	_check_floor_landing()
	_update_visuals(delta)


func _process(delta: float) -> void:
	if not dead and state != State.DEAD:
		return
	_process_death_sequence(delta)


func _move_with_rope(delta: float, velocity_after_gravity: Vector2) -> void:
	if is_clinging_surface:
		motion_mode = MOTION_MODE_FLOATING
		move_and_slide()
		return

	motion_mode = MOTION_MODE_GROUNDED
	up_direction = Vector2.UP
	velocity = Rope.finalize_attached_body_velocity(
		self,
		velocity,
		velocity_after_gravity,
		delta
	)
	move_and_slide()


func _check_floor_landing() -> void:
	if is_clinging_surface or not is_on_floor():
		return
	if not _was_airborne:
		return

	_was_airborne = false
	var impact_vy := _last_airborne_vy
	_last_airborne_vy = 0.0
	var ratio := clampf(impact_vy / 640.0, 0.35, 1.45)
	var splat := landing_squish_strength * ratio
	_squish_y = minf(_squish_y, clampf(1.0 - splat * 0.72, 0.56, 0.92))
	_squish_velocity -= splat * 11.5
	_wobble_amplitude = maxf(_wobble_amplitude, clampf(0.35 + splat * 1.1, 0.0, 1.25))

	if _spider_drop_slam_active:
		_spider_drop_slam_active = false
		_trigger_drop_slam_impact()


func _trigger_drop_slam_impact() -> void:
	apply_radial_damage(118.0, tentacle_damage, tentacle_knockout_damage, global_position, self)
	_spawn_goo_burst(global_position + Vector2(0.0, -8.0), 14, _current_color)
	_wobble_amplitude = 1.15
	_squish_velocity -= 6.5
	# Phase 2 combo: ceiling drop-slam can chain quickly into a close-range bite or whip!
	if phase2_active and focus_target != null and is_instance_valid(focus_target):
		var dist := global_position.distance_to(focus_target.global_position)
		if dist <= close_range * 1.15:
			_pending_combo_state = State.BITE_LUNGE if rng.randf() < 0.55 else State.TENTACLE_ATTACK
			_attack_cooldown_timer = 0.25


func _refresh_focus_target(delta: float) -> void:
	_focus_refresh_timer = maxf(_focus_refresh_timer - delta, 0.0)
	if focus_target != null and (not is_instance_valid(focus_target) or not is_valid_target(focus_target)):
		focus_target = null
		_focus_refresh_timer = 0.0
	elif focus_target != null and global_position.distance_to(focus_target.global_position) > aggro_radius * 1.35:
		focus_target = null
		_focus_refresh_timer = 0.0

	if _focus_refresh_timer > 0.0:
		return
	_focus_refresh_timer = maxf(focus_refresh_seconds, 0.1)
	focus_target = get_closest_target(aggro_radius)


func _face_target() -> void:
	if focus_target == null or not is_instance_valid(focus_target):
		return
	var dx := focus_target.global_position.x - global_position.x
	if absf(dx) > 6.0:
		_facing_dir = signf(dx)


# ---------------------------------------------------------------------------
# Boss AI State Machine & Weighted Attack Director
# ---------------------------------------------------------------------------

func _enter_state(new_state: State) -> void:
	if state == State.DEAD:
		return

	_disable_attack_hitboxes()
	_attack_hit_ids.clear()
	state = new_state
	attack_phase = AttackPhase.NONE
	_phase_timer = 0.0
	_phase_duration = 0.1
	_target_telegraph_glow = 0.0
	_target_squish_y = 1.0

	match new_state:
		State.IDLE:
			_release_surface_cling()
			_target_color = _with_gel_alpha(_get_base_idle_color())
		State.STALK:
			_release_surface_cling()
			_target_color = _with_gel_alpha(_get_base_idle_color())
			_stalk_hop_timer = rng.randf_range(1.1, 2.0)
		State.SLIME_LAUNCHER:
			_last_attack_state = State.SLIME_LAUNCHER
			attack_phase = AttackPhase.WINDUP
			_phase_duration = maxf(launcher_windup_seconds * _get_phase_speed_scale(), 0.2)
			_phase_timer = _phase_duration
			_launcher_shots_remaining = launcher_shots_phase2 if phase2_active else launcher_shots_phase1
			_launcher_shot_timer = 0.0
			_launcher_from_cling = is_clinging_surface
			_target_color = _with_gel_alpha(_get_base_idle_color().lerp(launcher_telegraph_color, 0.48))
			_target_telegraph_color = launcher_telegraph_color
			_target_telegraph_glow = 0.92
			_face_target()
		State.BITE_LUNGE:
			_release_surface_cling()
			_last_attack_state = State.BITE_LUNGE
			attack_phase = AttackPhase.WINDUP
			_phase_duration = maxf(bite_windup_seconds * _get_phase_speed_scale(), 0.2)
			_phase_timer = _phase_duration
			_target_color = _with_gel_alpha(_get_base_idle_color().lerp(bite_telegraph_color, 0.56))
			_target_telegraph_color = bite_telegraph_color
			_target_telegraph_glow = 1.0
			_face_target()
			velocity.x = -_facing_dir * 75.0
		State.TENTACLE_ATTACK:
			_release_surface_cling()
			_last_attack_state = State.TENTACLE_ATTACK
			attack_phase = AttackPhase.WINDUP
			_phase_duration = maxf(tentacle_windup_seconds * _get_phase_speed_scale(), 0.2)
			_phase_timer = _phase_duration
			_tentacle_strike_progress = 0.0
			_whip_recover_progress = 0.0
			_target_color = _with_gel_alpha(_get_base_idle_color().lerp(tentacle_telegraph_color, 0.52))
			_target_telegraph_color = tentacle_telegraph_color
			_target_telegraph_glow = 0.95
			_face_target()
			_update_tentacle_aim_dir(1.0)
			var dist := global_position.distance_to(focus_target.global_position) if (focus_target != null and is_instance_valid(focus_target)) else 150.0
			tentacle_style = TentacleStyle.OVERHEAD_SLAM if (dist < 100.0 and rng.randf() < 0.35) else TentacleStyle.WHIP
		State.SPIDER_SKITTER:
			_last_attack_state = State.SPIDER_SKITTER
			attack_phase = AttackPhase.ACTIVE
			_spider_timer = maxf(spider_skitter_duration * (1.22 if phase2_active else 1.0), 1.0)
			_spider_wall_time = 0.0
			_spider_retarget_timer = 0.65
			_spider_drop_slam_active = false
			is_clinging_surface = true
			surface_normal = Vector2.UP
			_face_target()
			_spider_tangent_sign = _facing_dir
			_target_color = _with_gel_alpha(_get_base_idle_color().lerp(spider_telegraph_color, 0.55))
			_target_telegraph_color = spider_telegraph_color
			_target_telegraph_glow = 0.78
			_squish_velocity += 3.5
		State.STAGGER:
			_release_surface_cling()
			attack_phase = AttackPhase.RECOVER
			_phase_duration = maxf(stagger_duration_seconds, 0.25)
			_phase_timer = _phase_duration
			_pending_combo_state = State.IDLE
			_target_color = _with_gel_alpha(_get_base_idle_color())
			_target_telegraph_glow = 0.0
			_wobble_amplitude = 1.15
			_squish_velocity -= 5.2
			_eye_squint = 1.0
		State.DEAD:
			_release_surface_cling()
			_disable_attack_hitboxes()
			_target_color = _with_gel_alpha(dead_color)
			_target_telegraph_glow = 0.0


func _get_base_idle_color() -> Color:
	return phase2_tint_color if phase2_active else idle_color


func _get_phase_speed_scale() -> float:
	return clampf(phase2_cooldown_scale, 0.4, 1.0) if phase2_active else 1.0


func _finish_attack_to_stalk() -> void:
	_disable_attack_hitboxes()
	if _pending_combo_state != State.IDLE and focus_target != null and is_instance_valid(focus_target):
		var next_combo := _pending_combo_state
		_pending_combo_state = State.IDLE
		_enter_state(next_combo)
		return
	_attack_cooldown_timer = maxf(base_attack_cooldown * _get_phase_speed_scale(), 0.35)
	_enter_state(State.STALK)


func _select_next_attack() -> State:
	if _pending_combo_state != State.IDLE:
		var combo := _pending_combo_state
		_pending_combo_state = State.IDLE
		return combo

	if focus_target == null or not is_instance_valid(focus_target):
		return State.STALK

	var dist := global_position.distance_to(focus_target.global_position)
	var weights: Dictionary = {
		State.BITE_LUNGE: 1.0,
		State.TENTACLE_ATTACK: 1.0,
		State.SLIME_LAUNCHER: 1.0,
		State.SPIDER_SKITTER: 1.0,
	}

	if dist <= close_range:
		weights[State.BITE_LUNGE] = 3.1
		weights[State.TENTACLE_ATTACK] = 3.0
		weights[State.SPIDER_SKITTER] = 2.4 if phase2_active else 1.65
		weights[State.SLIME_LAUNCHER] = 0.55
	elif dist <= mid_range:
		weights[State.TENTACLE_ATTACK] = 2.3
		weights[State.BITE_LUNGE] = 1.4
		weights[State.SLIME_LAUNCHER] = 2.4
		weights[State.SPIDER_SKITTER] = 3.5 if _has_nearby_climbable_surface() else 2.7
	else:
		weights[State.SLIME_LAUNCHER] = 3.2
		weights[State.SPIDER_SKITTER] = 3.6
		weights[State.TENTACLE_ATTACK] = 0.8
		weights[State.BITE_LUNGE] = 0.4

	# Avoid immediate back-to-back repeats for varied boss pacing.
	if weights.has(_last_attack_state):
		weights[_last_attack_state] = float(weights[_last_attack_state]) * 0.15

	var total := 0.0
	for k in weights.keys():
		total += float(weights[k])
	if total <= 0.001:
		return State.SLIME_LAUNCHER

	var roll := rng.randf() * total
	var accum := 0.0
	for k in weights.keys():
		accum += float(weights[k])
		if roll <= accum:
			return k as State
	return State.SLIME_LAUNCHER


func _process_idle(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 420.0 * delta)
	if focus_target != null and is_instance_valid(focus_target):
		_enter_state(State.STALK)


func _process_stalk(delta: float) -> void:
	if focus_target == null or not is_instance_valid(focus_target):
		_enter_state(State.IDLE)
		return

	_face_target()
	if _attack_cooldown_timer <= 0.0 and is_on_floor():
		var chosen := _select_next_attack()
		if chosen != State.STALK:
			_enter_state(chosen)
			return

	if is_on_floor():
		_stalk_hop_timer = maxf(_stalk_hop_timer - delta, 0.0)
		var move_dir := _facing_dir
		if not has_safe_floor_ahead(move_dir, 14.0):
			velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
		else:
			velocity.x = move_toward(velocity.x, move_dir * stalk_slide_speed, 320.0 * delta)

		if _stalk_hop_timer <= 0.0:
			_stalk_hop_timer = rng.randf_range(1.6, 2.6) * _get_phase_speed_scale()
			var desired_hop := Vector2(move_dir * stalk_hop_horizontal_speed, -stalk_hop_vertical_speed)
			var safe_hop := find_safe_jump_velocity(desired_hop, gravity, false)
			if safe_hop != Vector2.ZERO:
				velocity = safe_hop
				_was_airborne = true
				_squish_velocity += 3.8
				_wobble_amplitude = maxf(_wobble_amplitude, 0.45)


# ---------------------------------------------------------------------------
# Attack 1: Slime Launcher (Ballistic Aiming Cannon + Minion Cap / Acid Glob)
# ---------------------------------------------------------------------------

func _process_slime_launcher(delta: float) -> void:
	if is_clinging_surface:
		# Hold firm on wall/ceiling while aiming & firing.
		velocity = -surface_normal * (surface_adhesion_speed * 0.5)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 560.0 * delta)

	_update_cannon_aim(delta)

	match attack_phase:
		AttackPhase.WINDUP:
			_phase_timer = maxf(_phase_timer - delta, 0.0)
			var p := 1.0 - (_phase_timer / maxf(_phase_duration, 0.05))
			_target_squish_y = lerpf(0.96, 0.84, p)
			_cannon_charge = clampf(p, 0.0, 1.0)
			if _phase_timer <= 0.0:
				attack_phase = AttackPhase.ACTIVE
				_launcher_shot_timer = 0.0
		AttackPhase.ACTIVE:
			_launcher_shot_timer = maxf(_launcher_shot_timer - delta, 0.0)
			var interval := maxf(launcher_shot_interval_seconds * _get_phase_speed_scale(), 0.15)
			_cannon_charge = clampf(1.0 - (_launcher_shot_timer / interval), 0.0, 1.0)
			if _launcher_shot_timer <= 0.0:
				_fire_slime_launcher_shot()
				_launcher_shots_remaining -= 1
				if _launcher_shots_remaining <= 0:
					attack_phase = AttackPhase.RECOVER
					_phase_duration = maxf(launcher_recover_seconds * _get_phase_speed_scale(), 0.15)
					_phase_timer = _phase_duration
					_target_telegraph_glow = 0.0
					_cannon_charge = 0.0
				else:
					_launcher_shot_timer = interval
		AttackPhase.RECOVER:
			_phase_timer = maxf(_phase_timer - delta, 0.0)
			_target_squish_y = 1.0
			if _phase_timer <= 0.0:
				if _launcher_from_cling:
					_launcher_from_cling = false
					# Drop off wall/ceiling cleanly after perched barrage!
					_release_surface_cling()
					if phase2_active and surface_normal.y > 0.5:
						_spider_drop_slam_active = true
						velocity.y = spider_drop_slam_speed * 0.75
				_finish_attack_to_stalk()


func _update_cannon_aim(delta: float) -> void:
	var muzzle_world := _get_cannon_muzzle_world_position()
	var target_pos := get_body_center() + Vector2(_facing_dir * 260.0, -40.0)
	var target_vel := Vector2.ZERO
	if focus_target != null and is_instance_valid(focus_target):
		target_pos = focus_target.global_position + Vector2(0.0, -28.0)
		if focus_target is CharacterBody2D:
			target_vel = (focus_target as CharacterBody2D).velocity
		_face_target()

	var launch_vel := compute_ballistic_launch_velocity(muzzle_world, target_pos, target_vel, gravity)
	var world_angle := launch_vel.angle()
	var local_angle := wrapf(world_angle - (body_visual.rotation if body_visual != null else 0.0), -PI, PI)
	_cannon_angle = lerp_angle(_cannon_angle, local_angle, clampf(delta * 9.5, 0.0, 1.0))


func compute_ballistic_launch_velocity(
	muzzle_world: Vector2,
	target_world: Vector2,
	target_vel: Vector2 = Vector2.ZERO,
	proj_gravity: float = 1500.0
) -> Vector2:
	var dist := muzzle_world.distance_to(target_world)
	var flight_t := clampf(dist / 460.0, 0.36, 1.05)
	var aim_pos := target_world + target_vel * (launcher_lead_factor * flight_t)
	var dx := aim_pos.x - muzzle_world.x
	var dy := aim_pos.y - muzzle_world.y
	var vx := dx / flight_t
	var vy := (dy - 0.5 * proj_gravity * flight_t * flight_t) / flight_t
	var vel := Vector2(vx, vy)
	var speed := vel.length()
	if speed < 0.001:
		vel = Vector2(_facing_dir, -0.8).normalized() * launcher_min_speed
	else:
		vel = vel.normalized() * clampf(speed, launcher_min_speed, launcher_max_speed)
	return vel


func _get_cannon_muzzle_world_position() -> Vector2:
	var dir_local := Vector2(cos(_cannon_angle), sin(_cannon_angle))
	# Dome anchor in BodyVisual local space (center = 0,0; ground = 0,+52; dome top ~ 0,-26).
	var local_muzzle := Vector2(_lean_x * 16.0, 2.0) + dir_local * 70.0
	if body_visual != null:
		return body_visual.to_global(local_muzzle)
	return get_body_center() + local_muzzle


func _fire_slime_launcher_shot() -> Node:
	if not is_inside_tree():
		return null
	var parent_node := get_parent()
	if parent_node == null:
		return null

	var muzzle_world := _get_cannon_muzzle_world_position()
	var target_pos := get_body_center() + Vector2(_facing_dir * 260.0, -30.0)
	var target_vel := Vector2.ZERO
	if focus_target != null and is_instance_valid(focus_target):
		target_pos = focus_target.global_position + Vector2(0.0, -28.0)
		if focus_target is CharacterBody2D:
			target_vel = (focus_target as CharacterBody2D).velocity

	var spawn_minion := (minion_scene != null) and (get_active_minion_count() < max_active_minions)
	var proj_gravity := gravity if spawn_minion else 1100.0
	var launch_vel := compute_ballistic_launch_velocity(muzzle_world, target_pos, target_vel, proj_gravity)
	var spread_rad := deg_to_rad(rng.randf_range(-launcher_angle_spread_deg, launcher_angle_spread_deg))
	launch_vel = launch_vel.rotated(spread_rad)

	var spawned: Node = null
	if spawn_minion:
		var minion := minion_scene.instantiate() as Node2D
		if minion != null:
			parent_node.add_child(minion)
			minion.global_position = muzzle_world + Vector2(0.0, 18.0)
			if minion is CharacterBody2D:
				(minion as CharacterBody2D).velocity = launch_vel
			if minion.get("airborne_from_jump") != null:
				minion.set("airborne_from_jump", true)
			if minion.get("state_transition_timer") != null:
				minion.set("state_transition_timer", 0.0)
			if focus_target != null and is_instance_valid(focus_target) and minion.get("focus_target") != null:
				minion.set("focus_target", focus_target)
			_spawned_minions.append(minion)
			spawned = minion
	elif glob_scene != null:
		var glob := glob_scene.instantiate() as Node2D
		if glob != null:
			parent_node.add_child(glob)
			glob.global_position = muzzle_world
			if glob.has_method("launch"):
				glob.call("launch", launch_vel, self, launcher_telegraph_color)
			spawned = glob

	# Heavy squishy barrel recoil & body knockback impulse!
	_cannon_recoil = 1.0
	_cannon_charge = 0.0
	_squish_y = clampf(_squish_y - 0.14, 0.68, 1.35)
	_squish_velocity -= 4.8
	_wobble_amplitude = maxf(_wobble_amplitude, 0.78)
	_impact_dir = -signf(launch_vel.x) if not is_zero_approx(launch_vel.x) else -_facing_dir
	_spawn_goo_burst(muzzle_world, 6, launcher_telegraph_color)
	return spawned


# ---------------------------------------------------------------------------
# Attack 2: Bite / Chomp Lunge (Crimson Flash + Procedural Maw + BiteHitbox)
# ---------------------------------------------------------------------------

func _process_bite_lunge(delta: float) -> void:
	match attack_phase:
		AttackPhase.WINDUP:
			_phase_timer = maxf(_phase_timer - delta, 0.0)
			var p := clampf(1.0 - (_phase_timer / maxf(_phase_duration, 0.05)), 0.0, 1.0)
			_face_target()
			velocity.x = move_toward(velocity.x, -_facing_dir * 48.0, 260.0 * delta)
			_target_squish_y = lerpf(0.95, 0.76, p)
			_maw_open = clampf(lerpf(0.15, 1.0, p), 0.0, 1.0)
			_maw_chomp = 0.0
			_eye_squint = maxf(_eye_squint, lerpf(0.2, 0.65, p))
			if _phase_timer <= 0.0:
				attack_phase = AttackPhase.ACTIVE
				_phase_duration = maxf(bite_active_seconds, 0.1)
				_phase_timer = _phase_duration
				_attack_hit_ids.clear()
				var lunge_vx := _facing_dir * bite_lunge_speed
				if is_on_floor() and not has_safe_floor_ahead(_facing_dir, 44.0):
					lunge_vx *= 0.35
				velocity.x = lunge_vx
				velocity.y = minf(velocity.y, -135.0)
				_was_airborne = true
				_squish_velocity += 5.4
				_wobble_amplitude = 0.85
				_position_bite_hitbox()
				_set_hitbox_active(bite_hitbox, bite_hitbox_shape, true)
		AttackPhase.ACTIVE:
			_phase_timer = maxf(_phase_timer - delta, 0.0)
			var p := clampf(1.0 - (_phase_timer / maxf(_phase_duration, 0.05)), 0.0, 1.0)
			if is_on_floor() and not has_safe_floor_ahead(signf(velocity.x), 14.0):
				velocity.x = 0.0
			# Snap jaws dramatically shut halfway through the lunge!
			if p < 0.45:
				_maw_open = 1.0
				_maw_chomp = 0.0
			else:
				_maw_open = clampf(1.0 - (p - 0.45) * 1.8, 0.0, 1.0)
				_maw_chomp = clampf((p - 0.45) * 2.2, 0.0, 1.0)
			_position_bite_hitbox()
			_poll_attack_hitbox(bite_hitbox, bite_damage, bite_knockout_damage)
			if _phase_timer <= 0.0:
				_set_hitbox_active(bite_hitbox, bite_hitbox_shape, false)
				attack_phase = AttackPhase.RECOVER
				_phase_duration = maxf(bite_recover_seconds * _get_phase_speed_scale(), 0.15)
				_phase_timer = _phase_duration
				_target_telegraph_glow = 0.0
				_maw_open = 0.0
				_maw_chomp = 0.4
		AttackPhase.RECOVER:
			_phase_timer = maxf(_phase_timer - delta, 0.0)
			velocity.x = move_toward(velocity.x, 0.0, 920.0 * delta)
			_maw_chomp = move_toward(_maw_chomp, 0.0, delta * 3.5)
			_target_squish_y = 1.0
			if _phase_timer <= 0.0:
				_finish_attack_to_stalk()


func _position_bite_hitbox() -> void:
	if bite_hitbox == null:
		return
	bite_hitbox.position = Vector2(_facing_dir * 54.0, -44.0)


# ---------------------------------------------------------------------------
# Attack 3: Squishy Slimy Whip / Overhead Slam Aimed Toward Player
# ---------------------------------------------------------------------------

func _update_tentacle_aim_dir(blend: float) -> void:
	var desired := Vector2(_facing_dir if not is_zero_approx(_facing_dir) else 1.0, -0.08).normalized()
	if focus_target != null and is_instance_valid(focus_target):
		var origin := get_body_center() + Vector2(0.0, -6.0)
		var target_pt := focus_target.global_position + Vector2(0.0, -30.0)
		var diff := target_pt - origin
		if diff.length_squared() > 16.0:
			desired = diff.normalized()
			# Keep whip above floor plane so it lashes cleanly across the arena.
			desired.y = clampf(desired.y, -0.78, 0.24)
			if desired.length_squared() > 0.001:
				desired = desired.normalized()
			if absf(diff.x) > 8.0:
				_facing_dir = signf(diff.x)
	_tentacle_aim_dir = _tentacle_aim_dir.lerp(desired, clampf(blend, 0.0, 1.0))
	if _tentacle_aim_dir.length_squared() > 0.001:
		_tentacle_aim_dir = _tentacle_aim_dir.normalized()
	else:
		_tentacle_aim_dir = Vector2(_facing_dir, 0.0)


func _process_tentacle_attack(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 620.0 * delta)

	match attack_phase:
		AttackPhase.WINDUP:
			_phase_timer = maxf(_phase_timer - delta, 0.0)
			var p := clampf(1.0 - (_phase_timer / maxf(_phase_duration, 0.05)), 0.0, 1.0)
			_update_tentacle_aim_dir(delta * 10.0)
			_target_squish_y = lerpf(0.96, 0.80, p)
			_tentacle_strike_progress = -p
			_eye_squint = maxf(_eye_squint, lerpf(0.15, 0.55, p))
			if _phase_timer <= 0.0:
				attack_phase = AttackPhase.ACTIVE
				_phase_duration = maxf(tentacle_active_seconds, 0.14)
				_phase_timer = _phase_duration
				_attack_hit_ids.clear()
				_tentacle_strike_progress = 0.0
				_squish_velocity += 5.2
				_wobble_amplitude = 0.96
				_lean_x = clampf(_lean_x + _tentacle_aim_dir.x * 0.20, -0.35, 0.35)
				_update_whip_geometry(delta)
				_position_tentacle_hitbox()
				_set_hitbox_active(tentacle_hitbox, tentacle_hitbox_shape, true)
		AttackPhase.ACTIVE:
			_phase_timer = maxf(_phase_timer - delta, 0.0)
			var p := clampf(1.0 - (_phase_timer / maxf(_phase_duration, 0.05)), 0.0, 1.0)
			_tentacle_strike_progress = p
			_update_whip_geometry(delta)
			_position_tentacle_hitbox()
			_poll_attack_hitbox(tentacle_hitbox, tentacle_damage, tentacle_knockout_damage)
			if _phase_timer <= 0.0:
				_set_hitbox_active(tentacle_hitbox, tentacle_hitbox_shape, false)
				var tip_world := _shader_pt_to_world(_whip_pts_shader[4])
				_spawn_goo_burst(tip_world, 10, tentacle_telegraph_color)
				attack_phase = AttackPhase.RECOVER
				_phase_duration = maxf(tentacle_recover_seconds * _get_phase_speed_scale(), 0.2)
				_phase_timer = _phase_duration
				_whip_recover_progress = 0.0
				_target_telegraph_glow = 0.0
		AttackPhase.RECOVER:
			_phase_timer = maxf(_phase_timer - delta, 0.0)
			_whip_recover_progress = clampf(1.0 - (_phase_timer / maxf(_phase_duration, 0.05)), 0.0, 1.0)
			_target_squish_y = 1.0
			if _phase_timer <= 0.0:
				_whip_active = 0.0
				_finish_attack_to_stalk()


func _shader_pt_to_body_local(shader_pt: Vector2) -> Vector2:
	# Shader virtual-pixel space (+Y UP, ground y = 0) -> BodyVisual local space (+Y DOWN, ground y = +52).
	return Vector2(shader_pt.x * 2.0, BODY_RADIUS - shader_pt.y * 2.0)


func _shader_pt_to_world(shader_pt: Vector2) -> Vector2:
	var local_pt := _shader_pt_to_body_local(shader_pt)
	if body_visual != null:
		return body_visual.to_global(local_pt)
	return get_body_center() + local_pt


func _position_tentacle_hitbox() -> void:
	if tentacle_hitbox == null:
		return
	var mid_local := _shader_pt_to_body_local(_whip_pts_shader[2])
	var tip_local := _shader_pt_to_body_local(_whip_pts_shader[4])
	var center_local := (mid_local + tip_local) * 0.5
	var seg_vec := tip_local - mid_local
	tentacle_hitbox.position = Vector2(0.0, -BODY_RADIUS) + center_local
	# CapsuleShape2D height is along local Y, so align local Y with whip segment direction.
	tentacle_hitbox.rotation = seg_vec.angle() + PI * 0.5 if seg_vec.length_squared() > 4.0 else PI * 0.5


# ---------------------------------------------------------------------------
# Attack 4: Spider-Slime Skitter (Floor / Wall / Ceiling Surface Clinging)
# ---------------------------------------------------------------------------

func _process_spider_skitter(delta: float) -> void:
	_spider_timer = maxf(_spider_timer - delta, 0.0)
	_spider_retarget_timer = maxf(_spider_retarget_timer - delta, 0.0)
	if absf(surface_normal.x) > 0.5 or surface_normal.y > 0.5:
		_spider_wall_time += delta

	# While skittering on the floor without a wall right ahead, periodically steer
	# toward the player so the spider form actively hunts them across the arena.
	if (
		surface_normal.y < -0.65
		and _spider_retarget_timer <= 0.0
		and focus_target != null
		and is_instance_valid(focus_target)
	):
		var wall_ahead := _probe_cling_surface(Vector2(_spider_tangent_sign, 0.0), surface_probe_distance * 1.9)
		if wall_ahead.is_empty():
			var dx_hunt := focus_target.global_position.x - global_position.x
			if absf(dx_hunt) > 42.0:
				_spider_tangent_sign = signf(dx_hunt)
		_spider_retarget_timer = 0.75

	# Compute tangent along the active surface normal.
	var tangent := _get_spider_tangent()
	var probe_ahead := _probe_cling_surface(tangent, surface_probe_distance)
	var probe_under := _probe_cling_surface(-surface_normal, surface_probe_distance + 18.0)

	# 1. Climb onto a wall or ceiling encountered ahead!
	if not probe_ahead.is_empty():
		var hit_normal := (probe_ahead.get("normal", Vector2.UP) as Vector2).normalized()
		if hit_normal.dot(surface_normal) < 0.65:
			_latch_surface_normal(hit_normal)
			tangent = _get_spider_tangent()
	# 2. If climbing up a wall, also check directly overhead for a climbable ceiling.
	elif absf(surface_normal.x) > 0.65:
		var probe_ceil := _probe_cling_surface(Vector2.UP, surface_probe_distance)
		if not probe_ceil.is_empty():
			var ceil_normal := (probe_ceil.get("normal", Vector2.DOWN) as Vector2).normalized()
			if ceil_normal.y > 0.65:
				_latch_surface_normal(ceil_normal)
				tangent = _get_spider_tangent()

	# 3. Handle running out of surface underneath while clinging.
	if probe_under.is_empty():
		if surface_normal.y < -0.65:
			# On floor: do not scuttle off a lethal ledge — reverse cleanly on floor.
			_spider_tangent_sign *= -1.0
			tangent = _get_spider_tangent()
		else:
			# Wall or ceiling ended: release cleanly back to gravity!
			_release_surface_cling()
			_finish_attack_to_stalk()
			return

	# Check lethal ledge ahead when skittering on the floor without a wall to climb.
	if surface_normal.y < -0.65 and probe_ahead.is_empty() and not has_safe_floor_ahead(signf(tangent.x), 24.0):
		_spider_tangent_sign *= -1.0
		tangent = _get_spider_tangent()

	var speed := spider_skitter_speed * (1.18 if phase2_active else 1.0)
	velocity = tangent * speed - surface_normal * surface_adhesion_speed
	_gait_phase += delta * (speed * 0.085)

	# 4. Opportunistic ceiling drop-slam or perched Slime Launcher combo!
	if focus_target != null and is_instance_valid(focus_target):
		var dx_to_target := focus_target.global_position.x - global_position.x
		# Ceiling drop-slam when directly over the player!
		if surface_normal.y > 0.65 and _spider_wall_time > 0.45 and absf(dx_to_target) < 88.0:
			_release_surface_cling()
			_spider_drop_slam_active = true
			velocity = Vector2(clampf(dx_to_target * 1.4, -140.0, 140.0), spider_drop_slam_speed)
			_was_airborne = true
			_enter_state(State.STALK)
			return

		# Wall or ceiling perch -> aimed Slime Launcher barrage (after a nice scuttling run!).
		if (absf(surface_normal.x) > 0.65 or surface_normal.y > 0.65) and _spider_wall_time > (1.45 if phase2_active else 1.85):
			_enter_state(State.SLIME_LAUNCHER)
			return

	if _spider_timer <= 0.0:
		if absf(surface_normal.x) > 0.65 or surface_normal.y > 0.65:
			# End wall/ceiling skitter with an aimed perched cannon volley or drop-slam.
			if rng.randf() < (0.72 if phase2_active else 0.55):
				_enter_state(State.SLIME_LAUNCHER)
				return
			_release_surface_cling()
			_spider_drop_slam_active = true
			velocity.y = spider_drop_slam_speed * 0.72
			_was_airborne = true
		elif focus_target != null and is_instance_valid(focus_target) and global_position.distance_to(focus_target.global_position) <= close_range * 1.1:
			# Skittering right up to the player on the floor chains cleanly into a whip or bite!
			_pending_combo_state = State.TENTACLE_ATTACK if rng.randf() < 0.55 else State.BITE_LUNGE
		_finish_attack_to_stalk()


func _get_spider_tangent() -> Vector2:
	# Floor: move toward target or chosen wall direction.
	if surface_normal.y < -0.65:
		return Vector2(_spider_tangent_sign, 0.0)
	# Wall (left or right): climb UP toward ceiling!
	if absf(surface_normal.x) > 0.65:
		return Vector2(0.0, -1.0)
	# Ceiling: scuttle toward player's X!
	if surface_normal.y > 0.65:
		if focus_target != null and is_instance_valid(focus_target):
			var dx := focus_target.global_position.x - global_position.x
			if absf(dx) > 12.0:
				_spider_tangent_sign = signf(dx)
		return Vector2(_spider_tangent_sign, 0.0)
	return Vector2(-surface_normal.y, surface_normal.x).normalized() * _spider_tangent_sign


func _latch_surface_normal(new_normal: Vector2) -> void:
	surface_normal = new_normal.normalized()
	is_clinging_surface = true
	_wobble_amplitude = maxf(_wobble_amplitude, 0.35)


func _release_surface_cling() -> void:
	is_clinging_surface = false
	surface_normal = Vector2.UP
	up_direction = Vector2.UP
	motion_mode = MOTION_MODE_GROUNDED


func _has_nearby_climbable_surface() -> bool:
	if not _probe_cling_surface(Vector2.RIGHT, surface_probe_distance * 2.2).is_empty():
		return true
	if not _probe_cling_surface(Vector2.LEFT, surface_probe_distance * 2.2).is_empty():
		return true
	if not _probe_cling_surface(Vector2.UP, surface_probe_distance * 2.4).is_empty():
		return true
	return false


func _probe_cling_surface(direction: Vector2, probe_len: float) -> Dictionary:
	if not is_inside_tree() or direction.length_squared() < 0.0001:
		return {}
	var world := get_world_2d()
	if world == null or world.direct_space_state == null:
		return {}
	var start := get_body_center()
	var end := start + direction.normalized() * probe_len
	var query := PhysicsRayQueryParameters2D.create(start, end, terrain_surface_mask)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var collider: Object = hit.get("collider")
	if not _is_valid_cling_surface_collider(collider):
		return {}
	return hit


func _is_valid_cling_surface_collider(collider: Object) -> bool:
	if collider == null or not is_instance_valid(collider):
		return false
	if collider is CharacterBody2D:
		return false
	if collider is CollisionObject2D:
		var col_obj := collider as CollisionObject2D
		for owner_id in col_obj.get_shape_owners():
			if col_obj.is_shape_owner_one_way_collision_enabled(owner_id):
				return false
	if collider is Node:
		var actor := CombatLayers.resolve_combat_actor(collider as Node)
		if actor != null and actor is CharacterBody2D:
			return false
		var walker: Node = collider as Node
		while walker != null and is_instance_valid(walker):
			if walker is CharacterBody2D:
				return false
			for excluded_group: StringName in [
				&"player", &"npc", &"player_clone",
				&"monster", &"monsters", &"enemy", &"enemies",
				&"one_way_platform",
			]:
				if walker.is_in_group(excluded_group):
					return false
			walker = walker.get_parent()
	return true


# ---------------------------------------------------------------------------
# Stagger, Damage, Phase 2 Escalation & Dramatic Death Sequence
# ---------------------------------------------------------------------------

func _process_stagger(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 740.0 * delta)
	_phase_timer = maxf(_phase_timer - delta, 0.0)
	_eye_squint = 0.92
	if _phase_timer <= 0.0:
		_finish_attack_to_stalk()


func _on_damaged(
	damage_taken: float,
	damage_source_position: Vector2,
	damage_source: Node,
	_knockout_damage: float
) -> void:
	_hurt_flash = 1.0
	var away := signf(global_position.x - damage_source_position.x)
	if is_zero_approx(away):
		away = -_facing_dir
	_impact_dir = clampf(away, -1.0, 1.0)
	_wobble_amplitude = maxf(_wobble_amplitude, 0.92)
	_squish_y = clampf(_squish_y - 0.12, 0.64, 1.32)
	_squish_velocity -= 3.6
	_eye_squint = maxf(_eye_squint, 0.82)

	if damage_source is Node2D and is_valid_target(damage_source as Node2D):
		focus_target = damage_source as Node2D

	# Trigger Phase 2 escalation at or below 50% HP!
	if not phase2_active and hp <= max_hp * phase2_hp_ratio:
		phase2_active = true
		_stagger_damage_accum = 0.0
		_spawn_goo_burst(get_body_center(), 16, phase2_accent_burst_color())
		_enter_state(State.STAGGER)
		return

	_stagger_damage_accum += damage_taken
	if _stagger_damage_accum >= stagger_damage_threshold:
		_stagger_damage_accum = 0.0
		_enter_state(State.STAGGER)
	elif not is_clinging_surface:
		velocity.x += away * 45.0


func phase2_accent_burst_color() -> Color:
	return Color(0.86, 0.34, 0.98, 0.92)


func _on_died() -> void:
	_enter_state(State.DEAD)
	set_physics_process(false)
	_death_burst_done = false
	_death_melt_timer = 0.0
	_death_fade_timer = 0.0
	_death_fall_vy = 0.0

	# Check if boss died above a floor (e.g. clinging to a wall or ceiling) so it
	# drops dramatically to the ground before melting into a puddle.
	var drop_hit := _probe_cling_surface(Vector2.DOWN, 900.0)
	if not drop_hit.is_empty():
		_death_floor_y = (drop_hit.get("position", global_position) as Vector2).y
	else:
		_death_floor_y = global_position.y

	if global_position.y < _death_floor_y - 6.0:
		_death_phase = 1
	else:
		_death_phase = 2
		_wobble_amplitude = 0.85


func _process_death_sequence(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	_hurt_flash = move_toward(_hurt_flash, 0.0, dt * 4.0)
	_cannon_extend = move_toward(_cannon_extend, 0.0, dt * 4.5)
	_whip_active = move_toward(_whip_active, 0.0, dt * 5.0)
	_maw_open = move_toward(_maw_open, 0.0, dt * 5.0)
	_maw_chomp = move_toward(_maw_chomp, 0.0, dt * 5.0)
	_spider_leg_extend = move_toward(_spider_leg_extend, 0.0, dt * 4.5)
	_tentacle_extend = move_toward(_tentacle_extend, 0.0, dt * 4.5)
	_telegraph_glow = move_toward(_telegraph_glow, 0.0, dt * 4.0)
	_current_color = _current_color.lerp(_with_gel_alpha(dead_color), clampf(dt * 4.0, 0.0, 1.0))

	if body_visual != null:
		body_visual.rotation = lerp_angle(body_visual.rotation, 0.0, clampf(dt * 8.0, 0.0, 1.0))

	if _death_phase == 1:
		# Dropping down from wall/ceiling to floor!
		_death_fall_vy = minf(_death_fall_vy + gravity * dt, 980.0)
		global_position.y += _death_fall_vy * dt
		_airborne_amount = move_toward(_airborne_amount, 0.85, dt * 8.0)
		if global_position.y >= _death_floor_y:
			global_position.y = _death_floor_y
			_death_phase = 2
			_airborne_amount = 0.0
			_squish_y = 0.65
			_wobble_amplitude = 1.1
			_spawn_goo_burst(global_position + Vector2(0.0, -10.0), 14, _current_color)
	elif _death_phase == 2:
		# Melting into a wide puddle.
		_death_melt_timer += dt
		_airborne_amount = move_toward(_airborne_amount, 0.0, dt * 10.0)
		var melt_dur := maxf(death_melt_seconds, 0.2)
		_melt_amount = clampf(_death_melt_timer / melt_dur, 0.0, 1.0)
		_wobble_amplitude = lerpf(_wobble_amplitude, 0.0, clampf(dt * 3.0, 0.0, 1.0))
		_wobble_phase += dt * 12.0
		if _melt_amount >= 1.0:
			_death_phase = 3
			if not _death_burst_done:
				_death_burst_done = true
				_spawn_goo_burst(global_position + Vector2(0.0, -8.0), 22, _current_color)
	elif _death_phase == 3:
		# Fade out puddle and free.
		_death_fade_timer += dt
		var fade_dur := maxf(death_fade_seconds, 0.1)
		var alpha := clampf(1.0 - (_death_fade_timer / fade_dur), 0.0, 1.0)
		modulate.a = alpha
		if _death_fade_timer >= fade_dur:
			queue_free()
			return

	if shadow_polygon != null:
		shadow_polygon.visible = _death_phase >= 2
		shadow_polygon.scale = Vector2(lerpf(1.0, 1.45, _melt_amount), lerpf(1.0, 0.65, _melt_amount))
		shadow_polygon.color.a = _shadow_base_alpha * (1.0 - _melt_amount * 0.45)

	_update_appendage_segments(dt)
	_push_all_shader_uniforms()


# ---------------------------------------------------------------------------
# Hitbox Helpers (Strictly Enabled Only During Active Strike Frames; Deferred-Safe)
# ---------------------------------------------------------------------------

func _disable_attack_hitboxes() -> void:
	_set_hitbox_active(tentacle_hitbox, tentacle_hitbox_shape, false)
	_set_hitbox_active(bite_hitbox, bite_hitbox_shape, false)


func _set_hitbox_active(area: Area2D, shape: CollisionShape2D, active: bool) -> void:
	if area == tentacle_hitbox:
		_tentacle_hitbox_active = active
	elif area == bite_hitbox:
		_bite_hitbox_active = active
	if area != null:
		area.set_deferred(&"monitoring", active)
	if shape != null:
		shape.set_deferred(&"disabled", not active)


func is_tentacle_hitbox_active() -> bool:
	return _tentacle_hitbox_active


func is_bite_hitbox_active() -> bool:
	return _bite_hitbox_active


func _poll_attack_hitbox(area: Area2D, dmg: float, ko_dmg: float) -> void:
	if area == null:
		return
	if area == tentacle_hitbox and not _tentacle_hitbox_active:
		return
	if area == bite_hitbox and not _bite_hitbox_active:
		return
	if not area.monitoring:
		return
	for body in area.get_overlapping_bodies():
		_try_attack_hitbox_damage(body, dmg, ko_dmg)
	for other_area in area.get_overlapping_areas():
		_try_attack_hitbox_damage(other_area, dmg, ko_dmg)


func _try_attack_hitbox_damage(hit_node: Node, dmg: float, ko_dmg: float) -> void:
	var target := _resolve_touch_damage_target(hit_node)
	if not _is_valid_combat_target(target):
		return
	var target_id := target.get_instance_id()
	if _attack_hit_ids.has(target_id):
		return
	_attack_hit_ids[target_id] = true
	target.call("take_damage", dmg, global_position, self, ko_dmg)


# ---------------------------------------------------------------------------
# Visuals: Spring-Damper Body, Surface Normal Rotation, IK Spider Legs & Tentacles
# ---------------------------------------------------------------------------

func _update_visuals(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	_breath_time += dt

	# Rotate BodyVisual smoothly so its grounded bottom aligns with the active surface normal.
	if body_visual != null:
		var desired_rot := Vector2.UP.angle_to(surface_normal) if is_clinging_surface else 0.0
		body_visual.rotation = lerp_angle(body_visual.rotation, desired_rot, clampf(dt * 11.0, 0.0, 1.0))

	# Smoothly blend Phase 2 visual escalation, telegraph glow, cannon, and limb extension.
	_phase2_visual = move_toward(_phase2_visual, 1.0 if phase2_active else 0.0, dt * 1.8)
	_hurt_flash = move_toward(_hurt_flash, 0.0, dt * 6.5)
	_telegraph_glow = move_toward(_telegraph_glow, _target_telegraph_glow, dt * 5.0)
	_current_color = _current_color.lerp(_target_color, clampf(dt * color_blend_speed, 0.0, 1.0))
	_current_telegraph_color = _current_telegraph_color.lerp(_target_telegraph_color, clampf(dt * 8.0, 0.0, 1.0))

	var target_cannon_ext := 1.0 if (state == State.SLIME_LAUNCHER and attack_phase != AttackPhase.RECOVER) else 0.0
	_cannon_extend = move_toward(_cannon_extend, target_cannon_ext, dt * (3.6 if target_cannon_ext > _cannon_extend else 4.2))
	_cannon_recoil = move_toward(_cannon_recoil, 0.0, dt * 5.2)

	var target_spider_lift := 1.0 if (state == State.SPIDER_SKITTER or is_clinging_surface) else 0.0
	_spider_lift = move_toward(_spider_lift, target_spider_lift, dt * 5.5)

	var target_leg_ext := 1.0 if (state == State.SPIDER_SKITTER or is_clinging_surface) else 0.0
	if state == State.STALK and is_on_floor() and absf(velocity.x) > 18.0:
		target_leg_ext = 0.62 if phase2_active else 0.42
		_gait_phase += dt * absf(velocity.x) * 0.075
	_spider_leg_extend = move_toward(_spider_leg_extend, target_leg_ext, dt * 4.8)

	_update_whip_geometry(dt)

	var grounded := is_on_floor() or is_clinging_surface
	_airborne_amount = move_toward(_airborne_amount, 0.0 if grounded else 1.0, dt * (12.0 if grounded else 9.0))

	# Heavier viscous 2nd-order spring-damper squish.
	var breath := sin(_breath_time * 2.3) * 0.035
	var eff_target_y := _target_squish_y + (breath if grounded else 0.0)
	if not grounded and absf(velocity.y) > 90.0:
		eff_target_y = clampf(1.0 + clampf(absf(velocity.y) / 720.0, 0.0, 1.0) * 0.22, 0.75, 1.28)
	var sub_dt := dt * 0.5
	for _i in range(2):
		var accel := (eff_target_y - _squish_y) * spring_stiffness - _squish_velocity * spring_damping
		_squish_velocity += accel * sub_dt
		_squish_y = clampf(_squish_y + _squish_velocity * sub_dt, 0.52, 1.46)

	_wobble_phase += dt * 13.5
	_wobble_amplitude = maxf(_wobble_amplitude - dt * 1.45, 0.0)
	if _wobble_amplitude <= 0.01:
		_impact_dir = move_toward(_impact_dir, 0.0, dt * 3.5)

	var desired_lean := clampf(velocity.x / 460.0, -1.0, 1.0) * 0.22 if not is_clinging_surface else 0.0
	_lean_x = lerpf(_lean_x, desired_lean, clampf(dt * 9.0, 0.0, 1.0))

	# Track player for the shifting eye cluster.
	var target_look := Vector2.ZERO
	if focus_target != null and is_instance_valid(focus_target):
		var delta_vec := focus_target.global_position - get_body_center()
		if delta_vec.length_squared() > 16.0:
			var local_vec := delta_vec.rotated(-(body_visual.rotation if body_visual != null else 0.0))
			target_look = local_vec.normalized()
	_look_offset = _look_offset.lerp(target_look, clampf(dt * 8.0, 0.0, 1.0))

	var desired_squint := 0.0
	if state == State.STAGGER:
		desired_squint = 0.92
	elif state == State.BITE_LUNGE and attack_phase == AttackPhase.ACTIVE:
		desired_squint = 0.72
	elif attack_phase == AttackPhase.WINDUP:
		desired_squint = 0.45
	_eye_squint = move_toward(_eye_squint, desired_squint, dt * 6.5)

	# Ground shadow hides on walls/ceilings and scales smoothly with squash & altitude.
	if shadow_polygon != null:
		var on_wall_or_ceil := is_clinging_surface and surface_normal.y > -0.65
		shadow_polygon.visible = not on_wall_or_ceil
		if shadow_polygon.visible:
			var sx := _volume_preserving_x(_squish_y)
			shadow_polygon.scale = Vector2(clampf(sx * (1.0 - _airborne_amount * 0.35), 0.55, 1.45), 1.0)
			shadow_polygon.color.a = _shadow_base_alpha * (1.0 - _airborne_amount * 0.55)

	# Oozing drip trail when skittering or sliding quickly.
	if _ooze_particles != null:
		_ooze_particles.emitting = is_clinging_surface or velocity.length() > 75.0
		_ooze_particles.color = Color(_current_color.r, _current_color.g, _current_color.b, 0.78)

	_update_appendage_segments(dt)
	_push_all_shader_uniforms()


func _update_whip_geometry(dt: float) -> void:
	if state != State.TENTACLE_ATTACK:
		_whip_active = move_toward(_whip_active, 0.0, dt * 6.5)
		if _whip_active <= 0.01:
			for i in range(5):
				_whip_radii_shader[i] = 0.0
			for d_i in range(3):
				_whip_drop_r_shader[d_i] = 0.0
			return

	_whip_wave_phase += dt * (22.0 if attack_phase == AttackPhase.ACTIVE else 12.0)

	# Shader virtual-pixel coordinates (+X right, +Y UP, ground y = 0; 1 virtual px = 2 world px).
	var dir_s := Vector2(_tentacle_aim_dir.x, -_tentacle_aim_dir.y)
	if dir_s.length_squared() < 0.001:
		dir_s = Vector2(_facing_dir if not is_zero_approx(_facing_dir) else 1.0, 0.08)
	dir_s = dir_s.normalized()
	var perp_s := Vector2(-dir_s.y, dir_s.x)
	if perp_s.y < 0.0:
		perp_s = -perp_s

	# Root anchored deep inside the boss's flank/shoulder so smin pulls liquid gel seamlessly!
	var root_pt := Vector2(dir_s.x * 16.0 + _lean_x * 10.0, maxf(23.0 * _squish_y, 12.0))
	var pts: Array[Vector2] = [root_pt, root_pt, root_pt, root_pt, root_pt]
	var radii: Array[float] = [12.0, 7.6, 5.2, 3.8, 5.2]
	var drops: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var drop_r: Array[float] = [0.0, 0.0, 0.0]

	if state == State.TENTACLE_ATTACK and attack_phase == AttackPhase.WINDUP:
		var c := clampf(-_tentacle_strike_progress, 0.0, 1.0)
		_whip_active = smoothstep(0.0, 0.45, c)
		var coil := smoothstep(0.0, 1.0, c)
		if tentacle_style == TentacleStyle.WHIP:
			# Viscous coiling hook curling UP & BACK opposite the player before snapping forward!
			var tremble := sin(_whip_wave_phase * 1.4) * 1.6 * coil
			pts[1] = root_pt + (-dir_s * 12.0 + perp_s * 18.0) * coil
			pts[2] = root_pt + (-dir_s * 24.0 + perp_s * 36.0) * coil + perp_s * tremble
			pts[3] = root_pt + (-dir_s * 14.0 + perp_s * 48.0) * coil - dir_s * tremble
			pts[4] = root_pt + (dir_s * 6.0 + perp_s * 44.0) * coil + perp_s * tremble
			radii = [12.5 * _whip_active, 8.8 * _whip_active, 6.8 * _whip_active, 5.4 * _whip_active, 6.4 * _whip_active]
		else:
			# High overhead gelatinous club coil.
			var fdir := _facing_dir if not is_zero_approx(_facing_dir) else 1.0
			pts[1] = root_pt + Vector2(-fdir * 4.0, 22.0) * coil
			pts[2] = root_pt + Vector2(-fdir * 2.0, 44.0) * coil
			pts[3] = root_pt + Vector2(fdir * 8.0, 62.0) * coil
			pts[4] = root_pt + Vector2(fdir * 20.0, 68.0) * coil
			radii = [12.5 * _whip_active, 8.8 * _whip_active, 7.2 * _whip_active, 6.4 * _whip_active, 8.2 * _whip_active]
	elif state == State.TENTACLE_ATTACK and attack_phase == AttackPhase.ACTIVE:
		_whip_active = 1.0
		var prog := clampf(_tentacle_strike_progress, 0.0, 1.0)
		if tentacle_style == TentacleStyle.WHIP:
			# Explosive fluid S-wave whip crack straight along dir_s toward the player!
			var max_reach := tentacle_whip_reach * 0.52
			var crack_ext := sin(clampf(prog * 1.38, 0.0, 1.0) * PI * 0.72)
			var reach := lerpf(24.0, max_reach, crack_ext)
			# Traveling kinetic wave shooting from shoulder (u=0) to bulbous whip tip (u=1).
			var wave_amp := lerpf(10.5, 5.0, prog)
			for i in range(1, 5):
				var u := float(i) * 0.25
				var along_d := reach * u
				var s_wave := sin(u * PI * 1.55 - prog * 10.5) * wave_amp * sin(u * PI * 0.90)
				var pt := root_pt + dir_s * along_d + perp_s * s_wave
				pt.y = maxf(pt.y, 4.5)
				pts[i] = pt
			# Stretchy rubbery neck thinning smoothly at max extension + heavy wet teardrop tip!
			var stretch_thin := 1.0 - 0.18 * crack_ext
			radii = [12.0, 7.8 * stretch_thin, 5.6 * stretch_thin, 4.5 * stretch_thin, 5.8 + 0.9 * crack_ext]

			# 3 flying slimy droplets pinching off the cracking whip tip!
			if prog > 0.22:
				var d_t := clampf((prog - 0.22) / 0.78, 0.0, 1.0)
				var fade := sin(d_t * PI)
				var tip := pts[4]
				drops[0] = tip + dir_s * (6.0 + d_t * 16.0) + perp_s * (3.0 - d_t * 5.0)
				drops[1] = tip + dir_s * (3.0 + d_t * 11.0) + perp_s * (-4.0 - d_t * 7.0)
				drops[2] = pts[3] + perp_s * (-4.5 - d_t * 9.0)
				drop_r[0] = 2.6 * fade
				drop_r[1] = 2.1 * fade
				drop_r[2] = 1.9 * fade
		else:
			# Overhead heavy slimy slam arc smashing into the ground!
			var fdir := _facing_dir if not is_zero_approx(_facing_dir) else 1.0
			var drop_p := clampf(prog * 1.45, 0.0, 1.0)
			var ease_slam := drop_p * drop_p
			var slam_reach := tentacle_slam_reach * 0.52
			var tip_pt := Vector2(
				lerpf(root_pt.x + fdir * 16.0, root_pt.x + fdir * slam_reach, drop_p),
				maxf(lerpf(root_pt.y + 66.0, 5.5, ease_slam), 4.5)
			)
			for i in range(1, 5):
				var u := float(i) * 0.25
				var arch := sin(u * PI) * lerpf(36.0, 14.0, ease_slam)
				var pt := root_pt.lerp(tip_pt, u) + Vector2(0.0, arch)
				pt.y = maxf(pt.y, 4.5)
				pts[i] = pt
			var splat := 1.0 + 0.35 * smoothstep(0.65, 1.0, drop_p)
			radii = [12.0, 7.6, 5.8, 5.2, 7.4 * splat]
			if drop_p > 0.6:
				var st := (drop_p - 0.6) / 0.4
				var fade := sin(st * PI)
				drops[0] = tip_pt + Vector2(fdir * (7.0 + st * 14.0), 4.0 + sin(st * PI) * 8.0)
				drops[1] = tip_pt + Vector2(-fdir * (6.0 + st * 10.0), 3.0 + sin(st * PI) * 6.0)
				drops[2] = tip_pt + Vector2(fdir * (2.0 + st * 6.0), 8.0 + st * 9.0)
				drop_r = [2.7 * fade, 2.2 * fade, 2.0 * fade]
	else:
		# Elastic wet-taffy snap-back retraction right into the boss's gel mass!
		var rec := clampf(_whip_recover_progress if state == State.TENTACLE_ATTACK else (1.0 - _whip_active), 0.0, 1.0)
		var remain := clampf(1.0 - rec, 0.0, 1.0)
		_whip_active = remain
		var max_reach := (tentacle_whip_reach if tentacle_style == TentacleStyle.WHIP else tentacle_slam_reach) * 0.48
		var elastic := remain * remain
		var slosh := sin(rec * PI * 3.5) * 11.0 * remain
		for i in range(1, 5):
			var u := float(i) * 0.25
			var pt := root_pt + dir_s * (max_reach * elastic * u) + perp_s * (slosh * u)
			pt.y = maxf(pt.y, 4.5)
			pts[i] = pt
		radii = [11.5 * remain, 7.8 * remain, 5.8 * remain, 4.6 * remain, 5.4 * remain]

	_whip_pts_shader = pts
	_whip_radii_shader = radii
	_whip_drops_shader = drops
	_whip_drop_r_shader = drop_r

	# Tight bounding box around the whip & droplets so fragment shader skips empty pixels fast.
	var min_x := pts[0].x
	var max_x := pts[0].x
	var min_y := pts[0].y
	var max_y := pts[0].y
	for p in pts:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	for d_i in range(3):
		if drop_r[d_i] > 0.25:
			min_x = minf(min_x, drops[d_i].x)
			max_x = maxf(max_x, drops[d_i].x)
			min_y = minf(min_y, drops[d_i].y)
			max_y = maxf(max_y, drops[d_i].y)
	var pad := 18.0
	_whip_bounds_shader = Vector4(min_x - pad, maxf(min_y - pad, 0.0), max_x + pad, max_y + pad)


func _update_appendage_segments(_delta: float) -> void:
	var back_ab: Array[Vector4] = []
	var back_r: Array[Vector2] = []
	var front_ab: Array[Vector4] = []
	var front_r: Array[Vector2] = []

	# Articulated 2-joint IK Spider Legs (4 back, 2 front) rendered on Back/FrontAppendages.
	# (Whip/Slam tentacles are seamlessly metaball-fused directly into BodySprite!)
	if _spider_leg_extend > 0.03:
		var ext := smoothstep(0.0, 1.0, _spider_leg_extend)
		for leg in _legs:
			var hip: Vector2 = leg["hip"]
			var rest_foot: Vector2 = leg["foot"]
			var bend: float = float(leg["bend"])
			var phase_off: float = float(leg["phase"])
			var l1: float = float(leg["l1"]) * ext
			var l2: float = float(leg["l2"]) * ext

			var stride := sin(_gait_phase + phase_off) * 18.0 * ext
			var lift := maxf(cos(_gait_phase + phase_off), 0.0) * 16.0 * ext
			var foot := hip.lerp(rest_foot + Vector2(stride, -lift), ext)
			var knee := _solve_two_bone_ik(hip, foot, l1, l2, bend)

			var r_hip := 8.5 * ext
			var r_knee := 5.8 * ext
			var r_foot := 3.2 * ext
			if int(leg["layer"]) == 0:
				_append_segment(back_ab, back_r, hip, knee, r_hip, r_knee)
				_append_segment(back_ab, back_r, knee, foot, r_knee, r_foot)
			else:
				_append_segment(front_ab, front_r, hip, knee, r_hip, r_knee)
				_append_segment(front_ab, front_r, knee, foot, r_knee, r_foot)

	_upload_appendage_layer(_back_mat, back_ab, back_r)
	_upload_appendage_layer(_front_mat, front_ab, front_r)


func _solve_two_bone_ik(
	hip: Vector2,
	foot: Vector2,
	l1: float,
	l2: float,
	bend_sign: float
) -> Vector2:
	var to_foot := foot - hip
	var dist := to_foot.length()
	var safe_l1 := maxf(l1, 2.0)
	var safe_l2 := maxf(l2, 2.0)
	var clamped_d := clampf(dist, absf(safe_l1 - safe_l2) + 0.5, safe_l1 + safe_l2 - 0.5)
	var dir := to_foot / maxf(dist, 0.001)
	var cos_a := clampf(
		(safe_l1 * safe_l1 + clamped_d * clamped_d - safe_l2 * safe_l2) / (2.0 * safe_l1 * clamped_d),
		-1.0,
		1.0
	)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	# Arch spider knees UPWARD (-Y in BodyVisual local space) and slightly outward.
	var perp := Vector2(-dir.y, dir.x) * bend_sign
	if perp.y > 0.0:
		perp = -perp
	return hip + dir * (cos_a * safe_l1) + perp * (sin_a * safe_l1)


func _append_segment(
	ab_list: Array[Vector4],
	r_list: Array[Vector2],
	a_local: Vector2,
	b_local: Vector2,
	ra_local: float,
	rb_local: float
) -> void:
	if ab_list.size() >= MAX_APPENDAGE_SEGMENTS:
		return
	# Convert world-pixel local offsets to 2x2 virtual-pixel grid coordinates (/ 2.0).
	ab_list.append(Vector4(a_local.x * 0.5, a_local.y * 0.5, b_local.x * 0.5, b_local.y * 0.5))
	r_list.append(Vector2(ra_local * 0.5, rb_local * 0.5))


func _upload_appendage_layer(
	mat: ShaderMaterial,
	ab_list: Array[Vector4],
	r_list: Array[Vector2]
) -> void:
	if mat == null:
		return
	var count := ab_list.size()
	while ab_list.size() < MAX_APPENDAGE_SEGMENTS:
		ab_list.append(Vector4.ZERO)
		r_list.append(Vector2.ZERO)
	mat.set_shader_parameter(&"segment_count", count)
	mat.set_shader_parameter(&"seg_ab", ab_list)
	mat.set_shader_parameter(&"seg_r", r_list)


func _push_all_shader_uniforms() -> void:
	var outline := _derive_outline_color(_current_color)
	var sx := _volume_preserving_x(_squish_y)

	if _body_mat != null:
		_body_mat.set_shader_parameter(&"base_color", _current_color)
		_body_mat.set_shader_parameter(&"outline_color", outline)
		_body_mat.set_shader_parameter(&"telegraph_color", _current_telegraph_color)
		_body_mat.set_shader_parameter(&"telegraph_glow", _telegraph_glow)
		_body_mat.set_shader_parameter(&"squash_stretch", Vector2(sx, _squish_y))
		_body_mat.set_shader_parameter(&"lean_x", _lean_x)
		_body_mat.set_shader_parameter(&"wobble_amplitude", _wobble_amplitude)
		_body_mat.set_shader_parameter(&"wobble_phase", _wobble_phase)
		_body_mat.set_shader_parameter(&"impact_dir", _impact_dir)
		_body_mat.set_shader_parameter(&"melt_amount", _melt_amount)
		_body_mat.set_shader_parameter(&"airborne_amount", _airborne_amount)
		_body_mat.set_shader_parameter(&"spider_lift", _spider_lift)
		_body_mat.set_shader_parameter(&"phase2_amount", _phase2_visual)
		_body_mat.set_shader_parameter(&"hurt_flash", _hurt_flash)
		_body_mat.set_shader_parameter(&"cannon_extend", _cannon_extend)
		_body_mat.set_shader_parameter(&"cannon_angle", _cannon_angle)
		_body_mat.set_shader_parameter(&"cannon_charge", _cannon_charge)
		_body_mat.set_shader_parameter(&"cannon_recoil", _cannon_recoil)
		_body_mat.set_shader_parameter(&"whip_active", _whip_active)
		_body_mat.set_shader_parameter(&"whip_wave_phase", _whip_wave_phase)
		_body_mat.set_shader_parameter(&"whip_pts", _whip_pts_shader)
		_body_mat.set_shader_parameter(&"whip_radii", _whip_radii_shader)
		_body_mat.set_shader_parameter(&"whip_bounds", _whip_bounds_shader)
		_body_mat.set_shader_parameter(&"whip_drops", _whip_drops_shader)
		_body_mat.set_shader_parameter(&"whip_drop_r", _whip_drop_r_shader)
		_body_mat.set_shader_parameter(&"maw_open", _maw_open)
		_body_mat.set_shader_parameter(&"maw_chomp", _maw_chomp)
		_body_mat.set_shader_parameter(&"facing_dir", _facing_dir)
		_body_mat.set_shader_parameter(&"look_offset", _look_offset)
		_body_mat.set_shader_parameter(&"eye_squint", _eye_squint)

	for layer_mat in [_back_mat, _front_mat]:
		if layer_mat == null:
			continue
		layer_mat.set_shader_parameter(&"base_color", _current_color)
		layer_mat.set_shader_parameter(&"outline_color", outline)
		layer_mat.set_shader_parameter(&"telegraph_color", _current_telegraph_color)
		layer_mat.set_shader_parameter(&"telegraph_glow", _telegraph_glow)
		layer_mat.set_shader_parameter(&"phase2_amount", _phase2_visual)
		layer_mat.set_shader_parameter(&"hurt_flash", _hurt_flash)


func _with_gel_alpha(color: Color) -> Color:
	return Color(color.r, color.g, color.b, minf(color.a, BLOB_GEL_ALPHA))


func _derive_outline_color(fill_color: Color) -> Color:
	return Color(
		clampf(fill_color.r * 0.23, 0.02, 0.34),
		clampf(fill_color.g * 0.25, 0.02, 0.34),
		clampf(fill_color.b * 0.31 + 0.03, 0.03, 0.38),
		1.0
	)


func _volume_preserving_x(scale_y: float) -> float:
	return clampf(1.0 / pow(maxf(scale_y, 0.38), 0.72), 0.70, 1.44)


func _spawn_goo_burst(world_pos: Vector2, count: int, tint: Color) -> void:
	if not is_inside_tree() or get_parent() == null:
		return
	var burst := CPUParticles2D.new()
	burst.global_position = world_pos
	burst.one_shot = true
	burst.explosiveness = 0.90
	burst.amount = maxi(count, 4)
	burst.lifetime = 0.55
	burst.direction = Vector2(0.0, -1.0)
	burst.spread = 145.0
	burst.gravity = Vector2(0.0, 560.0)
	burst.initial_velocity_min = 70.0
	burst.initial_velocity_max = 220.0
	burst.scale_amount_min = 3.0
	burst.scale_amount_max = 6.0
	burst.color = Color(tint.r, tint.g, tint.b, 0.92)
	get_parent().add_child(burst)
	burst.emitting = true
	var cleanup_timer := get_tree().create_timer(0.75)
	cleanup_timer.timeout.connect(func() -> void:
		if is_instance_valid(burst):
			burst.queue_free()
	)
