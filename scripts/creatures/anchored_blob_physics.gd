class_name AnchoredBlobPhysics
extends Node

## Logic-first 2D damped spring-mass simulation for a pixel-art soft-tissue or
## gelatinous blob anchored to a torso/attachment point.
##
## Owns pure simulation state with zero rendering or shader dependencies.
## Supports direct directional impulses, asymmetric soft-tissue clamping,
## volume-preserving squash & stretch, tip bend/shear lag, 1px shading shift,
## and inertial lag from parent torso acceleration.

signal state_updated

const MAX_SUBSTEP_SECONDS: float = 1.0 / 120.0
const IMPACT_ENERGY_DECAY_RATE: float = 7.5
const REST_OFFSET_EPSILON: float = 0.01
const REST_VELOCITY_EPSILON: float = 0.05

@export_group("Spring Physics")
## Spring stiffness (s^-2). Soft-tissue default snaps back crisply; lower (~150-190) feels slime-like.
@export_range(10.0, 1500.0, 5.0) var stiffness: float = 320.0
## Viscous damping (s^-1). Soft-tissue default settles in 1-2 crisp bounces; lower (~4-6) wobbles longer.
@export_range(0.5, 100.0, 0.25) var damping: float = 12.5
## Resting gravity sag displacement (px) relative to the pinned base (+Y down).
@export var gravity_sag: Vector2 = Vector2(0.0, 0.75)
## Multiplier applied to incoming apply_impulse() strength values.
@export_range(0.0, 10.0, 0.05) var impact_multiplier: float = 1.0
## Hard maximum displacement (px) so the free mass never detaches from its pinned base.
@export_range(0.5, 16.0, 0.25, "suffix:px") var max_offset_px: float = 2.25
## Volume-preserving squash & stretch intensity. Kept subtle for soft tissue; raise (~0.30+) for slime.
@export_range(0.0, 0.65, 0.01) var squash_strength: float = 0.08
## Master squishiness scale (1.0 = default soft tissue; >1.0 = softer, bouncier, stretchier; <1.0 = firmer).
@export_range(0.0, 2.5, 0.05, "suffix:x") var squishiness: float = 1.0:
	set(value):
		squishiness = clampf(value, 0.0, 2.5)
		if is_inside_tree():
			_enforce_anchor_clamps()
			_update_deformation_metrics()
			state_updated.emit()
## Quantizes render offset and highlight/shadow shift to whole pixel increments.
@export var snap_to_pixels: bool = true

@export_group("Pull / Drag")
## Maximum pull stretch factor relative to effective max_offset_px while grabbed/dragged.
@export_range(1.0, 4.0, 0.1) var pull_max_offset_multiplier: float = 2.2
## Hard safety ceiling (px) on pull displacement so padded sprite textures never clip.
@export_range(2.0, 12.0, 0.5, "suffix:px") var pull_hard_cap_px: float = 8.5
## Elastic snap-back impulse multiplier when releasing a dragged pull.
@export_range(0.5, 4.0, 0.1) var pull_release_snap_multiplier: float = 1.65
## Volume-preserving elongation intensity along the pull axis while actively pulling.
@export_range(0.0, 1.0, 0.05) var pull_stretch_factor: float = 0.24

@export_group("Soft-Tissue Clamps & Deformation")
## Tighter downward stretch limit with slightly freer upward rebound inside max_offset_px.
@export var use_asymmetric_clamps: bool = true
@export_range(0.2, 1.0, 0.02) var downward_clamp_ratio: float = 0.62
@export_range(0.2, 1.0, 0.02) var upward_clamp_ratio: float = 1.0
@export_range(0.2, 1.0, 0.02) var horizontal_clamp_ratio: float = 0.85
@export_range(0.0, 0.4, 0.02) var boundary_restitution: float = 0.05
## Directional bend/shear lag intensity for the free end while the base remains locked.
@export_range(0.0, 1.5, 0.02) var bend_strength: float = 0.22
@export_range(0.0, 6.0, 0.25, "suffix:px") var max_bend_px: float = 1.25
## Minimum displacement signal (px) before triggering a 1px highlight/shadow shift.
@export_range(0.05, 2.0, 0.05, "suffix:px") var shade_shift_threshold_px: float = 0.35
@export_range(0.0, 3.0, 0.5, "suffix:px") var max_shade_shift_px: float = 1.0

