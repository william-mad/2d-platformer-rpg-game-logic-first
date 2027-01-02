class_name BlobTestNPCFront
extends StaticBody2D

## Front-facing static test NPC with paired left/right anchored pixel-art soft-body
## attachments driven by two independent AnchoredBlobPhysics instances.
##
## Reuses the exact same logic-first physics component and pixel-snapped shader as
## BlobTestNPC, adding lateral cross-ripple attenuation, organic stiffness desync,
## vertical-squash outward splay, and symmetric front/center depth compression.

signal blob_struck(direction: Vector2, strength: float, source: Node, mode: StringName)

const MODE_LATERAL_LEFT: StringName = &"lateral_from_left"
const MODE_LATERAL_RIGHT: StringName = &"lateral_from_right"
const MODE_VERTICAL: StringName = &"vertical"
const MODE_CENTER_POKE: StringName = &"center_poke"

const CYCLE_MODES: Array[Dictionary] = [
	{"dir": Vector2.RIGHT, "center": false, "label": "RIGHT (from left)"},
	{"dir": Vector2.LEFT, "center": false, "label": "LEFT (from right)"},
	{"dir": Vector2.DOWN, "center": false, "label": "DOWN (splay out)"},
	{"dir": Vector2.UP, "center": false, "label": "UP (pull in)"},
	{"dir": Vector2.ZERO, "center": true, "label": "CENTER (depth squish)"},
]

@export_group("Size Scale")
## Uniform pixel-snapped visual size scale for both paired front masses (0.5x to 2.0x).
@export_range(0.5, 2.0, 0.05, "suffix:x") var blob_size_scale: float = 1.0:
	set(value):
		blob_size_scale = clampf(value, 0.5, 2.0)
		_apply_size_scale()
## Master squishiness scale (higher = stretches/deforms more on impacts and pulls; lower = firmer).
@export_range(0.25, 2.5, 0.05, "suffix:x") var blob_squishiness: float = 1.0:
	set(value):
		blob_squishiness = clampf(value, 0.25, 2.5)
		_apply_squishiness()
## Subtly scales resting gravity sag and max bounce travel with sqrt(blob_size_scale).
@export var scale_physics_with_size: bool = true:
	set(value):
		scale_physics_with_size = value
		_apply_size_scale()
## Shows a compact bottom-left in-game HSlider overlay to adjust blob size & squishiness live (hidden in Clean Mode).
@export var show_size_slider_ui: bool = true:
	set(value):
		show_size_slider_ui = value
		_refresh_size_slider_visibility()

@export_group("Pull / Drag")
## Minimum pointer drag distance (world px) before a click switches into interactive Pull mode.
@export_range(1.0, 16.0, 0.5, "suffix:px") var pull_drag_threshold_px: float = 4.0
## Converts mouse drag delta (world px) into local elastic pull distance.
@export_range(0.15, 1.5, 0.05) var pull_drag_sensitivity: float = 0.55
## Optional sympathetic pull ratio on the opposite lobe (0.0 = strictly independent per-lobe pull).
@export_range(0.0, 0.75, 0.05) var partner_pull_coupling: float = 0.0

@export_group("Paired Coupling")
## Delay (seconds) before an attenuated lateral ripple hits the opposite side.
@export_range(0.0, 0.25, 0.005, "suffix:s") var cross_ripple_delay_seconds: float = 0.035
## Strength multiplier applied to the opposite side on a lateral hit.
@export_range(0.1, 1.0, 0.02) var side_attenuation: float = 0.72:
	set(value):
		side_attenuation = value
		_sync_pair_tuning()
## Total stiffness spread across the pair (left gets -spread/2, right gets +spread/2).
@export_range(0.0, 0.2, 0.01) var stiffness_variance_spread: float = 0.08:
	set(value):
		stiffness_variance_spread = value
		_sync_pair_tuning()
