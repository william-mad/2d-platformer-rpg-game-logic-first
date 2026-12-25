class_name SporeRocket
extends Monster

## A planted mushroom-rocket. It sleeps until it perceives a player, warns
## with a pressurized glowing tremble, launches straight up with an ignition
## blast & PixelFX flame thruster, tips over mid-air and homes in like a
## missile with a drifting smoke trail. The first thing it touches sets off a
## layered ImpactBurst explosion. Destroying it before impact stops the blast.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const RADIAL_GLOW_TEX: Texture2D = preload("res://images/sprites/effects/soft_radial_glow.tres")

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
@export_range(0.05, 2.0, 0.05, "suffix:s") var windup_seconds: float = 0.65
@export var launch_speed: float = 520.0
@export var windup_chirp_enabled: bool = true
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
@export var dormant_color: Color = Color(0.9, 0.82, 0.68, 1.0)
@export var windup_color: Color = Color(0.98, 0.72, 0.42, 1.0)
@export var flying_color: Color = Color(0.96, 0.78, 0.56, 1.0)
@export var cap_dormant_color: Color = Color(0.84, 0.28, 0.16, 1.0)
@export var cap_blink_color: Color = Color(1.0, 0.92, 0.52, 1.0)
@export var hurt_color: Color = Color(0.98, 0.98, 1.0, 1.0)
@export var dead_color: Color = Color(0.42, 0.38, 0.32, 0.8)
@export var damage_flash_color: Color = Color(1.0, 0.75, 0.6, 1.0)
@export_range(0.03, 0.3, 0.01, "suffix:s") var smoke_trail_interval_seconds: float = 0.075

