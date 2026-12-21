class_name ManaBalanceModule
extends InteractiveActivityModule

const ZONE_PERFECT := &"perfect"
const ZONE_WARNING := &"warning"
const ZONE_FAILURE := &"failure"
const CURRENT_DIRECTIONS: Array[Vector2] = [
	Vector2.UP,
	Vector2(0.70710678, -0.70710678),
	Vector2.RIGHT,
	Vector2(0.70710678, 0.70710678),
	Vector2.DOWN,
	Vector2(-0.70710678, 0.70710678),
	Vector2.LEFT,
	Vector2(-0.70710678, -0.70710678),
]
const CURRENT_NAMES: Array[String] = [
	"N",
	"NE",
	"E",
	"SE",
	"S",
	"SW",
	"W",
	"NW",
]

const ManaBalanceVesselScript := preload(
	"res://scripts/activities/mana_balance/mana_balance_vessel.gd"
)
const ManaBalanceFieldScript := preload(
	"res://scripts/activities/mana_balance/mana_balance_field.gd"
)

const STATUS_HARMONY_LOW := "Hold the orb in the bright center."
const STATUS_HARMONY_MID := "Harmonic resonance building..."
const STATUS_HARMONY_HIGH := "Almost sealed • hold steady!"
const STATUS_WARNING := "Drifting • guide it inward"
const STATUS_FAILURE := "Unstable • recover the orb!"
const STATUS_STABILIZED := "Aether stabilized! Current strengthened."
const STATUS_AWAKENED := "Mana channels unsealed!"

@export var default_config: ManaBalanceConfig

var config: ManaBalanceConfig
var concentration: float = 0.0
var perfect_hold_seconds: float = 0.0
var current_multiplier: float = 1.0
var best_multiplier: float = 1.0
var longest_perfect_hold: float = 0.0
var current_force_strength: float = 0.0
var current_direction: Vector2 = Vector2.RIGHT
var current_zone: StringName = ZONE_PERFECT

var _configured: bool = false
var _resetting: bool = false
var _reset_remaining: float = 0.0
var _force_change_remaining: float = 0.0
var _direction_index: int = 0
var _next_direction_index: int = 0
var _previous_applied_direction: Vector2 = Vector2.RIGHT
var _applied_direction: Vector2 = Vector2.RIGHT
var _direction_transition_elapsed: float = 0.0
var _last_published_signature: String = ""
var _rng := RandomNumberGenerator.new()

var _status_message: String = STATUS_HARMONY_LOW
var _visual_time: float = 0.0
var _harmony_level: float = 0.0
var _warning_level: float = 0.0
var _danger_level: float = 0.0
var _stabilization_flash: float = 0.0
var _awakening_pending: bool = false
var _awakening_flourish_played: bool = false
var _awakening_flourish: float = 0.0
var _shake_strength: float = 0.0
var _basin_shader_material: ShaderMaterial

@onready var vessel: ManaBalanceVesselScript = %Vessel
@onready var orb_field: Node2D = %OrbField
@onready var arena_background: ColorRect = %Background
@onready var field_canvas: ManaBalanceFieldScript = %FieldCanvas
@onready var orb: ControlledActivityOrb = %ControlledOrb


func _ready() -> void:
	if arena_background != null and arena_background.material is ShaderMaterial:
		_basin_shader_material = arena_background.material.duplicate() as ShaderMaterial
		arena_background.material = _basin_shader_material


func _exit_tree() -> void:
	_basin_shader_material = null


func configure(
	context: Dictionary,
	input_source: InteractiveActivityInputSource
) -> bool:
	if not super.configure(context, input_source):
		return false
	var supplied_config := context.get("module_config") as ManaBalanceConfig
	config = supplied_config if supplied_config != null else default_config
	if config == null or not config.is_valid_config():
		return false
	if orb == null or not orb.configure(config.get_orb_config()):
		return false
	orb.set_input_source(input_source)
	var half_size := config.arena_size * 0.5
	orb.set_movement_bounds(Rect2(-half_size, config.arena_size))
	orb.modulate.a = 0.0
	_awakening_pending = bool(context.get("mana_awakening_pending", false))
	_awakening_flourish_played = false
	_configure_visuals()
	_rng.seed = hash(String(context.get("session_id", "")))
	_configured = true
	_reset_runtime_state()
	_sync_result(false)
	_push_visual_state(0.0)
	return true


