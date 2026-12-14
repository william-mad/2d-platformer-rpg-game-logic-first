class_name DadTrainingSpot extends NpcNeedSpot
## Daily coaching is owned by the ordinary scheduler, not the one-time tutorial.
## The staged routine measures game minutes, so waiting during a story clock hold
## does not accidentally finish a real-time timer and send Dad wandering away.

const TRAINING_DEFINITION: NpcSpotDefinition = preload("res://data/npc_spots/dad_training.tres")
const HOME_SCENE := "res://scenes/testscenes/realhometest.tscn"

@export_group("Coaching Presentation")
## Point this at the existing dummy; no dummy/body/sprite dimensions are changed.
@export var practice_dummy_path: NodePath
@export_range(0.05, 1.0, 0.05, "suffix:s") var facing_refresh_seconds := 0.2
## Seated background actions always render behind walking characters (0 / Player 1)
## while remaining in front of the stone seat prop (-10) and background layers.
@export var seated_action_z_index: int = -7

var _facing_elapsed := 0.0
var _seated_dad_ref: WeakRef
var _has_saved_dad_z := false
var _saved_dad_z := 0


func _exit_tree() -> void:
	_restore_seated_dad_z()
	super._exit_tree()


func _process(delta: float) -> void:
	super._process(delta)
	refresh_seated_presentation_now()
	_facing_elapsed += delta
	if _facing_elapsed < facing_refresh_seconds:
		return
	_facing_elapsed = 0.0
	var dad := _resolve_live_dad()
	var dummy := get_node_or_null(practice_dummy_path) as Node2D
	if dad == null or dummy == null:
		return
	var dad_machine := dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
	if dad_machine == null or dad_machine.current_state == null:
		return
	# Dialogue/scripted claims may temporarily face Dad toward the player. Resume
	# coaching presentation only after normal RoutineTask ownership has returned.
	if dad_machine.has_scripted_control_claim():
		return
	if dad_machine.current_state.name != &"RoutineTask":
		return
	if dad_machine.get_routine_task_target() != self:
		return
	dad_machine.face_x_direction(dummy.global_position.x - dad.global_position.x)


func refresh_seated_presentation_now() -> void:
	var dad := _resolve_live_dad()
	if _is_dad_sharpening_here(dad):
		_apply_seated_dad_presentation(dad)
	else:
		_restore_seated_dad_z()


func is_dad_seated_sharpening() -> bool:
	return _has_saved_dad_z and _seated_dad_ref != null and is_instance_valid(_seated_dad_ref.get_ref())


func uses_aligned_routine_presentation() -> bool:
	return true


func _resolve_live_dad() -> Node2D:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations != null and locations.has_method("get_live_npc"):
		var live_dad := locations.call("get_live_npc", "dad") as Node2D
		if live_dad != null and is_instance_valid(live_dad):
			return live_dad
	var parent_node := get_parent()
	if parent_node != null:
		var sibling_dad := parent_node.get_node_or_null("DadNpc") as Node2D
		if sibling_dad != null and is_instance_valid(sibling_dad):
			return sibling_dad
	return null


func _is_dad_sharpening_here(dad: Node2D) -> bool:
	if dad == null or not is_instance_valid(dad) or not dad.is_inside_tree():
		return false
	var dad_machine := dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
	if dad_machine == null or dad_machine.current_state == null:
		return false
	var state_name := dad_machine.current_state.name
	var seat_radius := maxf(dad_machine.stop_distance, 32.0)
	if state_name == &"RoutineTask" and dad_machine.get_routine_task_target() == self:
		return absf(dad.global_position.x - global_position.x) <= seat_radius
	if state_name == &"ScriptedHold" and dad_machine.has_method("get_scripted_hold_animation"):
		if StringName(dad_machine.call("get_scripted_hold_animation")) == &"sharpen_blade":
			return absf(dad.global_position.x - global_position.x) <= maxf(seat_radius, 40.0)
	return false


func _apply_seated_dad_presentation(dad: Node2D) -> void:
	var prev_dad := _seated_dad_ref.get_ref() as Node2D if _seated_dad_ref != null else null
	if not _has_saved_dad_z or prev_dad != dad:
		_restore_seated_dad_z()
		_seated_dad_ref = weakref(dad)
		_saved_dad_z = dad.z_index
		_has_saved_dad_z = true
	dad.global_position.x = roundf(global_position.x)
	if dad.z_index != seated_action_z_index:
		dad.z_index = seated_action_z_index


func _restore_seated_dad_z() -> void:
	if _has_saved_dad_z and _seated_dad_ref != null:
		var dad := _seated_dad_ref.get_ref() as Node2D
		if dad != null and is_instance_valid(dad):
			dad.z_index = _saved_dad_z
	_has_saved_dad_z = false
	_saved_dad_z = 0
	_seated_dad_ref = null


static func complete_breakfast_departure(dad: Node2D, departure_door: NpcTravelDoor) -> bool:
	# Breakfast visibly walks Dad to the existing house exit first. Its owner must
	# release the temporary NPC claim before this handoff, allowing NpcLocations to
	# capture clean state and NpcWorldSimulation to create the real 07:40 activity.
	if not is_instance_valid(dad) or not is_instance_valid(departure_door):
		return false
	if not dad.is_inside_tree() or not departure_door.is_inside_tree():
		return false
	var locations := dad.get_node_or_null("/root/NpcLocations")
	var dad_machine := dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
	if locations == null or dad_machine == null or dad_machine.has_scripted_control_claim():
		return false
	if String(locations.call("get_npc_id", dad)) != "dad":
		return false
	if String(locations.call("get_current_scene_path")) != HOME_SCENE:
		return false
	if departure_door.target_scene_path != TRAINING_DEFINITION.scene_path:
		return false
	if absf(dad.global_position.x - departure_door.global_position.x) > maxf(dad_machine.stop_distance, 24.0):
		return false
	if not bool(locations.call("request_travel", dad, TRAINING_DEFINITION.scene_path)):
		return false
	# The unseen part of the 07:20 -> 07:40 story interval finishes his short yard
	# walk. Only an offscreen record is positioned; never teleport a live character.
	var record: Dictionary = locations.call("get_record_snapshot", "dad")
	record["last_position"] = TRAINING_DEFINITION.position
	record["spawn_random"] = false
	locations.call("update_simulated_record", "dad", record)
	return true