@export_group("Parent Torso Acceleration")
## Automatically advances in _physics_process while inside the scene tree.
@export var auto_step: bool = true
## Samples a parent Node2D's world motion so torso acceleration drives inertial lag.
@export var track_parent_acceleration: bool = true
@export var parent_motion_target_path: NodePath = NodePath("..")
## Scales parent torso acceleration (px/s^2) into opposing inertial acceleration on the blob.
@export_range(0.0, 1.5, 0.01) var parent_inertia_scale: float = 0.35
@export_range(100.0, 15000.0, 50.0, "suffix:px/s2") var max_parent_acceleration: float = 6000.0
@export_range(8.0, 256.0, 4.0, "suffix:px") var teleport_guard_distance_px: float = 64.0

@export_group("Paired & Front-View Dynamics")
## Side sign for paired front-facing setups: 0 = standalone/side-facing, -1 = left, +1 = right.
@export_range(-1.0, 1.0, 1.0) var side_sign: float = 0.0
## Attenuation factor used when propagating lateral impacts to the opposite mass in a pair.
@export_range(0.0, 1.0, 0.02) var side_attenuation: float = 0.72
## Fractional stiffness variance (e.g. -0.04 / +0.04 for ~8% organic desync between paired springs).
@export_range(-0.25, 0.25, 0.01) var stiffness_variance: float = 0.0
## Front-view lateral splay derived from vertical squash/rebound (outward on downward squash, inward on rebound).
@export_range(0.0, 1.0, 0.02) var splay_strength: float = 0.0
## Horizontal shear intensity for top-edge anchored front-view sway.
@export_range(0.0, 1.5, 0.02) var horizontal_shear_strength: float = 0.0

## Current displacement of the free mass relative to the pinned anchor (in local pixels).
var offset: Vector2 = Vector2.ZERO
## Current spring velocity of the free mass (px/s).
var velocity: Vector2 = Vector2.ZERO
## Volume-preserving squash & stretch scale (squash_stretch.x * squash_stretch.y == 1.0).
var squash_stretch: Vector2 = Vector2.ONE
## Directional bend/shear displacement at the free end (px).
var bend_shear: Vector2 = Vector2.ZERO
## Lateral splay offset (px) induced by vertical squash/rebound when side_sign != 0.
var splay_offset_x: float = 0.0
## Horizontal shear (px at free lower edge) for top-edge anchored front-view sway.
var horizontal_shear_px: float = 0.0
## Subtle highlight/shadow shift vector (px) along the active deformation.
var shade_shift_px: Vector2 = Vector2.ZERO
## Normalized direction of the most recent impulse.
var last_impact_direction: Vector2 = Vector2.ZERO
## Horizontal facing sign (+1 right, -1 left) used when converting world-space vectors.
var facing_x: float = 1.0
## True while actively held/pulled by a click-and-drag interaction.
var is_grabbed: bool = false
## Current local elastic target displacement relative to gravity_sag while grabbed.
var grab_target_offset: Vector2 = Vector2.ZERO

var _impact_energy: float = 0.0
var _depth_compression_energy: float = 0.0
var _release_envelope_px: float = 0.0
var _pull_visual_factor: float = 0.0
var _pending_delayed_impulses: Array[Dictionary] = []
var _has_parent_sample: bool = false
var _last_parent_world_position: Vector2 = Vector2.ZERO
var _last_parent_velocity: Vector2 = Vector2.ZERO
var _pending_external_acceleration: Vector2 = Vector2.ZERO


func _ready() -> void:
	reset_to_rest()
	_sync_parent_motion_from_node()


func _physics_process(delta: float) -> void:
	if not auto_step:
		return
	var parent_acc := _pending_external_acceleration
	_pending_external_acceleration = Vector2.ZERO
	if track_parent_acceleration:
		parent_acc += _sample_tracked_parent_acceleration(delta)
	step(delta, parent_acc)


## Applies a directional impulse to the free mass in local blob coordinates.
## Any hurtbox, collision sensor, or debug trigger can call this from any angle.
func apply_impulse(direction: Vector2, strength: float) -> void:
	if not is_finite(strength) or strength <= 0.0:
		return
	if not direction.is_finite() or direction.length_squared() <= 0.000001:
		return

	if is_grabbed:
		cancel_pull()

	var dir := direction.normalized()
	var effective_strength := strength * get_effective_impact_multiplier()
	if effective_strength <= 0.0:
		return

	velocity += dir * effective_strength
	var max_speed := maxf(get_effective_max_offset_px(), 1.0) * 120.0
	if velocity.length() > max_speed:
		velocity = velocity.normalized() * max_speed

	last_impact_direction = dir
	_impact_energy = clampf(_impact_energy + clampf(effective_strength / 55.0, 0.2, 1.0), 0.0, 1.0)
	_update_deformation_metrics()
	state_updated.emit()


