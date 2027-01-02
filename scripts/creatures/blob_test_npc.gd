class_name BlobTestNPC
extends StaticBody2D

## Stationary test NPC with an anchored pixel-art soft-tissue/blob attachment.
## Wired into the existing Damage_Area / PlayerAttackHitbox / spell combat flow
## and equipped with quick click/keyboard directional debug impulse triggers.

signal blob_struck(direction: Vector2, strength: float, source: Node)
signal walk_preview_changed(enabled: bool)

const STATIC_SIDE_REGION := Rect2(200.0, 400.0, 100.0, 200.0)
const WALK_ROW_Y: float = 200.0
const WALK_CELL_SIZE := Vector2(100.0, 200.0)
const WALK_FRAME_COUNT: int = 6
## Per-frame torso bob offsets (px) relative to Row 3 Col 3 static side pose (54, 121),
## aligned pixel-for-pixel to Row 2 cols 1-6 collarbone & ribcage contours in bloobtest1.png.
const WALK_TORSO_OFFSETS: Array[Vector2] = [
	Vector2(0.0, -2.0),  # Frame 1 -> cell (54, 119)
	Vector2(0.0, -2.0),  # Frame 2 -> cell (54, 119)
	Vector2(0.0, 0.0),   # Frame 3 -> cell (54, 121)
	Vector2(0.0, -2.0),  # Frame 4 -> cell (54, 119)
	Vector2(0.0, -1.0),  # Frame 5 -> cell (54, 120)
	Vector2(-1.0, -3.0), # Frame 6 -> cell (53, 118)
]

const CARDINAL_TEST_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT,
	Vector2.LEFT,
	Vector2.DOWN,
	Vector2.UP,
]
const CARDINAL_DIRECTION_LABELS: PackedStringArray = [
	"RIGHT (hit from left)",
	"LEFT (hit from right)",
	"DOWN (hit from above)",
	"UP (hit from below)",
]

@export_group("Size Scale")
## Uniform pixel-snapped visual scale for the attached blob (controllable in Inspector or UI slider).
@export_range(0.5, 2.0, 0.05, "suffix:x") var blob_size_scale: float = 1.0:
	set(value):
		blob_size_scale = clampf(value, 0.5, 2.0)
		_apply_size_scale()
## Master squishiness scale (higher = stretches/deforms more on hits, walks, and pulls; lower = firmer).
@export_range(0.25, 2.5, 0.05, "suffix:x") var blob_squishiness: float = 1.0:
	set(value):
		blob_squishiness = clampf(value, 0.25, 2.5)
		_apply_squishiness()
## Subtly scales resting sag and max bounce travel with sqrt(blob_size_scale).
@export var scale_physics_with_size: bool = true:
	set(value):
		scale_physics_with_size = value
		_apply_size_scale()

@export_group("Pull / Drag")
## Minimum pointer drag distance (world px) before a click switches into interactive Pull mode.
@export_range(1.0, 16.0, 0.5, "suffix:px") var pull_drag_threshold_px: float = 4.0
## Converts mouse drag delta (world px) into local elastic pull distance.
@export_range(0.15, 1.5, 0.05) var pull_drag_sensitivity: float = 0.55

@export_group("Walk Cycle Preview")
## Plays Row 2 (cols 1-6) in place and shifts BlobAnchor by per-frame torso bob offsets.
@export var preview_walk_cycle: bool = false:
	set(value):
		if preview_walk_cycle == value:
			return
		preview_walk_cycle = value
		_apply_walk_preview_state()
		walk_preview_changed.emit(preview_walk_cycle)
