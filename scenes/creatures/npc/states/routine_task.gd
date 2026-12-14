class_name NpcStateRoutineTask extends NpcState

const Stages = preload("res://scripts/systems/npc_routine_stage_policy.gd")
const TaskPlane = preload("res://scripts/visual/character_task_plane.gd")

@export var routine_target_path: NodePath
@export var routine_value_name: StringName = &""
@export var default_animation_name: StringName = &"routine_task"
@export var default_duration_seconds: float = 3.0
@export_range(0.0, 1440.0, 1.0, "suffix:min") var default_game_minutes: float = 30.0
@export_range(-100.0, 100.0, 0.1, "suffix:/h") var default_value_delta_per_game_hour: float = 0.0
@export var default_finish_when_value_sated: bool = true
@export var progress_tick_seconds: float = 1.0
@export var task_plane_z_index: int = -2
@export_range(0.0, 16.0, 1.0, "suffix:px") var task_plane_lift_px: float = 3.0

var active_routine_target: Node2D
var routine_timer: float = 0.0
var total_routine_seconds: float = 0.0
var progress_elapsed: float = 0.0
var active_value_name: StringName = &""
var active_value_delta_per_game_hour: float = 0.0
var active_finish_when_value_sated: bool = true
var warned_resolution_failures: Dictionary = {}
var staged_definition: NpcSpotDefinition
var stage_checkpoint: Dictionary = {}
var stage_animation_id: StringName = &""
var _task_plane_active: bool = false
var _saved_task_plane_z: int = 0
var _task_plane_lift_store: Dictionary = {}


func on_action_session_refreshed() -> void:
	active_routine_target = machine.get_routine_task_target()


func enter() -> void:
	super.enter()
	var exact_target_bound := _active_routine_is_exact_target_bound()
	active_routine_target = _resolve_routine_target()
	progress_elapsed = 0.0
	staged_definition = null
	stage_checkpoint = {}
	stage_animation_id = &""

	if active_routine_target == null:
		routine_timer = 0.0
		if exact_target_bound:
			next_state = get_state(&"Idle")
		else:
			machine.call_deferred("request_state", &"Idle", null, "missing_routine_task_spot", 20)
		return

	if not is_close_to(active_routine_target.global_position, machine.stop_distance):
		_clear_task_plane_presentation()
		machine.call_deferred(
			"request_active_action_approach", action_session_id, "walk_to_routine_task", 20
		)
		return

	_begin_routine_task(active_routine_target)


func exit() -> void:
	_clear_task_plane_presentation()
	super.exit()


func physics_process(delta: float) -> NpcState:
	if not action_session_is_current():
		return reconcile_invalid_action_session()
	stop_horizontal()

	if _active_routine_is_exact_target_bound():
		active_routine_target = _resolve_routine_target()
		if active_routine_target == null:
			return reconcile_invalid_action_session()
	else:
		if active_routine_target == null or not is_instance_valid(active_routine_target):
			active_routine_target = _resolve_routine_target()
			if active_routine_target == null:
				_clear_routine_target()
				return get_state(&"Idle")

		if not _target_can_be_used(active_routine_target):
			_clear_routine_target()
			active_routine_target = _resolve_routine_target()
			if active_routine_target == null:
				return get_state(&"Idle")

	if not is_close_to(active_routine_target.global_position, machine.stop_distance):
		_clear_task_plane_presentation()
		machine.begin_active_action_approach(action_session_id)
		return get_state(&"MoveToTarget")

	_sync_task_plane_presentation(active_routine_target)

	if staged_definition != null:
		return _process_staged_routine(delta)

	if routine_timer <= 0.0:
		_begin_routine_task(active_routine_target)
		if staged_definition != null:
			return _process_staged_routine(delta)

	routine_timer -= delta
	_apply_routine_progress(delta)

	if routine_timer <= 0.0 or _routine_value_is_sated():
		_clear_routine_target()
		return get_state(&"Idle")

	return next_state


func _begin_routine_task(routine_target: Node2D) -> void:
	stop_horizontal()
	if routine_target.has_method("get_routine_task_definition"):
		var definition := routine_target.call("get_routine_task_definition") as NpcSpotDefinition
		if Stages.supports(definition):
			staged_definition = definition
			stage_checkpoint = Stages.for_activity(definition, machine.get_active_action_descriptor())
			total_routine_seconds = machine.get_real_seconds_for_game_minutes(Stages.total_minutes(definition), default_duration_seconds)
			_update_stage_presentation()
			_sync_task_plane_presentation(routine_target)
			return
	active_value_name = _get_task_value_name(routine_target)
	active_value_delta_per_game_hour = _get_task_value_delta_per_game_hour(routine_target)
	active_finish_when_value_sated = _get_task_finish_when_value_sated(routine_target)
	routine_timer = _get_task_duration_seconds(routine_target)
	total_routine_seconds = maxf(routine_timer, 0.001)
	_play_routine_animation(routine_target)
	_sync_task_plane_presentation(routine_target)


