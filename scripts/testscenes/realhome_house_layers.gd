class_name RealHomeHouseLayers extends Node

## Coordinates interactive visual layers for RealHomeTest:
## 1) Per-door knob-turn rattle overlays (`layout_house_interactable1(1)`) played
##    individually whenever Mom's bedroom door or Maid's bedroom door is tried.
## 2) Dynamic `oc1` (Over Character 1) depth for the kitchen dining table so it
##    renders in front of characters ONLY while performing seated/eating actions.
## 3) Translucent shower-curtain overlay effect: characters actively showering
##    render in front of the shower curtain (`-5 > -6`) with lowered frosted
##    alpha and a slight upward visual lift so they read on a second depth plane
##    inside the shower while staying visible through the curtain.
## 4) Bedroom window day/twilight/night overlay (`layout_house2_interactable_window`)
##    synced to WorldTime's brightness curve across its 4 authored frames.
## 5) Player bed sleep/intro overlay (`layout_house2_interactable_player_bed`)
##    showing the player sleeping or waking in bed while cleanly hiding the
##    standing player body sprites until they get out of bed.
## 6) Z-axis interior door swing overlays (`layout_house2_door_zaxis`) for
##    the bedroom and bathroom doorways, layered ahead of characters (`z=8`)
##    and behind `HouseOverPlayerColliders` (`z=15`) without horizontal flipping.

const CHARACTER_GROUPS: Array[StringName] = [&"player", &"npc", &"social_npc"]

const ZAXIS_DOOR_FRAME_AJAR: int = 0
const ZAXIS_DOOR_FRAME_HALF: int = 1
const ZAXIS_DOOR_FRAME_OPEN: int = 2

const WINDOW_FRAME_DAY: int = 0
const WINDOW_FRAME_TWILIGHT: int = 1
const WINDOW_FRAME_NIGHT: int = 2
const WINDOW_FRAME_DEEP_NIGHT: int = 3
const WINDOW_DAY_BRIGHTNESS_MIN: float = 0.45
const WINDOW_TWILIGHT_BRIGHTNESS_MIN: float = 0.14
const WINDOW_NIGHT_BRIGHTNESS_MIN: float = 0.04

const BED_FRAME_EMPTY: int = 0
const BED_FRAME_AWAKE: int = 1
const BED_FRAME_DROWSY: int = 2
const BED_FRAME_ASLEEP: int = 3

# Two crisp knob turns synced with the 0.5s locked-door rattle audio.
const KNOB_TURN_WINDOWS: Array[Vector2] = [
	Vector2(0.0, 0.14),
	Vector2(0.22, 0.38),
]
const KNOB_ANIMATION_DURATION: float = 0.42

@export_group("Door Knob Overlays")
@export var mom_door_knob_overlay_path: NodePath = NodePath("../HouseInteractable1/MomDoorKnobOverlay")
@export var maid_door_knob_overlay_path: NodePath = NodePath("../HouseInteractable1/MaidDoorKnobOverlay")
@export var mom_door_sources: Array[NodePath] = [
	NodePath("../MomBedroomDoor"),
	NodePath("../MomBedroomLockedDoorFeedback"),
]
@export var maid_door_sources: Array[NodePath] = [
	NodePath("../LockedSideRoomDoor"),
	NodePath("../LockedSideRoomDoor/MaidRoomNpcDoor"),
]

@export_group("Over-Character Action Layer (OC1)")
@export var oc1_sprite_path: NodePath = NodePath("../HouseInteractableOC1")
@export var first_breakfast_path: NodePath = NodePath("../FirstBreakfast")
@export var table_zone_x_min: float = -18.0
@export var table_zone_x_max: float = 235.0
@export var shower_zone_x_min: float = 805.0
@export var shower_zone_x_max: float = 925.0
@export var first_floor_min_y: float = 120.0
@export var oc1_table_z_index: int = -6
@export var oc1_seated_character_z_index: int = -7
@export var shower_character_z_index: int = -5
@export var shower_character_tint: Color = Color(0.88, 0.91, 0.95, 0.34)
@export_range(0.0, 64.0, 0.5, "suffix:px") var shower_character_lift_px: float = 9.0

@export_group("Bedroom Window Day/Night")
@export var bedroom_window_overlay_path: NodePath = NodePath("../HouseInteractable1/BedroomWindowOverlay")
@export_range(0.0, 5.0, 0.05, "suffix:s") var window_time_poll_seconds: float = 0.25