## Converts a world-space impact direction into local blob coordinates using facing_x
## before applying the impulse.
func apply_world_impulse(world_direction: Vector2, strength: float) -> void:
	apply_impulse(_world_to_local_vector(world_direction), strength)


## Schedules an attenuated/delayed impulse processed deterministically inside step(delta).
## When attenuation < 0, defaults to this component's side_attenuation export.
func apply_delayed_impulse(
	direction: Vector2,
	strength: float,
	delay_seconds: float = 0.0,
	attenuation: float = -1.0
) -> void:
	if not is_finite(strength) or strength <= 0.0:
		return
	if not direction.is_finite() or direction.length_squared() <= 0.000001:
		return
	var eff_attenuation := side_attenuation if attenuation < 0.0 else attenuation
	var scaled_strength := strength * clampf(eff_attenuation, 0.0, 2.0)
	if scaled_strength <= 0.0:
		return
	var safe_delay := maxf(delay_seconds, 0.0) if is_finite(delay_seconds) else 0.0
	if safe_delay <= 0.0001:
		apply_impulse(direction, scaled_strength)
		return
	_pending_delayed_impulses.append({
		"direction": direction.normalized(),
		"strength": scaled_strength,
		"remaining": safe_delay,
	})


## Converts a world-space direction into local blob coordinates using facing_x
## before scheduling an attenuated/delayed impulse.
func apply_world_delayed_impulse(
	world_direction: Vector2,
	strength: float,
	delay_seconds: float = 0.0,
	attenuation: float = -1.0
) -> void:
	apply_delayed_impulse(_world_to_local_vector(world_direction), strength, delay_seconds, attenuation)


## Triggers a brief front-on depth compression (horizontal widen + subtle outward splay +
## 1px highlight/shadow shift) to sell direct center pokes in 2D.
func apply_depth_compression(strength: float = 1.0) -> void:
	if not is_finite(strength) or strength <= 0.0:
		return
	var effective := strength * get_effective_impact_multiplier()
	if effective <= 0.0:
		return
	_depth_compression_energy = clampf(_depth_compression_energy + clampf(effective, 0.35, 1.0), 0.0, 1.0)
	var outward_x := signf(side_sign) * 26.0 * minf(effective, 1.5)
	var settle_y := 18.0 * minf(effective, 1.5)
	velocity += Vector2(outward_x, settle_y)
	var max_speed := maxf(get_effective_max_offset_px(), 1.0) * 120.0
	if velocity.length() > max_speed:
		velocity = velocity.normalized() * max_speed
	last_impact_direction = Vector2.DOWN
	_impact_energy = maxf(_impact_energy, clampf(effective * 0.65, 0.35, 0.9))
	_update_deformation_metrics()
	state_updated.emit()


## Begins an interactive pull/grab in local blob coordinates.
func begin_pull(local_drag_delta: Vector2 = Vector2.ZERO) -> void:
	is_grabbed = true
	velocity *= 0.25
	_pending_delayed_impulses.clear()
	update_pull(local_drag_delta)


## Begins an interactive pull/grab from a world-space drag delta (converted via facing_x).
func begin_world_pull(world_drag_delta: Vector2 = Vector2.ZERO) -> void:
	begin_pull(_world_to_local_vector(world_drag_delta))


## Updates the active elastic pull target using soft asymptotic resistance so the
## anchored base never detaches even under long drags.
func update_pull(local_drag_delta: Vector2) -> void:
	if not is_grabbed:
		is_grabbed = true
	if not local_drag_delta.is_finite():
		return
	var max_pull := get_effective_max_pull_px()
	var drag_len := local_drag_delta.length()
	if drag_len <= 0.0001 or max_pull <= 0.01:
		grab_target_offset = Vector2.ZERO
	else:
		# Smooth rubbery saturation: feels responsive for short drags and tightens elastically near max_pull.
		var sat_len := max_pull * drag_len / (drag_len + max_pull * 0.85)
		grab_target_offset = (local_drag_delta / drag_len) * sat_len
		last_impact_direction = local_drag_delta / drag_len
	_update_deformation_metrics()
	state_updated.emit()


## Updates the active pull target from a world-space drag delta (converted via facing_x).
func update_world_pull(world_drag_delta: Vector2) -> void:
	update_pull(_world_to_local_vector(world_drag_delta))


