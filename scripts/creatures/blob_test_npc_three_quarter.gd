class_name BlobTestNPCThreeQuarter
extends StaticBody2D

## 3/4-facing static test NPC with two overlapping anchored pixel-art soft-body
## masses: foreground NearBlob (higher z_index) overlapping background FarBlob
## (lower z_index, darker AO-shaded tone).
##
## Reuses AnchoredBlobPhysics and anchored_blob.gdshader, mirrors cleanly via
## facing (+1 or -1), scales proportionally from anchored bases across the size
## slider range, and ripples lateral hits across depth.

signal blob_struck(direction: Vector2, strength: float, source: Node, mode: StringName)

const MODE_NEAR_FIRST: StringName = &"horizontal_near_first"
const MODE_FAR_FIRST: StringName = &"horizontal_far_first"
const MODE_VERTICAL: StringName = &"vertical_3q"

const CARDINAL_TEST_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT,
	Vector2.LEFT,
	Vector2.DOWN,
	Vector2.UP,
]
const CARDINAL_DIRECTION_LABELS: PackedStringArray = [
	"RIGHT (depth ripple)",
	"LEFT (depth ripple)",
	"DOWN (3/4 angle)",
	"UP (rebound)",
]

@export_group("3/4 Orientation & Size")
## Facing direction: +1 faces right-forward, -1 mirrors left-forward while keeping NearBlob in front.
@export_enum("Left:-1", "Right:1") var facing: int = 1:
	set(value):
		facing = -1 if value < 0 else 1
		_apply_facing_and_layout()
## Uniform pixel-snapped size scale for both NearBlob and FarBlob (wired to the live size slider).
@export_range(0.5, 2.0, 0.05, "suffix:x") var blob_size_scale: float = 1.0:
	set(value):
		blob_size_scale = clampf(value, 0.5, 2.0)
		_apply_size_scale()
## Master squishiness scale (higher = stretches/deforms more on impacts and pulls; lower = firmer).
@export_range(0.25, 2.5, 0.05, "suffix:x") var blob_squishiness: float = 1.0:
	set(value):
		blob_squishiness = clampf(value, 0.25, 2.5)
		_apply_squishiness()
## Subtly adjusts physics feel with size (larger = more sag & slightly softer/lower damping; smaller = firmer/snappier).
@export var scale_physics_with_size: bool = true:
	set(value):
		scale_physics_with_size = value
		_apply_size_scale()

@export_group("Pull / Drag")
## Minimum pointer drag distance (world px) before a click switches into interactive Pull mode.
@export_range(1.0, 16.0, 0.5, "suffix:px") var pull_drag_threshold_px: float = 4.0
## Converts mouse drag delta (world px) into local elastic pull distance.
@export_range(0.15, 1.5, 0.05) var pull_drag_sensitivity: float = 0.55
## Optional sympathetic pull ratio on the opposite depth lobe (0.0 = strictly independent per-lobe pull).
@export_range(0.0, 0.75, 0.05) var partner_pull_coupling: float = 0.0

@export_group("3/4 Depth Coupling")
## Delay (seconds) before an attenuated horizontal impact ripples to the opposite depth layer.
@export_range(0.0, 0.25, 0.005, "suffix:s") var depth_ripple_delay_seconds: float = 0.035
## Attenuation applied to the secondary depth layer on horizontal impacts.
@export_range(0.1, 1.0, 0.02) var side_attenuation: float = 0.72:
	set(value):
		side_attenuation = value
		_sync_pair_tuning()
## Total stiffness spread across NearBlob (-spread/2) and FarBlob (+spread/2) for organic desync.
@export_range(0.0, 0.2, 0.01) var stiffness_variance_spread: float = 0.08:
	set(value):
		stiffness_variance_spread = value
		_sync_pair_tuning()
## Subtle 3/4 chest-angle horizontal bias added to vertical hits (downward pulls slightly forward-down).
@export_range(0.0, 0.45, 0.02) var chest_angle_vertical_bias: float = 0.22