## Static body region_rect restored when preview_walk_cycle is disabled.
@export var static_body_region: Rect2 = STATIC_SIDE_REGION
## Per-frame walk torso bob offsets (falls back to WALK_TORSO_OFFSETS when empty).
@export var custom_walk_torso_offsets: Array[Vector2] = []
## Short heading shown on DebugLabel (e.g. "Side" or "Clothed").
@export var debug_label_title: String = "Side"
## Playback rate for the 6-frame side walk cycle preview.
@export_range(2.0, 18.0, 0.5, "suffix:fps") var walk_preview_fps: float = 8.0
## Peak vertical torso acceleration (px/s^2) fed into AnchoredBlobPhysics during walk preview.
@export_range(0.0, 3500.0, 50.0, "suffix:px/s2") var walk_vertical_accel_px: float = 1450.0
## Subtle horizontal sway acceleration (px/s^2) fed into AnchoredBlobPhysics during walk preview.
@export_range(0.0, 1200.0, 20.0, "suffix:px/s2") var walk_horizontal_accel_px: float = 280.0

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
## Enables click-near-blob and J/L/K/U/H directional poke hotkeys when Clean Mode is off.
@export var debug_triggers_enabled: bool = true
@export_range(16.0, 240.0, 2.0, "suffix:px") var debug_click_radius_px: float = 26.0
@export_range(64.0, 800.0, 8.0, "suffix:px") var debug_key_range_px: float = 280.0
@export_range(10.0, 300.0, 2.0) var debug_impulse_strength: float = 58.0
@export_range(1.0, 4.0, 0.1) var debug_heavy_multiplier: float = 1.8
@export var debug_label_visible: bool = true

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var body_sprite: Sprite2D = get_node_or_null("BodyVisual/BodySprite") as Sprite2D
@onready var blob_anchor: Marker2D = get_node_or_null("BodyVisual/BlobAnchor") as Marker2D
@onready var blob_physics: AnchoredBlobPhysics = get_node_or_null("BodyVisual/BlobAnchor/AnchoredBlobPhysics") as AnchoredBlobPhysics
@onready var blob_visual: AnchoredBlobVisual = get_node_or_null("BodyVisual/BlobAnchor/AnchoredBlobVisual") as AnchoredBlobVisual
@onready var damage_area: Area2D = get_node_or_null("Damage_Area") as Area2D
@onready var body_bump_area: Area2D = get_node_or_null("BodyBumpArea") as Area2D
@onready var debug_label: Label = get_node_or_null("DebugLabel") as Label

var _last_damage_tags: Array[StringName] = []
var _cycle_index: int = 0
var _bump_cooldown: float = 0.0
var _last_hit_caption: String = "J/L/K/U/H"
var _last_hit_caption_timer: float = 0.0
var _base_stiffness: float = 320.0
var _base_damping: float = 12.5
var _base_gravity_sag: Vector2 = Vector2(0.0, 0.75)
var _base_max_offset_px: float = 1.75
var _base_physics_captured: bool = false
var _base_blob_anchor_position: Vector2 = Vector2(6.0, -79.0)
var _walk_phase: float = 0.0
var _walk_frame_index: int = -1
var _pointer_down: bool = false
var _pointer_button: int = MOUSE_BUTTON_LEFT
var _pointer_press_world: Vector2 = Vector2.ZERO
var _is_dragging_pull: bool = false


func _ready() -> void:
	# Join attack_target so PlayerAttackHitbox and spells can strike freely without
	# being blocked by PLAYER_NPC_COMBAT_IMMUNE or treated as a climbable wall.
	add_to_group(&"attack_target")
	if body_sprite != null:
		body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if blob_anchor != null:
		_base_blob_anchor_position = blob_anchor.position
	if blob_visual != null and blob_physics != null:
		blob_visual.set_physics_component(blob_physics)
	_capture_base_physics()
	_apply_size_scale()
	_apply_squishiness()
	_apply_walk_preview_state()
	if body_bump_area != null and not body_bump_area.body_entered.is_connected(_on_body_bump_entered):
		body_bump_area.body_entered.connect(_on_body_bump_entered)
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_refresh_debug_label()


func _exit_tree() -> void:
	_cancel_active_pull()
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)


func _physics_process(delta: float) -> void:
	if not preview_walk_cycle or _is_gameplay_locked():
		return
	_step_walk_cycle_preview(delta)