## Subtle outward lateral impulse ratio added on downward hits to enhance front splay.
@export_range(0.0, 0.6, 0.02) var downward_splay_impulse_ratio: float = 0.26
## Click radius around the chest midpoint that triggers symmetric center depth compression.
@export_range(4.0, 32.0, 1.0, "suffix:px") var center_poke_radius_px: float = 14.0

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
@export_range(16.0, 240.0, 2.0, "suffix:px") var debug_click_radius_px: float = 26.0
@export_range(64.0, 800.0, 8.0, "suffix:px") var debug_key_range_px: float = 280.0
@export_range(10.0, 300.0, 2.0) var debug_impulse_strength: float = 58.0
@export_range(1.0, 4.0, 0.1) var debug_heavy_multiplier: float = 1.8
@export var debug_label_visible: bool = true

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var body_sprite: Sprite2D = get_node_or_null("BodyVisual/BodySprite") as Sprite2D
@onready var left_blob_anchor: Marker2D = get_node_or_null("BodyVisual/LeftBlobAnchor") as Marker2D
@onready var right_blob_anchor: Marker2D = get_node_or_null("BodyVisual/RightBlobAnchor") as Marker2D
@onready var left_blob_physics: AnchoredBlobPhysics = get_node_or_null("BodyVisual/LeftBlobAnchor/LeftBlobPhysics") as AnchoredBlobPhysics
@onready var right_blob_physics: AnchoredBlobPhysics = get_node_or_null("BodyVisual/RightBlobAnchor/RightBlobPhysics") as AnchoredBlobPhysics
@onready var left_blob_visual: AnchoredBlobVisual = get_node_or_null("BodyVisual/LeftBlobAnchor/LeftBlobVisual") as AnchoredBlobVisual
@onready var right_blob_visual: AnchoredBlobVisual = get_node_or_null("BodyVisual/RightBlobAnchor/RightBlobVisual") as AnchoredBlobVisual
@onready var damage_area: Area2D = get_node_or_null("Damage_Area") as Area2D
@onready var body_bump_area: Area2D = get_node_or_null("BodyBumpArea") as Area2D
@onready var debug_label: Label = get_node_or_null("DebugLabel") as Label

var _last_damage_tags: Array[StringName] = []
var _cycle_index: int = 0
var _bump_cooldown: float = 0.0
var _last_hit_caption: String = "J/L/K/U/O"
var _last_hit_caption_timer: float = 0.0
var _base_left_stiffness: float = 320.0
var _base_right_stiffness: float = 320.0
var _base_left_damping: float = 12.5
var _base_right_damping: float = 12.5
var _base_left_sag: Vector2 = Vector2(0.0, 0.7)
var _base_right_sag: Vector2 = Vector2(0.0, 0.7)
var _base_left_max_offset: float = 2.0
var _base_right_max_offset: float = 2.0
var _base_physics_captured: bool = false
var _slider_layer: CanvasLayer
var _all_slider: HSlider
var _all_slider_value_label: Label
var _front_slider: HSlider
var _front_slider_value_label: Label
var _three_quarter_slider: HSlider
var _three_quarter_slider_value_label: Label
var _side_slider: HSlider
var _side_slider_value_label: Label
var _squish_slider: HSlider
var _squish_slider_value_label: Label
var _walk_preview_button: Button
var _syncing_slider_ui: bool = false
var _pointer_down: bool = false
var _pointer_button: int = MOUSE_BUTTON_LEFT
var _pointer_press_world: Vector2 = Vector2.ZERO
var _is_dragging_pull: bool = false
var _grabbed_side: int = 0 # -1 = left, +1 = right, 0 = both (center)


func _ready() -> void:
	add_to_group(&"attack_target")
	if body_sprite != null:
		body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if left_blob_visual != null and left_blob_physics != null:
		left_blob_visual.set_physics_component(left_blob_physics)
	if right_blob_visual != null and right_blob_physics != null:
		right_blob_visual.set_physics_component(right_blob_physics)
	_sync_pair_tuning()
	_capture_base_physics()
	_apply_size_scale()
	_apply_squishiness()
	if body_bump_area != null and not body_bump_area.body_entered.is_connected(_on_body_bump_entered):
		body_bump_area.body_entered.connect(_on_body_bump_entered)
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_build_size_slider_ui()
	_refresh_size_slider_visibility()
	_refresh_debug_label()


func _exit_tree() -> void:
	_cancel_active_pull()
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)
	if _slider_layer != null and is_instance_valid(_slider_layer):
		_slider_layer.queue_free()
		_slider_layer = null