## Releases an active pull and fires an elastic snap-back rebound opposite the stretched vector.
func release_pull(snap_multiplier: float = 1.0) -> void:
	if not is_grabbed:
		return
	var rest_offset := _clamp_offset_value(gravity_sag)
	var stretch_vec := offset - rest_offset
	if stretch_vec.length_squared() < 0.01:
		stretch_vec = grab_target_offset
	is_grabbed = false
	grab_target_offset = Vector2.ZERO
	_release_envelope_px = maxf(offset.length(), get_effective_max_offset_px())

	var stretch_len := stretch_vec.length()
	if stretch_len > 0.05:
		var snap_dir := -(stretch_vec / stretch_len)
		var omega := sqrt(get_effective_stiffness())
		var snap_speed := stretch_len * omega * maxf(pull_release_snap_multiplier * snap_multiplier, 0.2)
		velocity = snap_dir * minf(snap_speed, maxf(get_effective_max_offset_px(), 1.0) * 110.0)
		last_impact_direction = snap_dir
		_impact_energy = clampf(stretch_len / maxf(get_effective_max_offset_px(), 0.5), 0.35, 1.0)
	_update_deformation_metrics()
	state_updated.emit()


## Cancels an active pull silently without triggering a snap-back impulse.
func cancel_pull() -> void:
	if not is_grabbed:
		return
	is_grabbed = false
	grab_target_offset = Vector2.ZERO
	_update_deformation_metrics()
	state_updated.emit()


## Returns the effective stiffness including stiffness_variance and squishiness.
## At squishiness == 1.0, squishiness contributes an exact 1.0x multiplier.
func get_effective_stiffness() -> float:
	var var_mult := 1.0 + clampf(stiffness_variance, -0.5, 0.5)
	var sq := clampf(squishiness, 0.2, 2.5)
	var squish_mult := pow(sq, -0.65)
	return maxf(stiffness * var_mult * squish_mult, 1.0)


## Returns effective damping scaled by squishiness (1.0x at squishiness == 1.0).
func get_effective_damping() -> float:
	var sq := clampf(squishiness, 0.2, 2.5)
	return maxf(damping * pow(sq, -0.55), 0.5)


## Returns effective max_offset_px scaled by squishiness (1.0x at squishiness == 1.0).
func get_effective_max_offset_px() -> float:
	var mult := maxf(1.0 + (squishiness - 1.0) * 0.85, 0.35)
	return minf(maxf(max_offset_px, 0.05) * mult, maxf(pull_hard_cap_px, 2.0))


## Returns maximum elastic pull travel in pixels (capped by pull_hard_cap_px for zero texture clipping).
func get_effective_max_pull_px() -> float:
	var base_pull := get_effective_max_offset_px() * maxf(pull_max_offset_multiplier, 1.0)
	return minf(base_pull, maxf(pull_hard_cap_px, 2.0))


## Returns effective squash_strength scaled by squishiness (1.0x at squishiness == 1.0).
func get_effective_squash_strength() -> float:
	var sq := clampf(squishiness, 0.0, 2.5)
	var mult := pow(sq, 1.35) if sq > 0.0 else 0.0
	return clampf(maxf(squash_strength, 0.0) * mult, 0.0, 0.75)


## Returns effective impact_multiplier scaled by squishiness (1.0x at squishiness == 1.0).
func get_effective_impact_multiplier() -> float:
	var mult := maxf(1.0 + (squishiness - 1.0) * 0.45, 0.35)
	return maxf(impact_multiplier, 0.0) * mult


## Queues an explicit parent torso acceleration (in world px/s^2) to be applied on the
## next physics tick, or pass directly into step(delta, parent_acceleration).
func queue_parent_acceleration(world_acceleration: Vector2) -> void:
	if world_acceleration.is_finite():
		_pending_external_acceleration += world_acceleration


## Feeds a parent torso world position manually (useful when driving from custom
## simulation code or headless unit tests) and steps the spring by delta.
func step_with_parent_position(delta: float, parent_world_position: Vector2) -> void:
	var acc := _compute_parent_acceleration_from_position(parent_world_position, delta)
	step(delta, acc)


## Resets parent motion history cleanly so teleports or scene spawns never inject a spike.
func sync_parent_position(parent_world_position: Vector2) -> void:
	_last_parent_world_position = parent_world_position
	_last_parent_velocity = Vector2.ZERO
	_has_parent_sample = true


