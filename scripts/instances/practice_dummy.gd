class_name PracticeDummy extends Node2D

## Confirmed damage, not button presses: tutorial and saved practice rewards use
## the same observation without changing the player's attack/input behaviour.
signal player_struck(damage_taken: float, attack_tags: Array[StringName])
signal player_knocked_out(player: Player)

var _last_damage_tags: Array[StringName] = []


func set_last_damage_tags(tags: Array[StringName]) -> void:
	_last_damage_tags = tags.duplicate()

@export var max_health: float = 100.0
@export var reset_after_seconds: float = 2.0
@export var invulnerable: bool = false
@export var count_player_practice: bool = true
@export var practice_session_timeout_seconds: float = 5.0
@export var attack_aim_offset: Vector2 = Vector2(0.0, -48.0)

@export_group("Rebound Practice")
## A spring-mounted target: first lean away, then return toward the hitter.
@export var swing_enabled := true
@export_range(10.0, 80.0, 1.0, "suffix:deg") var swing_angle_degrees := 51.0
@export_range(0.8, 3.0, 0.05, "suffix:s") var swing_period_seconds := 1.25
@export_range(1.0, 8.0, 0.1, "suffix:s") var swing_duration_seconds := 3.2
## Hinge pivot in PracticeDummy local coordinates (center axle/V-tip vertex).
@export var swing_pivot_offset := Vector2(0.0, -14.0)
## Immediate recoil makes contact feel crisp, without delaying the next return.
@export_range(0.0, 15.0, 0.5, "suffix:deg") var contact_kick_degrees := 8.0
## Separate outgoing contact bounds include the head; incoming attack geometry
## keeps its original PC dimensions. The stationary base cannot knock anyone out.
@export var swing_contact_bounds := Rect2(-28.0, -160.0, 56.0, 146.0)
@export_flags_2d_physics var swing_player_mask: int = 2

@export_group("Hit Feedback")
@export var hit_flash_color: Color = Color(1.0, 0.92, 0.36, 1.0)
@export var knocked_down_flash_color: Color = Color(1.0, 0.45, 0.28, 1.0)
@export var hit_feedback_seconds: float = 0.16
@export var hit_bounce_pixels: float = 8.0

@export_group("Debug")
@export var debug_label_visible: bool = false

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var debug_label: Label = get_node_or_null("DebugLabel") as Label

var current_health: float = 100.0
var player_practice_active: bool = false
var player_practice_session_seconds: float = 0.0
var player_practice_total_seconds: float = 0.0
var player_practice_today_seconds: float = 0.0
var player_practice_hits_total: int = 0
var player_practice_damage_total: float = 0.0
var last_player_hit_real_time: float = -1.0

var _reset_timer: float = 0.0
var _knocked_down: bool = false
var _player_practice_seconds_since_last_hit: float = 0.0
var _visual_rest_position: Vector2 = Vector2.ZERO
var _visual_rest_rotation: float = 0.0
var _hit_tween: Tween
var _swing_active := false
var _swing_elapsed := 0.0
var _swing_direction := 1.0
var _swing_angle := 0.0
var _swing_base_angle := 0.0
var _contact_recoil := 0.0
var _knocked_players: Dictionary = {}
var _hazard_shape := RectangleShape2D.new()
var _damage_area: Area2D
var _damage_area_rest := Transform2D.IDENTITY
var _base_visual: Node2D
var _base_rest := Transform2D.IDENTITY


func _ready() -> void:
	add_to_group("training_dummy")
	add_to_group("attack_target")
	current_health = maxf(max_health, 1.0)

	if body_visual != null:
		_visual_rest_position = body_visual.position
		_visual_rest_rotation = body_visual.rotation
		_base_visual = body_visual.get_node_or_null("Base") as Node2D
		if _base_visual != null:
			_base_rest = body_visual.transform * _base_visual.transform
	_damage_area = get_node_or_null("Damage_Area") as Area2D
	if _damage_area != null:
		_damage_area_rest = _damage_area.transform

	if debug_label != null:
		_update_debug_label()

	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_connect_world_time()
	var saves := get_node_or_null("/root/SaveSystem")
	if saves != null:
		saves.load_finished.connect(_on_load_finished)
	var flow := get_node_or_null("/root/GameplayFlow")
	if flow != null:
		flow.world_progression_lock_changed.connect(_on_world_lock_changed)