@export_group("Combat Impulse")
@export_range(5.0, 300.0, 1.0) var base_hit_impulse: float = 48.0
@export_range(0.0, 80.0, 0.5) var damage_impulse_scale: float = 10.0
@export_range(0.0, 5.0, 0.05) var knockout_impulse_scale: float = 0.45
@export_range(5.0, 200.0, 1.0) var min_hit_impulse: float = 32.0
@export_range(20.0, 400.0, 5.0) var max_hit_impulse: float = 160.0
@export_range(0.0, 0.4, 0.01, "suffix:s") var hit_flash_seconds: float = 0.11

@export_group("Body Contact Bump")
@export var bump_on_player_contact: bool = true
@export_range(20.0, 400.0, 5.0, "suffix:px/s") var bump_min_player_speed: float = 85.0
@export_range(0.02, 1.0, 0.01) var bump_velocity_to_impulse: float = 0.18
@export_range(0.05, 1.0, 0.05, "suffix:s") var bump_cooldown_seconds: float = 0.22

@export_group("Debug Triggers")
@export var debug_triggers_enabled: bool = true
@export_range(16.0, 240.0, 2.0, "suffix:px") var debug_click_radius_px: float = 28.0
@export_range(64.0, 800.0, 8.0, "suffix:px") var debug_key_range_px: float = 280.0
@export_range(10.0, 300.0, 2.0) var debug_impulse_strength: float = 58.0
@export_range(1.0, 4.0, 0.1) var debug_heavy_multiplier: float = 1.8
@export var debug_label_visible: bool = true

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var body_sprite: Sprite2D = get_node_or_null("BodyVisual/BodySprite") as Sprite2D
@onready var far_blob_anchor: Marker2D = get_node_or_null("BodyVisual/FarBlobAnchor") as Marker2D
@onready var near_blob_anchor: Marker2D = get_node_or_null("BodyVisual/NearBlobAnchor") as Marker2D
@onready var far_blob_physics: AnchoredBlobPhysics = get_node_or_null("BodyVisual/FarBlobAnchor/FarBlobPhysics") as AnchoredBlobPhysics
@onready var near_blob_physics: AnchoredBlobPhysics = get_node_or_null("BodyVisual/NearBlobAnchor/NearBlobPhysics") as AnchoredBlobPhysics
@onready var far_blob_visual: AnchoredBlobVisual = get_node_or_null("BodyVisual/FarBlobAnchor/FarBlobVisual") as AnchoredBlobVisual
@onready var near_blob_visual: AnchoredBlobVisual = get_node_or_null("BodyVisual/NearBlobAnchor/NearBlobVisual") as AnchoredBlobVisual
@onready var damage_area: Area2D = get_node_or_null("Damage_Area") as Area2D
@onready var body_bump_area: Area2D = get_node_or_null("BodyBumpArea") as Area2D
@onready var debug_label: Label = get_node_or_null("DebugLabel") as Label

var _last_damage_tags: Array[StringName] = []
var _cycle_index: int = 0
var _bump_cooldown: float = 0.0
var _last_hit_caption: String = "J/L/K/U/T"
var _last_hit_caption_timer: float = 0.0

var _base_near_stiffness: float = 320.0
var _base_near_damping: float = 12.5
var _base_near_sag: Vector2 = Vector2(0.25, 0.78)
var _base_near_max_offset: float = 2.15
var _base_far_stiffness: float = 320.0
var _base_far_damping: float = 12.5
var _base_far_sag: Vector2 = Vector2(0.22, 0.74)
var _base_far_max_offset: float = 2.05
var _base_physics_captured: bool = false
var _pointer_down: bool = false
var _pointer_button: int = MOUSE_BUTTON_LEFT
var _pointer_press_world: Vector2 = Vector2.ZERO
var _is_dragging_pull: bool = false
var _grabbed_layer: int = 0 # 1 = Near, -1 = Far, 0 = both