@export_group("Player Bed Overlay")
@export var player_bed_overlay_path: NodePath = NodePath("../HouseInteractable2/PlayerBedOverlay")
@export var player_sleep_spot_path: NodePath = NodePath("../PlayerSleepSpot")

@export_group("Z-Axis Interior Doors")
@export var zaxis_doors_root_path: NodePath = NodePath("../HouseZAxisDoors")
@export var zaxis_doors_z_index: int = 8
@export var bedroom_zaxis_overlay_path: NodePath = NodePath("../HouseZAxisDoors/BedroomDoorZAxisOverlay")
@export var bedroom_interior_door_path: NodePath = NodePath("../BedroomClassroomInteriorDoor")
@export var bathroom_zaxis_overlay_path: NodePath = NodePath("../HouseZAxisDoors/BathroomDoorZAxisOverlay")
@export var bathroom_interior_door_path: NodePath = NodePath("../HallBathroomInteriorDoor")

var _door_overlays: Dictionary = {}
var _door_timers: Dictionary = {}
var _zaxis_doors_root: Node2D
var _zaxis_doors: Dictionary = {}
var _oc1_sprite: Sprite2D
var _first_breakfast: Node
var _seated_characters: Dictionary = {}
var _showering_characters: Dictionary = {}
var _bedroom_window_overlay: Sprite2D
var _window_poll_timer: float = 0.0
var _player_bed_overlay: Sprite2D
var _player_sleep_spot: Node
var _intro_bed_active: bool = false
var _intro_bed_frame: int = BED_FRAME_EMPTY
var _intro_bed_player_ref: WeakRef
var _bed_hidden_characters: Dictionary = {}


func _ready() -> void:
	_door_overlays[&"mom"] = get_node_or_null(mom_door_knob_overlay_path) as Sprite2D
	_door_overlays[&"maid"] = get_node_or_null(maid_door_knob_overlay_path) as Sprite2D
	for overlay in _door_overlays.values():
		var sprite := overlay as Sprite2D
		if sprite != null:
			sprite.visible = false

	_oc1_sprite = get_node_or_null(oc1_sprite_path) as Sprite2D
	if _oc1_sprite != null:
		_oc1_sprite.z_index = oc1_table_z_index
	_first_breakfast = get_node_or_null(first_breakfast_path)

	_ensure_window_node()
	_ensure_bed_nodes()
	_connect_world_time_signals()
	refresh_window_now()
	_update_player_bed_visual()

	_connect_door_sources(&"mom", mom_door_sources)
	_connect_door_sources(&"maid", maid_door_sources)
	_setup_zaxis_doors()

	var host := get_parent()
	if host != null:
		SpriteNormalMapBinder.apply_to_subtree(host)
		if not host.child_entered_tree.is_connected(_on_host_child_entered_tree):
			host.child_entered_tree.connect(_on_host_child_entered_tree)


func _process(delta: float) -> void:
	_update_door_knob_animations(delta)
	_update_zaxis_doors()
	_update_oc1_character_layering()
	_update_player_bed_visual()
	_poll_bedroom_window_time(delta)


func _exit_tree() -> void:
	_disconnect_world_time_signals()
	_disconnect_zaxis_doors()
	var host := get_parent()
	if host != null and host.child_entered_tree.is_connected(_on_host_child_entered_tree):
		host.child_entered_tree.disconnect(_on_host_child_entered_tree)
	for entry in _seated_characters.values():
		_restore_character_z(entry)
	_seated_characters.clear()
	for entry in _showering_characters.values():
		_restore_showering_character(entry)
	_showering_characters.clear()
	for entry in _bed_hidden_characters.values():
		_restore_bed_hidden_character(entry)
	_bed_hidden_characters.clear()
	_intro_bed_active = false
	_intro_bed_frame = BED_FRAME_EMPTY
	_intro_bed_player_ref = null
	if _player_bed_overlay != null and is_instance_valid(_player_bed_overlay):
		_player_bed_overlay.frame = BED_FRAME_EMPTY


func _on_host_child_entered_tree(node: Node) -> void:
	call_deferred("_bind_node_normals", node)


func _bind_node_normals(node: Node) -> void:
	if node != null and is_instance_valid(node) and node.is_inside_tree():
		SpriteNormalMapBinder.apply_to_subtree(node)


func play_door_knob_turn(door_id: StringName) -> void:
	var sprite := _door_overlays.get(door_id) as Sprite2D
	if sprite == null or not is_instance_valid(sprite):
		return
	_door_timers[door_id] = 0.0
	sprite.visible = _is_knob_turned_at(0.0)


