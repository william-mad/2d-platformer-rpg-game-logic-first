class_name MonsterBell extends Node2D

signal rung(actor: Node, payload: Dictionary)

@export_range(0.05, 2.0, 0.05, "suffix:s") var ring_cooldown_seconds: float = 0.45
@export_range(0.1, 2.0, 0.05, "suffix:s") var ring_sound_seconds: float = 0.65
@export_range(0.0, 1.0, 0.01) var ring_sound_volume: float = 0.22

@export_group("Swing")
## Spring-mounted alarm bell: kicks away from a strike, then settles via damped oscillation.
@export var swing_enabled: bool = true
@export_range(10.0, 80.0, 1.0, "suffix:deg") var swing_angle_degrees: float = 38.0
@export_range(0.4, 3.0, 0.05, "suffix:s") var swing_period_seconds: float = 1.0
@export_range(1.0, 8.0, 0.1, "suffix:s") var swing_duration_seconds: float = 3.2
@export_range(0.0, 15.0, 0.5, "suffix:deg") var contact_kick_degrees: float = 8.0

@onready var bell_visual: Node2D = get_node_or_null("BellVisual") as Node2D
@onready var event_emitter: NpcRadiusEventEmitter = (
	get_node_or_null("NpcRadiusEventEmitter") as NpcRadiusEventEmitter
)

var ring_count: int = 0
var _last_ring_msec: int = -1000000
var _ring_audio: AudioStreamPlayer2D
var _visual_rest_rotation: float = 0.0
var _swing_active := false
var _swing_elapsed := 0.0
var _swing_direction := -1.0
var _swing_angle := 0.0
var _swing_base_angle := 0.0
var _contact_recoil := 0.0


func _ready() -> void:
	add_to_group(&"attack_target")
	add_to_group(&"monster_bell")
	if bell_visual != null:
		_visual_rest_rotation = bell_visual.rotation
	_setup_ring_audio()


func _physics_process(delta: float) -> void:
	if _is_gameplay_locked():
		return
	if not swing_enabled:
		if _swing_active:
			_stop_swing()
		return
	if not _swing_active or delta <= 0.0:
		return

	var duration := maxf(swing_duration_seconds, 0.1)
	var period := maxf(swing_period_seconds, 0.1)
	var offset := _initial_swing_phase()
	var max_rad := deg_to_rad(swing_angle_degrees)
	var remaining := minf(delta, duration - _swing_elapsed)
	while remaining > 0.000001:
		var step := minf(remaining, 0.02)
		_swing_elapsed += step
		remaining -= step
		var envelope := pow(maxf(0.0, 1.0 - _swing_elapsed / duration), 1.5)
		_swing_base_angle = _swing_direction * max_rad * envelope * sin(TAU * _swing_elapsed / period + offset)
		_contact_recoil = move_toward(_contact_recoil, 0.0, deg_to_rad(80.0) * step)
		var angle := clampf(_swing_base_angle + _contact_recoil, -max_rad, max_rad)
		_apply_swing_pose(angle)
	if _swing_elapsed >= duration - 0.000001:
		_stop_swing()


func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	_knockout_damage: float = 0.0
) -> void:
	if amount <= 0.0:
		return
	var now_msec := Time.get_ticks_msec()
	if now_msec - _last_ring_msec < int(maxf(ring_cooldown_seconds, 0.05) * 1000.0):
		return
	_last_ring_msec = now_msec

	var actor := _resolve_responsible_actor(damage_source)
	var payload: Dictionary = {}
	if event_emitter != null:
		payload = event_emitter.emit_radius_event(
			actor,
			self,
			self,
			global_position,
			{
				"damage_source_position": damage_source_position,
				"false_alarm_reaction_priority": 45,
				"false_alarm_directed_opinion_delta": {
					"favor": -2.0,
					"trust": -1.0,
					"anger": 2.0,
				},
			}
		)
	ring_count += 1
	_play_ring_sound()
	_trigger_swing(damage_source_position)
	rung.emit(actor, payload)


func is_swinging() -> bool:
	return _swing_active


func get_swing_angle() -> float:
	return _swing_angle