func start_activity() -> void:
	if not _configured or _stopped or _running:
		return
	_reset_runtime_state()
	orb.set_movement_enabled(true)
	super.start_activity()
	_sync_result(false)
	_push_visual_state(0.0)


func stop_activity(reason: StringName) -> Dictionary:
	if _stopped:
		return get_result()
	orb.set_movement_enabled(false)
	orb.set_external_force(Vector2.ZERO)
	_resetting = false
	_shake_strength = 0.0
	if vessel != null:
		vessel.position = Vector2.ZERO
	_sync_result(false)
	_push_visual_state(0.0)
	return super.stop_activity(reason)


func get_concentration() -> float:
	return concentration


func get_current_multiplier() -> float:
	return current_multiplier


func get_current_force_strength() -> float:
	return current_force_strength


func get_current_zone() -> StringName:
	return current_zone


func get_controlled_orb() -> ControlledActivityOrb:
	return orb


func get_next_current_direction() -> Vector2:
	return CURRENT_DIRECTIONS[_next_direction_index]


func get_telegraph_ratio() -> float:
	if config == null or _resetting:
		return 0.0
	var window := _get_effective_telegraph_window()
	if window <= 0.001 or _force_change_remaining > window:
		return 0.0
	return clampf(1.0 - (_force_change_remaining / window), 0.0, 1.0)


func is_telegraphing_shift() -> bool:
	return get_telegraph_ratio() > 0.001


func trigger_awakening_flourish() -> void:
	if _awakening_flourish_played:
		return
	_awakening_flourish_played = true
	_awakening_pending = false
	_awakening_flourish = 1.0
	_stabilization_flash = maxf(_stabilization_flash, 0.9)
	_shake_strength = maxf(_shake_strength, 3.0)
	_update_status(STATUS_AWAKENED)
	if field_canvas != null:
		field_canvas.trigger_stabilization_burst(0, current_multiplier, true)
	_push_visual_state(0.0)


func _process(delta: float) -> void:
	super._process(delta)
	if not _configured:
		return
	var safe_delta := maxf(delta, 0.0)
	_visual_time += safe_delta
	_update_visual_envelopes(safe_delta)
	_push_visual_state(safe_delta)


func _physics_process(delta: float) -> void:
	if not _running or not _configured:
		return
	var safe_delta := maxf(delta, 0.0)
	if _resetting:
		_reset_remaining -= safe_delta
		if (
			_reset_remaining <= 0.0
			or activity_input.was_role_pressed(&"confirm")
		):
			_finish_success_reset()
		return

	_force_change_remaining -= safe_delta
	if _force_change_remaining <= 0.0:
		_advance_to_next_current_direction()
		_force_change_remaining = config.force_change_interval

	_update_applied_direction(safe_delta)
	_apply_current_force_to_orb()
	_update_balance_rules(safe_delta)


func _reset_runtime_state() -> void:
	concentration = 0.0
	perfect_hold_seconds = 0.0
	current_multiplier = 1.0
	best_multiplier = 1.0
	longest_perfect_hold = 0.0
	current_force_strength = config.starting_force_strength
	current_zone = ZONE_PERFECT
	_resetting = false
	_reset_remaining = 0.0
	_force_change_remaining = config.force_change_interval
	_visual_time = 0.0
	_harmony_level = 0.0
	_warning_level = 0.0
	_danger_level = 0.0
	_stabilization_flash = 0.0
	_awakening_flourish = 0.0
	_shake_strength = 0.0
	_result["score"] = 0.0
	_result["attempts"] = 0
	_result["successes"] = 0
	_result["failures"] = 0
	_result["elapsed_seconds"] = 0.0
	_direction_index = _rng.randi_range(0, CURRENT_DIRECTIONS.size() - 1)
	_set_current_direction(_direction_index)
	_previous_applied_direction = current_direction
	_applied_direction = current_direction
	_direction_transition_elapsed = config.force_transition_seconds
	_next_direction_index = _roll_next_direction_index(_direction_index)
	orb.reset_orb(Vector2.ZERO)
	orb.set_external_force(current_direction * current_force_strength)
	if field_canvas != null:
		field_canvas.reset_effects(Vector2.ZERO)
		field_canvas.awakening_seal_broken = false
	if vessel != null:
		vessel.position = Vector2.ZERO
	_last_published_signature = ""
	_update_status(STATUS_HARMONY_LOW)