## Resets the spring cleanly to its resting gravity-sagged equilibrium.
func reset_to_rest() -> void:
	is_grabbed = false
	grab_target_offset = Vector2.ZERO
	_release_envelope_px = 0.0
	_pull_visual_factor = 0.0
	offset = _clamp_offset_value(gravity_sag)
	velocity = Vector2.ZERO
	last_impact_direction = Vector2.ZERO
	splay_offset_x = 0.0
	horizontal_shear_px = 0.0
	_impact_energy = 0.0
	_depth_compression_energy = 0.0
	_pending_delayed_impulses.clear()
	_pending_external_acceleration = Vector2.ZERO
	_update_deformation_metrics()
	state_updated.emit()


## Advances the pure 2D damped spring-mass simulation by delta seconds.
## parent_acceleration is specified in world px/s^2 and converted into opposing inertial lag.
func step(delta: float, parent_acceleration: Vector2 = Vector2.ZERO) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	var safe_delta := minf(delta, 0.1)
	var rest_offset := _clamp_offset_value(gravity_sag)
	var local_parent_acc := _world_to_local_vector(parent_acceleration) if parent_acceleration.is_finite() else Vector2.ZERO
	var acc_len := local_parent_acc.length()
	var acc_cap := maxf(max_parent_acceleration, 0.0)
	if acc_cap > 0.0 and acc_len > acc_cap:
		local_parent_acc = (local_parent_acc / acc_len) * acc_cap
	elif acc_cap <= 0.0:
		local_parent_acc = Vector2.ZERO

	# Fictitious inertial acceleration opposes parent torso acceleration.
	var inertial_acc := -local_parent_acc * maxf(parent_inertia_scale, 0.0)
	var k := get_effective_stiffness() if stiffness > 0.0 else 0.0
	var c := get_effective_damping() if damping > 0.0 else 0.0

	var remaining := safe_delta
	while remaining > 0.000001:
		var dt := minf(remaining, MAX_SUBSTEP_SECONDS)
		remaining -= dt
		if is_grabbed:
			# Smooth critically-damped elastic tracking toward the dragged pull point.
			var target_pos := rest_offset + grab_target_offset
			var track_k := 720.0
			var track_c := 52.0
			var pull_acc := -track_k * (offset - target_pos) - track_c * velocity
			velocity += pull_acc * dt
			offset += velocity * dt
			_enforce_pull_clamps()
			_pull_visual_factor = minf(_pull_visual_factor + dt * 14.0, 1.0)
			_impact_energy = maxf(_impact_energy - dt * IMPACT_ENERGY_DECAY_RATE, 0.0)
			_depth_compression_energy = maxf(_depth_compression_energy - dt * IMPACT_ENERGY_DECAY_RATE, 0.0)
		else:
			_advance_delayed_impulses(dt)

			var spring_acc := -k * (offset - rest_offset) - c * velocity + inertial_acc
			velocity += spring_acc * dt
			offset += velocity * dt
			_enforce_anchor_clamps()
			_pull_visual_factor = maxf(_pull_visual_factor - dt * 9.0, 0.0)
			_impact_energy = maxf(_impact_energy - dt * IMPACT_ENERGY_DECAY_RATE, 0.0)
			_depth_compression_energy = maxf(_depth_compression_energy - dt * (IMPACT_ENERGY_DECAY_RATE * 1.1), 0.0)

	if (
		not is_grabbed
		and inertial_acc.length_squared() < 0.0001
		and _pending_delayed_impulses.is_empty()
		and _impact_energy <= 0.001
		and _depth_compression_energy <= 0.001
		and offset.distance_to(rest_offset) < REST_OFFSET_EPSILON
		and velocity.length() < REST_VELOCITY_EPSILON
	):
		offset = rest_offset
		velocity = Vector2.ZERO

	_update_deformation_metrics()
	state_updated.emit()


## Returns the continuous displacement including front-view splay, clamped within anchor limits.
func get_effective_offset_px() -> Vector2:
	if is_zero_approx(splay_offset_x):
		return offset
	return _clamp_offset_value(offset + Vector2(splay_offset_x, 0.0))


## Returns the pixel displacement ready for rendering (integer-snapped when snap_to_pixels is true).
func get_render_offset_px() -> Vector2:
	var eff := get_effective_offset_px()
	return eff.round() if snap_to_pixels else eff


## Returns the bend/shear vector ready for rendering.
func get_render_bend_px() -> Vector2:
	return bend_shear.round() if snap_to_pixels else bend_shear


## Returns the horizontal shear ready for rendering.
func get_render_horizontal_shear_px() -> float:
	return roundf(horizontal_shear_px) if snap_to_pixels else horizontal_shear_px


## Returns the effective upward displacement limit in pixels.
func get_effective_max_up_px() -> float:
	var cap := get_effective_max_offset_px()
	return cap * clampf(upward_clamp_ratio, 0.05, 1.0) if use_asymmetric_clamps else cap