func _process(delta: float) -> void:
	if _bump_cooldown > 0.0:
		_bump_cooldown = maxf(_bump_cooldown - maxf(delta, 0.0), 0.0)
	if _last_hit_caption_timer > 0.0:
		_last_hit_caption_timer = maxf(_last_hit_caption_timer - maxf(delta, 0.0), 0.0)
		if _last_hit_caption_timer <= 0.0:
			_last_hit_caption = "J/L/K/U/O"
	_sync_partner_offsets_to_visuals()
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
			var chest_center := get_chest_center_world_position()
			var hit_radius := maxf(debug_click_radius_px, 18.0 * blob_size_scale)
			if click_world.distance_to(chest_center) <= hit_radius:
				_pointer_down = true
				_pointer_button = mouse_event.button_index
				_pointer_press_world = click_world
				_is_dragging_pull = false
				# Strictly independent per-lobe selection: left half grabs Left lobe, right half grabs Right lobe.
				_grabbed_side = -1 if click_world.x < chest_center.x else 1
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
				# Quick click & release without drag = PUSH (center squish or directional push).
				var chest_center := get_chest_center_world_position()
				var dist := release_world.distance_to(chest_center)
				var mult := debug_heavy_multiplier if btn == MOUSE_BUTTON_RIGHT else 1.0
				if dist <= maxf(center_poke_radius_px, 4.0):
					trigger_center_poke(mult, "PUSH CENTER")
				else:
					var dir := (chest_center - release_world).normalized()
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
				begin_blob_pull(_grabbed_side, drag_delta * pull_drag_sensitivity)
			else:
				update_blob_pull(drag_delta * pull_drag_sensitivity)
			get_viewport().set_input_as_handled()
			return

	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if not _is_player_within_debug_key_range():
		return

	# Share unused directional hotkeys cleanly with sibling side-facing BlobTestNPC
	# so both perspectives can be compared simultaneously on one keypress.
	match key_event.physical_keycode:
		KEY_J:
			trigger_debug_impulse(Vector2.RIGHT)
		KEY_L:
			trigger_debug_impulse(Vector2.LEFT)
		KEY_K:
			trigger_debug_impulse(Vector2.DOWN)
		KEY_U:
			trigger_debug_impulse(Vector2.UP)
		KEY_O:
			trigger_center_poke(1.0)
		KEY_H:
			var entry: Dictionary = CYCLE_MODES[_cycle_index % CYCLE_MODES.size()]
			_cycle_index = (_cycle_index + 1) % CYCLE_MODES.size()
			if bool(entry.get("center", false)):
				trigger_center_poke(1.0, String(entry.get("label", "CENTER")))
			else:
				trigger_debug_impulse(entry.get("dir", Vector2.RIGHT) as Vector2, 1.0, String(entry.get("label", "")))


func set_last_damage_tags(tags: Array[StringName]) -> void:
	_last_damage_tags = tags.duplicate()


## Standard combat entry point called by Damage_Area, PlayerAttackHitbox, and player spells.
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

	var strength := clampf(
		base_hit_impulse
		+ maxf(amount, 0.0) * damage_impulse_scale
		+ maxf(knockout_damage, 0.0) * knockout_impulse_scale,
		min_hit_impulse,
		max_hit_impulse
	)

	var chest_center := get_chest_center_world_position()
	if damage_source == null and damage_source_position.distance_to(chest_center) <= maxf(center_poke_radius_px * 0.5, 4.0):
		_apply_center_compression(strength / maxf(debug_impulse_strength, 1.0), damage_source, "HIT CENTER")
		return

	var impact_dir := _resolve_impact_direction(damage_source_position, damage_source, hit_tags)
	_route_directional_strike(impact_dir, strength, damage_source, "HIT (%+.1f,%+.1f)" % [impact_dir.x, impact_dir.y])


## Fires a directional test impulse routed through the front-facing paired rules.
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
	_route_directional_strike(dir, strength, self, caption)


## Fires a symmetric front/center depth compression on both masses.
func trigger_center_poke(
	strength_multiplier: float = 1.0,
	caption_override: String = ""
) -> void:
	var caption := caption_override if not caption_override.is_empty() else "CENTER SQUISH"
	_apply_center_compression(maxf(strength_multiplier, 0.1), self, caption)


## Routes a world-space vertical or 2D parent torso acceleration into both springs.
func step_pair_with_torso_acceleration(delta: float, world_acceleration: Vector2) -> void:
	if left_blob_physics != null and is_instance_valid(left_blob_physics):
		left_blob_physics.step(delta, world_acceleration)
	if right_blob_physics != null and is_instance_valid(right_blob_physics):
		right_blob_physics.step(delta, world_acceleration)
	_sync_partner_offsets_to_visuals()
	if left_blob_visual != null and is_instance_valid(left_blob_visual):
		left_blob_visual.sync_from_physics()
	if right_blob_visual != null and is_instance_valid(right_blob_visual):
		right_blob_visual.sync_from_physics()


func _sync_partner_offsets_to_visuals() -> void:
	var loff := left_blob_physics.get_effective_offset_px() if left_blob_physics != null and is_instance_valid(left_blob_physics) else Vector2.ZERO
	var roff := right_blob_physics.get_effective_offset_px() if right_blob_physics != null and is_instance_valid(right_blob_physics) else Vector2.ZERO
	if left_blob_visual != null and is_instance_valid(left_blob_visual):
		left_blob_visual.set_partner_offset_px(roff)
	if right_blob_visual != null and is_instance_valid(right_blob_visual):
		right_blob_visual.set_partner_offset_px(loff)