func _ready() -> void:
	add_to_group(&"attack_target")
	if body_sprite != null:
		body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if near_blob_visual != null and near_blob_physics != null:
		near_blob_visual.set_physics_component(near_blob_physics)
	if far_blob_visual != null and far_blob_physics != null:
		far_blob_visual.set_physics_component(far_blob_physics)
	_capture_base_physics()
	_sync_pair_tuning()
	_apply_facing_and_layout()
	_apply_size_scale()
	_apply_squishiness()
	if body_bump_area != null and not body_bump_area.body_entered.is_connected(_on_body_bump_entered):
		body_bump_area.body_entered.connect(_on_body_bump_entered)
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_refresh_debug_label()


func _exit_tree() -> void:
	_cancel_active_pull()
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)


func _process(delta: float) -> void:
	if _bump_cooldown > 0.0:
		_bump_cooldown = maxf(_bump_cooldown - maxf(delta, 0.0), 0.0)
	if _last_hit_caption_timer > 0.0:
		_last_hit_caption_timer = maxf(_last_hit_caption_timer - maxf(delta, 0.0), 0.0)
		if _last_hit_caption_timer <= 0.0:
			_last_hit_caption = "J/L/K/U/T"
	_refresh_debug_label()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_use_debug_triggers():
		_cancel_active_pull()
		return

	var mouse_event := event as InputEventMouseButton
	if mouse_event != null and (
		mouse_event.button_index == MOUSE_BUTTON_LEFT
		or mouse_event.button_index == MOUSE_BUTTON_RIGHT
	):
		if mouse_event.pressed:
			var click_world := get_global_mouse_position()
			var center_world := get_chest_center_world_position()
			var hit_radius := maxf(debug_click_radius_px, 18.0 * blob_size_scale)
			if click_world.distance_to(center_world) <= hit_radius:
				_pointer_down = true
				_pointer_button = mouse_event.button_index
				_pointer_press_world = click_world
				_is_dragging_pull = false
				# Strictly independent per-lobe selection: foreground Near lobe takes priority if closer, else Far lobe.
				var near_center := get_near_anchor_world_position() + Vector2(1.6 * float(facing), 10.0) * blob_size_scale
				var far_center := get_far_anchor_world_position() + Vector2(3.6 * float(facing), 10.0) * blob_size_scale
				var near_dist := click_world.distance_to(near_center)
				var far_dist := click_world.distance_to(far_center)
				_grabbed_layer = 1 if near_dist <= far_dist else -1
				get_viewport().set_input_as_handled()
				return
		elif _pointer_down and mouse_event.button_index == _pointer_button:
			var release_world := get_global_mouse_position()
			var was_dragging := _is_dragging_pull
			var btn := _pointer_button
			_pointer_down = false
			_is_dragging_pull = false
			if was_dragging:
				release_blob_pull(debug_heavy_multiplier if btn == MOUSE_BUTTON_RIGHT else 1.0)
			else:
				# Quick click & release without drag = PUSH away from click position.
				var center_world := get_chest_center_world_position()
				var away := center_world - release_world
				var dir := away.normalized() if away.length_squared() > 9.0 else Vector2.DOWN
				var mult := debug_heavy_multiplier if btn == MOUSE_BUTTON_RIGHT else 1.0
				trigger_debug_impulse(dir, mult, "PUSH (%+.1f,%+.1f)" % [dir.x, dir.y])
			get_viewport().set_input_as_handled()
			return

	var motion_event := event as InputEventMouseMotion
	if motion_event != null and _pointer_down:
		var current_world := get_global_mouse_position()
		var drag_delta := current_world - _pointer_press_world
		if _is_dragging_pull or drag_delta.length() >= maxf(pull_drag_threshold_px, 1.0):
			if not _is_dragging_pull:
				_is_dragging_pull = true
				begin_blob_pull(_grabbed_layer, drag_delta * pull_drag_sensitivity)
			else:
				update_blob_pull(drag_delta * pull_drag_sensitivity)
			get_viewport().set_input_as_handled()
			return

	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if not _is_player_within_debug_key_range():
		return

	# Share directional test keys across Side, Front, and 3/4 NPCs; T flips 3/4 facing.
	match key_event.physical_keycode:
		KEY_J:
			trigger_debug_impulse(Vector2.RIGHT)
		KEY_L:
			trigger_debug_impulse(Vector2.LEFT)
		KEY_K:
			trigger_debug_impulse(Vector2.DOWN)
		KEY_U:
			trigger_debug_impulse(Vector2.UP)
		KEY_H:
			var dir := CARDINAL_TEST_DIRECTIONS[_cycle_index % CARDINAL_TEST_DIRECTIONS.size()]
			var label := CARDINAL_DIRECTION_LABELS[_cycle_index % CARDINAL_DIRECTION_LABELS.size()]
			_cycle_index = (_cycle_index + 1) % CARDINAL_TEST_DIRECTIONS.size()
			trigger_debug_impulse(dir, 1.0, label)
		KEY_T:
			toggle_facing()


