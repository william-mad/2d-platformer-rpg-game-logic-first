class_name PoisonCloud
extends Area2D

## Lingering aftermath of a puffshroom detonation: distinctly non-fiery toxic
## fungal gas rupture — billowing chartreuse spore puffs, bubbling toxic puddle,
## swirling poison mist, rising toxic spore motes, and a red-to-lime flash light.
## Monsters are immune (layer 2 only), and the cloud itself is the damage source.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const RADIAL_GLOW_TEX: Texture2D = preload("res://images/sprites/effects/soft_radial_glow.tres")

@export var damage_per_tick: float = 0.35
@export var knockout_damage_per_tick: float = 3.0
@export_range(0.1, 5.0, 0.1, "suffix:s") var tick_interval_seconds: float = 0.5
@export_range(0.5, 20.0, 0.5, "suffix:s") var cloud_duration_seconds: float = 4.0
@export_range(0.0, 1.0, 0.05) var initial_damage_flash_alpha: float = 0.72
@export var burst_sound_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var burst_volume: float = 0.2

var _remaining_seconds: float = 0.0
var _tick_timer: float = 0.0
var _wobble_phase: float = 0.0
var _finished: bool = false

@onready var flash_polygon: Polygon2D = get_node_or_null("Flash") as Polygon2D
@onready var haze_polys: Array[Polygon2D] = []
@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D

var _mist_fx: PixelFxPlayer
var _puddle_fx: PixelFxPlayer
var _spore_motes: CPUParticles2D
var _cloud_light: PointLight2D
var _burst_audio: AudioStreamPlayer2D


func _ready() -> void:
	add_to_group(&"poison_cloud")
	_remaining_seconds = maxf(cloud_duration_seconds, 0.2)
	_tick_timer = maxf(tick_interval_seconds, 0.1)
	for child in get_children():
		var polygon := child as Polygon2D
		if polygon != null and polygon.name != &"Flash":
			haze_polys.append(polygon)
	_spawn_toxic_rupture_fx()
	_spawn_cloud_light()
	_play_burst_sound()
	_play_flash()


func _spawn_toxic_rupture_fx() -> void:
	# Billowing spore-gas rupture (soft powdery puff cluster, NOT fiery explosion).
	if PIXEL_FX_SCRIPT.has_effect(&"spawn/poof"):
		var puffs := [
			{"name": "ToxicPuffCenter", "pos": Vector2(0.0, -8.0), "scale": 1.35, "speed": 1.05, "col": Color(0.76, 0.96, 0.30, 0.92), "z": 18},
			{"name": "ToxicPuffLeft", "pos": Vector2(-38.0, 4.0), "scale": 0.95, "speed": 1.2, "col": Color(0.62, 0.88, 0.26, 0.84), "z": 17},
			{"name": "ToxicPuffRight", "pos": Vector2(38.0, 2.0), "scale": 0.95, "speed": 1.15, "col": Color(0.68, 0.92, 0.28, 0.84), "z": 17},
		]
		for spec: Dictionary in puffs:
			var puff_fx := PixelFxPlayer.new()
			puff_fx.name = String(spec["name"])
			puff_fx.position = spec["pos"] as Vector2
			add_child(puff_fx)
			puff_fx.play(&"spawn/poof", {
				"loop": false,
				"auto_free": true,
				"scale": float(spec["scale"]),
				"speed_scale": float(spec["speed"]),
				"unshaded": true,
				"z_index": int(spec["z"]),
				"modulate": spec["col"] as Color,
			})

	# Expanding toxic dome splash right around the ground line.
	if PIXEL_FX_SCRIPT.has_effect(&"nature/acid-splash"):
		var splash_fx := PixelFxPlayer.new()
		splash_fx.name = "AcidSplashFx"
		splash_fx.position = Vector2(0.0, 6.0)
		add_child(splash_fx)
		splash_fx.play(&"nature/acid-splash", {
			"loop": false,
			"auto_free": true,
			"scale": 0.95,
			"speed_scale": 1.35,
			"unshaded": true,
			"z_index": 16,
		})

	# Lingering bubbling toxic ground puddle + swirling poison cloud.
	if PIXEL_FX_SCRIPT.has_effect(&"nature/toxic-puddle"):
		_puddle_fx = PixelFxPlayer.new()
		_puddle_fx.name = "ToxicPuddleFx"
		_puddle_fx.position = Vector2(0.0, 8.0)
		add_child(_puddle_fx)
		_puddle_fx.play(&"nature/toxic-puddle", {
			"loop": true,
			"auto_free": false,
			"scale": 0.86,
			"speed_scale": 1.0,
			"unshaded": true,
			"z_index": 11,
			"modulate": Color(0.88, 1.0, 0.62, 0.88),
		})

	if PIXEL_FX_SCRIPT.has_effect(&"nature/poison-cloud"):
		_mist_fx = PixelFxPlayer.new()
		_mist_fx.name = "PoisonMistFx"
		_mist_fx.position = Vector2(0.0, 4.0)
		add_child(_mist_fx)
		_mist_fx.play(&"nature/poison-cloud", {
			"loop": true,
			"auto_free": false,
			"scale": 0.92,
			"speed_scale": 1.0,
			"unshaded": true,
			"z_index": 12,
			"modulate": Color(0.90, 1.0, 0.68, 0.88),
		})

	# Rising glowing toxic spore motes drifting out of the ruptured sac.
	_spore_motes = CPUParticles2D.new()
	_spore_motes.name = "ToxicSporeMotes"
	_spore_motes.position = Vector2(0.0, -8.0)
	_spore_motes.z_index = 15
	_spore_motes.amount = 22
	_spore_motes.lifetime = 1.25
	_spore_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_spore_motes.emission_rect_extents = Vector2(62.0, 16.0)
	_spore_motes.direction = Vector2(0.0, -1.0)
	_spore_motes.spread = 35.0
	_spore_motes.gravity = Vector2(0.0, -18.0)
	_spore_motes.initial_velocity_min = 12.0
	_spore_motes.initial_velocity_max = 38.0
	_spore_motes.scale_amount_min = 1.8
	_spore_motes.scale_amount_max = 3.8
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray([
		Color(0.86, 1.0, 0.34, 0.95),
		Color(0.56, 0.88, 0.22, 0.72),
		Color(0.38, 0.62, 0.18, 0.0),
	])
	_spore_motes.color_ramp = ramp
	add_child(_spore_motes)


