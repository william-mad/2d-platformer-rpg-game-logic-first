class_name RealHomeHouseLayers extends Node

## Coordinates interactive visual layers for RealHomeTest:
## 1) Per-door knob-turn rattle overlays (`layout_house_interactable1(1)`) played
##    individually whenever Mom's bedroom door or Maid's bedroom door is tried.
## 2) Dynamic `oc1` (Over Character 1) depth for the kitchen dining table so the
##    table renders in front of characters ONLY while they perform seated/eating
##    actions at the table, while walking characters stay in front of the table.

const CHARACTER_GROUPS: Array[StringName] = [&"player", &"npc", &"social_npc"]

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
@export var first_floor_min_y: float = 120.0
@export var oc1_table_z_index: int = -6
@export var oc1_seated_character_z_index: int = -7

var _door_overlays: Dictionary = {}
var _door_timers: Dictionary = {}
var _oc1_sprite: Sprite2D
var _first_breakfast: Node
var _seated_characters: Dictionary = {}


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

	_connect_door_sources(&"mom", mom_door_sources)
	_connect_door_sources(&"maid", maid_door_sources)

	var host := get_parent()
	if host != null:
		SpriteNormalMapBinder.apply_to_subtree(host)
		if not host.child_entered_tree.is_connected(_on_host_child_entered_tree):
			host.child_entered_tree.connect(_on_host_child_entered_tree)


func _process(delta: float) -> void:
	_update_door_knob_animations(delta)
	_update_oc1_character_layering()


func _exit_tree() -> void:
	var host := get_parent()
	if host != null and host.child_entered_tree.is_connected(_on_host_child_entered_tree):
		host.child_entered_tree.disconnect(_on_host_child_entered_tree)
	for entry in _seated_characters.values():
		_restore_character_z(entry)
	_seated_characters.clear()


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

	var active_ids: Dictionary = {}
	for group_name in CHARACTER_GROUPS:
		for candidate in get_tree().get_nodes_in_group(group_name):
			var character := candidate as Node2D
			if character == null or not is_instance_valid(character):
				continue
			if not host.is_ancestor_of(character):
				continue
			var cid := character.get_instance_id()
			if active_ids.has(cid):
				continue
			if _is_character_performing_table_action(character):
				active_ids[cid] = character
				_apply_seated_z(character)

	for tracked_id in _seated_characters.keys():
		if active_ids.has(tracked_id):
			continue
		_restore_character_z(_seated_characters[tracked_id])
		_seated_characters.erase(tracked_id)


func _is_character_performing_table_action(character: Node2D) -> bool:
	var pos := character.global_position
	if pos.y < first_floor_min_y or pos.x < table_zone_x_min or pos.x > table_zone_x_max:
		return false

	if character.is_in_group(&"player"):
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