func set_last_damage_tags(tags: Array[StringName]) -> void:
	_last_damage_tags = tags.duplicate()


## Standard combat entry point called by Damage_Area, PlayerAttackHitbox, and spells.
func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	knockout_damage: float = 0.0
) -> void:
	var hit_tags := _last_damage_tags.duplicate()
	_last_damage_tags.clear()
	if amount <= 0.0 or _is_gameplay_locked():
		return

	var impact_dir := _resolve_impact_direction(damage_source_position, damage_source, hit_tags)
	var strength := clampf(
		base_hit_impulse
		+ maxf(amount, 0.0) * damage_impulse_scale
		+ maxf(knockout_damage, 0.0) * knockout_impulse_scale,
		min_hit_impulse,
		max_hit_impulse
	)
	_route_3q_strike(impact_dir, strength, damage_source, "HIT (%+.1f,%+.1f)" % [impact_dir.x, impact_dir.y])


func trigger_debug_impulse(
	direction: Vector2,
	strength_multiplier: float = 1.0,
	caption_override: String = ""
) -> void:
	if direction.length_squared() <= 0.000001:
		return
	var dir := direction.normalized()
	var strength := maxf(debug_impulse_strength * maxf(strength_multiplier, 0.05), 1.0)
	var caption := caption_override if not caption_override.is_empty() else "POKE (%+.1f,%+.1f)" % [dir.x, dir.y]
	_route_3q_strike(dir, strength, self, caption)


func set_blob_size_scale(scale_value: float) -> void:
	blob_size_scale = scale_value


func set_blob_squishiness(squish_value: float) -> void:
	blob_squishiness = squish_value


func begin_blob_pull(layer: int, world_drag_delta: Vector2 = Vector2.ZERO) -> void:
	_grabbed_layer = clampi(layer, -1, 1)
	var couple := clampf(partner_pull_coupling, 0.0, 0.75)
	if near_blob_physics != null and is_instance_valid(near_blob_physics):
		if _grabbed_layer >= 0:
			near_blob_physics.begin_world_pull(world_drag_delta)
		elif couple > 0.001:
			near_blob_physics.begin_world_pull(world_drag_delta * couple)
	if far_blob_physics != null and is_instance_valid(far_blob_physics):
		if _grabbed_layer <= 0:
			far_blob_physics.begin_world_pull(world_drag_delta)
		elif couple > 0.001:
			far_blob_physics.begin_world_pull(world_drag_delta * couple)
	var layer_tag := "N" if _grabbed_layer > 0 else ("F" if _grabbed_layer < 0 else "NF")
	_last_hit_caption = "PULL %s (%+.0f,%+.0f)" % [layer_tag, world_drag_delta.x, world_drag_delta.y]
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func update_blob_pull(world_drag_delta: Vector2) -> void:
	var couple := clampf(partner_pull_coupling, 0.0, 0.75)
	if near_blob_physics != null and is_instance_valid(near_blob_physics):
		if _grabbed_layer >= 0:
			near_blob_physics.update_world_pull(world_drag_delta)
		elif couple > 0.001:
			near_blob_physics.update_world_pull(world_drag_delta * couple)
	if far_blob_physics != null and is_instance_valid(far_blob_physics):
		if _grabbed_layer <= 0:
			far_blob_physics.update_world_pull(world_drag_delta)
		elif couple > 0.001:
			far_blob_physics.update_world_pull(world_drag_delta * couple)
	var layer_tag := "N" if _grabbed_layer > 0 else ("F" if _grabbed_layer < 0 else "NF")
	_last_hit_caption = "PULL %s (%+.0f,%+.0f)" % [layer_tag, world_drag_delta.x, world_drag_delta.y]
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func release_blob_pull(snap_multiplier: float = 1.0) -> void:
	if near_blob_physics != null and is_instance_valid(near_blob_physics) and near_blob_physics.is_grabbed:
		near_blob_physics.release_pull(snap_multiplier)
	if far_blob_physics != null and is_instance_valid(far_blob_physics) and far_blob_physics.is_grabbed:
		far_blob_physics.release_pull(snap_multiplier)
	_last_hit_caption = "RELEASE SNAP"
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func _cancel_active_pull() -> void:
	_pointer_down = false
	_is_dragging_pull = false
	if near_blob_physics != null and is_instance_valid(near_blob_physics) and near_blob_physics.is_grabbed:
		near_blob_physics.cancel_pull()
	if far_blob_physics != null and is_instance_valid(far_blob_physics) and far_blob_physics.is_grabbed:
		far_blob_physics.cancel_pull()