func _update_balance_rules(delta: float) -> void:
	var distance := orb.get_orb_position().length()
	if distance <= config.perfect_radius:
		current_zone = ZONE_PERFECT
		concentration += config.concentration_fill_rate * delta
		perfect_hold_seconds += delta
		longest_perfect_hold = maxf(longest_perfect_hold, perfect_hold_seconds)
		current_multiplier = clampf(
			1.0
			+ floor(perfect_hold_seconds / config.multiplier_seconds_per_step) * 0.5,
			1.0,
			config.maximum_multiplier
		)
		best_multiplier = maxf(best_multiplier, current_multiplier)
		var fill_ratio := clampf(concentration / maxf(config.required_concentration, 0.001), 0.0, 1.0)
		if _awakening_flourish > 0.25:
			_update_status(STATUS_AWAKENED)
		elif is_telegraphing_shift():
			_update_status("Current shifting to %s" % CURRENT_NAMES[_next_direction_index])
		elif fill_ratio >= 0.72:
			_update_status(STATUS_HARMONY_HIGH)
		elif fill_ratio >= 0.30:
			_update_status(STATUS_HARMONY_MID)
		else:
			_update_status(STATUS_HARMONY_LOW)
	elif distance <= config.warning_radius:
		current_zone = ZONE_WARNING
		concentration -= config.warning_drain_rate * delta
		_reset_multiplier_streak()
		_update_status(STATUS_WARNING)
	else:
		current_zone = ZONE_FAILURE
		concentration -= config.failure_drain_rate * delta
		_reset_multiplier_streak()
		_update_status(STATUS_FAILURE)

	concentration = clampf(concentration, 0.0, config.required_concentration)
	if concentration >= config.required_concentration:
		_register_success()
	else:
		_sync_result(true)


func _reset_multiplier_streak() -> void:
	perfect_hold_seconds = 0.0
	current_multiplier = 1.0


func _register_success() -> void:
	var awarded_multiplier := current_multiplier
	var awarded_points := config.base_success_score * awarded_multiplier
	var next_successes := int(_result.get("successes", 0)) + 1
	_result["attempts"] = int(_result.get("attempts", 0)) + 1
	_result["successes"] = next_successes
	_result["score"] = float(_result.get("score", 0.0)) + awarded_points
	current_force_strength = minf(
		config.maximum_force_strength,
		current_force_strength + config.force_increase_per_success
	)
	concentration = 0.0
	_reset_multiplier_streak()
	_advance_to_next_current_direction(true)
	_force_change_remaining = config.force_change_interval
	_resetting = true
	_reset_remaining = config.reset_delay_seconds
	orb.set_movement_enabled(false)
	orb.set_external_force(Vector2.ZERO)
	orb.reset_orb(Vector2.ZERO)

	var trigger_awakening_now := _awakening_pending and not _awakening_flourish_played
	_stabilization_flash = 1.0
	_shake_strength = 3.2 if trigger_awakening_now else 2.0
	if trigger_awakening_now:
		_awakening_flourish_played = true
		_awakening_pending = false
		_awakening_flourish = 1.0
		_update_status(STATUS_AWAKENED)
	else:
		_update_status(STATUS_STABILIZED)
	if field_canvas != null:
		field_canvas.trigger_stabilization_burst(
			int(round(awarded_points)),
			awarded_multiplier,
			trigger_awakening_now
		)
	_sync_result(true)


func _finish_success_reset() -> void:
	_resetting = false
	_reset_remaining = 0.0
	orb.reset_orb(Vector2.ZERO)
	_previous_applied_direction = current_direction
	_applied_direction = current_direction
	_direction_transition_elapsed = config.force_transition_seconds
	orb.set_external_force(current_direction * current_force_strength)
	orb.set_movement_enabled(true)
	_update_status(STATUS_HARMONY_LOW)
	_sync_result(true)


func _advance_to_next_current_direction(immediate_blend: bool = false) -> void:
	_previous_applied_direction = _applied_direction
	_set_current_direction(_next_direction_index)
	_next_direction_index = _roll_next_direction_index(_direction_index)
	if immediate_blend or config.force_transition_seconds <= 0.0:
		_applied_direction = current_direction
		_direction_transition_elapsed = config.force_transition_seconds
	else:
		_direction_transition_elapsed = 0.0
		if field_canvas != null:
			field_canvas.trigger_shift_wave(current_direction)