func _process(delta: float) -> void:
	if _bump_cooldown > 0.0:
		_bump_cooldown = maxf(_bump_cooldown - maxf(delta, 0.0), 0.0)
	if _last_hit_caption_timer > 0.0:
		_last_hit_caption_timer = maxf(_last_hit_caption_timer - maxf(delta, 0.0), 0.0)
		if _last_hit_caption_timer <= 0.0:
			_last_hit_caption = "J/L/K/U/H"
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
			var blob_center := get_blob_center_world_position()
			var hit_radius := maxf(debug_click_radius_px, 16.0 * blob_size_scale)
			if click_world.distance_to(blob_center) <= hit_radius:
				_pointer_down = true
				_pointer_button = mouse_event.button_index
				_pointer_press_world = click_world
				_is_dragging_pull = false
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
				var center_world := get_blob_center_world_position()
				var away := center_world - release_world
				var dir := away.normalized() if away.length_squared() > 9.0 else Vector2.DOWN
				var mult := debug_heavy_multiplier if btn == MOUSE_BUTTON_RIGHT else 1.0
				trigger_debug_impulse(dir, mult, "PUSH (%+.1f, %+.1f)" % [dir.x, dir.y])
			get_viewport().set_input_as_handled()
			return

	var motion_event := event as InputEventMouseMotion
	if motion_event != null and _pointer_down:
		var current_world := get_global_mouse_position()
		var drag_delta := current_world - _pointer_press_world
		if _is_dragging_pull or drag_delta.length() >= maxf(pull_drag_threshold_px, 1.0):
			if not _is_dragging_pull:
				_is_dragging_pull = true
				begin_blob_pull(drag_delta * pull_drag_sensitivity)
			else:
				update_blob_pull(drag_delta * pull_drag_sensitivity)
			get_viewport().set_input_as_handled()
			return

	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if not _is_player_within_debug_key_range():
		return

	# Do not consume unused directional debug hotkeys so side-facing and front-facing
	# test NPCs placed side-by-side respond simultaneously on a single keypress.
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

	var impact_dir := _resolve_impact_direction(damage_source_position, damage_source, hit_tags)
	var strength := clampf(
		base_hit_impulse
		+ maxf(amount, 0.0) * damage_impulse_scale
		+ maxf(knockout_damage, 0.0) * knockout_impulse_scale,
		min_hit_impulse,
		max_hit_impulse
	)
	_apply_blob_strike(impact_dir, strength, damage_source, "HIT (%+.1f, %+.1f)" % [impact_dir.x, impact_dir.y])


## Convenience helper for debug triggers, scripts, and automated tests.
func trigger_debug_impulse(
	direction: Vector2,
	strength_multiplier: float = 1.0,
	caption_override: String = ""
) -> void:
	if direction.length_squared() <= 0.000001:
		return
	var dir := direction.normalized()
	var strength := maxf(debug_impulse_strength * maxf(strength_multiplier, 0.05), 1.0)
	var caption := caption_override if not caption_override.is_empty() else "POKE (%+.1f, %+.1f)" % [dir.x, dir.y]
	_apply_blob_strike(dir, strength, self, caption)


func get_blob_anchor_world_position() -> Vector2:
	if blob_visual != null and is_instance_valid(blob_visual):
		return blob_visual.get_anchor_world_position()
	if blob_anchor != null and is_instance_valid(blob_anchor):
		return blob_anchor.global_position
	return global_position + Vector2(6.0, -79.0)


func get_blob_center_world_position() -> Vector2:
	return get_blob_anchor_world_position() + Vector2(4.5, 11.0) * blob_size_scale


func get_attack_aim_position() -> Vector2:
	return get_blob_anchor_world_position()


func set_blob_size_scale(scale_value: float) -> void:
	blob_size_scale = scale_value


func set_blob_squishiness(squish_value: float) -> void:
	blob_squishiness = squish_value


func begin_blob_pull(world_drag_delta: Vector2 = Vector2.ZERO) -> void:
	if blob_physics != null and is_instance_valid(blob_physics):
		blob_physics.begin_world_pull(world_drag_delta)
	_last_hit_caption = "PULL (%+.0f,%+.0f)" % [world_drag_delta.x, world_drag_delta.y]
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func update_blob_pull(world_drag_delta: Vector2) -> void:
	if blob_physics != null and is_instance_valid(blob_physics):
		blob_physics.update_world_pull(world_drag_delta)
	_last_hit_caption = "PULL (%+.0f,%+.0f)" % [world_drag_delta.x, world_drag_delta.y]
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func release_blob_pull(snap_multiplier: float = 1.0) -> void:
	if blob_physics != null and is_instance_valid(blob_physics):
		blob_physics.release_pull(snap_multiplier)
	_last_hit_caption = "RELEASE SNAP"
	_last_hit_caption_timer = 1.8
	_refresh_debug_label()