func get_left_anchor_world_position() -> Vector2:
	if left_blob_visual != null and is_instance_valid(left_blob_visual):
		return left_blob_visual.get_anchor_world_position()
	if left_blob_anchor != null and is_instance_valid(left_blob_anchor):
		return left_blob_anchor.global_position
	return global_position + Vector2(0.0, -76.0)


func get_right_anchor_world_position() -> Vector2:
	if right_blob_visual != null and is_instance_valid(right_blob_visual):
		return right_blob_visual.get_anchor_world_position()
	if right_blob_anchor != null and is_instance_valid(right_blob_anchor):
		return right_blob_anchor.global_position
	return global_position + Vector2(0.0, -76.0)


func get_chest_center_world_position() -> Vector2:
	return (get_left_anchor_world_position() + get_right_anchor_world_position()) * 0.5 + Vector2(0.0, 8.0 * blob_size_scale)


func get_attack_aim_position() -> Vector2:
	return get_chest_center_world_position()


func set_blob_size_scale(scale_value: float) -> void:
	blob_size_scale = scale_value


func set_blob_squishiness(squish_value: float) -> void:
	blob_squishiness = squish_value


func begin_blob_pull(side: int, world_drag_delta: Vector2 = Vector2.ZERO) -> void:
	_grabbed_side = clampi(side, -1, 1)
	var couple := clampf(partner_pull_coupling, 0.0, 0.75)
	if left_blob_physics != null and is_instance_valid(left_blob_physics):
		if _grabbed_side <= 0:
			left_blob_physics.begin_world_pull(world_drag_delta)
		elif couple > 0.001:
			left_blob_physics.begin_world_pull(world_drag_delta * couple)
	if right_blob_physics != null and is_instance_valid(right_blob_physics):
		if _grabbed_side >= 0:
			right_blob_physics.begin_world_pull(world_drag_delta)
		elif couple > 0.001:
			right_blob_physics.begin_world_pull(world_drag_delta * couple)
	_sync_partner_offsets_to_visuals()
	var side_tag := "L" if _grabbed_side < 0 else ("R" if _grabbed_side > 0 else "LR")
	_last_hit_caption = "PULL %s (%+.0f,%+.0f)" % [side_tag, world_drag_delta.x, world_drag_delta.y]
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func update_blob_pull(world_drag_delta: Vector2) -> void:
	var couple := clampf(partner_pull_coupling, 0.0, 0.75)
	if left_blob_physics != null and is_instance_valid(left_blob_physics):
		if _grabbed_side <= 0:
			left_blob_physics.update_world_pull(world_drag_delta)
		elif couple > 0.001:
			left_blob_physics.update_world_pull(world_drag_delta * couple)
	if right_blob_physics != null and is_instance_valid(right_blob_physics):
		if _grabbed_side >= 0:
			right_blob_physics.update_world_pull(world_drag_delta)
		elif couple > 0.001:
			right_blob_physics.update_world_pull(world_drag_delta * couple)
	_sync_partner_offsets_to_visuals()
	var side_tag := "L" if _grabbed_side < 0 else ("R" if _grabbed_side > 0 else "LR")
	_last_hit_caption = "PULL %s (%+.0f,%+.0f)" % [side_tag, world_drag_delta.x, world_drag_delta.y]
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func release_blob_pull(snap_multiplier: float = 1.0) -> void:
	if left_blob_physics != null and is_instance_valid(left_blob_physics) and left_blob_physics.is_grabbed:
		left_blob_physics.release_pull(snap_multiplier)
	if right_blob_physics != null and is_instance_valid(right_blob_physics) and right_blob_physics.is_grabbed:
		right_blob_physics.release_pull(snap_multiplier)
	_sync_partner_offsets_to_visuals()
	_last_hit_caption = "RELEASE SNAP"
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func _cancel_active_pull() -> void:
	_pointer_down = false
	_is_dragging_pull = false
	if left_blob_physics != null and is_instance_valid(left_blob_physics) and left_blob_physics.is_grabbed:
		left_blob_physics.cancel_pull()
	if right_blob_physics != null and is_instance_valid(right_blob_physics) and right_blob_physics.is_grabbed:
		right_blob_physics.cancel_pull()


func _apply_squishiness() -> void:
	if left_blob_physics != null and is_instance_valid(left_blob_physics):
		left_blob_physics.squishiness = blob_squishiness
	if right_blob_physics != null and is_instance_valid(right_blob_physics):
		right_blob_physics.squishiness = blob_squishiness
	if _squish_slider != null and is_instance_valid(_squish_slider) and not _syncing_slider_ui:
		_syncing_slider_ui = true
		_squish_slider.value = blob_squishiness
		_syncing_slider_ui = false
	if _squish_slider_value_label != null and is_instance_valid(_squish_slider_value_label):
		_squish_slider_value_label.text = "%.2fx" % blob_squishiness


