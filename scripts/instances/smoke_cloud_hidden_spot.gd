class_name SmokeCloudHiddenSpot
extends HiddenSpot

## Temporary concealing smoke cloud spawned by the Smoke Bomb ability/item.
## Extends HiddenSpot with the exact same hide collision layer/mask as
## FixedFloweringBushHiddenSpot so PlayerStateHidden, monster targeting, NPC
## sight checks, and MotherCareSystem recognize it natively.

signal cloud_deployed(cloud: SmokeCloudHiddenSpot)
signal cloud_warning_started(cloud: SmokeCloudHiddenSpot)
signal cloud_expired(cloud: SmokeCloudHiddenSpot)

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const AUDIO_DIRECTOR_PATH: String = "/root/AudioDirector"

const BURST_PHASE_SECONDS: float = 0.28
const DEFAULT_CLOUD_HEIGHT: float = 68.0
const EXIT_DISSIPATE_MIN_SECONDS: float = 0.55

@export var duration_seconds: float = 5.0:
	set(value):
		duration_seconds = maxf(value, 0.2)
@export var cloud_radius: float = 84.0:
	set(value):
		cloud_radius = maxf(value, 28.0)
		_sync_collision_shape()
		_rebuild_puff_layout()
@export var cloud_height: float = DEFAULT_CLOUD_HEIGHT:
	set(value):
		cloud_height = maxf(value, 36.0)
		_sync_collision_shape()
		_rebuild_puff_layout()
@export var fade_out_seconds: float = 1.0:
	set(value):
		fade_out_seconds = maxf(value, 0.1)
@export var breaks_pursuit_sight_on_enter: bool = true
@export var allow_free_movement_inside_cloud: bool = true
@export var dissipate_quickly_on_early_exit: bool = true

@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D

var _elapsed: float = 0.0
var _active_duration: float = 5.0
var _expired: bool = false
var _dissipating_after_exit: bool = false
var _warning_emitted: bool = false
var _occupying_player: WeakRef = null
var _puffs: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _visual_node: Node2D = null


func _ready() -> void:
	if not is_in_group(&"hidden_spot"):
		add_to_group(&"hidden_spot")
	if not is_in_group(&"smoke_cloud_hidden_spot"):
		add_to_group(&"smoke_cloud_hidden_spot")

	# Match FixedFloweringBushHiddenSpot's exact non-colliding hide sensor setup.
	collision_layer = 0
	collision_mask = 10
	monitorable = false
	monitoring = true
	move_with_player_while_hidden = false
	suspend_gravity_while_hidden = false

	_active_duration = maxf(duration_seconds, 0.2)
	_sync_collision_shape()
	_rebuild_puff_layout()
	_ensure_visual_node()
	_spawn_impact_burst_fx()
	_play_deploy_sfx()
	cloud_deployed.emit(self)


func _exit_tree() -> void:
	# Fail-safe: never leave a player trapped in Hidden or invisible on scene exit.
	if not _expired:
		_expired = true
		_release_occupying_player()


func configure(
	p_duration: float = 5.0,
	p_radius: float = 84.0,
	p_fade_out: float = 1.0,
	p_allow_airborne_hide: bool = false
) -> void:
	duration_seconds = maxf(p_duration, 0.2)
	_active_duration = duration_seconds
	cloud_radius = maxf(p_radius, 28.0)
	fade_out_seconds = clampf(p_fade_out, 0.1, duration_seconds)
	allow_airborne_hide = p_allow_airborne_hide
	_sync_collision_shape()
	_rebuild_puff_layout()
	if _visual_node != null and is_instance_valid(_visual_node):
		_visual_node.queue_redraw()


func _process(delta: float) -> void:
	if _expired:
		return
	step_lifetime(maxf(delta, 0.0))


func step_lifetime(delta: float) -> void:
	if _expired:
		return
	_elapsed += maxf(delta, 0.0)

	var remaining := get_remaining_seconds()
	if not _warning_emitted and remaining <= get_effective_fade_out_seconds():
		_warning_emitted = true
		cloud_warning_started.emit(self)

	# Keep check tight if the occupying player somehow drifted outside without physics_process.
	var occupier := _get_occupying_player()
	if occupier != null and not contains_player(occupier):
		_release_occupying_player()

	if _visual_node != null and is_instance_valid(_visual_node):
		_visual_node.queue_redraw()

	if _elapsed >= _active_duration:
		expire_now()