func _apply_squishiness() -> void:
	if near_blob_physics != null and is_instance_valid(near_blob_physics):
		near_blob_physics.squishiness = blob_squishiness
	if far_blob_physics != null and is_instance_valid(far_blob_physics):
		far_blob_physics.squishiness = blob_squishiness


func toggle_facing() -> void:
	facing = -facing
	_last_hit_caption = "FACING %s" % ("RIGHT" if facing > 0 else "LEFT")
	_last_hit_caption_timer = 1.4
	_refresh_debug_label()


## Deterministic stepping helper for headless tests and custom parent-motion simulation.
func step_pair_with_torso_acceleration(delta: float, world_acceleration: Vector2) -> void:
	if near_blob_physics != null and is_instance_valid(near_blob_physics):
		near_blob_physics.step(delta, world_acceleration)
	if far_blob_physics != null and is_instance_valid(far_blob_physics):
		far_blob_physics.step(delta, world_acceleration)
	if near_blob_visual != null and is_instance_valid(near_blob_visual):
		near_blob_visual.sync_from_physics()
	if far_blob_visual != null and is_instance_valid(far_blob_visual):
		far_blob_visual.sync_from_physics()


func get_near_anchor_world_position() -> Vector2:
	if near_blob_visual != null and is_instance_valid(near_blob_visual):
		return near_blob_visual.get_anchor_world_position()
	if near_blob_anchor != null and is_instance_valid(near_blob_anchor):
		return near_blob_anchor.global_position
	return global_position + Vector2(0.0, -76.0)


func get_far_anchor_world_position() -> Vector2:
	if far_blob_visual != null and is_instance_valid(far_blob_visual):
		return far_blob_visual.get_anchor_world_position()
	if far_blob_anchor != null and is_instance_valid(far_blob_anchor):
		return far_blob_anchor.global_position
	return global_position + Vector2(8.0 * float(facing), -77.0)


func get_chest_center_world_position() -> Vector2:
	var near_pos := get_near_anchor_world_position()
	var far_pos := get_far_anchor_world_position()
	return (near_pos + far_pos) * 0.5 + Vector2(2.0 * float(facing) * blob_size_scale, 8.0 * blob_size_scale)


func get_attack_aim_position() -> Vector2:
	return get_chest_center_world_position()