func is_door_knob_turned(door_id: StringName) -> bool:
	var sprite := _door_overlays.get(door_id) as Sprite2D
	return sprite != null and is_instance_valid(sprite) and sprite.visible


func is_character_under_oc1(character: Node2D) -> bool:
	if character == null or not is_instance_valid(character):
		return false
	return _seated_characters.has(character.get_instance_id())


func is_character_showering_in_curtain(character: Node2D) -> bool:
	if character == null or not is_instance_valid(character):
		return false
	return _showering_characters.has(character.get_instance_id())


func get_active_oc1_characters() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for entry in _seated_characters.values():
		var ref := entry.get("ref") as WeakRef
		var actor := ref.get_ref() as Node2D if ref != null else null
		if actor != null and is_instance_valid(actor):
			result.append(actor)
	return result


func refresh_oc1_now() -> void:
	_update_oc1_character_layering()


static func window_frame_for_brightness(brightness: float) -> int:
	if brightness >= WINDOW_DAY_BRIGHTNESS_MIN:
		return WINDOW_FRAME_DAY
	if brightness >= WINDOW_TWILIGHT_BRIGHTNESS_MIN:
		return WINDOW_FRAME_TWILIGHT
	if brightness >= WINDOW_NIGHT_BRIGHTNESS_MIN:
		return WINDOW_FRAME_NIGHT
	return WINDOW_FRAME_DEEP_NIGHT


static func window_frame_for_hour(hour: float) -> int:
	var normalized_hour := fposmod(hour, 24.0)
	var brightness := RealTest1HandmadeBackground.brightness_for_hour(normalized_hour)
	return window_frame_for_brightness(brightness)


func apply_window_for_hour(hour: float) -> void:
	_ensure_window_node()
	if _bedroom_window_overlay == null or not is_instance_valid(_bedroom_window_overlay):
		return
	var target_frame := clampi(window_frame_for_hour(hour), WINDOW_FRAME_DAY, WINDOW_FRAME_DEEP_NIGHT)
	if _bedroom_window_overlay.frame != target_frame:
		_bedroom_window_overlay.frame = target_frame


func refresh_window_now() -> void:
	var hour := 12.0
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time != null and world_time.has_method("get_snapshot"):
		var snapshot: Dictionary = world_time.call("get_snapshot")
		hour = float(snapshot.get("time_of_day_hours", 12.0))
	apply_window_for_hour(hour)


func get_bedroom_window_frame() -> int:
	_ensure_window_node()
	if _bedroom_window_overlay == null or not is_instance_valid(_bedroom_window_overlay):
		return WINDOW_FRAME_DAY
	return _bedroom_window_overlay.frame


func set_intro_bed_frame(frame_idx: int, player: Node2D = null) -> void:
	_ensure_bed_nodes()
	var clamped := clampi(frame_idx, BED_FRAME_EMPTY, BED_FRAME_ASLEEP)
	if clamped == BED_FRAME_EMPTY:
		clear_intro_bed_state()
		return
	_intro_bed_active = true
	_intro_bed_frame = clamped
	if player != null and is_instance_valid(player):
		_intro_bed_player_ref = weakref(player)
	_update_player_bed_visual()


func clear_intro_bed_state() -> void:
	_intro_bed_active = false
	_intro_bed_frame = BED_FRAME_EMPTY
	_intro_bed_player_ref = null
	_update_player_bed_visual()


func is_player_in_bed() -> bool:
	return get_player_bed_frame() != BED_FRAME_EMPTY


func get_player_bed_frame() -> int:
	_ensure_bed_nodes()
	if _player_bed_overlay == null or not is_instance_valid(_player_bed_overlay):
		return BED_FRAME_EMPTY
	return _player_bed_overlay.frame


func refresh_bed_now() -> void:
	_update_player_bed_visual()


static func zaxis_frame_for_open_progress(progress: float) -> int:
	var p := clampf(progress, 0.0, 1.0)
	if p < 1.0 / 3.0:
		return ZAXIS_DOOR_FRAME_AJAR
	if p < 2.0 / 3.0:
		return ZAXIS_DOOR_FRAME_HALF
	return ZAXIS_DOOR_FRAME_OPEN


