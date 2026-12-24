class_name PlayerClone
extends CharacterBody2D

## Self-contained Mana Clone actor that reuses PlayerVisualRig (identical sprites
## & AnimationLibrary as Player) with an arcane shimmer, lives strictly in group
## &"player_clone" on non-blocking Layer 13, calms Mom via MomRelaxRadius, and
## runs a clean 4-state AI to help Mom with chores or assigned tasks.

signal dispersed(clone: PlayerClone)
signal task_work_stepped(task_id: StringName, work_done: float, remaining_work: float)
signal task_completed(task_id: StringName)

enum State {
	FOLLOW_OR_ASSIST_MOM,
	MOVE_TO_TASK,
	PERFORM_TASK,
	DISPERSE,
}

const CLONE_GROUP: StringName = &"player_clone"
const CLONE_COLLISION_LAYER: int = 4096 # Layer 13 (non-blocking player clone)
const CLONE_COLLISION_MASK: int = 513 # Layer 1 terrain + Layer 10 one-way platform
const MOTHER_CARE_PATH: String = "/root/MotherCareSystem"
const PLAYER_CLONE_SYSTEM_PATH: String = "/root/PlayerCloneSystem"

@export_range(40.0, 260.0, 2.0, "suffix:px/s") var walk_speed: float = 128.0
@export_range(0.0, 3000.0, 10.0, "suffix:px/s²") var gravity: float = 1500.0
@export_range(24.0, 180.0, 2.0, "suffix:px") var mom_follow_min_distance: float = 54.0
@export_range(40.0, 220.0, 2.0, "suffix:px") var mom_follow_max_distance: float = 112.0
@export_range(6.0, 48.0, 1.0, "suffix:px") var task_arrival_tolerance: float = 18.0
@export_range(0.25, 2.0, 0.05) var work_speed_multiplier: float = 0.85
@export_range(0.1, 2.0, 0.05, "suffix:s") var task_scan_interval: float = 0.45

@onready var visual_rig: PlayerVisualRig = $PlayerVisualRig

var ai_state: State = State.FOLLOW_OR_ASSIST_MOM
var assigned_task_id: StringName = &""
var _active_task_target: Node2D = null
var _task_scan_cooldown: float = 0.0
var _position_sync_elapsed: float = 0.0
var _dispersing: bool = false
var _work_anim_timer: float = 0.0
var _facing_left: bool = false


func _ready() -> void:
	if not is_in_group(String(CLONE_GROUP)):
		add_to_group(CLONE_GROUP)
	if is_in_group("player"):
		remove_from_group("player")
	collision_layer = CLONE_COLLISION_LAYER
	collision_mask = CLONE_COLLISION_MASK
	z_index = 0
	if visual_rig != null:
		visual_rig.set_arcane_shimmer(true)
		visual_rig.apply_facing_left(_facing_left)
		visual_rig.play_animation(&"idle")
		visual_rig.play_summon_flourish(0.36)


func _exit_tree() -> void:
	_release_active_task_target()


func configure_from_system(
	spawn_pos: Vector2,
	initial_facing_left: bool,
	task_id: StringName = &"",
	play_summon_fx: bool = true
) -> void:
	global_position = spawn_pos
	_facing_left = initial_facing_left
	assigned_task_id = task_id
	ai_state = State.FOLLOW_OR_ASSIST_MOM
	_dispersing = false
	_active_task_target = null
	_task_scan_cooldown = 0.0
	if visual_rig != null:
		visual_rig.set_arcane_shimmer(true)
		visual_rig.apply_facing_left(_facing_left)
		visual_rig.play_animation(&"idle")
		if play_summon_fx:
			visual_rig.play_summon_flourish(0.36)


func set_assigned_task_id(task_id: StringName) -> void:
	if assigned_task_id == task_id and _active_task_target != null and is_instance_valid(_active_task_target):
		return
	_release_active_task_target()
	assigned_task_id = task_id
	_task_scan_cooldown = 0.0
	if ai_state != State.DISPERSE:
		ai_state = State.FOLLOW_OR_ASSIST_MOM