func expire_now() -> void:
	if _expired:
		return
	_expired = true
	monitoring = false
	_release_occupying_player()
	if _is_occupied:
		stop_hidden_control()
	cloud_expired.emit(self)
	if is_inside_tree():
		queue_free()


func is_expired() -> bool:
	return _expired


func is_in_warning_fade() -> bool:
	return not _expired and get_remaining_seconds() <= get_effective_fade_out_seconds()


func get_remaining_seconds() -> float:
	if _expired:
		return 0.0
	return maxf(_active_duration - _elapsed, 0.0)


func get_effective_fade_out_seconds() -> float:
	return clampf(fade_out_seconds, 0.05, maxf(_active_duration, 0.05))


func get_fade_alpha() -> float:
	if _expired:
		return 0.0
	var remaining := get_remaining_seconds()
	var fade_span := get_effective_fade_out_seconds()
	if remaining >= fade_span:
		return 1.0
	return clampf(remaining / maxf(fade_span, 0.001), 0.0, 1.0)


func get_burst_progress() -> float:
	return clampf(_elapsed / maxf(BURST_PHASE_SECONDS, 0.01), 0.0, 1.0)


func bypasses_hide_skill_requirement() -> bool:
	return true


func breaks_line_of_sight_on_enter() -> bool:
	return breaks_pursuit_sight_on_enter


func allows_free_movement_while_hidden() -> bool:
	return allow_free_movement_inside_cloud


func contains_player(actor: Node2D) -> bool:
	if _expired or _dissipating_after_exit or actor == null or not is_instance_valid(actor):
		return false
	if not is_inside_tree() or not actor.is_inside_tree():
		return false
	var dx := absf(actor.global_position.x - global_position.x)
	var dy := actor.global_position.y - global_position.y
	# Slightly forgiving vertical window so crouching/standing feet inside the cloud register immediately.
	return dx <= cloud_radius and dy <= 24.0 and dy >= -(cloud_height + 16.0)


func start_hidden_control(hider: Node2D = null) -> void:
	super.start_hidden_control(hider)
	if hider != null and is_instance_valid(hider):
		_occupying_player = weakref(hider)
	if _visual_node != null and is_instance_valid(_visual_node):
		_visual_node.queue_redraw()


func stop_hidden_control() -> void:
	var was_occupied := _is_occupied
	_occupying_player = null
	super.stop_hidden_control()
	if was_occupied and not _expired and dissipate_quickly_on_early_exit:
		_dissipating_after_exit = true
		monitoring = false
		var target_fade := clampf(fade_out_seconds, EXIT_DISSIPATE_MIN_SECONDS, 1.2)
		var remaining := get_remaining_seconds()
		if remaining > target_fade:
			_active_duration = _elapsed + target_fade
		if not _warning_emitted:
			_warning_emitted = true
			cloud_warning_started.emit(self)
	if _visual_node != null and is_instance_valid(_visual_node):
		_visual_node.queue_redraw()


func get_smoke_state() -> Dictionary:
	return {
		"expired": _expired,
		"occupied": _is_occupied,
		"elapsed": _elapsed,
		"remaining": get_remaining_seconds(),
		"duration": _active_duration,
		"cloud_radius": cloud_radius,
		"in_warning_fade": is_in_warning_fade(),
		"fade_alpha": get_fade_alpha(),
		"dissipating_after_exit": _dissipating_after_exit,
	}


func _get_occupying_player() -> Node2D:
	if _occupying_player == null:
		return null
	var ref := _occupying_player.get_ref() as Node2D
	if ref != null and is_instance_valid(ref) and ref.is_inside_tree():
		return ref
	_occupying_player = null
	return null


func _release_occupying_player() -> void:
	var occupier := _get_occupying_player()
	_occupying_player = null
	if occupier == null:
		return
	if occupier.has_method("exit_hidden_state_from_spot"):
		occupier.call("exit_hidden_state_from_spot", self)