@export_group("Death Cleanup")
@export_range(0.0, 5.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.05
@export_range(0.05, 5.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.3
@export var death_sink_pixels: float = 10.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var body_polygon: Polygon2D = get_node_or_null("BodyVisual/Placeholder/Body") as Polygon2D
@onready var cap_dome: Polygon2D = get_node_or_null("BodyVisual/Placeholder/CapDome") as Polygon2D
@onready var core_window: Polygon2D = get_node_or_null("BodyVisual/Placeholder/CoreWindow") as Polygon2D
@onready var ground_shadow: Polygon2D = get_node_or_null("BodyVisual/Placeholder/Shadow") as Polygon2D
@onready var spore_rocket_sprite: AnimatedSprite2D = get_node_or_null("BodyVisual/SporeRocketSprite") as AnimatedSprite2D
@onready var placeholder_visual: Node2D = get_node_or_null("BodyVisual/Placeholder") as Node2D

var phase: Phase = Phase.DORMANT
var focus_target: Node2D
var focus_refresh_timer: float = 0.0
var windup_timer: float = 0.0
var windup_elapsed: float = 0.0
var flight_elapsed_seconds: float = 0.0
var smoke_trail_timer: float = 0.0
var hurt_stagger_timer: float = 0.0
var damage_flash_timer: float = 0.0
var detonation_started: bool = false
var rng := RandomNumberGenerator.new()
var death_tween: Tween

var _thruster_fx: PixelFxPlayer
var _thruster_light: PointLight2D
var _core_glow_sprite: Sprite2D
var _launch_warning: Node2D
var _warning_audio: AudioStreamPlayer2D


func _init() -> void:
	if impact_burst_scene == null:
		impact_burst_scene = load("res://scenes/monsters/impact_burst.tscn") as PackedScene


func _exit_tree() -> void:
	impact_burst_scene = null
	_stop_thruster_fx()


func _ready() -> void:
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	super._ready()
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.spore_rocket"
	add_to_group(&"spore_rocket")
	touch_damage_enabled = false
	_setup_rocket_glow_nodes()
	_hide_placeholder_if_art_exists()


func _setup_rocket_glow_nodes() -> void:
	if body_visual == null:
		return
	var falloff := RADIAL_GLOW_TEX

	_thruster_light = PointLight2D.new()
	_thruster_light.name = "ThrusterLight"
	_thruster_light.position = Vector2(0.0, -6.0)
	_thruster_light.texture = falloff
	_thruster_light.color = Color(1.0, 0.45, 0.12, 1.0)
	_thruster_light.energy = 0.0
	_thruster_light.enabled = false
	_thruster_light.texture_scale = 1.4
	_thruster_light.range_z_min = -1024
	_thruster_light.range_z_max = 1024
	body_visual.add_child(_thruster_light)

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	_core_glow_sprite = Sprite2D.new()
	_core_glow_sprite.name = "CoreGlow"
	_core_glow_sprite.position = Vector2(0.0, -17.0)
	_core_glow_sprite.texture = falloff
	_core_glow_sprite.material = add_mat
	_core_glow_sprite.modulate = Color(1.0, 0.42, 0.12, 0.0)
	_core_glow_sprite.scale = Vector2(0.14, 0.14)
	_core_glow_sprite.visible = false
	body_visual.add_child(_core_glow_sprite)

	# Crisp overhead blinking "!" heads-up icon during launch windup.
	_launch_warning = Node2D.new()
	_launch_warning.name = "LaunchWarning"
	_launch_warning.position = Vector2(0.0, -48.0)
	_launch_warning.z_index = 22
	_launch_warning.visible = false
	add_child(_launch_warning)

	var badge_bg := Polygon2D.new()
	badge_bg.color = Color(0.18, 0.04, 0.04, 0.92)
	badge_bg.polygon = PackedVector2Array([
		Vector2(-7, -10), Vector2(7, -10), Vector2(9, -6), Vector2(9, 4),
		Vector2(5, 8), Vector2(0, 12), Vector2(-5, 8), Vector2(-9, 4), Vector2(-9, -6)
	])
	_launch_warning.add_child(badge_bg)

	var excl_bar := Polygon2D.new()
	excl_bar.color = Color(1.0, 0.28, 0.12, 1.0)
	excl_bar.polygon = PackedVector2Array([Vector2(-2, -7), Vector2(2, -7), Vector2(1.5, 1), Vector2(-1.5, 1)])
	_launch_warning.add_child(excl_bar)

	var excl_dot := Polygon2D.new()
	excl_dot.color = Color(1.0, 0.92, 0.45, 1.0)
	excl_dot.polygon = PackedVector2Array([Vector2(-1.8, 3), Vector2(1.8, 3), Vector2(1.8, 6.2), Vector2(-1.8, 6.2)])
	_launch_warning.add_child(excl_dot)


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
		windup_elapsed = 0.0
		smoke_trail_timer = 0.0
		_apply_visual_squish(1.08, 0.9, windup_color)
		_play_windup_warning_chirp()
		_play_spore_rocket_animation(&"launch")


func _process_windup(delta: float) -> void:
	apply_gravity(delta, gravity)
	velocity.x = move_toward(velocity.x, 0.0, hurt_stagger_deceleration * delta)
	_move_with_rope()
	_process_hurt_stagger(delta)

	windup_timer = maxf(windup_timer - delta, 0.0)
	windup_elapsed += delta
	var ratio := clampf(1.0 - windup_timer / maxf(windup_seconds, 0.05), 0.0, 1.0)
	# Rapid, unmistakable warning blink accelerating right before liftoff.
	var blink_wave := sin(windup_elapsed * (22.0 + 38.0 * ratio))
	var blink_on := blink_wave > 0.0
	var pulse := 1.0 if blink_on else 0.18

	if body_visual != null:
		# Anticipation crouch & tremble: the mushroom cap coils before launching.
		var shake := lerpf(1.0, 2.4, ratio)
		body_visual.position.x = rng.randf_range(-shake, shake)
		body_visual.scale = Vector2(lerpf(1.02, 1.18, ratio), lerpf(0.98, 0.80, ratio))
	if body_polygon != null:
		body_polygon.color = windup_color.lerp(Color(1.0, 0.92, 0.58, 1.0), pulse * 0.55)
	if cap_dome != null:
		cap_dome.color = cap_blink_color if blink_on else cap_dormant_color
	if core_window != null:
		core_window.color = Color(1.0, 0.96, 0.65, 1.0) if blink_on else Color(1.0, 0.28, 0.1, 0.85)
	if _launch_warning != null:
		_launch_warning.visible = true
		_launch_warning.position.y = -48.0 - (3.0 if blink_on else 0.0)
		_launch_warning.scale = Vector2.ONE * (1.15 if blink_on else 0.88)
		_launch_warning.modulate = Color(1.0, 0.96, 0.72, 1.0) if blink_on else Color(1.0, 0.32, 0.16, 0.45)
	if _thruster_light != null:
		_thruster_light.enabled = true
		_thruster_light.energy = lerpf(0.55, 2.1, ratio) * pulse
		_thruster_light.texture_scale = lerpf(1.1, 2.0, ratio)
	if _core_glow_sprite != null:
		_core_glow_sprite.visible = true
		var glow_s := lerpf(0.12, 0.28, ratio) * (0.75 + 0.35 * pulse)
		_core_glow_sprite.scale = Vector2(glow_s, glow_s)
		_core_glow_sprite.modulate = Color(1.0, 0.44 + 0.42 * pulse, 0.14, lerpf(0.45, 0.96, ratio) * pulse)

	smoke_trail_timer -= delta
	if smoke_trail_timer <= 0.0:
		smoke_trail_timer = 0.12
		_spawn_smoke_puff(global_position + Vector2(rng.randf_range(-6.0, 6.0), -2.0), 0.28, Color(0.95, 0.82, 0.64, 0.65))

	if windup_timer <= 0.0:
		_launch()


func _launch() -> void:
	if body_visual != null:
		body_visual.position.x = 0.0
	if cap_dome != null:
		cap_dome.color = cap_dormant_color
	if _launch_warning != null:
		_launch_warning.visible = false
	if ground_shadow != null:
		ground_shadow.visible = false
	collision_mask = 3  # terrain + players/NPCs: the first touch is the blast
	velocity = Vector2(0.0, -launch_speed)
	flight_elapsed_seconds = 0.0
	smoke_trail_timer = 0.0
	phase = Phase.LAUNCH
	_apply_visual_squish(0.85, 1.2, flying_color)
	_play_spore_rocket_animation(&"fly")
	_spawn_launch_pad_fx()
	_start_thruster_fx()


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
	if _thruster_light != null:
		_thruster_light.enabled = true
		_thruster_light.energy = 1.45 + 0.25 * sin(flight_elapsed_seconds * 42.0)
	if _core_glow_sprite != null:
		_core_glow_sprite.visible = true
		_core_glow_sprite.scale = Vector2(0.18, 0.18)
		_core_glow_sprite.modulate = Color(1.0, 0.68, 0.22, 0.82)

	smoke_trail_timer -= delta
	if smoke_trail_timer <= 0.0:
		smoke_trail_timer = maxf(smoke_trail_interval_seconds, 0.03)
		var back_dir := -velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.DOWN
		_spawn_smoke_puff(
			global_position + back_dir * 16.0,
			rng.randf_range(0.24, 0.36),
			Color(0.88, 0.82, 0.72, 0.58)
		)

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


# Launch & Thruster FX --------------------------------------------------------

func _spawn_launch_pad_fx() -> void:
	if not is_inside_tree():
		return
	var parent := _get_burst_parent()
	if parent == null:
		return
	if PIXEL_FX_SCRIPT.has_effect(&"impacts/heavy-landing"):
		PIXEL_FX_SCRIPT.spawn(parent, &"impacts/heavy-landing", global_position + Vector2(0.0, 6.0), {
			"loop": false,
			"auto_free": true,
			"scale": 0.62,
			"speed_scale": 1.35,
			"unshaded": true,
			"z_index": 18,
			"modulate": Color(1.0, 0.78, 0.48, 0.88),
		})


func _start_thruster_fx() -> void:
	_stop_thruster_fx()
	if body_visual == null or not PIXEL_FX_SCRIPT.has_effect(&"fire/fireball"):
		return
	_thruster_fx = PixelFxPlayer.new()
	_thruster_fx.name = "ThrusterFlameFx"
	# Fireball sprite points +X; rotating -PI/2 aims the head up into the nozzle
	# and streams the roaring flame plume straight out the tail (+Y in local space).
	_thruster_fx.position = Vector2(0.0, 4.0)
	_thruster_fx.rotation = -PI / 2.0
	body_visual.add_child(_thruster_fx)
	_thruster_fx.play(&"fire/fireball", {
		"loop": true,
		"auto_free": false,
		"scale": 0.42,
		"speed_scale": 1.6,
		"unshaded": true,
		"z_index": -1,
	})


func _stop_thruster_fx() -> void:
	if _thruster_fx != null and is_instance_valid(_thruster_fx):
		_thruster_fx.queue_free()
	_thruster_fx = null
	if _thruster_light != null and is_instance_valid(_thruster_light):
		_thruster_light.enabled = false
		_thruster_light.energy = 0.0
	if _core_glow_sprite != null and is_instance_valid(_core_glow_sprite):
		_core_glow_sprite.visible = false
	if _launch_warning != null and is_instance_valid(_launch_warning):
		_launch_warning.visible = false


func _play_windup_warning_chirp() -> void:
	if not windup_chirp_enabled or not is_inside_tree():
		return
	if _warning_audio == null:
		var generator := AudioStreamGenerator.new()
		generator.mix_rate = 22050.0
		generator.buffer_length = 0.22
		_warning_audio = AudioStreamPlayer2D.new()
		_warning_audio.name = "WarningChirpAudio"
		_warning_audio.stream = generator
		_warning_audio.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
		add_child(_warning_audio)
	_warning_audio.stop()
	_warning_audio.play()
	var playback := _warning_audio.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var duration := 0.18
	var frame_count := int(22050.0 * duration)
	for i in range(frame_count):
		var p := float(i) / float(frame_count)
		# Two quick rising alert pips before liftoff.
		var pip := 1.0 if (p < 0.38 or p > 0.54) else 0.0
		var freq := lerpf(520.0, 1180.0, p)
		var env := sin(p * PI) * pip
		var sample := sin(p * TAU * freq * duration) * env * 0.14
		playback.push_frame(Vector2(sample, sample))


func _spawn_smoke_puff(world_pos: Vector2, fx_scale: float, tint: Color) -> void:
	if not is_inside_tree() or not PIXEL_FX_SCRIPT.has_effect(&"spawn/poof"):
		return
	var parent := _get_burst_parent()
	if parent == null:
		return
	PIXEL_FX_SCRIPT.spawn(parent, &"spawn/poof", world_pos, {
		"loop": false,
		"auto_free": true,
		"scale": fx_scale,
		"speed_scale": 1.65,
		"unshaded": true,
		"z_index": 14,
		"modulate": tint,
	})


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
		# Shot down mid-flight: harmless fizzle poof, no explosion, no loot.
		_spawn_smoke_puff(global_position, 0.55, Color(1.0, 0.9, 0.72, 0.85))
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
	_stop_thruster_fx()
	_apply_visual_squish(1.3, 0.45, dead_color)
	_play_spore_rocket_animation(&"blast")
	set_physics_process(false)
	if detonation_started and body_visual != null:
		# The ImpactBurst owns the blast spectacle; hide the dead shell right away.
		body_visual.visible = false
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