func _route_3q_strike(
	impact_direction: Vector2,
	strength: float,
	source: Node,
	caption: String
) -> void:
	var dir := impact_direction.normalized()
	var mode := MODE_VERTICAL

	if absf(dir.x) >= absf(dir.y) and absf(dir.x) > 0.35:
		# Horizontal hit: side facing the impact moves immediately; opposite depth layer
		# receives a slightly attenuated & delayed ripple.
		var near_faces_impact := (dir.x * float(facing)) > 0.0
		if near_faces_impact:
			mode = MODE_NEAR_FIRST
			if near_blob_physics != null:
				near_blob_physics.apply_world_impulse(dir, strength)
			if far_blob_physics != null:
				far_blob_physics.apply_world_delayed_impulse(dir, strength, depth_ripple_delay_seconds, side_attenuation)
			if near_blob_visual != null and hit_flash_seconds > 0.0:
				near_blob_visual.trigger_hit_flash(hit_flash_seconds)
			if far_blob_visual != null and hit_flash_seconds > 0.0:
				far_blob_visual.trigger_hit_flash(hit_flash_seconds * 0.65)
		else:
			mode = MODE_FAR_FIRST
			if far_blob_physics != null:
				far_blob_physics.apply_world_impulse(dir, strength)
			if near_blob_physics != null:
				near_blob_physics.apply_world_delayed_impulse(dir, strength, depth_ripple_delay_seconds, side_attenuation)
			if far_blob_visual != null and hit_flash_seconds > 0.0:
				far_blob_visual.trigger_hit_flash(hit_flash_seconds)
			if near_blob_visual != null and hit_flash_seconds > 0.0:
				near_blob_visual.trigger_hit_flash(hit_flash_seconds * 0.65)
	else:
		# Vertical hit: pull along the slight 3/4 chest angle (downward pulls subtly forward-down,
		# upward rebounds subtly back-up) using asymmetric vertical clamps.
		mode = MODE_VERTICAL
		var angle_bias_x := float(facing) * maxf(chest_angle_vertical_bias, 0.0) * signf(dir.y)
		var angled_dir := Vector2(dir.x + angle_bias_x, dir.y).normalized()
		if near_blob_physics != null:
			near_blob_physics.apply_world_impulse(angled_dir, strength)
		if far_blob_physics != null:
			far_blob_physics.apply_world_impulse(angled_dir, strength * 0.94)
		if hit_flash_seconds > 0.0:
			if near_blob_visual != null:
				near_blob_visual.trigger_hit_flash(hit_flash_seconds)
			if far_blob_visual != null:
				far_blob_visual.trigger_hit_flash(hit_flash_seconds * 0.85)

	_last_hit_caption = caption
	_last_hit_caption_timer = 1.8
	blob_struck.emit(dir, strength, source, mode)
	_refresh_debug_label()


func _capture_base_physics() -> void:
	if _base_physics_captured:
		return
	if near_blob_physics != null:
		_base_near_stiffness = near_blob_physics.stiffness
		_base_near_damping = near_blob_physics.damping
		_base_near_sag = near_blob_physics.gravity_sag
		_base_near_max_offset = near_blob_physics.max_offset_px
	if far_blob_physics != null:
		_base_far_stiffness = far_blob_physics.stiffness
		_base_far_damping = far_blob_physics.damping
		_base_far_sag = far_blob_physics.gravity_sag
		_base_far_max_offset = far_blob_physics.max_offset_px
	_base_physics_captured = near_blob_physics != null or far_blob_physics != null


func _sync_pair_tuning() -> void:
	var half_spread := clampf(stiffness_variance_spread * 0.5, 0.0, 0.15)
	if near_blob_physics != null:
		near_blob_physics.side_attenuation = side_attenuation
		near_blob_physics.stiffness_variance = -half_spread
	if far_blob_physics != null:
		far_blob_physics.side_attenuation = side_attenuation
		far_blob_physics.stiffness_variance = half_spread