func _process(delta: float) -> void:
	if _is_gameplay_locked():
		return
	_update_reset(delta)
	_update_player_practice(delta)


func _physics_process(delta: float) -> void:
	if _is_gameplay_locked():
		return
	if not swing_enabled:
		if _swing_active:
			_stop_swing()
		return
	if not _swing_active or delta <= 0.0:
		return
	# Only active swings query physics. Bounded 20ms samples keep the swept body
	# from skipping a player on a slow frame, even across an oscillation's peak.
	var duration := maxf(swing_duration_seconds, 0.1)
	var period := maxf(swing_period_seconds, 0.1)
	var offset := _initial_swing_phase()
	var first_return_start := period * (0.25 - offset / TAU)
	var first_return_end := period * (0.75 - offset / TAU)
	var remaining := minf(delta, duration - _swing_elapsed)
	while remaining > 0.000001:
		var step := minf(remaining, 0.02)
		var previous_elapsed := _swing_elapsed
		var previous_angle := _swing_angle
		_swing_elapsed += step
		remaining -= step
		var envelope := pow(maxf(0.0, 1.0 - _swing_elapsed / duration), 1.5)
		_swing_base_angle = _swing_direction * deg_to_rad(swing_angle_degrees) * envelope * sin(TAU * _swing_elapsed / period + offset)
		_contact_recoil = move_toward(_contact_recoil, 0.0, deg_to_rad(80.0) * step)
		var angle := clampf(_swing_base_angle + _contact_recoil, -deg_to_rad(swing_angle_degrees), deg_to_rad(swing_angle_degrees))
		# Only the first return (outward peak to opposite peak) can hurt. Missing
		# it consumes the opportunity too: residual motion and re-hits stay safe.
		# Clip the swept sample to this window, including on a long frame.
		# Clock holds deliberately do NOT freeze this real-time combat exercise.
		if _swing_elapsed >= first_return_start and previous_elapsed < first_return_end:
			var contact_start := clampf((first_return_start - previous_elapsed) / step, 0.0, 1.0)
			var contact_end := clampf((first_return_end - previous_elapsed) / step, 0.0, 1.0)
			_sweep_player_contact(lerpf(previous_angle, angle, contact_start), lerpf(previous_angle, angle, contact_end))
		_apply_swing_pose(angle)
	if _swing_elapsed >= duration - 0.000001:
		_stop_swing()


func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	_knockout_damage: float = 0.0
) -> void:
	var hit_tags := _last_damage_tags.duplicate()
	_last_damage_tags.clear()
	if amount <= 0.0 or _is_gameplay_locked():
		return
	# Repeated strikes on the depleted target must not postpone its reset or
	# generate extra practice hits while it has no health left to lose.
	if not invulnerable and current_health <= 0.0:
		return

	var damage_taken := amount
	if not invulnerable:
		var previous_health := current_health
		current_health = maxf(current_health - amount, 0.0)
		damage_taken = previous_health - current_health
		_reset_timer = maxf(reset_after_seconds, 0.0)
		if current_health <= 0.0:
			_knocked_down = true

	if count_player_practice and damage_taken > 0.0 and _damage_source_is_player(damage_source):
		_register_player_hit(damage_taken)
		# Confirm mastery without broadcasting a world assault event: practice must
		# not change Dad's AI, the return swing, or the legacy ten-hit global reward.
		get_node("/root/DamageEvents").confirm_attack(damage_taken, damage_source, self)
		# A depleted dummy or zero-damage effect cannot advance a lesson.
		if damage_taken > 0.0:
			player_struck.emit(damage_taken, hit_tags)

	_play_hit_feedback(damage_source_position)
	if damage_taken > 0.0 and swing_enabled:
		if not _swing_active:
			_start_swing(damage_source_position)
		else:
			# Re-hits give a small immediate shove, not a new invulnerable wind-up.
			# The bounded impulse cannot overpower the stronger returning swing.
			_contact_recoil = deg_to_rad(contact_kick_degrees) * _away_direction(damage_source_position)
			_apply_swing_pose(clampf(_swing_base_angle + _contact_recoil, -deg_to_rad(swing_angle_degrees), deg_to_rad(swing_angle_degrees)))
	_update_debug_label()