func _process_staged_routine(delta: float) -> NpcState:
	if Stages.completed(staged_definition, stage_checkpoint):
		_clear_routine_target()
		return get_state(&"Idle")
	progress_elapsed += maxf(delta, 0.0)
	if progress_elapsed < maxf(progress_tick_seconds, 0.1):
		return next_state
	var minutes := machine.get_game_hours_for_real_seconds(progress_elapsed) * 60.0
	var result := Stages.advance(staged_definition, stage_checkpoint, minutes)
	if not machine.update_active_action_metadata(action_session_id, {Stages.CHECKPOINT_KEY: result.checkpoint}, "", false):
		return reconcile_invalid_action_session()
	progress_elapsed = 0.0
	stage_checkpoint = result.checkpoint
	# Metadata is committed before value signals can cause an interruption. The
	# terminal session descriptor therefore retains exactly the applied interval.
	if not (result.value_deltas as Dictionary).is_empty():
		machine.apply_value_delta(result.value_deltas, null, false)
	machine.update_active_action_metadata(action_session_id, {Stages.CHECKPOINT_KEY: stage_checkpoint})
	if not action_session_is_current():
		return reconcile_invalid_action_session()
	_update_stage_presentation()
	if Stages.completed(staged_definition, stage_checkpoint):
		_clear_routine_target()
		return get_state(&"Idle")
	return next_state


func _update_stage_presentation() -> void:
	routine_timer = machine.get_real_seconds_for_game_minutes(
		maxf(Stages.total_minutes(staged_definition) - float(stage_checkpoint.elapsed_game_minutes), 0.0), 0.0
	)
	var stage := Stages.stage_at(staged_definition, stage_checkpoint)
	if stage != null and stage.stage_id != stage_animation_id:
		stage_animation_id = stage.stage_id
		var animation := stage.animation_name if stage.animation_name != &"" else staged_definition.routine_animation_name
		if animation != &"":
			play_animation(animation)


func get_stage_debug_descriptor() -> Dictionary:
	return {"stage_id": String(stage_animation_id), "checkpoint": stage_checkpoint.duplicate(true)} if staged_definition != null else {}


func _resolve_routine_target() -> Node2D:
	if machine == null:
		return null
	var descriptor: Dictionary = machine.get_active_action_descriptor()
	if _descriptor_is_exact_target_bound(descriptor):
		return _resolve_exact_routine_target(descriptor)

	var assigned_target := machine.get_routine_task_target()
	if _target_can_be_used(assigned_target):
		return assigned_target

	if String(routine_target_path) != "" and machine.npc != null:
		var configured_target := machine.npc.get_node_or_null(routine_target_path) as Node2D
		if _target_can_be_used(configured_target):
			machine.set_action_target(&"RoutineTask", configured_target, action_session_id)
			return configured_target

	machine.set_action_target(&"RoutineTask", null, action_session_id)
	var closest_spot := find_closest_need_spot(&"RoutineTask", routine_value_name)
	if closest_spot != null:
		machine.set_action_target(&"RoutineTask", closest_spot, action_session_id)

	return closest_spot


func _resolve_exact_routine_target(descriptor: Dictionary) -> Node2D:
	var expected_scene := _descriptor_expected_scene(descriptor)
	var actual_scene := _get_current_scene_path()
	if not expected_scene.is_empty() and actual_scene != expected_scene:
		_fail_exact_routine_action(
			"routine_wrong_scene", descriptor, expected_scene, actual_scene
		)
		return null

	var assigned_target := machine.get_active_action_target()
	var expected_spot := _descriptor_expected_spot(descriptor)
	if (
		assigned_target == null
		or not is_instance_valid(assigned_target)
		or not _target_matches_expected_spot(assigned_target, expected_spot)
		or not _target_can_be_used(assigned_target, descriptor)
	):
		_fail_exact_routine_action(
			"scheduled_routine_spot_missing", descriptor, expected_scene, actual_scene
		)
		return null
	return assigned_target


func _target_can_be_used(routine_target: Node2D, descriptor: Dictionary = {}) -> bool:
	if routine_target == null or not is_instance_valid(routine_target):
		return false
	if routine_target.has_method("can_serve_npc_need"):
		return bool(routine_target.call(
			"can_serve_npc_need",
			npc,
			&"RoutineTask",
			_descriptor_intended_value_name(descriptor)
		))

	return true