static func zaxis_frame_for_close_progress(progress: float) -> int:
	var p := clampf(progress, 0.0, 1.0)
	if p < 1.0 / 3.0:
		return ZAXIS_DOOR_FRAME_OPEN
	if p < 2.0 / 3.0:
		return ZAXIS_DOOR_FRAME_HALF
	return ZAXIS_DOOR_FRAME_AJAR


func get_zaxis_door_overlay(door_key: StringName) -> Sprite2D:
	var entry: Dictionary = _zaxis_doors.get(door_key, {})
	var overlay := entry.get("overlay") as Sprite2D
	if overlay != null and is_instance_valid(overlay):
		return overlay
	return null


func is_zaxis_door_visible(door_key: StringName) -> bool:
	var overlay := get_zaxis_door_overlay(door_key)
	return overlay != null and overlay.visible


func get_zaxis_door_frame(door_key: StringName) -> int:
	var overlay := get_zaxis_door_overlay(door_key)
	return overlay.frame if overlay != null else ZAXIS_DOOR_FRAME_AJAR


func refresh_zaxis_doors_now() -> void:
	_update_zaxis_doors()


func _connect_door_sources(door_id: StringName, source_paths: Array[NodePath]) -> void:
	for source_path in source_paths:
		var source := get_node_or_null(source_path)
		if source == null or not source.has_signal(&"interaction_attempted"):
			continue
		var callback := Callable(self, "_on_door_interaction_attempted").bind(door_id)
		if not source.is_connected(&"interaction_attempted", callback):
			source.connect(&"interaction_attempted", callback)


func _on_door_interaction_attempted(_actor: Node, door_id: StringName) -> void:
	play_door_knob_turn(door_id)


func _update_door_knob_animations(delta: float) -> void:
	if _door_timers.is_empty():
		return
	for door_id in _door_timers.keys():
		var elapsed := float(_door_timers[door_id]) + delta
		var sprite := _door_overlays.get(door_id) as Sprite2D
		if elapsed >= KNOB_ANIMATION_DURATION or sprite == null or not is_instance_valid(sprite):
			if sprite != null and is_instance_valid(sprite):
				sprite.visible = false
			_door_timers.erase(door_id)
			continue
		_door_timers[door_id] = elapsed
		sprite.visible = _is_knob_turned_at(elapsed)


func _is_knob_turned_at(elapsed: float) -> bool:
	for window in KNOB_TURN_WINDOWS:
		if elapsed >= window.x and elapsed < window.y:
			return true
	return false


func _update_oc1_character_layering() -> void:
	var host := get_parent()
	if host == null or not is_inside_tree():
		return
	if _oc1_sprite != null and is_instance_valid(_oc1_sprite) and _oc1_sprite.z_index != oc1_table_z_index:
		_oc1_sprite.z_index = oc1_table_z_index

	var active_seated_ids: Dictionary = {}
	var active_shower_ids: Dictionary = {}
	for group_name in CHARACTER_GROUPS:
		for candidate in get_tree().get_nodes_in_group(group_name):
			var character := candidate as Node2D
			if character == null or not is_instance_valid(character):
				continue
			if not host.is_ancestor_of(character):
				continue
			var cid := character.get_instance_id()
			if active_seated_ids.has(cid) or active_shower_ids.has(cid):
				continue
			var pos := character.global_position
			if pos.y < first_floor_min_y:
				continue
			if pos.x >= table_zone_x_min and pos.x <= table_zone_x_max and _is_character_performing_table_action(character):
				active_seated_ids[cid] = character
				_apply_seated_z(character)
			elif pos.x >= shower_zone_x_min and pos.x <= shower_zone_x_max and _is_character_performing_shower_action(character):
				active_shower_ids[cid] = character
				_apply_showering_visual(character)

	for tracked_id in _seated_characters.keys():
		if active_seated_ids.has(tracked_id):
			continue
		_restore_character_z(_seated_characters[tracked_id])
		_seated_characters.erase(tracked_id)

	for tracked_id in _showering_characters.keys():
		if active_shower_ids.has(tracked_id):
			continue
		_restore_showering_character(_showering_characters[tracked_id])
		_showering_characters.erase(tracked_id)