## Returns the effective downward displacement limit in pixels.
func get_effective_max_down_px() -> float:
	var cap := get_effective_max_offset_px()
	return cap * clampf(downward_clamp_ratio, 0.05, 1.0) if use_asymmetric_clamps else cap


## Returns the effective horizontal displacement limit in pixels.
func get_effective_max_horizontal_px() -> float:
	var cap := get_effective_max_offset_px()
	return cap * clampf(horizontal_clamp_ratio, 0.05, 1.0) if use_asymmetric_clamps else cap


## Returns true once the oscillator has settled back at its resting gravity sag.
func is_at_rest() -> bool:
	if is_grabbed:
		return false
	var rest_offset := _clamp_offset_value(gravity_sag)
	return (
		_pending_delayed_impulses.is_empty()
		and offset.distance_to(rest_offset) <= REST_OFFSET_EPSILON
		and velocity.length() <= REST_VELOCITY_EPSILON
		and _impact_energy <= 0.001
		and _depth_compression_energy <= 0.001
	)


## Returns a read-only snapshot of all simulation & deformation outputs for renderers or diagnostics.
func get_deformation_state() -> Dictionary:
	return {
		"offset_px": get_render_offset_px(),
		"raw_offset_px": get_effective_offset_px(),
		"velocity": velocity,
		"squash_stretch": squash_stretch,
		"bend_shear_px": get_render_bend_px(),
		"raw_bend_shear_px": bend_shear,
		"splay_offset_x": splay_offset_x,
		"horizontal_shear_px": get_render_horizontal_shear_px(),
		"raw_horizontal_shear_px": horizontal_shear_px,
		"shade_shift_px": shade_shift_px,
		"snap_to_pixels": snap_to_pixels,
		"impact_energy": _impact_energy,
		"depth_compression_energy": _depth_compression_energy,
		"squishiness": squishiness,
		"is_grabbed": is_grabbed,
		"pull_factor": _pull_visual_factor,
	}


func _advance_delayed_impulses(dt: float) -> void:
	if _pending_delayed_impulses.is_empty():
		return
	var still_pending: Array[Dictionary] = []
	for item: Dictionary in _pending_delayed_impulses:
		var rem := float(item.get("remaining", 0.0)) - dt
		if rem <= 0.0:
			var dir: Vector2 = item.get("direction", Vector2.ZERO)
			var str_val := float(item.get("strength", 0.0))
			if dir.length_squared() > 0.000001 and str_val > 0.0:
				var eff := str_val * get_effective_impact_multiplier()
				velocity += dir * eff
				var max_speed := maxf(get_effective_max_offset_px(), 1.0) * 120.0
				if velocity.length() > max_speed:
					velocity = velocity.normalized() * max_speed
				last_impact_direction = dir
				_impact_energy = clampf(_impact_energy + clampf(eff / 55.0, 0.2, 1.0), 0.0, 1.0)
		else:
			item["remaining"] = rem
			still_pending.append(item)
	_pending_delayed_impulses = still_pending


func _world_to_local_vector(vec: Vector2) -> Vector2:
	if facing_x < 0.0:
		return Vector2(-vec.x, vec.y)
	return vec


func _clamp_offset_value(candidate: Vector2) -> Vector2:
	var cap := get_effective_max_offset_px()
	var result := candidate
	if use_asymmetric_clamps:
		var rx := get_effective_max_horizontal_px()
		var ry := get_effective_max_down_px() if result.y >= 0.0 else get_effective_max_up_px()
		var nx := result.x / rx
		var ny := result.y / ry
		var u := sqrt(nx * nx + ny * ny)
		if u > 1.0:
			result /= u
	var radial_len := result.length()
	if radial_len > cap:
		result = (result / radial_len) * cap
	return result


func _enforce_pull_clamps() -> void:
	var max_pull := get_effective_max_pull_px()
	var rest_offset := _clamp_offset_value(gravity_sag)
	var rel := offset - rest_offset
	var rel_len := rel.length()
	if rel_len > max_pull:
		var normal := rel / rel_len
		offset = rest_offset + normal * max_pull
		var outward_v := velocity.dot(normal)
		if outward_v > 0.0:
			velocity -= outward_v * normal