func _active_routine_is_exact_target_bound() -> bool:
	if machine == null or action_session_id.is_empty():
		return false
	if machine.get_active_action_session_id() != action_session_id:
		return false
	return _descriptor_is_exact_target_bound(machine.get_active_action_descriptor())


func _descriptor_is_exact_target_bound(descriptor: Dictionary) -> bool:
	if String(descriptor.get("action_kind", "")) != "RoutineTask":
		return false
	var metadata = descriptor.get("metadata", {})
	return (
		String(descriptor.get("source", "")) == "schedule"
		or not _descriptor_expected_spot(descriptor).is_empty()
		or _dictionary_has_nonempty_value(
			descriptor, ["activity_id", "scheduled_activity_id", "schedule_activity_id"]
		)
		or (
			metadata is Dictionary
			and _dictionary_has_nonempty_value(
				metadata, ["activity_id", "scheduled_activity_id", "schedule_activity_id"]
			)
		)
		or not _descriptor_expected_scene(descriptor).is_empty()
	)


func _descriptor_expected_spot(descriptor: Dictionary) -> String:
	var spot_id := String(descriptor.get("spot_id", "")).strip_edges()
	if not spot_id.is_empty():
		return spot_id
	var metadata = descriptor.get("metadata", {})
	return String(metadata.get("spot_id", "")).strip_edges() if metadata is Dictionary else ""


func _descriptor_expected_scene(descriptor: Dictionary) -> String:
	var scene_path := String(descriptor.get(
		"scene_path", descriptor.get("target_scene_path", "")
	)).strip_edges()
	if not scene_path.is_empty():
		return scene_path
	var metadata = descriptor.get("metadata", {})
	if not (metadata is Dictionary):
		return ""
	return String(metadata.get(
		"scene_path", metadata.get("target_scene_path", "")
	)).strip_edges()


func _descriptor_intended_value_name(descriptor: Dictionary) -> StringName:
	var value_name := String(descriptor.get("value_name", "")).strip_edges()
	var metadata = descriptor.get("metadata", {})
	if value_name.is_empty() and metadata is Dictionary:
		value_name = String(metadata.get("value_name", "")).strip_edges()
	return StringName(value_name) if not value_name.is_empty() else routine_value_name


func _dictionary_has_nonempty_value(dictionary: Dictionary, keys: Array[String]) -> bool:
	for key in keys:
		if not String(dictionary.get(key, "")).strip_edges().is_empty():
			return true
	return false


func _target_matches_expected_spot(routine_target: Node2D, expected_spot: String) -> bool:
	if expected_spot.is_empty():
		return true
	return NpcActivityIdentity.get_persistent_spot_id(
		routine_target, &"RoutineTask"
	) == expected_spot


func _get_current_scene_path() -> String:
	if npc != null and is_instance_valid(npc) and npc.is_inside_tree():
		var scene_tree := npc.get_tree()
		if scene_tree != null and scene_tree.current_scene != null:
			var scene_path := String(scene_tree.current_scene.scene_file_path).strip_edges()
			if not scene_path.is_empty():
				return scene_path
	var locations := get_node_or_null("/root/NpcLocations")
	if locations != null and locations.has_method("get_current_scene_path"):
		return String(locations.call("get_current_scene_path")).strip_edges()
	return ""


func _fail_exact_routine_action(
	reason: String,
	descriptor: Dictionary,
	expected_scene: String,
	actual_scene: String
) -> void:
	if machine == null or action_session_id.is_empty():
		return
	if machine.get_active_action_session_id() != action_session_id:
		return
	var warning_key := "%s|%s" % [action_session_id, reason]
	if OS.is_debug_build() and not warned_resolution_failures.has(warning_key):
		warned_resolution_failures[warning_key] = true
		push_warning(
			"RoutineTask target failure: npc=%s session=%s expected_spot=%s expected_scene=%s actual_scene=%s reason=%s" % [
				_get_npc_label(), action_session_id, _descriptor_expected_spot(descriptor),
				expected_scene, actual_scene, reason,
			]
		)
	machine.fail_active_action(action_session_id, reason)


func _get_npc_label() -> String:
	if npc != null and is_instance_valid(npc):
		if npc.has_method("get_npc_location_id"):
			var npc_id := String(npc.call("get_npc_location_id")).strip_edges()
			if not npc_id.is_empty():
				return "%s(%s)" % [npc.name, npc_id]
		return String(npc.name)
	return "unknown"