func _rotate_around_pivot(point: Vector2, angle: float) -> Vector2:
	if is_zero_approx(angle):
		return point
	return swing_pivot_offset + (point - swing_pivot_offset).rotated(angle)


func get_attack_aim_position() -> Vector2:
	return to_global(_rotate_around_pivot(attack_aim_offset, _swing_angle))


func is_swinging() -> bool:
	return _swing_active


func get_swing_angle() -> float:
	return _swing_angle


func get_swing_danger_radius() -> float:
	# A conservative foot-to-target clearance for the lesson's spacing objective.
	var local_reach := absf(swing_contact_bounds.position.y - swing_pivot_offset.y) * sin(deg_to_rad(absf(swing_angle_degrees))) + swing_contact_bounds.size.x * 0.5
	return local_reach * absf(global_transform.get_scale().x) + 12.0


func _start_swing(source_position: Vector2) -> void:
	_swing_direction = _away_direction(source_position)
	_swing_elapsed = 0.0
	_swing_active = true
	_contact_recoil = 0.0
	_swing_base_angle = _swing_direction * deg_to_rad(swing_angle_degrees) * sin(_initial_swing_phase())
	_apply_swing_pose(_swing_base_angle)
	_knocked_players.clear()
	# Hits during a cycle still count, but do not restart the wind-up. Otherwise
	# holding attack could indefinitely prevent the rebound that teaches spacing.


func _away_direction(source_position: Vector2) -> float:
	var direction := signf(global_position.x - source_position.x)
	return direction if not is_zero_approx(direction) else 1.0


func _initial_swing_phase() -> float:
	return asin(clampf(contact_kick_degrees / maxf(swing_angle_degrees, 0.001), 0.0, 0.5))


func _stop_swing() -> void:
	_swing_active = false
	_swing_elapsed = 0.0
	_swing_base_angle = 0.0
	_contact_recoil = 0.0
	_knocked_players.clear()
	_apply_swing_pose(0.0)


func _apply_swing_pose(angle: float) -> void:
	_swing_angle = angle
	if is_instance_valid(body_visual):
		body_visual.position = _rotate_around_pivot(_visual_rest_position, angle)
		body_visual.rotation = _visual_rest_rotation + angle
		if is_instance_valid(_base_visual):
			# The existing wooden base stays planted; only its post/pivot leans.
			_base_visual.global_transform = global_transform * _base_rest
	if is_instance_valid(_damage_area):
		_damage_area.transform = Transform2D(
			_damage_area_rest.get_rotation() + angle,
			_rotate_around_pivot(_damage_area_rest.origin, angle)
		)


func _sweep_player_contact(from_angle: float, to_angle: float) -> void:
	var bounds := swing_contact_bounds.abs()
	if not bounds.has_area():
		return
	if not _hazard_shape.size.is_equal_approx(bounds.size):
		_hazard_shape.size = bounds.size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _hazard_shape
	query.collision_mask = swing_player_mask
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var samples := maxi(1, ceili(absf(to_angle - from_angle) / deg_to_rad(2.0)))
	for index in range(samples + 1):
		var angle := lerpf(from_angle, to_angle, float(index) / samples)
		query.transform = global_transform * Transform2D(angle, _rotate_around_pivot(bounds.get_center(), angle))
		for hit: Dictionary in get_world_2d().direct_space_state.intersect_shape(query, 8):
			var player := hit.get("collider") as Player
			if player == null or player.dead or player.is_downed or player.max_knockout <= 0.0 or _knocked_players.has(player.get_instance_id()):
				continue
			_knocked_players[player.get_instance_id()] = true
			# Use the game's normal, recoverable Downed state. Practice costs no HP
			# and does not replace movement code or detach/change the player's rope.
			player.receive_practice_knockdown(global_position)
			player_knocked_out.emit(player)


