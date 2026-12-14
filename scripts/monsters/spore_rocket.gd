class_name SporeRocket
extends Monster

## A planted mushroom-rocket. It sleeps until it perceives a player, warns
## with a short shake, launches straight up, tips over mid-air and homes in
## like a missile: its velocity turns toward the target at a limited rate, so
## it is fast but a late sidestep still makes it overshoot. The first thing it
## touches (terrain, player, NPC) sets off a big impact blast. Destroying it
## before impact keeps the blast from ever happening.

enum Phase {
	DORMANT,
	WINDUP,
	LAUNCH,
	FLY,
	DEAD
}

@export_group("Senses")
@export_range(24.0, 1600.0, 1.0, "suffix:px") var alert_radius: float = 480.0
## Puffshroom lesson applied: rescan often, never stand blind.
@export_range(0.1, 30.0, 0.1, "suffix:s") var focus_refresh_seconds: float = 0.4

@export_group("Launch")
@export_range(0.05, 2.0, 0.05, "suffix:s") var windup_seconds: float = 0.35
@export var launch_speed: float = 520.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var launch_duration_seconds: float = 0.3
@export_range(0.5, 8.0, 0.1, "rad/s") var flight_turn_rate: float = 3.4
## A rocket that never hits anything still comes down eventually.
@export_range(1.0, 12.0, 0.5, "suffix:s") var flight_timeout_seconds: float = 4.0
@export var gravity: float = 1500.0

@export_group("Blast")
@export_range(24.0, 400.0, 1.0, "suffix:px") var blast_radius: float = 200.0
@export var blast_damage: float = 4.0
@export var blast_knockout_damage: float = 45.0
## Proximity fuse: a target this close during flight detonates the rocket even
## without a direct collision (a very close target is tighter than the
## missile's own turning radius).
@export_range(0.0, 200.0, 1.0, "suffix:px") var blast_proximity_distance: float = 45.0
@export var impact_burst_scene: PackedScene

@export_group("Hurt")
@export_range(0.0, 2.0, 0.01, "suffix:s") var hurt_stagger_seconds: float = 0.25
@export var hurt_stagger_deceleration: float = 900.0

@export_group("Visual Indicator")
@export var dormant_color: Color = Color(0.85, 0.6, 0.38, 1.0)
@export var windup_color: Color = Color(0.95, 0.55, 0.3, 1.0)
@export var flying_color: Color = Color(1.0, 0.66, 0.32, 1.0)
@export var hurt_color: Color = Color(0.98, 0.98, 1.0, 1.0)
@export var dead_color: Color = Color(0.42, 0.38, 0.32, 0.8)
@export var damage_flash_color: Color = Color(1.0, 0.75, 0.6, 1.0)