func _apply_facing_and_layout() -> void:
	var is_flipped := facing < 0
	var sign_x := float(facing)
	var s := blob_size_scale

	if body_sprite != null and is_instance_valid(body_sprite):
		body_sprite.flip_h = is_flipped
		# Row 3 Col 1 3/4 body center sits at cell x=46 within the 100px frame.
		# Mirroring in place maps cell x=46 -> 99-46=53 so facing=-1 never drifts sideways.
		body_sprite.position = Vector2(-53.0 if is_flipped else -46.0, -200.0)

	# Keep both anchors pinned on the 3/4 chest wall (exact cell (46,124) & (54,123) at 1.0x)
	# while scaling horizontal stagger proportionally so NearBlob overlaps FarBlob cleanly from 0.5x to 2.0x.
	var near_x_unsigned := roundf(-1.5 * (s - 1.0))
	var stagger_px := clampf(roundf(8.0 * pow(s, 0.55)), 5.0, 12.0)
	var far_x_unsigned := near_x_unsigned + stagger_px

	if near_blob_anchor != null and is_instance_valid(near_blob_anchor):
		near_blob_anchor.position = Vector2(near_x_unsigned * sign_x, -76.0)
	if far_blob_anchor != null and is_instance_valid(far_blob_anchor):
		far_blob_anchor.position = Vector2(far_x_unsigned * sign_x, -77.0)

	# Keep all 3/4 layers at z_index = 0 (matching all other NPCs, strictly behind Player z_index = 1
	# and in front of background walls/props), using strict scene-tree order so NearBlobAnchor always
	# renders in front of FarBlobAnchor which renders in front of BodySprite.
	if body_visual != null and is_instance_valid(body_visual):
		body_visual.z_index = 0
		if far_blob_anchor != null and near_blob_anchor != null:
			if near_blob_anchor.get_index() < far_blob_anchor.get_index():
				body_visual.move_child(near_blob_anchor, body_visual.get_child_count() - 1)
	if far_blob_visual != null and is_instance_valid(far_blob_visual):
		far_blob_visual.z_index = 0
		far_blob_visual.set_flipped_h(is_flipped)
	if near_blob_visual != null and is_instance_valid(near_blob_visual):
		near_blob_visual.z_index = 0
		near_blob_visual.set_flipped_h(is_flipped)

	if near_blob_physics != null and is_instance_valid(near_blob_physics):
		near_blob_physics.facing_x = sign_x
		if near_blob_anchor != null:
			near_blob_physics.sync_parent_position(near_blob_anchor.global_position)
	if far_blob_physics != null and is_instance_valid(far_blob_physics):
		far_blob_physics.facing_x = sign_x
		if far_blob_anchor != null:
			far_blob_physics.sync_parent_position(far_blob_anchor.global_position)


func _apply_size_scale() -> void:
	_apply_facing_and_layout()
	if near_blob_visual != null and is_instance_valid(near_blob_visual):
		near_blob_visual.size_scale = blob_size_scale
	if far_blob_visual != null and is_instance_valid(far_blob_visual):
		far_blob_visual.size_scale = blob_size_scale

	if _base_physics_captured:
		var s := blob_size_scale
		var sag_factor := pow(s, 0.65) if scale_physics_with_size else 1.0
		var travel_factor := pow(s, 0.50) if scale_physics_with_size else 1.0
		var stiffness_factor := (1.0 / pow(s, 0.35)) if scale_physics_with_size else 1.0
		var damping_factor := (1.0 / pow(s, 0.25)) if scale_physics_with_size else 1.0

		if near_blob_physics != null and is_instance_valid(near_blob_physics):
			near_blob_physics.stiffness = _base_near_stiffness * stiffness_factor
			near_blob_physics.damping = _base_near_damping * damping_factor
			near_blob_physics.gravity_sag = _base_near_sag * sag_factor
			near_blob_physics.max_offset_px = _base_near_max_offset * travel_factor
			if near_blob_physics.is_at_rest():
				near_blob_physics.reset_to_rest()
		if far_blob_physics != null and is_instance_valid(far_blob_physics):
			far_blob_physics.stiffness = _base_far_stiffness * stiffness_factor
			far_blob_physics.damping = _base_far_damping * damping_factor
			far_blob_physics.gravity_sag = _base_far_sag * sag_factor
			far_blob_physics.max_offset_px = _base_far_max_offset * travel_factor
			if far_blob_physics.is_at_rest():
				far_blob_physics.reset_to_rest()