func _cancel_active_pull() -> void:
	_pointer_down = false
	_is_dragging_pull = false
	if blob_physics != null and is_instance_valid(blob_physics) and blob_physics.is_grabbed:
		blob_physics.cancel_pull()


func _apply_squishiness() -> void:
	if blob_physics != null and is_instance_valid(blob_physics):
		blob_physics.squishiness = blob_squishiness


func set_preview_walk_cycle(enabled: bool) -> void:
	preview_walk_cycle = enabled


func toggle_preview_walk_cycle() -> void:
	preview_walk_cycle = not preview_walk_cycle
	_last_hit_caption = "WALK PREVIEW ON" if preview_walk_cycle else "WALK PREVIEW OFF"
	_last_hit_caption_timer = 1.4
	_refresh_debug_label()


func get_current_walk_frame() -> int:
	return _walk_frame_index


func get_walk_frame_torso_offset(frame_idx: int) -> Vector2:
	var table: Array[Vector2] = custom_walk_torso_offsets if custom_walk_torso_offsets.size() >= WALK_FRAME_COUNT else WALK_TORSO_OFFSETS
	if frame_idx < 0 or frame_idx >= table.size():
		return Vector2.ZERO
	return table[frame_idx]


## Deterministic step helper for walk-cycle preview animation and torso-bob inertia.
func _step_walk_cycle_preview(delta: float) -> void:
	var safe_delta := maxf(delta, 0.0)
	if safe_delta <= 0.0:
		return
	var fps := maxf(walk_preview_fps, 0.5)
	_walk_phase = fposmod(_walk_phase + safe_delta * fps, float(WALK_FRAME_COUNT))
	var next_frame := int(floor(_walk_phase)) % WALK_FRAME_COUNT
	if next_frame != _walk_frame_index:
		_apply_walk_frame(next_frame)

	# Continuous 2-step gait torso acceleration synced to the 6-frame walk cycle:
	# - Phase 0 / 3 (passing high, y=-2): downward torso acceleration -> upward inertial lag (-Y)
	# - Phase 1.5..2 / 4.5..5 (foot strike low, y=0/-1): upward stop accel -> downward sag (+Y)
	if blob_physics != null and is_instance_valid(blob_physics):
		var step_angle := TAU * (_walk_phase / 3.0)
		var cycle_angle := TAU * (_walk_phase / float(WALK_FRAME_COUNT))
		var torso_acc := Vector2(
			-sin(cycle_angle) * maxf(walk_horizontal_accel_px, 0.0),
			cos(step_angle) * maxf(walk_vertical_accel_px, 0.0)
		)
		blob_physics.queue_parent_acceleration(torso_acc)


func _apply_walk_preview_state() -> void:
	if not is_inside_tree():
		return
	if preview_walk_cycle:
		_walk_phase = 0.0
		_apply_walk_frame(0)
	else:
		_walk_frame_index = -1
		if body_sprite != null and is_instance_valid(body_sprite):
			body_sprite.region_enabled = true
			body_sprite.region_rect = static_body_region
		if blob_anchor != null and is_instance_valid(blob_anchor):
			blob_anchor.position = _base_blob_anchor_position
			if blob_physics != null and is_instance_valid(blob_physics):
				blob_physics.sync_parent_position(blob_anchor.global_position)