func _spawn_cloud_light() -> void:
	_cloud_light = PointLight2D.new()
	_cloud_light.name = "ToxicBlastLight"
	_cloud_light.position = Vector2(0.0, -14.0)
	_cloud_light.texture = RADIAL_GLOW_TEX
	_cloud_light.color = Color(1.0, 0.22, 0.12, 1.0)
	_cloud_light.energy = 1.85
	_cloud_light.texture_scale = 2.1
	_cloud_light.range_z_min = -1024
	_cloud_light.range_z_max = 1024
	add_child(_cloud_light)

	var light_tween := create_tween()
	light_tween.tween_property(_cloud_light, "color", Color(0.58, 0.98, 0.24, 1.0), 0.24)
	light_tween.parallel().tween_property(_cloud_light, "energy", 0.62, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _play_flash() -> void:
	if flash_polygon == null:
		return
	flash_polygon.color = Color(0.76, 0.98, 0.36, initial_damage_flash_alpha)
	flash_polygon.scale = Vector2.ONE * 0.45
	flash_polygon.modulate.a = initial_damage_flash_alpha
	var tween := create_tween()
	tween.tween_property(flash_polygon, "scale", Vector2.ONE * 1.15, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(flash_polygon, "modulate:a", 0.0, 0.32)


func _physics_process(delta: float) -> void:
	if _finished:
		return
	_remaining_seconds -= delta
	if _remaining_seconds <= 0.0:
		_dissipate()
		return

	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = maxf(tick_interval_seconds, 0.1)
		_apply_poison_tick()

	_wobble_phase += delta
	_wobble_visuals(delta)


func _apply_poison_tick() -> void:
	if not is_inside_tree():
		return
	for body in get_overlapping_bodies():
		var candidate := body as Node2D
		if candidate == null or not is_instance_valid(candidate):
			continue
		if candidate.is_in_group("monster") or candidate.is_in_group("monsters"):
			continue
		if not candidate.has_method("take_damage"):
			continue
		var dead_value = candidate.get("dead")
		if typeof(dead_value) == TYPE_BOOL and bool(dead_value):
			continue
		if candidate.has_method("get_current_health") and float(candidate.call("get_current_health")) <= 0.0:
			continue
		candidate.call("take_damage", damage_per_tick, global_position, self, knockout_damage_per_tick)


func _wobble_visuals(_delta: float) -> void:
	var thinning := clampf(_remaining_seconds / maxf(cloud_duration_seconds, 0.2), 0.0, 1.0)
	var haze_base := 0.12 if _mist_fx != null else 0.28
	for index in haze_polys.size():
		var polygon := haze_polys[index]
		var offset := float(index) * 2.1
		polygon.position.x = sin(_wobble_phase * 1.7 + offset) * 6.0
		polygon.position.y = cos(_wobble_phase * 1.3 + offset) * 4.0 - 18.0
		polygon.modulate.a = (haze_base + 0.06 * sin(_wobble_phase * 2.0 + offset)) * thinning
	if _mist_fx != null and is_instance_valid(_mist_fx):
		_mist_fx.modulate.a = clampf(thinning * 1.25, 0.0, 0.9)
	if _puddle_fx != null and is_instance_valid(_puddle_fx):
		_puddle_fx.modulate.a = clampf(thinning * 1.35, 0.0, 0.9)
	if _spore_motes != null and is_instance_valid(_spore_motes):
		_spore_motes.emitting = thinning > 0.25
	if _cloud_light != null and is_instance_valid(_cloud_light) and _wobble_phase > 0.35:
		_cloud_light.energy = 0.62 * thinning


func _dissipate() -> void:
	if _finished:
		return
	_finished = true
	set_deferred("monitoring", false)
	if _spore_motes != null and is_instance_valid(_spore_motes):
		_spore_motes.emitting = false
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	if _cloud_light != null and is_instance_valid(_cloud_light):
		tween.parallel().tween_property(_cloud_light, "energy", 0.0, 0.4)
	tween.tween_callback(Callable(self, "queue_free"))


func _play_burst_sound() -> void:
	if not burst_sound_enabled or not is_inside_tree():
		return
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = 22050.0
	generator.buffer_length = 0.26
	_burst_audio = AudioStreamPlayer2D.new()
	_burst_audio.name = "ToxicBurstAudio"
	_burst_audio.stream = generator
	_burst_audio.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(_burst_audio)
	_burst_audio.play()
	var playback := _burst_audio.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	var duration := 0.24
	var frame_count := int(22050.0 * duration)
	var lp := 0.0
	for i in range(frame_count):
		var progress := float(i) / float(frame_count)
		# Wet organic sac pop followed by airy gas hiss.
		var pop := sin(progress * TAU * lerpf(240.0, 85.0, progress) * duration) * exp(-progress * 18.0)
		var hiss_env := sin(clampf(progress * 2.2, 0.0, 1.0) * PI) * pow(1.0 - progress, 1.2)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.22)
		var sample := (pop * 0.5 + (white - lp) * 0.65 * hiss_env) * burst_volume
		playback.push_frame(Vector2(sample, sample))