func _resolve_impact_direction(
	damage_source_position: Vector2,
	damage_source: Node,
	hit_tags: Array[StringName]
) -> Vector2:
	var center_pos := get_chest_center_world_position()
	var player_source := damage_source as Player
	if (
		player_source != null
		and is_instance_valid(player_source)
		and damage_source_position.distance_to(player_source.global_position) < 6.0
	):
		var strike_y := player_source.global_position.y - 38.0
		var hitbox := player_source.get_node_or_null("AttackHitbox") as PlayerAttackHitbox
		if hitbox != null:
			for child in hitbox.get_children():
				var col := child as CollisionShape2D
				if col != null and not col.disabled:
					strike_y = col.global_position.y
					break

		var dx := center_pos.x - player_source.global_position.x
		var dy := center_pos.y - strike_y
		var same_ground_level := absf(player_source.global_position.y - global_position.y) < 20.0

		if hit_tags.has(&"overhead") or player_source.global_position.y < global_position.y - 20.0:
			dy = maxf(dy, 28.0)
		elif hit_tags.has(&"crouch") or hit_tags.has(&"low"):
			dy = minf(dy, -24.0)
		elif (same_ground_level or absf(dy) < 10.0) and absf(dx) >= 8.0:
			dy = 0.0

		var vec := Vector2(dx, dy)
		if vec.length_squared() > 0.01:
			return vec.normalized()

		var fallback_x := -1.0 if player_source.sprite_2d != null and player_source.sprite_2d.flip_h else 1.0
		return Vector2(fallback_x, 0.0)

	var delta := center_pos - damage_source_position
	if delta.length_squared() > 0.001:
		return delta.normalized()
	return Vector2(float(facing), 0.0)


func _on_body_bump_entered(body: Node2D) -> void:
	if not bump_on_player_contact or _bump_cooldown > 0.0 or _is_gameplay_locked():
		return
	if body == null or not is_instance_valid(body) or not body.is_in_group(&"player"):
		return
	var char_body := body as CharacterBody2D
	if char_body == null:
		return
	var speed := char_body.velocity.length()
	if speed < bump_min_player_speed:
		return

	_bump_cooldown = maxf(bump_cooldown_seconds, 0.05)
	var dir := char_body.velocity.normalized()
	var strength := clampf(speed * bump_velocity_to_impulse, min_hit_impulse * 0.65, max_hit_impulse * 0.75)
	_route_3q_strike(dir, strength, char_body, "BUMP (%+.1f,%+.1f)" % [dir.x, dir.y])


func _can_use_debug_triggers() -> bool:
	if not debug_triggers_enabled or _is_gameplay_locked():
		return false
	if CleanModeSystem.is_clean_active(self):
		return false
	return is_visible_in_tree()


func _is_player_within_debug_key_range() -> bool:
	if not is_inside_tree():
		return false
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player == null or not is_instance_valid(player):
		return true
	return player.global_position.distance_to(global_position) <= maxf(debug_key_range_px, 16.0)


func _is_gameplay_locked() -> bool:
	if not is_inside_tree():
		return false
	var flow := get_node_or_null("/root/GameplayFlow")
	return get_tree().paused or (flow != null and flow.is_world_progression_locked())


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_refresh_debug_label()


func _refresh_debug_label() -> void:
	if debug_label == null:
		return
	var should_show := debug_label_visible and not CleanModeSystem.is_clean_active(self)
	debug_label.visible = should_show
	if not should_show:
		return
	var noff := near_blob_physics.get_render_offset_px() if near_blob_physics != null else Vector2.ZERO
	var foff := far_blob_physics.get_render_offset_px() if far_blob_physics != null else Vector2.ZERO
	debug_label.text = "3/4\n%s N[%+.0f,%+.0f] F[%+.0f,%+.0f]" % [
		_last_hit_caption, noff.x, noff.y, foff.x, foff.y
	]