func _roll_next_direction_index(from_index: int, force_any: bool = false) -> int:
	var opposite_index := (from_index + 4) % CURRENT_DIRECTIONS.size()
	var candidate := from_index
	for _attempt in 10:
		candidate = _rng.randi_range(0, CURRENT_DIRECTIONS.size() - 1)
		if (force_any or candidate != opposite_index) and candidate != from_index:
			break
	if not force_any and (candidate == opposite_index or candidate == from_index):
		candidate = (from_index + 2) % CURRENT_DIRECTIONS.size()
	return candidate


func _set_current_direction(index: int) -> void:
	_direction_index = wrapi(index, 0, CURRENT_DIRECTIONS.size())
	current_direction = CURRENT_DIRECTIONS[_direction_index]


func _update_applied_direction(delta: float) -> void:
	if config.force_transition_seconds <= 0.0:
		_applied_direction = current_direction
		return
	if _direction_transition_elapsed >= config.force_transition_seconds:
		_applied_direction = current_direction
		return
	_direction_transition_elapsed = minf(
		config.force_transition_seconds,
		_direction_transition_elapsed + delta
	)
	var t := clampf(_direction_transition_elapsed / config.force_transition_seconds, 0.0, 1.0)
	var eased := t * t * (3.0 - 2.0 * t)
	var angle_delta := angle_difference(_previous_applied_direction.angle(), current_direction.angle())
	_applied_direction = Vector2.from_angle(_previous_applied_direction.angle() + angle_delta * eased)


func _apply_current_force_to_orb() -> void:
	var surge_factor := 1.0
	if config.current_surge_amplitude > 0.0:
		surge_factor += sin(_visual_time * 2.6) * config.current_surge_amplitude
	var applied_force := _applied_direction * (current_force_strength * surge_factor)
	if (
		config.sweet_spot_stability_damping > 0.0
		and orb.movement_enabled
		and orb.get_orb_position().length() <= config.perfect_radius
	):
		applied_force -= orb.get_orb_velocity() * config.sweet_spot_stability_damping
	orb.set_external_force(applied_force)


func _get_effective_telegraph_window() -> float:
	if config == null or config.force_telegraph_seconds <= 0.0:
		return 0.0
	return minf(config.force_telegraph_seconds, config.force_change_interval * 0.65)


func _configure_visuals() -> void:
	if _basin_shader_material == null and arena_background != null and arena_background.material is ShaderMaterial:
		_basin_shader_material = arena_background.material.duplicate() as ShaderMaterial
		arena_background.material = _basin_shader_material
	var half_size := config.arena_size * 0.5
	if arena_background != null:
		arena_background.position = -half_size
		arena_background.size = config.arena_size
	if field_canvas != null:
		field_canvas.configure_geometry(
			config.arena_size,
			config.perfect_radius,
			config.warning_radius
		)
	if vessel != null and orb_field != null:
		vessel.set_basin_rect(Rect2(orb_field.position - half_size, config.arena_size))


func _update_visual_envelopes(delta: float) -> void:
	var blend := 1.0 - exp(-9.0 * delta)
	var target_harmony := (
		clampf(0.28 + _get_concentration_ratio() * 0.72, 0.0, 1.0)
		if current_zone == ZONE_PERFECT and _running
		else 0.0
	)
	var target_warning := 1.0 if current_zone == ZONE_WARNING and _running else 0.0
	var target_danger := 1.0 if current_zone == ZONE_FAILURE and _running else 0.0
	_harmony_level = lerpf(_harmony_level, target_harmony, blend)
	_warning_level = lerpf(_warning_level, target_warning, blend)
	_danger_level = lerpf(_danger_level, target_danger, blend)

	_stabilization_flash = maxf(0.0, _stabilization_flash - delta * 2.1)
	_awakening_flourish = maxf(0.0, _awakening_flourish - delta * 0.95)
	_shake_strength = maxf(0.0, _shake_strength - delta * 7.5)

	if vessel != null:
		var ambient_tremor := 0.0
		if _running and not _resetting:
			if current_zone == ZONE_FAILURE:
				ambient_tremor = 1.6
			elif current_zone == ZONE_WARNING:
				ambient_tremor = 0.45
		var total_shake := maxf(_shake_strength, ambient_tremor)
		if total_shake > 0.04:
			vessel.position = Vector2(
				roundf(sin(_visual_time * 58.0) * total_shake),
				roundf(cos(_visual_time * 47.0 + 1.1) * total_shake * 0.75)
			)
		else:
			vessel.position = Vector2.ZERO


