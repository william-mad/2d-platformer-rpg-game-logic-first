class_name ImpactBurst
extends Node2D

## Layered impact explosion visual for Spore Rocket detonations:
## combines PixelFX fiery blast + debris + additive impact flash + PointLight2D
## pulse + expanding shockwave ring, then frees itself cleanly.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const RADIAL_GLOW_TEX: Texture2D = preload("res://images/sprites/effects/soft_radial_glow.tres")

@export var burst_radius: float = 155.0
@export_range(0.1, 3.0, 0.05, "suffix:s") var burst_seconds: float = 0.45
@export_range(0.4, 4.0, 0.05, "suffix:s") var cleanup_seconds: float = 1.45
@export var burst_color: Color = Color(1.0, 0.66, 0.28, 1.0)
@export var boom_sound_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var boom_volume: float = 0.24

@onready var flash_poly: Polygon2D = get_node_or_null("Flash") as Polygon2D
@onready var ring_line: Line2D = get_node_or_null("Ring") as Line2D

var _blast_light: PointLight2D
var _boom_audio: AudioStreamPlayer2D


func _ready() -> void:
	add_to_group(&"impact_burst")
	z_index = 20
	_spawn_layered_pixelfx()
	_spawn_blast_light()
	_play_boom_sound()
	_animate_ring_and_cleanup()


func _spawn_layered_pixelfx() -> void:
	if PIXEL_FX_SCRIPT.has_effect(&"explosions/big-explosion"):
		var big_fx := PixelFxPlayer.new()
		big_fx.name = "BigExplosionFx"
		big_fx.position = Vector2(0.0, 26.0)
		add_child(big_fx)
		big_fx.play(&"explosions/big-explosion", {
			"loop": false,
			"auto_free": true,
			"scale": 0.95,
			"speed_scale": 2.4,
			"unshaded": true,
			"z_index": 2,
		})

	if PIXEL_FX_SCRIPT.has_effect(&"explosions/dirt-explosion"):
		var dirt_fx := PixelFxPlayer.new()
		dirt_fx.name = "DirtExplosionFx"
		dirt_fx.position = Vector2(0.0, 14.0)
		add_child(dirt_fx)
		dirt_fx.play(&"explosions/dirt-explosion", {
			"loop": false,
			"auto_free": true,
			"scale": 0.72,
			"speed_scale": 2.1,
			"unshaded": true,
			"z_index": 1,
			"modulate": Color(1.0, 0.88, 0.76, 0.85),
		})

	if PIXEL_FX_SCRIPT.has_effect(&"impacts/hit-flash"):
		var flash_fx := PixelFxPlayer.new()
		flash_fx.name = "HitFlashFx"
		flash_fx.position = Vector2(0.0, 4.0)
		add_child(flash_fx)
		flash_fx.play(&"impacts/hit-flash", {
			"loop": false,
			"auto_free": true,
			"scale": 1.65,
			"speed_scale": 1.25,
			"additive": true,
			"z_index": 4,
			"modulate": Color(1.0, 0.86, 0.52, 1.0),
		})


func _spawn_blast_light() -> void:
	_blast_light = PointLight2D.new()
	_blast_light.name = "BlastLight"
	_blast_light.texture = RADIAL_GLOW_TEX
	_blast_light.color = Color(1.0, 0.54, 0.16, 1.0)
	_blast_light.energy = 2.6
	_blast_light.texture_scale = 2.8
	_blast_light.range_z_min = -1024
	_blast_light.range_z_max = 1024
	add_child(_blast_light)

	var light_tween := create_tween()
	light_tween.tween_property(_blast_light, "energy", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	light_tween.parallel().tween_property(_blast_light, "texture_scale", 3.6, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _animate_ring_and_cleanup() -> void:
	var wave_time := maxf(burst_seconds, 0.05)
	var total_time := maxf(cleanup_seconds, wave_time)
	var ring_tween := create_tween()

	if flash_poly != null:
		flash_poly.scale = Vector2.ONE * 8.0
		flash_poly.modulate = Color(1.0, 0.94, 0.72, 0.92)
		ring_tween.tween_property(flash_poly, "scale", Vector2.ONE * (burst_radius * 0.78), wave_time * 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ring_tween.parallel().tween_property(flash_poly, "modulate:a", 0.0, wave_time * 0.55)

	if ring_line != null:
		ring_line.scale = Vector2.ONE * 10.0
		ring_line.modulate = Color(burst_color.r, burst_color.g, burst_color.b, 0.95)
		ring_tween.parallel().tween_property(ring_line, "scale", Vector2.ONE * burst_radius, wave_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ring_tween.parallel().tween_property(ring_line, "modulate:a", 0.0, wave_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var cleanup_tween := create_tween()
	cleanup_tween.tween_interval(total_time)
	cleanup_tween.tween_callback(Callable(self, "queue_free"))


func _play_boom_sound() -> void:
	if not boom_sound_enabled or not is_inside_tree():
		return
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = 22050.0
	generator.buffer_length = 0.25
	_boom_audio = AudioStreamPlayer2D.new()
	_boom_audio.name = "BoomAudio"
	_boom_audio.stream = generator
	_boom_audio.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(_boom_audio)
	_boom_audio.play()
	var playback := _boom_audio.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	var duration := 0.22
	var frame_count := int(22050.0 * duration)
	var lp := 0.0
	for i in range(frame_count):
		var progress := float(i) / float(frame_count)
		var env := pow(1.0 - progress, 1.8)
		var bass_freq := lerpf(135.0, 38.0, progress)
		var bass := sin(progress * TAU * bass_freq * duration)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.16)
		var sample := (bass * 0.65 + lp * 0.55) * env * boom_volume
		playback.push_frame(Vector2(sample, sample))