func _enforce_anchor_clamps() -> void:
	var base_cap := get_effective_max_offset_px()
	var restitution := clampf(boundary_restitution, 0.0, 0.4)

	# After releasing an extended drag pull, shrink-wrap the radial envelope monotonically
	# as the mass whips back inward so it never pops in 1 frame onto base_cap.
	if _release_envelope_px > base_cap + 0.01:
		var cur_len := offset.length()
		if cur_len <= base_cap:
			_release_envelope_px = base_cap
		else:
			_release_envelope_px = maxf(base_cap, minf(_release_envelope_px, cur_len))
			if cur_len > _release_envelope_px:
				var normal := offset / cur_len
				offset = normal * _release_envelope_px
				var outward_v := velocity.dot(normal)
				if outward_v > 0.0:
					velocity -= (1.0 + restitution) * outward_v * normal
			return

	var cap := base_cap

	if use_asymmetric_clamps:
		var rx := get_effective_max_horizontal_px()
		var ry := get_effective_max_down_px() if offset.y >= 0.0 else get_effective_max_up_px()
		var nx := offset.x / rx
		var ny := offset.y / ry
		var u := sqrt(nx * nx + ny * ny)
		if u > 1.0:
			offset /= u
			var normal := Vector2(offset.x / (rx * rx), offset.y / (ry * ry))
			if normal.length_squared() > 0.000001:
				normal = normal.normalized()
				var outward_v := velocity.dot(normal)
				if outward_v > 0.0:
					velocity -= (1.0 + restitution) * outward_v * normal

	var radial_len := offset.length()
	if radial_len > cap:
		var normal := offset / radial_len
		offset = normal * cap
		var outward_v := velocity.dot(normal)
		if outward_v > 0.0:
			velocity -= (1.0 + restitution) * outward_v * normal