func _is_character_performing_table_action(character: Node2D) -> bool:
	if character.is_in_group(&"player"):
		if character.has_method("is_seated_at_table") and bool(character.call("is_seated_at_table")):
			return true
		var current_state: Variant = character.get("current_state")
		if current_state is Node and is_instance_valid(current_state):
			if StringName((current_state as Node).name) == &"Sit":
				return true
		var spot_action := StringName(character.get("active_spot_action"))
		if spot_action in [&"eat", &"sit", &"rest", &"meal_eat"]:
			return true
		if _first_breakfast != null and is_instance_valid(_first_breakfast):
			var session_id := StringName(_first_breakfast.get("_session_id"))
			if session_id != &"":
				return true
		return false

	var machine := character.get_node_or_null("NpcStateMachine")
	if machine == null:
		return false
	var npc_state: Variant = machine.get("current_state")
	if not (npc_state is Node) or not is_instance_valid(npc_state):
		return false
	var state_name := StringName((npc_state as Node).name)
	if state_name in [&"Eat", &"Rest"]:
		return true
	if state_name == &"ScriptedHold" and machine.has_method("get_scripted_hold_animation"):
		var hold_anim := StringName(machine.call("get_scripted_hold_animation"))
		if hold_anim in [&"eat", &"sit", &"rest"]:
			return true
	return false


func _is_character_performing_shower_action(character: Node2D) -> bool:
	if character.is_in_group(&"player"):
		var spot_action := StringName(character.get("active_spot_action"))
		return spot_action == &"shower"

	var machine := character.get_node_or_null("NpcStateMachine")
	if machine == null:
		return false
	var npc_state: Variant = machine.get("current_state")
	if not (npc_state is Node) or not is_instance_valid(npc_state):
		return false
	var state_name := StringName((npc_state as Node).name)
	if state_name == &"RoutineTask":
		var stage_anim := StringName(npc_state.get("stage_animation_id"))
		if stage_anim == &"shower":
			return true
		var target: Variant = npc_state.get("active_routine_target")
		if target is NpcShowerSpot:
			return true
		if target is Node and is_instance_valid(target):
			var spot_id_val := StringName((target as Node).get("spot_id"))
			if String(spot_id_val).contains("shower"):
				return true
	if state_name == &"ScriptedHold" and machine.has_method("get_scripted_hold_animation"):
		return StringName(machine.call("get_scripted_hold_animation")) == &"shower"
	return false


func _apply_seated_z(character: Node2D) -> void:
	var cid := character.get_instance_id()
	if not _seated_characters.has(cid):
		_seated_characters[cid] = {
			"ref": weakref(character),
			"original_z": character.z_index,
		}
	if character.z_index != oc1_seated_character_z_index:
		character.z_index = oc1_seated_character_z_index


func _restore_character_z(entry: Dictionary) -> void:
	var ref := entry.get("ref") as WeakRef
	if ref == null:
		return
	var character := ref.get_ref() as Node2D
	if character != null and is_instance_valid(character):
		character.z_index = int(entry.get("original_z", 0))


func _apply_showering_visual(character: Node2D) -> void:
	var cid := character.get_instance_id()
	var entry: Dictionary = _showering_characters.get(cid, {})
	if entry.is_empty():
		entry = {
			"ref": weakref(character),
			"original_z": character.z_index,
			"sprites": {},
			"offset_visuals": {},
		}
		_showering_characters[cid] = entry

	if character.z_index != shower_character_z_index:
		character.z_index = shower_character_z_index

	var sprite_map: Dictionary = entry["sprites"]
	var offset_map: Dictionary = entry["offset_visuals"]
	for child in character.get_children():
		if not _is_character_body_visual(child):
			continue
		var visual := child as CanvasItem
		var sid := visual.get_instance_id()
		if not sprite_map.has(sid):
			sprite_map[sid] = {
				"ref": weakref(visual),
				"original_modulate": visual.modulate,
			}
		var orig_mod: Color = sprite_map[sid]["original_modulate"]
		var desired_mod := Color(
			orig_mod.r * shower_character_tint.r,
			orig_mod.g * shower_character_tint.g,
			orig_mod.b * shower_character_tint.b,
			orig_mod.a * shower_character_tint.a
		)
		if visual.modulate != desired_mod:
			visual.modulate = desired_mod

		_apply_shower_lift_recursive(child, offset_map)


func _is_character_body_visual(node: Node) -> bool:
	return node is Sprite2D or node is AnimatedSprite2D or (node is Polygon2D and node.name == &"BodyVisual")