func _push_visual_state(delta: float) -> void:
	if config == null:
		return
	var conc_ratio := _get_concentration_ratio()
	var telegraph := get_telegraph_ratio()
	var force_span := maxf(config.maximum_force_strength - config.starting_force_strength, 1.0)
	var force_ratio := clampf(
		(current_force_strength - config.starting_force_strength) / force_span,
		0.0,
		1.0
	)
	var step_progress := 0.0
	if current_zone == ZONE_PERFECT and config.multiplier_seconds_per_step > 0.0:
		step_progress = fposmod(perfect_hold_seconds, config.multiplier_seconds_per_step) / config.multiplier_seconds_per_step

	var stress := clampf(_warning_level * 0.45 + _danger_level, 0.0, 1.0)
	if _basin_shader_material != null:
		_basin_shader_material.set_shader_parameter("harmony_level", _harmony_level)
		_basin_shader_material.set_shader_parameter("warning_level", _warning_level)
		_basin_shader_material.set_shader_parameter("danger_level", _danger_level)
		_basin_shader_material.set_shader_parameter(
			"awakening_flash",
			maxf(_stabilization_flash * 0.55, _awakening_flourish)
		)
		_basin_shader_material.set_shader_parameter("flow_dir", _applied_direction)
		_basin_shader_material.set_shader_parameter("flow_speed", 0.55 + force_ratio * 1.45)

	var state := {
		"concentration_ratio": conc_ratio,
		"multiplier": current_multiplier,
		"max_multiplier": config.maximum_multiplier,
		"multiplier_step_progress": step_progress,
		"successes": int(_result.get("successes", 0)),
		"score": int(round(float(_result.get("score", 0.0)))),
		"zone": current_zone,
		"current_dir_name": CURRENT_NAMES[_direction_index],
		"next_dir_name": CURRENT_NAMES[_next_direction_index],
		"telegraph_ratio": telegraph,
		"force_intensity_ratio": force_ratio,
		"status_text": _status_message,
		"resetting": _resetting,
		"awakening_pending": _awakening_pending,
		"awakening_flourish": _awakening_flourish,
		"stabilization_flash": _stabilization_flash,
		"harmony_level": _harmony_level,
		"stress_level": stress,
		"orb_position": orb.get_orb_position() if orb != null else Vector2.ZERO,
		"orb_velocity": orb.get_orb_velocity() if orb != null else Vector2.ZERO,
		"applied_direction": _applied_direction,
		"target_direction": current_direction,
		"next_direction": CURRENT_DIRECTIONS[_next_direction_index],
	}
	if vessel != null:
		vessel.update_visual_state(state, delta)
	if field_canvas != null:
		field_canvas.update_field_state(state, delta)


func _get_concentration_ratio() -> float:
	if config == null or config.required_concentration <= 0.0:
		return 0.0
	return clampf(concentration / config.required_concentration, 0.0, 1.0)


func _update_status(message: String) -> void:
	_status_message = message


func _sync_result(emit_if_changed: bool) -> void:
	_result["details"] = {
		"best_multiplier": best_multiplier,
		"longest_perfect_hold": longest_perfect_hold,
		"final_force_strength": current_force_strength,
		"final_concentration": concentration,
		"current_multiplier": current_multiplier,
		"current_zone": String(current_zone),
		"resetting": _resetting,
		"current_direction": CURRENT_NAMES[_direction_index],
		"next_direction": CURRENT_NAMES[_next_direction_index],
	}
	var signature := "%s|%d|%.1f|%d|%d|%d|%s" % [
		String(current_zone),
		int(floor(concentration * 10.0)),
		current_multiplier,
		int(_result.get("score", 0.0)),
		int(_result.get("successes", 0)),
		int(_result.get("failures", 0)),
		str(_resetting),
	]
	if emit_if_changed and signature != _last_published_signature:
		result_changed.emit(get_result())
	_last_published_signature = signature