func _apply_walk_frame(frame_idx: int) -> void:
	var clamped := posmod(frame_idx, WALK_FRAME_COUNT)
	_walk_frame_index = clamped
	if body_sprite != null and is_instance_valid(body_sprite):
		body_sprite.region_enabled = true
		body_sprite.region_rect = Rect2(
			float(clamped) * WALK_CELL_SIZE.x,
			WALK_ROW_Y,
			WALK_CELL_SIZE.x,
			WALK_CELL_SIZE.y
		)
	if blob_anchor != null and is_instance_valid(blob_anchor):
		blob_anchor.position = _base_blob_anchor_position + get_walk_frame_torso_offset(clamped)
		if blob_physics != null and is_instance_valid(blob_physics):
			# Sync tracked parent position on discrete pixel-frame snaps so the smooth
			# continuous gait acceleration drives inertial bounce without 1-tick spikes.
			blob_physics.sync_parent_position(blob_anchor.global_position)


func _capture_base_physics() -> void:
	if _base_physics_captured or blob_physics == null:
		return
	_base_stiffness = blob_physics.stiffness
	_base_damping = blob_physics.damping
	_base_gravity_sag = blob_physics.gravity_sag
	_base_max_offset_px = blob_physics.max_offset_px
	_base_physics_captured = true


func _apply_size_scale() -> void:
	if blob_visual != null and is_instance_valid(blob_visual):
		blob_visual.size_scale = blob_size_scale
	if blob_physics != null and is_instance_valid(blob_physics) and _base_physics_captured:
		var s := blob_size_scale
		var sag_factor := pow(s, 0.65) if scale_physics_with_size else 1.0
		var travel_factor := pow(s, 0.50) if scale_physics_with_size else 1.0
		var stiffness_factor := (1.0 / pow(s, 0.35)) if scale_physics_with_size else 1.0
		var damping_factor := (1.0 / pow(s, 0.25)) if scale_physics_with_size else 1.0
		blob_physics.stiffness = _base_stiffness * stiffness_factor
		blob_physics.damping = _base_damping * damping_factor
		blob_physics.gravity_sag = _base_gravity_sag * sag_factor
		blob_physics.max_offset_px = _base_max_offset_px * travel_factor
		if blob_physics.is_at_rest():
			blob_physics.reset_to_rest()


func _apply_blob_strike(
	impact_direction: Vector2,
	strength: float,
	source: Node,
	caption: String
) -> void:
	if blob_physics != null and is_instance_valid(blob_physics):
		blob_physics.apply_world_impulse(impact_direction, strength)
	if blob_visual != null and is_instance_valid(blob_visual) and hit_flash_seconds > 0.0:
		blob_visual.trigger_hit_flash(hit_flash_seconds)
	_last_hit_caption = caption
	_last_hit_caption_timer = 1.8
	blob_struck.emit(impact_direction, strength, source)
	_refresh_debug_label()


func _resolve_impact_direction(
	damage_source_position: Vector2,
	damage_source: Node,
	hit_tags: Array[StringName]
) -> Vector2:
	var anchor_pos := get_blob_anchor_world_position()
	var player_source := damage_source as Player
	if (
		player_source != null
		and is_instance_valid(player_source)
		and damage_source_position.distance_to(player_source.global_position) < 6.0
	):
		# PlayerAttackHitbox reports the player's foot position as global_position.
		# Combine body horizontal side with the active hitbox vertical center so
		# standing, crouching, overhead, and aerial strikes resolve cleanly in 4 directions.
		var strike_y := player_source.global_position.y - 38.0
		var hitbox := player_source.get_node_or_null("AttackHitbox") as PlayerAttackHitbox
		if hitbox != null:
			for child in hitbox.get_children():
				var col := child as CollisionShape2D
				if col != null and not col.disabled:
					strike_y = col.global_position.y
					break

		var dx := anchor_pos.x - player_source.global_position.x
		var dy := anchor_pos.y - strike_y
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

	var delta := anchor_pos - damage_source_position
	if delta.length_squared() > 0.001:
		return delta.normalized()
	return Vector2.RIGHT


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
	_apply_blob_strike(dir, strength, char_body, "BUMP (%+.1f, %+.1f)" % [dir.x, dir.y])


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
	var off := blob_physics.get_render_offset_px() if blob_physics != null else Vector2.ZERO
	debug_label.text = "%s\n%s [%+.0f,%+.0f]" % [debug_label_title, _last_hit_caption, off.x, off.y]