func _apply_shower_lift_recursive(node: Node, offset_map: Dictionary) -> void:
	if node is Sprite2D or node is AnimatedSprite2D or node is Polygon2D:
		var visual := node as Node2D
		var vid := visual.get_instance_id()
		if not offset_map.has(vid):
			offset_map[vid] = {
				"ref": weakref(visual),
				"original_offset": _get_visual_offset(visual),
			}
		var orig_offset: Vector2 = offset_map[vid]["original_offset"]
		var scale_y := visual.global_scale.y
		var signed_scale_y := scale_y if absf(scale_y) > 0.001 else 1.0
		var desired_offset := Vector2(orig_offset.x, orig_offset.y - (shower_character_lift_px / signed_scale_y))
		if not _get_visual_offset(visual).is_equal_approx(desired_offset):
			_set_visual_offset(visual, desired_offset)
	for nested in node.get_children():
		_apply_shower_lift_recursive(nested, offset_map)


func _get_visual_offset(visual: Node2D) -> Vector2:
	if visual is Sprite2D:
		return (visual as Sprite2D).offset
	if visual is AnimatedSprite2D:
		return (visual as AnimatedSprite2D).offset
	if visual is Polygon2D:
		return (visual as Polygon2D).offset
	return Vector2.ZERO


func _set_visual_offset(visual: Node2D, value: Vector2) -> void:
	if visual is Sprite2D:
		(visual as Sprite2D).offset = value
	elif visual is AnimatedSprite2D:
		(visual as AnimatedSprite2D).offset = value
	elif visual is Polygon2D:
		(visual as Polygon2D).offset = value


func _restore_showering_character(entry: Dictionary) -> void:
	var ref := entry.get("ref") as WeakRef
	var character := ref.get_ref() as Node2D if ref != null else null
	if character != null and is_instance_valid(character):
		character.z_index = int(entry.get("original_z", 0))
	var sprite_map: Dictionary = entry.get("sprites", {})
	for sprite_entry in sprite_map.values():
		var sref := sprite_entry.get("ref") as WeakRef
		var visual := sref.get_ref() as CanvasItem if sref != null else null
		if visual != null and is_instance_valid(visual):
			visual.modulate = sprite_entry.get("original_modulate", Color.WHITE)
	var offset_map: Dictionary = entry.get("offset_visuals", {})
	for offset_entry in offset_map.values():
		var oref := offset_entry.get("ref") as WeakRef
		var offset_visual := oref.get_ref() as Node2D if oref != null else null
		if offset_visual != null and is_instance_valid(offset_visual):
			_set_visual_offset(offset_visual, offset_entry.get("original_offset", Vector2.ZERO))


func _ensure_window_node() -> void:
	if _bedroom_window_overlay == null or not is_instance_valid(_bedroom_window_overlay):
		_bedroom_window_overlay = get_node_or_null(bedroom_window_overlay_path) as Sprite2D


func _ensure_bed_nodes() -> void:
	if _player_bed_overlay == null or not is_instance_valid(_player_bed_overlay):
		_player_bed_overlay = get_node_or_null(player_bed_overlay_path) as Sprite2D
	if _player_sleep_spot == null or not is_instance_valid(_player_sleep_spot):
		_player_sleep_spot = get_node_or_null(player_sleep_spot_path)


func _connect_world_time_signals() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		return
	if world_time.has_signal(&"time_changed") and not world_time.is_connected(&"time_changed", _on_world_time_changed):
		world_time.connect(&"time_changed", _on_world_time_changed)
	if world_time.has_signal(&"hour_changed") and not world_time.is_connected(&"hour_changed", _on_world_hour_changed):
		world_time.connect(&"hour_changed", _on_world_hour_changed)
	if world_time.has_signal(&"period_changed") and not world_time.is_connected(&"period_changed", _on_world_period_changed):
		world_time.connect(&"period_changed", _on_world_period_changed)


func _disconnect_world_time_signals() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		return
	if world_time.has_signal(&"time_changed") and world_time.is_connected(&"time_changed", _on_world_time_changed):
		world_time.disconnect(&"time_changed", _on_world_time_changed)
	if world_time.has_signal(&"hour_changed") and world_time.is_connected(&"hour_changed", _on_world_hour_changed):
		world_time.disconnect(&"hour_changed", _on_world_hour_changed)
	if world_time.has_signal(&"period_changed") and world_time.is_connected(&"period_changed", _on_world_period_changed):
		world_time.disconnect(&"period_changed", _on_world_period_changed)


func _on_world_time_changed(snapshot: Dictionary) -> void:
	apply_window_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


func _on_world_hour_changed(_hour: int, snapshot: Dictionary) -> void:
	apply_window_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


func _on_world_period_changed(_period: StringName, snapshot: Dictionary) -> void:
	apply_window_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