func get_all_size_slider() -> HSlider:
	return _all_slider


func get_front_size_slider() -> HSlider:
	return _front_slider


func get_three_quarter_size_slider() -> HSlider:
	return _three_quarter_slider


func get_side_size_slider() -> HSlider:
	return _side_slider


func get_squishiness_slider() -> HSlider:
	return _squish_slider


func get_walk_preview_button() -> Button:
	return _walk_preview_button


func _capture_base_physics() -> void:
	if _base_physics_captured:
		return
	if left_blob_physics != null:
		_base_left_stiffness = left_blob_physics.stiffness
		_base_left_damping = left_blob_physics.damping
		_base_left_sag = left_blob_physics.gravity_sag
		_base_left_max_offset = left_blob_physics.max_offset_px
	if right_blob_physics != null:
		_base_right_stiffness = right_blob_physics.stiffness
		_base_right_damping = right_blob_physics.damping
		_base_right_sag = right_blob_physics.gravity_sag
		_base_right_max_offset = right_blob_physics.max_offset_px
	_base_physics_captured = left_blob_physics != null or right_blob_physics != null


func _apply_size_scale() -> void:
	if left_blob_visual != null and is_instance_valid(left_blob_visual):
		left_blob_visual.size_scale = blob_size_scale
	if right_blob_visual != null and is_instance_valid(right_blob_visual):
		right_blob_visual.size_scale = blob_size_scale
	if _base_physics_captured:
		var s := blob_size_scale
		var sag_factor := pow(s, 0.65) if scale_physics_with_size else 1.0
		var travel_factor := pow(s, 0.50) if scale_physics_with_size else 1.0
		var stiffness_factor := (1.0 / pow(s, 0.35)) if scale_physics_with_size else 1.0
		var damping_factor := (1.0 / pow(s, 0.25)) if scale_physics_with_size else 1.0
		if left_blob_physics != null and is_instance_valid(left_blob_physics):
			left_blob_physics.stiffness = _base_left_stiffness * stiffness_factor
			left_blob_physics.damping = _base_left_damping * damping_factor
			left_blob_physics.gravity_sag = _base_left_sag * sag_factor
			left_blob_physics.max_offset_px = _base_left_max_offset * travel_factor
			if left_blob_physics.is_at_rest():
				left_blob_physics.reset_to_rest()
		if right_blob_physics != null and is_instance_valid(right_blob_physics):
			right_blob_physics.stiffness = _base_right_stiffness * stiffness_factor
			right_blob_physics.damping = _base_right_damping * damping_factor
			right_blob_physics.gravity_sag = _base_right_sag * sag_factor
			right_blob_physics.max_offset_px = _base_right_max_offset * travel_factor
			if right_blob_physics.is_at_rest():
				right_blob_physics.reset_to_rest()
	if _front_slider != null and is_instance_valid(_front_slider) and not _syncing_slider_ui:
		_syncing_slider_ui = true
		_front_slider.value = blob_size_scale
		_syncing_slider_ui = false
	if _front_slider_value_label != null and is_instance_valid(_front_slider_value_label):
		_front_slider_value_label.text = "%.2fx" % blob_size_scale