func assign_task_target(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or not _target_can_clone_perform(target):
		return false
	_release_active_task_target()
	_active_task_target = target
	assigned_task_id = _resolve_target_task_id(target)
	if ai_state != State.DISPERSE:
		ai_state = State.MOVE_TO_TASK
	return true


func begin_disperse(immediate: bool = false) -> void:
	if _dispersing:
		return
	_dispersing = true
	ai_state = State.DISPERSE
	velocity.x = 0.0
	_release_active_task_target()
	if immediate or visual_rig == null:
		_finish_disperse()
		return
	visual_rig.play_animation(&"idle")
	visual_rig.play_disperse_flourish(0.32, Callable(self, "_finish_disperse"))


func is_dispersing() -> bool:
	return _dispersing or ai_state == State.DISPERSE


func is_working() -> bool:
	return ai_state == State.PERFORM_TASK and _active_task_target != null and is_instance_valid(_active_task_target)


func get_ai_state() -> State:
	return ai_state


func get_ai_state_name() -> StringName:
	match ai_state:
		State.FOLLOW_OR_ASSIST_MOM:
			return &"FOLLOW_OR_ASSIST_MOM"
		State.MOVE_TO_TASK:
			return &"MOVE_TO_TASK"
		State.PERFORM_TASK:
			return &"PERFORM_TASK"
		State.DISPERSE:
			return &"DISPERSE"
		_:
			return &"UNKNOWN"


func get_active_task_target() -> Node2D:
	if _active_task_target != null and is_instance_valid(_active_task_target):
		return _active_task_target
	return null


func get_current_animation() -> StringName:
	return visual_rig.get_current_animation() if visual_rig != null else &""


func get_active_visual_sprite() -> Sprite2D:
	return visual_rig.get_active_visual_sprite() if visual_rig != null else null


func apply_facing_left(is_left: bool) -> void:
	_facing_left = is_left
	if visual_rig != null:
		visual_rig.apply_facing_left(is_left)


func on_swapped_to_position(new_pos: Vector2, play_fx: bool = true) -> void:
	global_position = new_pos
	velocity = Vector2.ZERO
	# Preserve active task assignment so the clone smoothly resumes walking back
	# to its chore or Mom from the player's old position.
	if ai_state == State.PERFORM_TASK:
		if _active_task_target != null and is_instance_valid(_active_task_target):
			if _active_task_target.has_method("end_clone_work"):
				_active_task_target.call("end_clone_work", self)
			elif _active_task_target.has_method("unregister_active_worker"):
				_active_task_target.call("unregister_active_worker", self)
			ai_state = State.MOVE_TO_TASK
		else:
			ai_state = State.FOLLOW_OR_ASSIST_MOM
	_position_sync_elapsed = 0.0
	var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
	if clone_sys != null and clone_sys.has_method("update_live_clone_pose"):
		clone_sys.call("update_live_clone_pose", self, global_position, _facing_left)
	if play_fx and visual_rig != null:
		visual_rig.play_swap_flourish(0.30)


func _physics_process(delta: float) -> void:
	var safe_delta := clampf(delta, 0.0, 0.05)
	if not is_on_floor():
		velocity.y += gravity * safe_delta
	else:
		velocity.y = maxf(velocity.y, 0.0)

	match ai_state:
		State.DISPERSE:
			velocity.x = 0.0
		State.FOLLOW_OR_ASSIST_MOM:
			_step_follow_or_assist_mom(safe_delta)
		State.MOVE_TO_TASK:
			_step_move_to_task(safe_delta)
		State.PERFORM_TASK:
			_step_perform_task(safe_delta)

	move_and_slide()
	_update_locomotion_animation()
	_sync_live_pose_to_system(safe_delta)


func _step_follow_or_assist_mom(delta: float) -> void:
	_task_scan_cooldown = maxf(_task_scan_cooldown - delta, 0.0)
	if _task_scan_cooldown <= 0.0:
		_task_scan_cooldown = task_scan_interval
		var candidate := _find_task_target()
		if candidate != null:
			_active_task_target = candidate
			ai_state = State.MOVE_TO_TASK
			return

	var mom := _find_live_mom()
	if mom == null:
		velocity.x = 0.0
		return

	var dx := mom.global_position.x - global_position.x
	var abs_dx := absf(dx)
	if abs_dx > mom_follow_max_distance:
		var dir_x := -1.0 if dx < 0.0 else 1.0
		velocity.x = dir_x * walk_speed
		apply_facing_left(dir_x < 0.0)
	elif abs_dx < mom_follow_min_distance * 0.45:
		# Step slightly aside so the clone never stacks directly on top of Mom.
		var away_x := 1.0 if dx <= 0.0 else -1.0
		velocity.x = away_x * (walk_speed * 0.65)
		apply_facing_left(away_x < 0.0)
	else:
		velocity.x = 0.0
		if abs_dx > 8.0:
			apply_facing_left(dx < 0.0)


func _step_move_to_task(_delta: float) -> void:
	if _active_task_target == null or not is_instance_valid(_active_task_target) or not _target_can_clone_perform(_active_task_target):
		_release_active_task_target()
		ai_state = State.FOLLOW_OR_ASSIST_MOM
		velocity.x = 0.0
		return

	var target_pos := _get_target_work_position(_active_task_target)
	var dx := target_pos.x - global_position.x
	if absf(dx) <= task_arrival_tolerance:
		velocity.x = 0.0
		_work_anim_timer = 0.0
		ai_state = State.PERFORM_TASK
		return

	var dir_x := -1.0 if dx < 0.0 else 1.0
	velocity.x = dir_x * walk_speed
	apply_facing_left(dir_x < 0.0)


func _step_perform_task(delta: float) -> void:
	velocity.x = 0.0
	if _active_task_target == null or not is_instance_valid(_active_task_target):
		_release_active_task_target()
		ai_state = State.FOLLOW_OR_ASSIST_MOM
		return

	var task_id := _resolve_target_task_id(_active_task_target)
	if not _target_can_clone_perform(_active_task_target):
		_release_active_task_target()
		ai_state = State.FOLLOW_OR_ASSIST_MOM
		task_completed.emit(task_id)
		var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
		if clone_sys != null and clone_sys.has_method("on_live_task_completed"):
			clone_sys.call("on_live_task_completed", task_id)
		return

	_work_anim_timer += delta
	var work_done := 0.0
	if _active_task_target.has_method("step_clone_work"):
		work_done = float(_active_task_target.call("step_clone_work", delta, self, work_speed_multiplier))
	elif _active_task_target.has_method("apply_worker_work_progress"):
		work_done = absf(float(_active_task_target.call("apply_worker_work_progress", self, delta, work_speed_multiplier)))

	var remaining := 0.0
	if _active_task_target.has_method("get_work_needed"):
		remaining = float(_active_task_target.call("get_work_needed"))
	if work_done > 0.0:
		task_work_stepped.emit(task_id, work_done, remaining)
		var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
		if clone_sys != null and clone_sys.has_method("on_live_task_progress"):
			clone_sys.call("on_live_task_progress", task_id, work_done, remaining, _active_task_target)

	if not _target_can_clone_perform(_active_task_target):
		_release_active_task_target()
		ai_state = State.FOLLOW_OR_ASSIST_MOM
		task_completed.emit(task_id)
		var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
		if clone_sys != null and clone_sys.has_method("on_live_task_completed"):
			clone_sys.call("on_live_task_completed", task_id)


func _update_locomotion_animation() -> void:
	if visual_rig == null:
		return
	if ai_state == State.DISPERSE:
		visual_rig.play_animation(&"idle")
		return
	if not is_on_floor() and velocity.y > 40.0:
		visual_rig.play_animation(&"fall")
		return
	if ai_state == State.PERFORM_TASK:
		var work_anim := &"crouch"
		if _active_task_target != null and is_instance_valid(_active_task_target):
			if _active_task_target.has_method("get_clone_work_animation"):
				var custom_anim := StringName(String(_active_task_target.call("get_clone_work_animation")))
				if custom_anim != &"" and visual_rig.has_animation(custom_anim):
					work_anim = custom_anim
			elif _active_task_target.has_method("is_table_eat_seat") and bool(_active_task_target.call("is_table_eat_seat")):
				work_anim = &"sit"
		visual_rig.play_animation(work_anim)
		return
	if absf(velocity.x) > 8.0:
		visual_rig.play_animation(&"walk")
	else:
		visual_rig.play_animation(&"idle")


func _find_task_target() -> Node2D:
	var candidates: Array[Node2D] = []
	for group_name in ["clone_task_target", "npc_work_spot"]:
		for node in get_tree().get_nodes_in_group(group_name):
			var node_2d := node as Node2D
			if node_2d == null or not is_instance_valid(node_2d) or candidates.has(node_2d):
				continue
			if not _target_can_clone_perform(node_2d):
				continue
			candidates.append(node_2d)

	if candidates.is_empty():
		return null

	if assigned_task_id != &"":
		for candidate: Node2D in candidates:
			if _resolve_target_task_id(candidate) == assigned_task_id:
				return candidate
		return null

	var best: Node2D = null
	var best_dist := INF
	for candidate: Node2D in candidates:
		var dist := global_position.distance_to(_get_target_work_position(candidate))
		if dist < best_dist:
			best_dist = dist
			best = candidate
	return best


func _target_can_clone_perform(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return false
	if target.has_method("can_clone_perform"):
		return bool(target.call("can_clone_perform", self))
	if target.has_method("can_player_work"):
		return bool(target.call("can_player_work", self))
	return false


func _get_target_work_position(target: Node2D) -> Vector2:
	if target == null or not is_instance_valid(target):
		return global_position
	if target.has_method("get_clone_work_position"):
		return Vector2(target.call("get_clone_work_position", self))
	if target.has_method("get_worker_target_global_position"):
		return Vector2(target.call("get_worker_target_global_position", self))
	return target.global_position


func _resolve_target_task_id(target: Node2D) -> StringName:
	if target == null or not is_instance_valid(target):
		return &""
	if target.has_method("get_clone_task_id"):
		var id := StringName(String(target.call("get_clone_task_id")))
		if id != &"":
			return id
	var raw_spot_id = target.get("spot_id")
	if raw_spot_id != null and not String(raw_spot_id).strip_edges().is_empty():
		return StringName(String(raw_spot_id).strip_edges())
	return StringName(target.name)


func _release_active_task_target() -> void:
	if _active_task_target != null and is_instance_valid(_active_task_target):
		if _active_task_target.has_method("end_clone_work"):
			_active_task_target.call("end_clone_work", self)
		elif _active_task_target.has_method("unregister_active_worker"):
			_active_task_target.call("unregister_active_worker", self)
	_active_task_target = null


func _find_live_mom() -> Node2D:
	var mother_care := get_node_or_null(MOTHER_CARE_PATH)
	if mother_care != null and mother_care.has_method("get_npc_bridge"):
		var bridge := mother_care.call("get_npc_bridge") as Node
		if bridge != null and bridge.has_method("find_live_mom"):
			var live_mom := bridge.call("find_live_mom") as Node2D
			if live_mom != null and is_instance_valid(live_mom):
				return live_mom
	for candidate in get_tree().get_nodes_in_group("npc"):
		var npc_2d := candidate as Node2D
		if npc_2d == null or not is_instance_valid(npc_2d):
			continue
		if npc_2d.get_node_or_null("MomRelaxRadius") != null:
			return npc_2d
		if String(npc_2d.name).to_lower().contains("mom"):
			return npc_2d
	return null


func _sync_live_pose_to_system(delta: float) -> void:
	_position_sync_elapsed += delta
	if _position_sync_elapsed < 0.15:
		return
	_position_sync_elapsed = 0.0
	var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
	if clone_sys != null and clone_sys.has_method("update_live_clone_pose"):
		clone_sys.call("update_live_clone_pose", self, global_position, _facing_left)


func _finish_disperse() -> void:
	dispersed.emit(self)
	if is_inside_tree():
		queue_free()