func _poll_bedroom_window_time(delta: float) -> void:
	_window_poll_timer -= maxf(delta, 0.0)
	if window_time_poll_seconds > 0.0 and _window_poll_timer > 0.0:
		return
	_window_poll_timer = window_time_poll_seconds
	refresh_window_now()


func _update_player_bed_visual() -> void:
	_ensure_bed_nodes()
	var desired_frame := BED_FRAME_EMPTY
	var sleeping_player: Node2D = null

	if _intro_bed_active:
		desired_frame = clampi(_intro_bed_frame, BED_FRAME_AWAKE, BED_FRAME_ASLEEP)
		if _intro_bed_player_ref != null:
			sleeping_player = _intro_bed_player_ref.get_ref() as Node2D
		if (sleeping_player == null or not is_instance_valid(sleeping_player)) and is_inside_tree():
			var host := get_parent()
			var candidate := get_tree().get_first_node_in_group(&"player") as Node2D
			if candidate != null and is_instance_valid(candidate) and (host == null or host.is_ancestor_of(candidate)):
				sleeping_player = candidate
	elif _player_sleep_spot != null and is_instance_valid(_player_sleep_spot):
		if _player_sleep_spot.has_method("get_sleep_bed_frame"):
			var spot_frame := int(_player_sleep_spot.call("get_sleep_bed_frame"))
			if spot_frame != BED_FRAME_EMPTY:
				desired_frame = clampi(spot_frame, BED_FRAME_AWAKE, BED_FRAME_ASLEEP)
				sleeping_player = _player_sleep_spot.get("active_player") as Node2D

	if _player_bed_overlay != null and is_instance_valid(_player_bed_overlay):
		if _player_bed_overlay.frame != desired_frame:
			_player_bed_overlay.frame = desired_frame

	var active_hidden_id: int = -1
	if desired_frame != BED_FRAME_EMPTY and sleeping_player != null and is_instance_valid(sleeping_player):
		active_hidden_id = sleeping_player.get_instance_id()
		_apply_bed_hidden_character(sleeping_player)

	for tracked_id in _bed_hidden_characters.keys():
		if tracked_id == active_hidden_id:
			continue
		_restore_bed_hidden_character(_bed_hidden_characters[tracked_id])
		_bed_hidden_characters.erase(tracked_id)


func _apply_bed_hidden_character(character: Node2D) -> void:
	var cid := character.get_instance_id()
	var entry: Dictionary = _bed_hidden_characters.get(cid, {})
	if entry.is_empty():
		entry = {
			"ref": weakref(character),
			"sprites": {},
		}
		_bed_hidden_characters[cid] = entry
	var sprite_map: Dictionary = entry["sprites"]
	for child in character.get_children():
		if not _is_character_body_visual(child):
			continue
		var visual := child as CanvasItem
		var sid := visual.get_instance_id()
		if not sprite_map.has(sid):
			sprite_map[sid] = {
				"ref": weakref(visual),
				"original_alpha": visual.modulate.a,
			}
		if not is_zero_approx(visual.modulate.a):
			var hidden_mod := visual.modulate
			hidden_mod.a = 0.0
			visual.modulate = hidden_mod


func _restore_bed_hidden_character(entry: Dictionary) -> void:
	var sprite_map: Dictionary = entry.get("sprites", {})
	for sprite_entry in sprite_map.values():
		var sref := sprite_entry.get("ref") as WeakRef
		var visual := sref.get_ref() as CanvasItem if sref != null else null
		if visual != null and is_instance_valid(visual):
			var restored_mod := visual.modulate
			restored_mod.a = float(sprite_entry.get("original_alpha", 1.0))
			visual.modulate = restored_mod


func _setup_zaxis_doors() -> void:
	_zaxis_doors_root = get_node_or_null(zaxis_doors_root_path) as Node2D
	if _zaxis_doors_root != null:
		_zaxis_doors_root.z_index = zaxis_doors_z_index
	_register_zaxis_door(&"bedroom", bedroom_interior_door_path, bedroom_zaxis_overlay_path)
	_register_zaxis_door(&"bathroom", bathroom_interior_door_path, bathroom_zaxis_overlay_path)
	_update_zaxis_doors()