func _build_size_slider_ui() -> void:
	if not show_size_slider_ui or _slider_layer != null:
		return

	_slider_layer = CanvasLayer.new()
	_slider_layer.name = "BlobSizeSliderHud"
	_slider_layer.layer = 25
	add_child(_slider_layer)

	var panel := PanelContainer.new()
	panel.name = "BlobSizePanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 12.0
	panel.offset_right = 282.0
	panel.offset_top = -164.0
	panel.offset_bottom = -12.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.14, 0.84)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.68, 0.56, 0.44, 0.78)
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	panel.add_theme_stylebox_override("panel", style)
	_slider_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	panel.add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 6)
	vbox.add_child(header_row)

	var title := Label.new()
	title.text = "Blob Controls"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.82, 1.0))
	header_row.add_child(title)

	var sibling_sides := _find_sibling_side_npcs()
	var sibling_side: BlobTestNPC = sibling_sides[0] if not sibling_sides.is_empty() else null
	_walk_preview_button = Button.new()
	_walk_preview_button.name = "WalkPreviewButton"
	_walk_preview_button.focus_mode = Control.FOCUS_NONE
	_walk_preview_button.custom_minimum_size = Vector2(62.0, 18.0)
	_walk_preview_button.add_theme_font_size_override("font_size", 9)
	_walk_preview_button.add_theme_color_override("font_color", Color(0.14, 0.17, 0.18, 1.0))
	_walk_preview_button.pressed.connect(_on_walk_preview_pressed)
	header_row.add_child(_walk_preview_button)
	for s_npc: BlobTestNPC in sibling_sides:
		if not s_npc.walk_preview_changed.is_connected(_on_sibling_walk_preview_changed):
			s_npc.walk_preview_changed.connect(_on_sibling_walk_preview_changed)
	_refresh_walk_preview_button(sibling_side.preview_walk_cycle if sibling_side != null else false)

	var flip_btn := Button.new()
	flip_btn.name = "FlipThreeQuarterButton"
	flip_btn.text = "Flip 3/4"
	flip_btn.focus_mode = Control.FOCUS_NONE
	flip_btn.custom_minimum_size = Vector2(54.0, 18.0)
	flip_btn.add_theme_font_size_override("font_size", 9)
	flip_btn.add_theme_color_override("font_color", Color(0.14, 0.17, 0.18, 1.0))
	flip_btn.pressed.connect(_on_flip_three_quarter_pressed)
	header_row.add_child(flip_btn)

	var label_color := Color(0.96, 0.92, 0.84, 1.0)
	var value_color := Color(1.0, 0.86, 0.62, 1.0)

	# All (master) size slider row
	var all_parts := _add_slider_row(vbox, "All", "AllSizeSlider", 0.5, 2.0, blob_size_scale, label_color, value_color)
	_all_slider = all_parts["slider"] as HSlider
	_all_slider_value_label = all_parts["value_label"] as Label
	_all_slider.value_changed.connect(_on_all_slider_changed)

	# Front size slider row
	var front_parts := _add_slider_row(vbox, "Front", "FrontSizeSlider", 0.5, 2.0, blob_size_scale, label_color, value_color)
	_front_slider = front_parts["slider"] as HSlider
	_front_slider_value_label = front_parts["value_label"] as Label
	_front_slider.value_changed.connect(_on_front_slider_changed)

	# 3/4 size slider row
	var sibling_3q := _find_sibling_three_quarter_npc()
	var initial_3q_scale := sibling_3q.blob_size_scale if sibling_3q != null else blob_size_scale
	var tq_parts := _add_slider_row(vbox, "3/4", "ThreeQuarterSizeSlider", 0.5, 2.0, initial_3q_scale, label_color, value_color)
	_three_quarter_slider = tq_parts["slider"] as HSlider
	_three_quarter_slider_value_label = tq_parts["value_label"] as Label
	_three_quarter_slider.value_changed.connect(_on_three_quarter_slider_changed)

	# Side size slider row
	var initial_side_scale := sibling_side.blob_size_scale if sibling_side != null else 1.0
	var side_parts := _add_slider_row(vbox, "Side", "SideSizeSlider", 0.5, 2.0, initial_side_scale, label_color, value_color)
	_side_slider = side_parts["slider"] as HSlider
	_side_slider_value_label = side_parts["value_label"] as Label
	_side_slider.value_changed.connect(_on_side_slider_changed)

	# Master Squishiness slider row (syncs Side, Front, and 3/4)
	var squish_parts := _add_slider_row(vbox, "Squish", "SquishinessSlider", 0.25, 2.5, blob_squishiness, Color(0.92, 0.88, 1.0, 1.0), Color(0.84, 0.94, 1.0, 1.0))
	_squish_slider = squish_parts["slider"] as HSlider
	_squish_slider_value_label = squish_parts["value_label"] as Label
	_squish_slider.value_changed.connect(_on_squish_slider_changed)

	var hint := Label.new()
	hint.text = "Drag blob = Pull | Click / Hit / Walk = Push"
	hint.add_theme_font_size_override("font_size", 9)
	hint.add_theme_color_override("font_color", Color(0.76, 0.74, 0.70, 0.92))
	vbox.add_child(hint)


func _add_slider_row(
	parent_box: VBoxContainer,
	row_label_text: String,
	slider_name: String,
	min_val: float,
	max_val: float,
	initial_val: float,
	label_color: Color,
	value_color: Color
) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent_box.add_child(row)

	var lbl := Label.new()
	lbl.text = row_label_text
	lbl.custom_minimum_size = Vector2(40.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", label_color)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.name = slider_name
	slider.min_value = min_val
	slider.max_value = max_val
	slider.step = 0.05
	slider.value = initial_val
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.text = "%.2fx" % initial_val
	val_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 10)
	val_lbl.add_theme_color_override("font_color", value_color)
	row.add_child(val_lbl)

	return {"slider": slider, "value_label": val_lbl}