func _update_deformation_metrics() -> void:
	var ref_max := maxf(get_effective_max_offset_px(), 0.5)
	var eff_k := get_effective_stiffness() if stiffness > 0.0 else 1.0
	var ref_speed := maxf(sqrt(eff_k) * ref_max, 8.0)
	var rest_offset := _clamp_offset_value(gravity_sag)
	var eff_squash := get_effective_squash_strength()

	# 1. Exact volume-preserving squash & stretch (sx * sy == exp(s) * exp(-s) == 1.0).
	#    - While actively PULLED (is_grabbed): ELONGATES along the pull axis and thins perpendicularly.
	#    - Under PUSH/impact/rebound: COMPRESSES along the impact axis and bulges perpendicularly.
	var log_scale := 0.0
	if is_grabbed:
		var pull_rel := offset - rest_offset
		var pull_len := pull_rel.length()
		if pull_len > 0.05:
			var pull_dir := pull_rel / pull_len
			var pull_norm := clampf(pull_len / maxf(get_effective_max_pull_px(), 0.5), 0.0, 1.0)
			# Horizontal pull -> +X stretch (log_scale > 0); vertical pull -> +Y stretch (log_scale < 0).
			var pull_axis := pull_dir.x * pull_dir.x - pull_dir.y * pull_dir.y
			var stretch_gain := maxf(pull_stretch_factor, 0.0) * (0.65 + 0.35 * clampf(squishiness, 0.25, 2.5))
			log_scale = clampf(pull_axis * pull_norm * stretch_gain, -0.42, 0.42)
	else:
		var impact_axis := (
			last_impact_direction.y * last_impact_direction.y
			- last_impact_direction.x * last_impact_direction.x
		) * _impact_energy
		var offset_axis := clampf((absf(offset.y) - absf(offset.x)) / ref_max, -1.0, 1.0)
		var vel_axis := clampf((absf(velocity.y) - absf(velocity.x)) / ref_speed, -1.0, 1.0)
		var depth_widen := _depth_compression_energy * (0.14 * maxf(0.5 + 0.5 * squishiness, 0.35))
		log_scale = clampf(
			(impact_axis * 0.60 + offset_axis * 0.25 + vel_axis * 0.25) * eff_squash
			+ depth_widen,
			-0.48,
			0.48
		)
	squash_stretch = Vector2(exp(log_scale), exp(-log_scale))

	# 2. Front-view lateral splay derived from vertical squash/rebound & depth compression:
	#    downward squash pushes left (-X) and right (+X) outward; upward rebound pulls inward.
	if not is_grabbed and not is_zero_approx(side_sign) and splay_strength > 0.0001:
		var vert_excursion := offset.y - rest_offset.y
		var dir_headroom := (
			maxf(get_effective_max_down_px() - rest_offset.y, 0.35)
			if vert_excursion >= 0.0
			else maxf(get_effective_max_up_px() + rest_offset.y, 0.5)
		)
		var norm_vert := clampf(vert_excursion / dir_headroom, -1.0, 1.0)
		var splay_driver := clampf(
			norm_vert * 0.78
			+ (velocity.y / ref_speed) * 0.24
			+ _depth_compression_energy * 0.55,
			-1.0,
			1.0
		)
		splay_offset_x = clampf(
			signf(side_sign) * splay_driver * splay_strength * ref_max,
			-ref_max * 0.65,
			ref_max * 0.65
		)
	else:
		splay_offset_x = 0.0

	# 3. Directional bend/shear: free end lags rapid velocity and whips opposite to impact.
	var bend_mult := clampf(squishiness, 0.2, 2.2)
	var vel_lag := (-velocity / ref_speed) * ref_max
	var impact_whip := -last_impact_direction * _impact_energy * ref_max * 0.55
	var raw_bend := (vel_lag * 0.65 + impact_whip * 0.35) * maxf(bend_strength, 0.0) * bend_mult
	var bend_cap := maxf(max_bend_px, 0.0) * bend_mult
	if is_grabbed or bend_cap <= 0.0:
		bend_shear = Vector2.ZERO
	elif raw_bend.length() > bend_cap:
		bend_shear = raw_bend.normalized() * bend_cap
	else:
		bend_shear = raw_bend

	# 4. Dedicated horizontal shear (px at lower free end) for top-edge anchored front sway.
	if horizontal_shear_strength > 0.0001:
		var shear_driver := (offset.x - rest_offset.x) * 0.55 + (velocity.x / ref_speed) * ref_max * 0.45
		var shear_cap := maxf(max_bend_px, 0.5)
		horizontal_shear_px = clampf(shear_driver * horizontal_shear_strength, -shear_cap, shear_cap)
	else:
		horizontal_shear_px = 0.0

	# 5. Subtle highlight/shadow shift along active deformation vector (1px crisp cue).
	var eff_offset := get_effective_offset_px()
	var shade_driver := (eff_offset - rest_offset) + (velocity / ref_speed) * 0.40
	if _depth_compression_energy > 0.15:
		# Direct center poke guarantees a crisp 1px depth shading shift.
		var depth_dir := Vector2(signf(side_sign) * 0.6, 0.85)
		shade_driver += depth_dir * _depth_compression_energy * maxf(shade_shift_threshold_px * 1.4, 0.45)
	var max_shift := maxf(max_shade_shift_px, 0.0)
	if max_shift <= 0.0:
		shade_shift_px = Vector2.ZERO
	elif snap_to_pixels:
		var threshold := maxf(shade_shift_threshold_px, 0.05)
		var shift_x := 0.0
		if absf(shade_driver.x) >= threshold:
			shift_x = signf(shade_driver.x) * minf(floorf(absf(shade_driver.x) / threshold), max_shift)
		var shift_y := 0.0
		if absf(shade_driver.y) >= threshold:
			shift_y = signf(shade_driver.y) * minf(floorf(absf(shade_driver.y) / threshold), max_shift)
		shade_shift_px = Vector2(shift_x, shift_y)
	else:
		shade_shift_px = Vector2(
			clampf(shade_driver.x, -max_shift, max_shift),
			clampf(shade_driver.y, -max_shift, max_shift)
		)


func _sync_parent_motion_from_node() -> void:
	var target := _resolve_parent_motion_target()
	if target != null:
		sync_parent_position(target.global_position)
	else:
		_has_parent_sample = false


func _resolve_parent_motion_target() -> Node2D:
	if parent_motion_target_path.is_empty():
		return get_parent() as Node2D
	return get_node_or_null(parent_motion_target_path) as Node2D


func _sample_tracked_parent_acceleration(delta: float) -> Vector2:
	var target := _resolve_parent_motion_target()
	if target == null or not is_instance_valid(target):
		_has_parent_sample = false
		return Vector2.ZERO
	return _compute_parent_acceleration_from_position(target.global_position, delta)


func _compute_parent_acceleration_from_position(world_pos: Vector2, delta: float) -> Vector2:
	if delta <= 0.00001 or not world_pos.is_finite():
		return Vector2.ZERO
	if not _has_parent_sample:
		sync_parent_position(world_pos)
		return Vector2.ZERO

	var displacement := world_pos - _last_parent_world_position
	if displacement.length() > maxf(teleport_guard_distance_px, 1.0):
		# Ignore scene spawns or teleports so the blob does not snap violently.
		sync_parent_position(world_pos)
		return Vector2.ZERO

	var current_velocity := displacement / delta
	var acceleration := (current_velocity - _last_parent_velocity) / delta
	_last_parent_world_position = world_pos
	_last_parent_velocity = current_velocity
	return acceleration