@export_group("Death Cleanup")
@export_range(0.0, 5.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.05
@export_range(0.05, 5.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.3
@export var death_sink_pixels: float = 10.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var body_polygon: Polygon2D = get_node_or_null("BodyVisual/Placeholder/Body") as Polygon2D
@onready var spore_rocket_sprite: AnimatedSprite2D = get_node_or_null("BodyVisual/SporeRocketSprite") as AnimatedSprite2D
@onready var placeholder_visual: Node2D = get_node_or_null("BodyVisual/Placeholder") as Node2D

var phase: Phase = Phase.DORMANT
var focus_target: Node2D
var focus_refresh_timer: float = 0.0
var windup_timer: float = 0.0
var flight_elapsed_seconds: float = 0.0
var hurt_stagger_timer: float = 0.0
var damage_flash_timer: float = 0.0
var detonation_started: bool = false
var rng := RandomNumberGenerator.new()
var death_tween: Tween


func _init() -> void:
	if impact_burst_scene == null:
		impact_burst_scene = load("res://scenes/monsters/impact_burst.tscn") as PackedScene


func _exit_tree() -> void:
	impact_burst_scene = null


func _ready() -> void:
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	super._ready()
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.spore_rocket"
	add_to_group(&"spore_rocket")
	touch_damage_enabled = false
	_hide_placeholder_if_art_exists()


func _hide_placeholder_if_art_exists() -> void:
	if spore_rocket_sprite == null or spore_rocket_sprite.sprite_frames == null:
		return
	for animation_name in spore_rocket_sprite.sprite_frames.get_animation_names():
		if spore_rocket_sprite.sprite_frames.get_frame_count(animation_name) > 0:
			if placeholder_visual != null:
				placeholder_visual.visible = false
			return


func _physics_process(delta: float) -> void:
	if dead or phase == Phase.DEAD:
		return

	damage_flash_timer = maxf(damage_flash_timer - delta, 0.0)

	match phase:
		Phase.DORMANT:
			_process_dormant(delta)
		Phase.WINDUP:
			_process_windup(delta)
		Phase.LAUNCH, Phase.FLY:
			_process_flight(delta)
		_:
			pass


# Ground phases ---------------------------------------------------------------

func _process_dormant(delta: float) -> void:
	apply_gravity(delta, gravity)
	velocity.x = move_toward(velocity.x, 0.0, hurt_stagger_deceleration * delta)
	_move_with_rope()
	_process_hurt_stagger(delta)

	focus_refresh_timer = maxf(focus_refresh_timer - delta, 0.0)
	if focus_refresh_timer > 0.0:
		return
	focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
	focus_target = get_closest_target(alert_radius)
	if is_valid_target(focus_target):
		phase = Phase.WINDUP
		windup_timer = maxf(windup_seconds, 0.05)
		_apply_visual_squish(0.9, 1.12, windup_color)
		_play_spore_rocket_animation(&"launch")


func _process_windup(delta: float) -> void:
	apply_gravity(delta, gravity)
	velocity.x = move_toward(velocity.x, 0.0, hurt_stagger_deceleration * delta)
	_move_with_rope()
	_process_hurt_stagger(delta)

	windup_timer = maxf(windup_timer - delta, 0.0)
	if body_visual != null:
		# Anticipation tremble: the rocket is pressurizing.
		body_visual.position.x = rng.randf_range(-1.5, 1.5)
		body_visual.scale = Vector2(0.92, 1.1)
	if body_polygon != null:
		body_polygon.color = windup_color

	if windup_timer <= 0.0:
		_launch()


func _launch() -> void:
	if body_visual != null:
		body_visual.position.x = 0.0
	collision_mask = 3  # terrain + players/NPCs: the first touch is the blast
	velocity = Vector2(0.0, -launch_speed)
	flight_elapsed_seconds = 0.0
	phase = Phase.LAUNCH
	_apply_visual_squish(0.85, 1.2, flying_color)
	_play_spore_rocket_animation(&"fly")


# Flight ----------------------------------------------------------------------

func _process_flight(delta: float) -> void:
	flight_elapsed_seconds += delta
	if phase == Phase.LAUNCH and flight_elapsed_seconds >= launch_duration_seconds:
		phase = Phase.FLY

	if phase == Phase.FLY:
		_steer_toward_target(delta)
		if focus_target != null and is_instance_valid(focus_target):
			# Proximity fuse: close enough counts as a hit.
			if global_position.distance_to(focus_target.global_position) <= blast_proximity_distance:
				_detonate()
				return
		if flight_elapsed_seconds >= flight_timeout_seconds:
			# A rocket that never hit anything comes down anyway.
			_detonate()
			return

	_apply_visual_squish(0.85, 1.2, flying_color)
	if body_visual != null:
		# The body points along its velocity (placeholder art faces up).
		body_visual.rotation = velocity.angle() + PI / 2.0

	var collision := move_and_collide(velocity * delta)
	if collision != null:
		_detonate()


func _steer_toward_target(delta: float) -> void:
	if focus_target == null or not is_instance_valid(focus_target):
		return  # lost target: keep flying straight until impact or timeout

	var desired_angle := (focus_target.global_position - global_position).angle()
	var turn := wrapf(desired_angle - velocity.angle(), -PI, PI)
	var max_turn := flight_turn_rate * delta
	velocity = velocity.rotated(clampf(turn, -max_turn, max_turn))


func _move_with_rope() -> void:
	velocity = Rope.finalize_attached_body_velocity(
		self,
		velocity,
		velocity,
		get_physics_process_delta_time()
	)
	move_and_slide()


# Blast -----------------------------------------------------------------------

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
	if impact_burst_scene != null and is_inside_tree():
		var burst := impact_burst_scene.instantiate() as ImpactBurst
		if burst != null:
			var parent := _get_burst_parent()
			parent.add_child(burst)
			burst.global_position = global_position
	# The rocket is gone; nothing is left to salvage from an impact.
	get_inventory().apply_save_data(InventoryModel.get_empty_save_data())
	die()


func _get_burst_parent() -> Node:
	if get_tree() != null and get_tree().current_scene != null:
		return get_tree().current_scene
	return get_parent()


func die() -> void:
	if (phase == Phase.LAUNCH or phase == Phase.FLY) and not detonation_started:
		# Shot down mid-flight: the rocket pops harmlessly and its volatile
		# payload burns up with it.
		get_inventory().apply_save_data(InventoryModel.get_empty_save_data())
	super.die()


# Damage ----------------------------------------------------------------------

func _process_hurt_stagger(delta: float) -> void:
	if hurt_stagger_timer <= 0.0:
		if damage_flash_timer <= 0.0 and phase == Phase.DORMANT:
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
	damage_flash_timer = maxf(hurt_stagger_seconds, 0.0)
	if phase == Phase.LAUNCH or phase == Phase.FLY:
		# A missile does not flinch mid-air; chipping it only matters if it
		# dies before impact.
		if body_polygon != null:
			body_polygon.color = damage_flash_color
		return
	hurt_stagger_timer = maxf(hurt_stagger_seconds, 0.0)
	apply_knockback_from(damage_source_position)
	_play_spore_rocket_animation(&"hurt")


func _on_died() -> void:
	phase = Phase.DEAD
	_apply_visual_squish(1.3, 0.45, dead_color)
	_play_spore_rocket_animation(&"blast")
	set_physics_process(false)
	_start_death_cleanup()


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
		death_tween.parallel().tween_property(body_visual, "scale", Vector2(1.3, 0.4), maxf(death_fade_seconds, 0.05))
	death_tween.tween_callback(Callable(self, "queue_free"))


# Visuals ---------------------------------------------------------------------

func _apply_visual_squish(scale_x: float, scale_y: float, color: Color) -> void:
	if body_visual != null:
		body_visual.scale = Vector2(scale_x, scale_y)
	if body_polygon != null:
		body_polygon.color = color


func _restore_visual_shape() -> void:
	_apply_visual_squish(1.0, 1.0, dormant_color)
	if body_visual != null:
		body_visual.position.x = 0.0


func _get_color_for_phase() -> Color:
	match phase:
		Phase.WINDUP:
			return windup_color
		Phase.LAUNCH, Phase.FLY:
			return flying_color
		Phase.DEAD:
			return dead_color
		_:
			return dormant_color


func _play_spore_rocket_animation(animation_name: StringName) -> void:
	# Animation slot for the finished illustrations: add named animations to
	# SporeRocketSprite's SpriteFrames and they are picked up automatically.
	if (
		spore_rocket_sprite == null
		or spore_rocket_sprite.sprite_frames == null
		or not spore_rocket_sprite.sprite_frames.has_animation(animation_name)
	):
		return
	if spore_rocket_sprite.animation == animation_name and spore_rocket_sprite.is_playing():
		return

	spore_rocket_sprite.play(animation_name)