func _register_zaxis_door(door_key: StringName, door_path: NodePath, overlay_path: NodePath) -> void:
	var door := get_node_or_null(door_path)
	var overlay := get_node_or_null(overlay_path) as Sprite2D
	if overlay != null:
		overlay.flip_h = false
		overlay.visible = false
		overlay.frame = ZAXIS_DOOR_FRAME_AJAR
	if door == null or overlay == null:
		return
	var anim_player := door.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var state_cb := Callable(self, "_on_zaxis_door_state_changed").bind(door_key)
	var anim_cb := Callable(self, "_on_zaxis_door_animation_started").bind(door_key)
	if door.has_signal(&"door_opened") and not door.is_connected(&"door_opened", state_cb):
		door.connect(&"door_opened", state_cb)
	if door.has_signal(&"door_closed") and not door.is_connected(&"door_closed", state_cb):
		door.connect(&"door_closed", state_cb)
	if anim_player != null and anim_player.has_signal(&"animation_started") and not anim_player.is_connected(&"animation_started", anim_cb):
		anim_player.connect(&"animation_started", anim_cb)
	_zaxis_doors[door_key] = {
		"door": door,
		"overlay": overlay,
		"anim_player": anim_player,
		"state_cb": state_cb,
		"anim_cb": anim_cb,
	}


func _disconnect_zaxis_doors() -> void:
	for entry in _zaxis_doors.values():
		var door := entry.get("door") as Node
		var anim_player := entry.get("anim_player") as AnimationPlayer
		var state_cb: Callable = entry.get("state_cb", Callable())
		var anim_cb: Callable = entry.get("anim_cb", Callable())
		if door != null and is_instance_valid(door) and state_cb.is_valid():
			if door.has_signal(&"door_opened") and door.is_connected(&"door_opened", state_cb):
				door.disconnect(&"door_opened", state_cb)
			if door.has_signal(&"door_closed") and door.is_connected(&"door_closed", state_cb):
				door.disconnect(&"door_closed", state_cb)
		if anim_player != null and is_instance_valid(anim_player) and anim_cb.is_valid():
			if anim_player.is_connected(&"animation_started", anim_cb):
				anim_player.disconnect(&"animation_started", anim_cb)
	_zaxis_doors.clear()


func _on_zaxis_door_state_changed(_door_id: StringName, door_key: StringName) -> void:
	_update_zaxis_door_visual(door_key)


func _on_zaxis_door_animation_started(_anim_name: StringName, door_key: StringName) -> void:
	_update_zaxis_door_visual(door_key)


func _update_zaxis_doors() -> void:
	if _zaxis_doors_root != null and is_instance_valid(_zaxis_doors_root):
		if _zaxis_doors_root.z_index != zaxis_doors_z_index:
			_zaxis_doors_root.z_index = zaxis_doors_z_index
	for door_key in _zaxis_doors.keys():
		_update_zaxis_door_visual(door_key)


func _update_zaxis_door_visual(door_key: StringName) -> void:
	var entry: Dictionary = _zaxis_doors.get(door_key, {})
	if entry.is_empty():
		return
	var door := entry.get("door") as Node
	var overlay := entry.get("overlay") as Sprite2D
	var anim_player := entry.get("anim_player") as AnimationPlayer
	if overlay == null or not is_instance_valid(overlay):
		return
	if overlay.flip_h:
		overlay.flip_h = false
	if door == null or not is_instance_valid(door):
		overlay.visible = false
		overlay.frame = ZAXIS_DOOR_FRAME_AJAR
		return

	var door_is_open := bool(door.get("_door_is_open"))
	var is_playing := anim_player != null and is_instance_valid(anim_player) and anim_player.is_playing()
	var current_anim := anim_player.current_animation if is_playing else &""

	if current_anim == &"open":
		var open_len := maxf(anim_player.current_animation_length, 0.001)
		var open_progress := clampf(anim_player.current_animation_position / open_len, 0.0, 1.0)
		overlay.visible = true
		overlay.frame = zaxis_frame_for_open_progress(open_progress)
		return

	if current_anim == &"close":
		var close_len := maxf(anim_player.current_animation_length, 0.001)
		var close_progress := clampf(anim_player.current_animation_position / close_len, 0.0, 1.0)
		if close_progress >= 1.0 and not door_is_open:
			overlay.visible = false
			overlay.frame = ZAXIS_DOOR_FRAME_AJAR
			return
		overlay.visible = true
		overlay.frame = zaxis_frame_for_close_progress(close_progress)
		return

	if door_is_open:
		overlay.visible = true
		overlay.frame = ZAXIS_DOOR_FRAME_OPEN
	else:
		overlay.visible = false
		overlay.frame = ZAXIS_DOOR_FRAME_AJAR