func _on_all_slider_changed(value: float) -> void:
	if _syncing_slider_ui:
		return
	_syncing_slider_ui = true
	if _all_slider_value_label != null and is_instance_valid(_all_slider_value_label):
		_all_slider_value_label.text = "%.2fx" % value
	blob_size_scale = value
	if _front_slider != null and is_instance_valid(_front_slider):
		_front_slider.value = value
	if _three_quarter_slider != null and is_instance_valid(_three_quarter_slider):
		_three_quarter_slider.value = value
	if _three_quarter_slider_value_label != null and is_instance_valid(_three_quarter_slider_value_label):
		_three_quarter_slider_value_label.text = "%.2fx" % value
	var sibling_3q := _find_sibling_three_quarter_npc()
	if sibling_3q != null:
		sibling_3q.set_blob_size_scale(value)
	var clamped_side := clampf(value, 0.5, 2.0)
	if _side_slider != null and is_instance_valid(_side_slider):
		_side_slider.value = clamped_side
	if _side_slider_value_label != null and is_instance_valid(_side_slider_value_label):
		_side_slider_value_label.text = "%.2fx" % clamped_side
	for s_npc: BlobTestNPC in _find_sibling_side_npcs():
		s_npc.set_blob_size_scale(clamped_side)
	_syncing_slider_ui = false


func _on_front_slider_changed(value: float) -> void:
	if _syncing_slider_ui:
		return
	_syncing_slider_ui = true
	blob_size_scale = value
	_syncing_slider_ui = false


func _on_three_quarter_slider_changed(value: float) -> void:
	if _three_quarter_slider_value_label != null and is_instance_valid(_three_quarter_slider_value_label):
		_three_quarter_slider_value_label.text = "%.2fx" % value
	if _syncing_slider_ui:
		return
	var sibling_3q := _find_sibling_three_quarter_npc()
	if sibling_3q != null:
		sibling_3q.set_blob_size_scale(value)


func _on_side_slider_changed(value: float) -> void:
	if _side_slider_value_label != null and is_instance_valid(_side_slider_value_label):
		_side_slider_value_label.text = "%.2fx" % value
	if _syncing_slider_ui:
		return
	for s_npc: BlobTestNPC in _find_sibling_side_npcs():
		s_npc.set_blob_size_scale(value)


func _on_squish_slider_changed(value: float) -> void:
	if _squish_slider_value_label != null and is_instance_valid(_squish_slider_value_label):
		_squish_slider_value_label.text = "%.2fx" % value
	if _syncing_slider_ui:
		return
	_syncing_slider_ui = true
	blob_squishiness = value
	for s_npc: BlobTestNPC in _find_sibling_side_npcs():
		s_npc.set_blob_squishiness(value)
	var sibling_3q := _find_sibling_three_quarter_npc()
	if sibling_3q != null:
		sibling_3q.set_blob_squishiness(value)
	_syncing_slider_ui = false


func _on_flip_three_quarter_pressed() -> void:
	var sibling_3q := _find_sibling_three_quarter_npc()
	if sibling_3q != null:
		sibling_3q.toggle_facing()


func _on_walk_preview_pressed() -> void:
	var sibling_sides := _find_sibling_side_npcs()
	if sibling_sides.is_empty():
		return
	var target_enabled := not sibling_sides[0].preview_walk_cycle
	for s_npc: BlobTestNPC in sibling_sides:
		if not s_npc.walk_preview_changed.is_connected(_on_sibling_walk_preview_changed):
			s_npc.walk_preview_changed.connect(_on_sibling_walk_preview_changed)
		s_npc.set_preview_walk_cycle(target_enabled)
	_refresh_walk_preview_button(target_enabled)


func _on_sibling_walk_preview_changed(enabled: bool) -> void:
	_refresh_walk_preview_button(enabled)


func _refresh_walk_preview_button(enabled: bool) -> void:
	if _walk_preview_button == null or not is_instance_valid(_walk_preview_button):
		return
	_walk_preview_button.text = "Walk: ON" if enabled else "Walk: OFF"


func _find_sibling_side_npcs() -> Array[BlobTestNPC]:
	var found: Array[BlobTestNPC] = []
	var parent := get_parent()
	if parent == null:
		return found
	for child in parent.get_children():
		if child is BlobTestNPC:
			found.append(child as BlobTestNPC)
	return found


func _find_sibling_side_npc() -> BlobTestNPC:
	var all_sides := _find_sibling_side_npcs()
	return all_sides[0] if not all_sides.is_empty() else null


func _find_sibling_three_quarter_npc() -> BlobTestNPCThreeQuarter:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is BlobTestNPCThreeQuarter:
			return child as BlobTestNPCThreeQuarter
	return null


func _refresh_size_slider_visibility() -> void:
	if _slider_layer == null or not is_instance_valid(_slider_layer):
		return
	_slider_layer.visible = show_size_slider_ui and not CleanModeSystem.is_clean_active(self)