func _sync_collision_shape() -> void:
	var shape_node := collision_shape if collision_shape != null else get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		return
	var rect := shape_node.shape as RectangleShape2D
	if rect == null:
		rect = RectangleShape2D.new()
		shape_node.shape = rect
	else:
		rect = rect.duplicate() as RectangleShape2D
		shape_node.shape = rect
	rect.size = Vector2(cloud_radius * 2.0, cloud_height)
	shape_node.position = Vector2(0.0, -cloud_height * 0.5)


func _ensure_visual_node() -> void:
	if _visual_node != null and is_instance_valid(_visual_node):
		return
	var existing := get_node_or_null("SmokeVisual") as Node2D
	if existing != null:
		_visual_node = existing
		return
	var drawer := _SmokeCloudVisual.new()
	drawer.name = "SmokeVisual"
	drawer.owner_cloud = self
	drawer.z_index = 18
	add_child(drawer)
	_visual_node = drawer


func _rebuild_puff_layout() -> void:
	_puffs.clear()
	_sparks.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42197

	# 24 layered pixel-art billowing smoke puffs (tier 0 = deep back, 1 = mid body, 2 = bright front).
	var tier_counts := [9, 9, 6]
	for tier in range(3):
		var count: int = tier_counts[tier]
		for i in range(count):
			var frac := (float(i) + 0.5) / float(count)
			var spread_x := lerpf(-cloud_radius * 0.86, cloud_radius * 0.86, frac) + rng.randf_range(-8.0, 8.0)
			var norm_edge := clampf(absf(spread_x) / maxf(cloud_radius, 1.0), 0.0, 1.0)
			var dome_h := cloud_height * (1.0 - norm_edge * norm_edge * 0.45)
			var base_y := -rng.randf_range(10.0, maxf(dome_h, 18.0))
			var base_r := rng.randf_range(16.0, 27.0) * (1.12 if tier == 0 else (1.0 if tier == 1 else 0.84))
			base_r *= clampf(cloud_radius / 84.0, 0.65, 1.35)
			_puffs.append({
				"tier": tier,
				"offset": Vector2(spread_x, base_y),
				"radius": base_r,
				"phase": rng.randf_range(0.0, TAU),
				"speed": rng.randf_range(1.4, 2.7),
				"drift_amp": Vector2(rng.randf_range(3.0, 7.0), rng.randf_range(2.0, 5.0)),
				"rise_speed": rng.randf_range(16.0, 34.0),
				"burst_dir": Vector2(spread_x, base_y + 12.0).normalized(),
			})

	# Brief canister sparks on pop.
	for s in range(10):
		var ang := rng.randf_range(-PI * 0.92, -PI * 0.08)
		_sparks.append({
			"dir": Vector2(cos(ang), sin(ang)),
			"dist": rng.randf_range(18.0, cloud_radius * 0.72),
			"size": rng.randi_range(2, 3),
		})


func _spawn_impact_burst_fx() -> void:
	# Optional layered PixelFx burst on deploy (non-headless only to keep headless tests spotless).
	if DisplayServer.get_name() == "headless":
		return
	if not PIXEL_FX_SCRIPT.has_effect(&"explosions/smoke-bomb"):
		return
	var scale_factor := clampf((cloud_radius * 2.0) / 210.0, 0.55, 1.25)
	PIXEL_FX_SCRIPT.spawn(self, &"explosions/smoke-bomb", Vector2(0.0, 2.0), {
		"scale": scale_factor,
		"speed_scale": 1.75,
		"loop": false,
		"auto_free": true,
		"unshaded": false,
		"additive": false,
		"modulate": Color(0.92, 0.93, 0.98, 0.88),
		"z_index": 19,
	})