func _apply_routine_progress(delta: float) -> void:
	progress_elapsed += delta
	var tick_seconds := maxf(progress_tick_seconds, 0.0)
	if tick_seconds > 0.0 and progress_elapsed < tick_seconds:
		return

	var progress_delta := progress_elapsed
	progress_elapsed = 0.0
	if active_value_name == &"" or is_equal_approx(active_value_delta_per_game_hour, 0.0):
		return

	var game_hours := machine.get_game_hours_for_real_seconds(progress_delta)
	if game_hours <= 0.0:
		return

	machine.apply_value_delta(
		{String(active_value_name): active_value_delta_per_game_hour * game_hours},
		null,
		false
	)


func _routine_value_is_sated() -> bool:
	if not active_finish_when_value_sated or active_value_name == &"":
		return false
	if is_equal_approx(active_value_delta_per_game_hour, 0.0):
		return false

	var current_value := machine.get_value(active_value_name)
	if active_value_delta_per_game_hour < 0.0:
		return current_value <= _get_task_value_minimum(active_routine_target)

	return current_value >= _get_task_value_maximum(active_routine_target)


func _clear_routine_target() -> void:
	_clear_task_plane_presentation()
	if machine != null:
		machine.set_action_target(&"RoutineTask", null, action_session_id)
	active_routine_target = null
	routine_timer = 0.0
	progress_elapsed = 0.0


func _uses_aligned_routine_presentation(routine_target: Node2D) -> bool:
	if routine_target == null or not is_instance_valid(routine_target):
		return false
	if (
		routine_target.has_method("uses_aligned_routine_presentation")
		and bool(routine_target.call("uses_aligned_routine_presentation"))
	):
		return true
	if stage_animation_id in [&"shower", &"sharpen_blade"]:
		return true
	var task_anim := _get_task_animation_name(routine_target)
	return task_anim in [&"shower", &"sharpen_blade"]


func _sync_task_plane_presentation(routine_target: Node2D) -> void:
	if npc == null or not is_instance_valid(npc) or _uses_aligned_routine_presentation(routine_target):
		_clear_task_plane_presentation()
		return
	if not _task_plane_active:
		_saved_task_plane_z = npc.z_index
		_task_plane_active = true
	if npc.z_index != task_plane_z_index:
		npc.z_index = task_plane_z_index
	if task_plane_lift_px > 0.0:
		TaskPlane.apply_visual_lift(npc, task_plane_lift_px, _task_plane_lift_store)


func _clear_task_plane_presentation() -> void:
	TaskPlane.restore_visual_lift(_task_plane_lift_store)
	if _task_plane_active and npc != null and is_instance_valid(npc):
		npc.z_index = _saved_task_plane_z
	_task_plane_active = false
	_saved_task_plane_z = 0


func _play_routine_animation(routine_target: Node2D) -> void:
	var task_animation := _get_task_animation_name(routine_target)
	if task_animation != &"":
		play_animation(task_animation)


func _get_task_animation_name(routine_target: Node) -> StringName:
	var value = _call_or_get(routine_target, &"get_routine_task_animation_name", &"routine_animation_name", default_animation_name)
	var animation := StringName(String(value))
	if animation != &"":
		return animation
	return animation_name


func _get_task_duration_seconds(routine_target: Node) -> float:
	var game_minutes := float(_call_or_get(
		routine_target,
		&"get_routine_task_game_minutes",
		&"routine_game_minutes",
		default_game_minutes
	))
	return maxf(machine.get_real_seconds_for_game_minutes(game_minutes, default_duration_seconds), 0.001)


func _get_task_value_name(routine_target: Node) -> StringName:
	var value = _call_or_get(routine_target, &"get_routine_task_value_name", &"value_name", routine_value_name)
	return StringName(String(value))


func _get_task_value_delta_per_game_hour(routine_target: Node) -> float:
	return float(_call_or_get(
		routine_target,
		&"get_routine_task_value_delta_per_game_hour",
		&"routine_value_delta_per_game_hour",
		default_value_delta_per_game_hour
	))


func _get_task_finish_when_value_sated(routine_target: Node) -> bool:
	return bool(_call_or_get(
		routine_target,
		&"get_routine_task_finish_when_value_sated",
		&"routine_finish_when_value_sated",
		default_finish_when_value_sated
	))


func _get_task_value_minimum(routine_target: Node) -> float:
	return float(_get_property_if_present(routine_target, &"value_min", 0.0))


func _get_task_value_maximum(routine_target: Node) -> float:
	return float(_get_property_if_present(routine_target, &"value_max", 100.0))


func _call_or_get(object: Node, method_name: StringName, property_name: StringName, fallback):
	if object != null and object.has_method(method_name):
		return object.call(method_name)

	return _get_property_if_present(object, property_name, fallback)


func _get_property_if_present(object: Object, property_name: StringName, fallback):
	if object == null:
		return fallback

	for property in object.get_property_list():
		if String(property.get("name", "")) == String(property_name):
			return object.get(property_name)

	return fallback