func can_be_targeted_by_monster() -> bool:
	return true


func get_current_health() -> float:
	# The alarm is a durable world prop, not a combatant monsters can destroy.
	return 1.0


func get_attack_aim_position() -> Vector2:
	return global_position + Vector2(0.0, -58.0)


func _trigger_swing(source_position: Vector2) -> void:
	if not swing_enabled or bell_visual == null:
		return
	var duration := maxf(swing_duration_seconds, 0.1)
	if not _swing_active or _swing_elapsed >= duration * 0.55:
		_start_swing(source_position)
	else:
		var max_rad := deg_to_rad(swing_angle_degrees)
		_contact_recoil = deg_to_rad(contact_kick_degrees) * _swing_direction_for_hit(source_position)
		_apply_swing_pose(clampf(_swing_base_angle + _contact_recoil, -max_rad, max_rad))


func _start_swing(source_position: Vector2) -> void:
	_swing_direction = _swing_direction_for_hit(source_position)
	_swing_elapsed = 0.0
	_swing_active = true
	_contact_recoil = 0.0
	_swing_base_angle = _swing_direction * deg_to_rad(swing_angle_degrees) * sin(_initial_swing_phase())
	_apply_swing_pose(_swing_base_angle)


func _away_direction(source_position: Vector2) -> float:
	var direction := signf(global_position.x - source_position.x)
	return direction if not is_zero_approx(direction) else 1.0


func _swing_direction_for_hit(source_position: Vector2) -> float:
	# BellVisual pivots at the top beam and hangs downward: negative rotation swings +X right.
	return -_away_direction(source_position)


func _initial_swing_phase() -> float:
	return asin(clampf(contact_kick_degrees / maxf(swing_angle_degrees, 0.001), 0.0, 0.5))


func _stop_swing() -> void:
	_swing_active = false
	_swing_elapsed = 0.0
	_swing_base_angle = 0.0
	_contact_recoil = 0.0
	_apply_swing_pose(0.0)


func _apply_swing_pose(angle: float) -> void:
	_swing_angle = angle
	if is_instance_valid(bell_visual):
		bell_visual.rotation = _visual_rest_rotation + angle


func _is_gameplay_locked() -> bool:
	if not is_inside_tree():
		return true
	var flow := get_node_or_null("/root/GameplayFlow")
	return get_tree().paused or (flow != null and flow.is_world_progression_locked())


func _exit_tree() -> void:
	_swing_active = false


func _resolve_responsible_actor(damage_source: Node) -> Node:
	var source := damage_source
	if source != null and source.has_method("get_damage_source"):
		var resolved := source.call("get_damage_source") as Node
		if resolved != null and resolved != source:
			source = resolved

	while source != null and is_instance_valid(source):
		if (
			source.is_in_group("player")
			or source.is_in_group("npc")
			or source.is_in_group("monster")
			or source.is_in_group("monsters")
		):
			return source
		source = source.get_parent()
	return null


func _setup_ring_audio() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = 22050.0
	generator.buffer_length = maxf(ring_sound_seconds + 0.1, 0.2)
	_ring_audio = AudioStreamPlayer2D.new()
	_ring_audio.name = "BellAudio"
	_ring_audio.stream = generator
	_ring_audio.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	_ring_audio.max_distance = event_emitter.radius if event_emitter != null else 1200.0
	add_child(_ring_audio)


func _play_ring_sound() -> void:
	if _ring_audio == null or ring_sound_volume <= 0.0:
		return
	_ring_audio.stop()
	_ring_audio.play()
	var playback := _ring_audio.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var mix_rate := 22050.0
	var duration := maxf(ring_sound_seconds, 0.1)
	var frame_count := int(mix_rate * duration)
	for frame in frame_count:
		var time := float(frame) / mix_rate
		var progress := time / duration
		var envelope := pow(1.0 - progress, 2.2)
		var sample := (
			sin(TAU * 720.0 * time)
			+ (sin(TAU * 1440.0 * time) * 0.48)
			+ (sin(TAU * 2165.0 * time) * 0.2)
		) * envelope * ring_sound_volume
		playback.push_frame(Vector2(sample, sample))
