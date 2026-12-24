class_name CloneSwapVfx
extends Node2D

## Crisp diegetic VFX + procedural WAV SFX helper for Clone Swap transposition
## and rejected-swap fizzles. Spawns arcane blink bursts at both endpoints, draws
## a brief glowing tether beam between the two positions, and synthesizes clean
## cached 16-bit WAV feedback tones without external audio file dependencies.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

const SWAP_BEAM_DURATION: float = 0.28
const FIZZLE_DURATION: float = 0.26
const COLOR_SWAP_PRIMARY := Color(0.42, 0.94, 1.0, 0.96)
const COLOR_SWAP_SECONDARY := Color(0.76, 0.56, 1.0, 0.90)
const COLOR_FIZZLE := Color(0.95, 0.44, 0.52, 0.92)

static var _swap_sfx_stream: AudioStreamWAV = null
static var _fizzle_sfx_stream: AudioStreamWAV = null

var _mode: StringName = &"swap"
var _point_a: Vector2 = Vector2.ZERO
var _point_b: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0
var _duration: float = SWAP_BEAM_DURATION


static func spawn_swap_effect(parent: Node, pos_a: Vector2, pos_b: Vector2) -> CloneSwapVfx:
	if parent == null or not is_instance_valid(parent):
		return null
	var vfx := CloneSwapVfx.new()
	vfx.name = "CloneSwapTetherVfx"
	vfx._mode = &"swap"
	vfx._point_a = pos_a + Vector2(0.0, -30.0)
	vfx._point_b = pos_b + Vector2(0.0, -30.0)
	vfx._duration = SWAP_BEAM_DURATION
	vfx.z_index = 24
	parent.add_child(vfx)

	if PIXEL_FX_SCRIPT.has_effect(&"arcane/blink-out"):
		PIXEL_FX_SCRIPT.spawn(parent, &"arcane/blink-out", pos_a + Vector2(0.0, -28.0), {
			"scale": 0.82,
			"speed_scale": 1.6,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"additive": true,
			"modulate": COLOR_SWAP_PRIMARY,
			"z_index": 22,
		})
		PIXEL_FX_SCRIPT.spawn(parent, &"arcane/blink-out", pos_b + Vector2(0.0, -28.0), {
			"scale": 0.82,
			"speed_scale": 1.6,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"additive": true,
			"modulate": COLOR_SWAP_SECONDARY,
			"z_index": 22,
		})
	if PIXEL_FX_SCRIPT.has_effect(&"arcane/blink-in"):
		PIXEL_FX_SCRIPT.spawn(parent, &"arcane/blink-in", pos_b + Vector2(0.0, -28.0), {
			"scale": 0.86,
			"speed_scale": 1.6,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"additive": true,
			"modulate": COLOR_SWAP_PRIMARY,
			"z_index": 23,
		})
		PIXEL_FX_SCRIPT.spawn(parent, &"arcane/blink-in", pos_a + Vector2(0.0, -28.0), {
			"scale": 0.82,
			"speed_scale": 1.6,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"additive": true,
			"modulate": COLOR_SWAP_SECONDARY,
			"z_index": 23,
		})

	play_swap_sfx(parent)
	return vfx


static func spawn_fizzle_effect(parent: Node, origin_pos: Vector2) -> CloneSwapVfx:
	if parent == null or not is_instance_valid(parent):
		return null
	var vfx := CloneSwapVfx.new()
	vfx.name = "CloneSwapFizzleVfx"
	vfx._mode = &"fizzle"
	vfx._point_a = origin_pos + Vector2(0.0, -30.0)
	vfx._point_b = vfx._point_a
	vfx._duration = FIZZLE_DURATION
	vfx.z_index = 24
	parent.add_child(vfx)
	play_fizzle_sfx(parent)
	return vfx


static func play_swap_sfx(host: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	if _swap_sfx_stream == null:
		_swap_sfx_stream = _build_swap_wav()
	_play_transient_wav(host, _swap_sfx_stream, -8.0)


static func play_fizzle_sfx(host: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	if _fizzle_sfx_stream == null:
		_fizzle_sfx_stream = _build_fizzle_wav()
	_play_transient_wav(host, _fizzle_sfx_stream, -10.0)


static func clear_cached_audio() -> void:
	_swap_sfx_stream = null
	_fizzle_sfx_stream = null


static func _play_transient_wav(host: Node, stream: AudioStreamWAV, volume_db: float) -> void:
	if stream == null or DisplayServer.get_name() == "headless":
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.bus = &"Master"
	host.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func _build_swap_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.19
	var count := int(float(mix_rate) * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase1 := 0.0
	var phase2 := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var freq1 := lerpf(420.0, 960.0, t * t)
		var freq2 := freq1 * 1.5
		phase1 += TAU * freq1 / float(mix_rate)
		phase2 += TAU * freq2 / float(mix_rate)
		var attack := clampf(t / 0.08, 0.0, 1.0)
		var release := pow(1.0 - t, 1.45)
		var env := attack * release
		var sample := (sin(phase1) * 0.62 + sin(phase2) * 0.38) * env * 0.65
		var s16 := clampi(int(round(sample * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, s16)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


static func _build_fizzle_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.16
	var count := int(float(mix_rate) * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var freq := lerpf(270.0, 125.0, t)
		phase += TAU * freq / float(mix_rate)
		var env := clampf(t / 0.05, 0.0, 1.0) * pow(1.0 - t, 1.3)
		var grit := sin(float(i) * 0.37) * 0.25
		var sample := (sin(phase) * 0.72 + grit) * env * 0.55
		var s16 := clampi(int(round(sample * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, s16)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _process(delta: float) -> void:
	_elapsed += maxf(delta, 0.0)
	if _elapsed >= _duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var ratio := clampf(_elapsed / maxf(_duration, 0.01), 0.0, 1.0)
	var alpha := 1.0 - ratio
	if _mode == &"swap":
		var outer := COLOR_SWAP_SECONDARY
		outer.a = alpha * 0.65
		var inner := COLOR_SWAP_PRIMARY
		inner.a = alpha * 0.95
		var w_outer := lerpf(7.0, 1.5, ratio)
		var w_inner := lerpf(3.0, 0.8, ratio)
		draw_line(_point_a, _point_b, outer, w_outer, false)
		draw_line(_point_a, _point_b, inner, w_inner, false)
		for pt: Vector2 in [_point_a, _point_b]:
			var r := lerpf(8.0, 24.0, ratio)
			var diamond := PackedVector2Array([
				pt + Vector2(0.0, -r),
				pt + Vector2(r * 0.78, 0.0),
				pt + Vector2(0.0, r),
				pt + Vector2(-r * 0.78, 0.0),
				pt + Vector2(0.0, -r),
			])
			draw_polyline(diamond, inner, 2.0, false)
	else:
		# Broken diamond fizzle burst on rejected swap.
		var col := COLOR_FIZZLE
		col.a = alpha * 0.92
		var r := lerpf(6.0, 20.0, ratio)
		for dir: Vector2 in [Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var n := dir.normalized()
			draw_line(_point_a + n * (r * 0.45), _point_a + n * r, col, 2.0, false)