func _route_directional_strike(
	impact_direction: Vector2,
	strength: float,
	source: Node,
	caption: String
) -> void:
	var dir := impact_direction.normalized()
	var mode := MODE_VERTICAL

	if absf(dir.x) >= absf(dir.y) and absf(dir.x) > 0.35:
		# Lateral strike: full immediate impulse to struck side, attenuated + delayed ripple to opposite side.
		if dir.x > 0.0:
			mode = MODE_LATERAL_LEFT
			if left_blob_physics != null:
				left_blob_physics.apply_world_impulse(dir, strength)
			if right_blob_physics != null:
				right_blob_physics.apply_delayed_impulse(dir, strength, cross_ripple_delay_seconds, side_attenuation)
			if left_blob_visual != null and hit_flash_seconds > 0.0:
				left_blob_visual.trigger_hit_flash(hit_flash_seconds)
			if right_blob_visual != null and hit_flash_seconds > 0.0:
				right_blob_visual.trigger_hit_flash(hit_flash_seconds * 0.65)
		else:
			mode = MODE_LATERAL_RIGHT
			if right_blob_physics != null:
				right_blob_physics.apply_world_impulse(dir, strength)
			if left_blob_physics != null:
				left_blob_physics.apply_delayed_impulse(dir, strength, cross_ripple_delay_seconds, side_attenuation)
			if right_blob_visual != null and hit_flash_seconds > 0.0:
				right_blob_visual.trigger_hit_flash(hit_flash_seconds)
			if left_blob_visual != null and hit_flash_seconds > 0.0:
				left_blob_visual.trigger_hit_flash(hit_flash_seconds * 0.65)
	else:
		# Vertical strike (above/below): drive both sides with subtle outward splay on downward compression.
		mode = MODE_VERTICAL
		var splay_push := maxf(dir.y, 0.0) * maxf(downward_splay_impulse_ratio, 0.0)
		var left_dir := Vector2(dir.x - splay_push, dir.y).normalized()
		var right_dir := Vector2(dir.x + splay_push, dir.y).normalized()
		if left_blob_physics != null:
			left_blob_physics.apply_world_impulse(left_dir, strength)
		if right_blob_physics != null:
			right_blob_physics.apply_world_impulse(right_dir, strength)
		if hit_flash_seconds > 0.0:
			if left_blob_visual != null:
				left_blob_visual.trigger_hit_flash(hit_flash_seconds)
			if right_blob_visual != null:
				right_blob_visual.trigger_hit_flash(hit_flash_seconds)

	_last_hit_caption = caption
	_last_hit_caption_timer = 1.8
	blob_struck.emit(dir, strength, source, mode)
	_refresh_debug_label()


func _apply_center_compression(
	compression_strength: float,
	source: Node,
	caption: String
) -> void:
	if left_blob_physics != null:
		left_blob_physics.apply_depth_compression(compression_strength)
	if right_blob_physics != null:
		right_blob_physics.apply_depth_compression(compression_strength)
	if hit_flash_seconds > 0.0:
		if left_blob_visual != null:
			left_blob_visual.trigger_hit_flash(hit_flash_seconds)
		if right_blob_visual != null:
			right_blob_visual.trigger_hit_flash(hit_flash_seconds)
	_last_hit_caption = caption
	_last_hit_caption_timer = 1.8
	blob_struck.emit(Vector2.ZERO, compression_strength * debug_impulse_strength, source, MODE_CENTER_POKE)
	_refresh_debug_label()


func _sync_pair_tuning() -> void:
	var half_spread := clampf(stiffness_variance_spread * 0.5, 0.0, 0.15)
	if left_blob_physics != null:
		left_blob_physics.side_sign = -1.0
		left_blob_physics.side_attenuation = side_attenuation
		left_blob_physics.stiffness_variance = -half_spread
	if right_blob_physics != null:
		right_blob_physics.side_sign = 1.0
		right_blob_physics.side_attenuation = side_attenuation
		right_blob_physics.stiffness_variance = half_spread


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
	return Vector2.DOWN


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
	_route_directional_strike(dir, strength, char_body, "BUMP (%+.1f,%+.1f)" % [dir.x, dir.y])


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
	_refresh_size_slider_visibility()
	_refresh_debug_label()


func _refresh_debug_label() -> void:
	if debug_label == null:
		return
	var should_show := debug_label_visible and not CleanModeSystem.is_clean_active(self)
	debug_label.visible = should_show
	if not should_show:
		return
	var loff := left_blob_physics.get_render_offset_px() if left_blob_physics != null else Vector2.ZERO
	var roff := right_blob_physics.get_render_offset_px() if right_blob_physics != null else Vector2.ZERO
	debug_label.text = "Front\n%s L[%+.0f,%+.0f] R[%+.0f,%+.0f]" % [
		_last_hit_caption, loff.x, loff.y, roff.x, roff.y
	]