func _play_deploy_sfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var audio_dir := get_node_or_null(AUDIO_DIRECTOR_PATH)
	if audio_dir != null and audio_dir.has_method("get_cue") and audio_dir.call("get_cue", &"sfx.smoke_bomb") != null:
		if audio_dir.has_method("play_sfx_2d"):
			audio_dir.call("play_sfx_2d", &"sfx.smoke_bomb", global_position, 0.08, -2.0)
			return
		if audio_dir.has_method("play_sfx"):
			audio_dir.call("play_sfx", &"sfx.smoke_bomb", 0.08, -2.0)
			return
	# Crisp procedural smoke-poof fallback (filtered noise burst + soft muffled pop).
	var wav := _build_smoke_poof_wav()
	if wav == null:
		return
	var player := AudioStreamPlayer2D.new()
	player.stream = wav
	player.volume_db = -7.0
	player.max_distance = 900.0
	player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func _build_smoke_poof_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.34
	var count := int(float(mix_rate) * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8123
	var lp := 0.0
	var thump_phase := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var noise := rng.randf_range(-1.0, 1.0)
		var cutoff := lerpf(0.32, 0.08, t)
		lp += cutoff * (noise - lp)
		var pop_freq := lerpf(155.0, 48.0, minf(t * 3.5, 1.0))
		thump_phase += TAU * pop_freq / float(mix_rate)
		var pop_env := exp(-t * 18.0)
		var puff_env := clampf(t / 0.04, 0.0, 1.0) * pow(1.0 - t, 1.55)
		var sample := (lp * puff_env * 0.78 + sin(thump_phase) * pop_env * 0.45) * 0.72
		var s16 := clampi(int(round(sample * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, s16)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


class _SmokeCloudVisual extends Node2D:
	var owner_cloud: SmokeCloudHiddenSpot = null

	const TIER_COLORS: Array[Color] = [
		Color(0.21, 0.22, 0.30, 0.90),
		Color(0.42, 0.44, 0.54, 0.92),
		Color(0.74, 0.77, 0.85, 0.86),
	]
	const RIM_HIGHLIGHT := Color(0.93, 0.94, 0.98, 0.76)
	const SHADOW_GROUND := Color(0.10, 0.11, 0.16, 0.42)
	const RING_ACTIVE := Color(0.68, 0.76, 0.90, 0.55)
	const RING_WARNING := Color(0.96, 0.68, 0.36, 0.82)

	func _draw() -> void:
		if owner_cloud == null or not is_instance_valid(owner_cloud) or owner_cloud._expired:
			return

		var t := owner_cloud._elapsed
		var burst := owner_cloud.get_burst_progress()
		var burst_ease := 1.0 - pow(1.0 - burst, 3.0)
		var fade := owner_cloud.get_fade_alpha()
		var warning := owner_cloud.is_in_warning_fade()
		var dissolve := 1.0 - fade

		# Subtle warning pulse in the final fade_out_seconds so expiry is unmistakable.
		var warn_pulse := 1.0
		if warning:
			warn_pulse = 0.72 + 0.28 * sin(t * 20.0)

		var radius := owner_cloud.cloud_radius * lerpf(0.24, 1.0, burst_ease)
		# Soft ground shadow strip beneath the smoke bank.
		var shadow_col := SHADOW_GROUND
		shadow_col.a *= fade * burst_ease
		var ground_w := floorf(radius * 1.92)
		draw_rect(Rect2(floorf(-ground_w * 0.5), -4.0, ground_w, 6.0), shadow_col)

		# Expanding impact shock ring during initial pop.
		if burst < 1.0:
			var ring_r := lerpf(10.0, owner_cloud.cloud_radius * 1.08, burst_ease)
			var ring_col := Color(0.92, 0.94, 0.99, (1.0 - burst) * 0.75)
			_draw_pixel_oval_outline(Vector2(0.0, -14.0), ring_r, ring_r * 0.34, ring_col, 2.0)

		# Layered pixel-art smoke puffs (back shadow -> mid billow -> front highlight).
		for puff: Dictionary in owner_cloud._puffs:
			var tier: int = int(puff["tier"])
			var base_off: Vector2 = puff["offset"]
			var base_r: float = float(puff["radius"])
			var phase: float = float(puff["phase"])
			var spd: float = float(puff["speed"])
			var amp: Vector2 = puff["drift_amp"]
			var rise: float = float(puff["rise_speed"])

			var swirl := Vector2(
				sin(t * spd + phase) * amp.x,
				cos(t * spd * 0.82 + phase * 1.3) * amp.y
			)
			# During warning dissolve, puffs rise upward and scatter outward while shrinking.
			var rise_vec := Vector2(
				signf(base_off.x) * dissolve * 16.0,
				-dissolve * rise
			)
			var pos := base_off * lerpf(0.18, 1.0, burst_ease) + swirl + rise_vec
			pos = Vector2(floorf(pos.x * 0.5) * 2.0, floorf(pos.y * 0.5) * 2.0)

			var puff_scale := lerpf(0.35, 1.0, burst_ease) * (1.0 - dissolve * 0.42)
			var r := maxf(floorf(base_r * puff_scale * 0.5) * 2.0, 2.0)
			var col := TIER_COLORS[clampi(tier, 0, TIER_COLORS.size() - 1)]
			col.a *= fade * (warn_pulse if warning else 1.0)
			if col.a <= 0.02:
				continue
			_draw_pixel_puff(pos, r, col, tier == 2)

		# Brief golden fuse sparks on initial canister detonation.
		if burst < 0.85:
			var spark_alpha := (1.0 - burst / 0.85) * 0.95
			for sp: Dictionary in owner_cloud._sparks:
				var sdir: Vector2 = sp["dir"]
				var sdist: float = float(sp["dist"]) * burst_ease
				var ssize: float = float(sp["size"])
				var spos := Vector2(0.0, -8.0) + sdir * sdist + Vector2(0.0, burst * burst * 14.0)
				spos = Vector2(floorf(spos.x), floorf(spos.y))
				draw_rect(Rect2(spos, Vector2(ssize, ssize)), Color(1.0, 0.84, 0.36, spark_alpha))

		# Ground cover duration gauge (clean pixel bar showing remaining conceal time at a glance).
		if owner_cloud._active_duration > 0.0:
			var ratio := clampf(owner_cloud.get_remaining_seconds() / maxf(owner_cloud._active_duration, 0.01), 0.0, 1.0)
			var bar_w := floorf(owner_cloud.cloud_radius * 1.15)
			var fill_w := floorf(bar_w * ratio)
			var bar_x := floorf(-bar_w * 0.5)
			var bar_col := RING_WARNING if warning else RING_ACTIVE
			bar_col.a *= maxf(fade, 0.25)
			draw_rect(Rect2(bar_x, 2.0, bar_w, 2.0), Color(0.08, 0.09, 0.13, 0.55 * fade))
			if fill_w >= 1.0:
				draw_rect(Rect2(bar_x, 2.0, fill_w, 2.0), bar_col)

	func _draw_pixel_puff(center: Vector2, r: float, color: Color, add_rim: bool) -> void:
		# Lush 4-band stepped pixel-art puff silhouette (pixel-snapped, zero blurry AA).
		var bands: Array[Vector2] = [
			Vector2(1.00, 0.42),
			Vector2(0.88, 0.68),
			Vector2(0.68, 0.88),
			Vector2(0.42, 1.00),
		]
		for band: Vector2 in bands:
			var bw := maxf(floorf(r * 2.0 * band.x * 0.5) * 2.0, 2.0)
			var bh := maxf(floorf(r * 1.85 * band.y * 0.5) * 2.0, 2.0)
			draw_rect(Rect2(center.x - floorf(bw * 0.5), center.y - floorf(bh * 0.5), bw, bh), color)
		if add_rim and r >= 8.0:
			var rim := RIM_HIGHLIGHT
			rim.a *= color.a
			var top_w := maxf(floorf(r * 0.82 * 0.5) * 2.0, 4.0)
			var top_y := center.y - floorf(r * 0.92)
			draw_rect(Rect2(center.x - floorf(top_w * 0.5), top_y, top_w, 2.0), rim)
			var mid_w := maxf(floorf(r * 1.24 * 0.5) * 2.0, 6.0)
			draw_rect(Rect2(center.x - floorf(mid_w * 0.5), top_y + 2.0, mid_w, 2.0), Color(rim.r, rim.g, rim.b, rim.a * 0.55))

	func _draw_pixel_oval_outline(center: Vector2, rx: float, ry: float, color: Color, thickness: float) -> void:
		var pts := PackedVector2Array()
		var segs := 20
		for i in range(segs + 1):
			var a := (float(i) / float(segs)) * TAU
			var p := center + Vector2(cos(a) * rx, sin(a) * ry)
			pts.append(Vector2(floorf(p.x), floorf(p.y)))
		draw_polyline(pts, color, thickness, false)