func _is_gameplay_locked() -> bool:
	if not is_inside_tree():
		return true
	var flow := get_node_or_null("/root/GameplayFlow")
	return get_tree().paused or (flow != null and flow.is_world_progression_locked())


func _on_world_lock_changed(locked: bool) -> void:
	if _hit_tween != null and _hit_tween.is_valid():
		if locked:
			_hit_tween.pause()
		else:
			_hit_tween.play()


func _on_load_finished(success: bool, _path: String) -> void:
	if success:
		# Momentum is transient, never an invisible attack restored over a load.
		# Lifetime hit counts/rewards are separately saved by the practice ledger.
		reset_dummy()


func get_current_health() -> float:
	return current_health


func get_player_practice_total_seconds() -> float:
	return player_practice_total_seconds


func get_player_practice_today_seconds() -> float:
	return player_practice_today_seconds


func get_player_practice_hits_total() -> int:
	return player_practice_hits_total


func consume_player_practice_seconds(amount: float) -> float:
	var consumed := clampf(amount, 0.0, player_practice_total_seconds)
	if consumed <= 0.0:
		return 0.0

	player_practice_total_seconds = maxf(player_practice_total_seconds - consumed, 0.0)
	player_practice_today_seconds = maxf(player_practice_today_seconds - consumed, 0.0)
	player_practice_session_seconds = maxf(player_practice_session_seconds - consumed, 0.0)
	_update_debug_label()
	return consumed


func is_training_dummy() -> bool:
	return true


func reset_dummy() -> void:
	_stop_swing()
	current_health = maxf(max_health, 1.0)
	_reset_timer = 0.0
	_knocked_down = false
	_restore_visual()
	_update_debug_label()


func is_knocked_down() -> bool:
	return _knocked_down


func _update_reset(delta: float) -> void:
	if _reset_timer <= 0.0:
		return

	_reset_timer = maxf(_reset_timer - maxf(delta, 0.0), 0.0)
	if _reset_timer <= 0.0:
		# Refresh target health independently of its physical spring. Resetting
		# health must not snap a still-moving dummy upright or cancel its rebound.
		current_health = maxf(max_health, 1.0)
		_knocked_down = false
		if not _swing_active:
			_restore_visual()
		_update_debug_label()


func _update_player_practice(delta: float) -> void:
	if not player_practice_active:
		return

	var safe_delta := maxf(delta, 0.0)
	var timeout := maxf(practice_session_timeout_seconds, 0.0)
	if timeout <= 0.0:
		_close_player_practice_session()
		return

	var remaining_active_seconds := timeout - _player_practice_seconds_since_last_hit
	if remaining_active_seconds <= 0.0:
		_close_player_practice_session()
		return

	var counted_seconds := minf(safe_delta, remaining_active_seconds)
	_add_player_practice_seconds(counted_seconds)
	_player_practice_seconds_since_last_hit += safe_delta

	if _player_practice_seconds_since_last_hit >= timeout:
		_close_player_practice_session()

	_update_debug_label()


func _register_player_hit(damage_taken: float) -> void:
	player_practice_hits_total += 1
	player_practice_damage_total += maxf(damage_taken, 0.0)
	last_player_hit_real_time = float(Time.get_ticks_msec()) / 1000.0
	_player_practice_seconds_since_last_hit = 0.0

	if not player_practice_active:
		player_practice_active = true
		player_practice_session_seconds = 0.0


func _add_player_practice_seconds(seconds: float) -> void:
	if seconds <= 0.0:
		return

	player_practice_session_seconds += seconds
	player_practice_total_seconds += seconds
	player_practice_today_seconds += seconds


func _close_player_practice_session() -> void:
	player_practice_active = false
	_player_practice_seconds_since_last_hit = 0.0


func _damage_source_is_player(damage_source: Node) -> bool:
	var source := damage_source
	if source != null and source.has_method("get_damage_source"):
		var resolved_source := source.call("get_damage_source") as Node
		if resolved_source != null and resolved_source != source:
			source = resolved_source

	while source != null and is_instance_valid(source):
		if source.is_in_group("player"):
			return true
		source = source.get_parent()

	return false


func _play_hit_feedback(damage_source_position: Vector2) -> void:
	if body_visual == null:
		return

	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()

	var away_direction := signf(global_position.x - damage_source_position.x)
	if is_zero_approx(away_direction):
		away_direction = 1.0

	var flash_color := knocked_down_flash_color if _knocked_down else hit_flash_color
	var bounce := Vector2(away_direction * hit_bounce_pixels, -hit_bounce_pixels * 0.35)
	var tilt := deg_to_rad(8.0 * away_direction) if _knocked_down else deg_to_rad(3.0 * away_direction)
	var half_time := maxf(hit_feedback_seconds * 0.5, 0.01)

	if not swing_enabled:
		body_visual.position = _visual_rest_position
		body_visual.rotation = _visual_rest_rotation
	body_visual.modulate = Color.WHITE

	_hit_tween = create_tween()
	_hit_tween.tween_property(body_visual, "modulate", flash_color, half_time)
	if not swing_enabled:
		_hit_tween.parallel().tween_property(body_visual, "position", _visual_rest_position + bounce, half_time)
		_hit_tween.parallel().tween_property(body_visual, "rotation", _visual_rest_rotation + tilt, half_time)
	_hit_tween.tween_property(body_visual, "modulate", Color.WHITE, half_time)
	if not swing_enabled:
		_hit_tween.parallel().tween_property(body_visual, "position", _visual_rest_position, half_time)
		_hit_tween.parallel().tween_property(body_visual, "rotation", _visual_rest_rotation, half_time)
	_hit_tween.tween_callback(Callable(self, "_clear_hit_tween"))


func _restore_visual() -> void:
	if body_visual == null:
		return

	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
		_hit_tween = null

	body_visual.position = _visual_rest_position
	body_visual.rotation = _visual_rest_rotation
	body_visual.modulate = Color.WHITE


func _clear_hit_tween() -> void:
	_hit_tween = null


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)
	# Removed scenes can outlive a transition; do not keep autoload callbacks.
	for binding in [
		["/root/SaveSystem", &"load_finished", _on_load_finished],
		["/root/GameplayFlow", &"world_progression_lock_changed", _on_world_lock_changed],
		["/root/WorldTime", &"day_changed", _on_world_day_changed],
	]:
		var source := get_node_or_null(binding[0])
		if source != null and source.is_connected(binding[1], binding[2]):
			source.disconnect(binding[1], binding[2])
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	_swing_active = false


func _connect_world_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_signal(&"day_changed"):
		return

	var callback := Callable(self, "_on_world_day_changed")
	if not world_time.is_connected(&"day_changed", callback):
		world_time.connect(&"day_changed", callback)


func _on_world_day_changed(_day: int, _snapshot: Dictionary) -> void:
	player_practice_today_seconds = 0.0
	_update_debug_label()


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_update_debug_label()


func _update_debug_label() -> void:
	if debug_label == null:
		return

	var should_show := debug_label_visible and not CleanModeSystem.is_clean_active(self)
	debug_label.visible = should_show
	if not should_show:
		return

	debug_label.text = "hits:%d  active:%.1fs  total:%.1fs" % [
		player_practice_hits_total,
		player_practice_session_seconds,
		player_practice_total_seconds,
	]
