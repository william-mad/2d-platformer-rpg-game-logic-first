class_name NpcStateRest extends NpcState

@export var rest_target_path: NodePath
@export var rest_value_name: StringName = &"tired"
@export_range(0.0, 100.0, 0.1) var tired_floor: float = 40.0
@export_range(0.0, 1.0, 0.01) var rest_in_place_chance: float = 0.0

@export_group("Bench Sitting")
@export var bench_sit_animation_name: StringName = &"rest_sit"
@export var bench_sit_occasional_animation_name: StringName = &"rest_sit_page_flip"
@export var bench_sit_sprite_offset: Vector2 = Vector2(0.0, 2.0)
@export_range(0.5, 60.0, 0.1, "suffix:s") var occasional_animation_min_interval: float = 4.0
@export_range(0.5, 60.0, 0.1, "suffix:s") var occasional_animation_max_interval: float = 9.0

@export_group("Couch Resting")
@export var couch_pose_loop_animations: Array[StringName] = [
	&"rest_couch_1",
	&"rest_couch_2",
	&"rest_couch_3",
]
@export var couch_pose_occasional_animations: Dictionary = {
	&"rest_couch_2": &"rest_couch_2_occasional",
}
@export var couch_pose_sprite_offsets: Dictionary = {
	&"rest_couch_1": Vector2(0.0, 0.0),
	&"rest_couch_2": Vector2(0.0, 4.0),
	&"rest_couch_3": Vector2(0.0, 3.0),
}
@export_range(0.5, 60.0, 0.1, "suffix:s") var couch_occasional_min_interval: float = 4.0
@export_range(0.5, 60.0, 0.1, "suffix:s") var couch_occasional_max_interval: float = 9.0
# Sits between HouseInteractable2 (sofa, z=-8) and HouseInteractableOC1 (-6) / walking Player (0).
@export var couch_rest_z_index: int = -7

var active_rest_target: Node2D
var resting_in_place: bool = false
var choice_rng := RandomNumberGenerator.new()

var _active_rest_pose_mode: StringName = &""
var _aligned_rest_target: Node2D = null
var _active_loop_animation_name: StringName = &""
var _active_occasional_animation_name: StringName = &""
var _active_pose_sprite_offset: Vector2 = Vector2.ZERO
var _playing_occasional_animation: bool = false
var _occasional_timer: float = 0.0
var _occasional_remaining_seconds: float = 0.0
var _has_saved_sprite_offset: bool = false
var _saved_sprite_offset: Vector2 = Vector2.ZERO
var _aligned_sprite: Sprite2D = null
var _has_saved_npc_z_index: bool = false
var _saved_npc_z_index: int = 0
var _z_adjusted_npc: Node2D = null


func on_action_session_refreshed() -> void:
	active_rest_target = machine.get_rest_target()
	resting_in_place = active_rest_target == null


func init() -> void:
	choice_rng.randomize()


func enter() -> void:
	# Chooses an assigned/preferred rest spot or occasionally rests where the NPC stands.
	begin_enter_without_animation()
	_clear_custom_rest_presentation()
	_breadcrumb(
		"npc_rest:enter",
		"%s tired=%.2f" % [_npc_label(), machine.get_value(rest_value_name)]
	)
	if _rest_state_disabled():
		_breadcrumb("npc_rest:disabled", _npc_label())
		active_rest_target = null
		resting_in_place = false
		next_state = get_state(&"Idle")
		stop_horizontal()
		return

	active_rest_target = _resolve_rest_target()
	resting_in_place = active_rest_target == null
	if active_rest_target != null and not is_close_to(active_rest_target.global_position, machine.stop_distance):
		if animation_name != &"":
			play_animation(animation_name)
		_breadcrumb("npc_rest:walk_to_target", "%s -> %s" % [_npc_label(), active_rest_target.name])
		machine.call_deferred(
			"request_active_action_approach", action_session_id, "walk_to_rest", 20
		)
		return

	stop_horizontal()
	var pose_mode := _get_rest_pose_mode(active_rest_target)
	if pose_mode != &"":
		_enter_custom_rest_presentation(active_rest_target, pose_mode)
	elif animation_name != &"":
		play_animation(animation_name)


func exit() -> void:
	_clear_custom_rest_presentation()
	_breadcrumb(
		"npc_rest:exit",
		"%s tired=%.2f in_place=%s" % [
			_npc_label(),
			machine.get_value(rest_value_name),
			str(resting_in_place),
		]
	)
	super.exit()


func physics_process(delta: float) -> NpcState:
	if not action_session_is_current():
		return reconcile_invalid_action_session()
	# The state machine's 10-second fatigue tick lowers tired while this state remains active.
	stop_horizontal()

	if active_rest_target != null and not _target_can_be_rested_at(active_rest_target):
		_breadcrumb("npc_rest:target_rejected", "%s %s" % [_npc_label(), active_rest_target.name])
		machine.set_action_target(&"Rest", null, action_session_id)
		active_rest_target = _resolve_rest_target()
		resting_in_place = active_rest_target == null

	if active_rest_target != null and not is_close_to(active_rest_target.global_position, machine.stop_distance):
		_clear_custom_rest_presentation()
		machine.begin_active_action_approach(action_session_id)
		return get_state(&"MoveToTarget")

	if rest_value_name == &"" or machine.get_value(rest_value_name) <= tired_floor:
		machine.set_action_target(&"Rest", null, action_session_id)
		return get_state(&"Idle")

	_update_custom_rest_presentation(delta)
	return next_state


func can_continue_during_talk() -> bool:
	if rest_value_name == &"" or machine.get_value(rest_value_name) <= tired_floor:
		return false
	if active_rest_target == null:
		return resting_in_place
	return (
		is_instance_valid(active_rest_target)
		and _target_can_be_rested_at(active_rest_target)
		and is_close_to(active_rest_target.global_position, machine.stop_distance)
	)


func process_talk_overlay(delta: float) -> StringName:
	stop_horizontal()
	if rest_value_name == &"" or machine.get_value(rest_value_name) <= tired_floor:
		machine.set_action_target(&"Rest", null, action_session_id)
		return &"Idle"
	if active_rest_target == null:
		_clear_custom_rest_presentation()
		return &"Rest" if resting_in_place else &"Idle"
	if not is_instance_valid(active_rest_target) or not _target_can_be_rested_at(active_rest_target):
		_clear_custom_rest_presentation()
		machine.set_action_target(&"Rest", null, action_session_id)
		return &"Idle"
	if not is_close_to(active_rest_target.global_position, machine.stop_distance):
		_clear_custom_rest_presentation()
		machine.begin_active_action_approach(action_session_id)
		return &"MoveToTarget"
	_update_custom_rest_presentation(delta)
	return &"Rest"


func resume_presentation_after_talk_overlay() -> void:
	if _active_rest_pose_mode != &"" and _get_rest_pose_mode(active_rest_target) == _active_rest_pose_mode:
		var clip := (
			_active_occasional_animation_name
			if _playing_occasional_animation and _active_occasional_animation_name != &""
			else _active_loop_animation_name
		)
		if clip != &"":
			play_animation(clip)
			_advance_animation_player_zero()
		_sync_custom_rest_alignment(active_rest_target)
		return
	super.resume_presentation_after_talk_overlay()


func is_bench_sitting() -> bool:
	return _active_rest_pose_mode == &"bench"


func is_couch_resting() -> bool:
	return _active_rest_pose_mode == &"couch"


func get_active_rest_pose_animation() -> StringName:
	return _active_loop_animation_name


func is_playing_occasional_bench_animation() -> bool:
	return _active_rest_pose_mode == &"bench" and _playing_occasional_animation


func is_playing_occasional_rest_animation() -> bool:
	return _active_rest_pose_mode != &"" and _playing_occasional_animation


func select_couch_pose(loop_animation_name: StringName) -> bool:
	if _active_rest_pose_mode != &"couch" or active_rest_target == null or not is_instance_valid(active_rest_target):
		return false
	if _resolve_npc_animation_name(loop_animation_name) == &"":
		return false
	_apply_couch_pose_selection(active_rest_target, loop_animation_name)
	return true


func is_resting_in_place() -> bool:
	return resting_in_place and active_rest_target == null


func get_tired_floor() -> float:
	return tired_floor


func _resolve_rest_target() -> Node2D:
	# Explicit assignments win; otherwise the NPC rolls in-place rest before weighted spot choice.
	if machine == null:
		return null

	var assigned_target := machine.get_rest_target()
	if _target_can_be_rested_at(assigned_target):
		_breadcrumb("npc_rest:target_assigned", "%s -> %s" % [_npc_label(), assigned_target.name])
		return assigned_target

	if String(rest_target_path) != "" and machine.npc != null:
		var configured_target := machine.npc.get_node_or_null(rest_target_path) as Node2D
		if _target_can_be_rested_at(configured_target):
			machine.set_action_target(&"Rest", configured_target, action_session_id)
			_breadcrumb("npc_rest:target_configured", "%s -> %s" % [_npc_label(), configured_target.name])
			return configured_target

	machine.set_action_target(&"Rest", null, action_session_id)
	if (
		machine.active_action != null
		and machine.active_action.session_id == action_session_id
		and bool(machine.active_action.metadata.get(
			"autonomous_in_place_target",
			false
		))
	):
		_breadcrumb("npc_rest:target_in_place", _npc_label())
		return null
	if choice_rng.randf() < clampf(rest_in_place_chance, 0.0, 1.0):
		_breadcrumb("npc_rest:target_in_place", _npc_label())
		return null

	var preferred_spot := find_weighted_casual_spot(&"Rest", choice_rng)
	if preferred_spot != null:
		machine.set_action_target(&"Rest", preferred_spot, action_session_id)
		_breadcrumb("npc_rest:target_weighted", "%s -> %s" % [_npc_label(), preferred_spot.name])
		return preferred_spot

	return null


func _target_can_be_rested_at(rest_target: Node2D) -> bool:
	if rest_target == null or not is_instance_valid(rest_target):
		return false
	if not rest_target.has_method("can_serve_npc_casual_activity"):
		_breadcrumb("npc_rest:spot_reject", "%s %s" % [_npc_label(), rest_target.name])
		return false
	var accepted := bool(rest_target.call("can_serve_npc_casual_activity", npc, &"Rest"))
	if not accepted:
		_breadcrumb("npc_rest:spot_reject", "%s %s" % [_npc_label(), rest_target.name])
	return accepted


func _rest_state_disabled() -> bool:
	return (
		DebugToolsConfig.TROUBLESHOOTING_MODE
		and DebugToolsConfig.DEBUG_DISABLE_REST_STATE
	)


func _npc_label() -> String:
	if npc != null and is_instance_valid(npc):
		if npc.has_method("get_npc_location_id"):
			var npc_id := String(npc.call("get_npc_location_id")).strip_edges()
			if not npc_id.is_empty():
				return "%s(%s)" % [npc.name, npc_id]
		return npc.name
	return name


func _breadcrumb(source: String, detail: String = "") -> void:
	CrashBreadcrumbs.mark(source, detail)


func _get_rest_pose_mode(rest_target: Node2D) -> StringName:
	if rest_target == null or not is_instance_valid(rest_target):
		return &""
	if rest_target.has_method("get_bench_sprite_center_y"):
		if bench_sit_animation_name != &"" and _resolve_npc_animation_name(bench_sit_animation_name) != &"":
			return &"bench"
		return &""
	if rest_target.has_method("get_rest_pose_kind"):
		var pose_kind := StringName(rest_target.call("get_rest_pose_kind"))
		if pose_kind == &"couch" and not _get_available_couch_loop_animations().is_empty():
			return &"couch"
	return &""


func _get_available_couch_loop_animations() -> Array[StringName]:
	var available: Array[StringName] = []
	for clip_name in couch_pose_loop_animations:
		if clip_name != &"" and _resolve_npc_animation_name(clip_name) != &"":
			available.append(clip_name)
	return available


func _enter_custom_rest_presentation(rest_target: Node2D, mode: StringName) -> void:
	_active_rest_pose_mode = mode
	_aligned_rest_target = rest_target
	_playing_occasional_animation = false
	_occasional_remaining_seconds = 0.0

	if mode == &"bench":
		_active_loop_animation_name = bench_sit_animation_name
		_active_occasional_animation_name = (
			bench_sit_occasional_animation_name
			if bench_sit_occasional_animation_name != &""
			and _resolve_npc_animation_name(bench_sit_occasional_animation_name) != &""
			else &""
		)
		_active_pose_sprite_offset = bench_sit_sprite_offset
		_schedule_next_occasional_animation()
		play_animation(_active_loop_animation_name)
		_advance_animation_player_zero()
		_sync_custom_rest_alignment(rest_target)
		return

	if mode == &"couch":
		var available := _get_available_couch_loop_animations()
		if available.is_empty():
			_clear_custom_rest_presentation()
			return
		var chosen_loop := available[choice_rng.randi_range(0, available.size() - 1)]
		_apply_couch_pose_selection(rest_target, chosen_loop)


func _apply_couch_pose_selection(rest_target: Node2D, loop_animation_name: StringName) -> void:
	_active_loop_animation_name = loop_animation_name
	var occasional_candidate := _lookup_pose_animation_entry(
		couch_pose_occasional_animations,
		loop_animation_name
	)
	_active_occasional_animation_name = (
		occasional_candidate
		if occasional_candidate != &"" and _resolve_npc_animation_name(occasional_candidate) != &""
		else &""
	)
	_active_pose_sprite_offset = _lookup_pose_offset_entry(
		couch_pose_sprite_offsets,
		loop_animation_name
	)
	_playing_occasional_animation = false
	_occasional_remaining_seconds = 0.0
	_schedule_next_occasional_animation()
	play_animation(_active_loop_animation_name)
	_advance_animation_player_zero()
	_sync_custom_rest_alignment(rest_target)


func _update_custom_rest_presentation(delta: float) -> void:
	var desired_mode := _get_rest_pose_mode(active_rest_target)
	if desired_mode == &"":
		if _active_rest_pose_mode != &"":
			_clear_custom_rest_presentation()
			if animation_name != &"":
				play_animation(animation_name)
		return

	if _active_rest_pose_mode != desired_mode or _aligned_rest_target != active_rest_target:
		_enter_custom_rest_presentation(active_rest_target, desired_mode)
		return

	_sync_custom_rest_alignment(active_rest_target)

	if _playing_occasional_animation:
		_occasional_remaining_seconds -= maxf(delta, 0.0)
		if _occasional_remaining_seconds <= 0.0 or _is_occasional_clip_finished():
			_playing_occasional_animation = false
			_occasional_remaining_seconds = 0.0
			_schedule_next_occasional_animation()
			play_animation(_active_loop_animation_name)
			_advance_animation_player_zero()
			_sync_custom_rest_alignment(active_rest_target)
		return

	if _active_occasional_animation_name != &"":
		_occasional_timer -= maxf(delta, 0.0)
		if _occasional_timer <= 0.0:
			_start_occasional_rest_animation(active_rest_target)


func _start_occasional_rest_animation(rest_target: Node2D) -> void:
	var resolved := _resolve_npc_animation_name(_active_occasional_animation_name)
	if resolved == &"":
		_schedule_next_occasional_animation()
		return
	_playing_occasional_animation = true
	play_animation(_active_occasional_animation_name)
	var anim_player := _get_npc_animation_player()
	var clip_length := 0.9
	if anim_player != null and anim_player.has_animation(resolved):
		var clip := anim_player.get_animation(resolved)
		if clip != null and clip.length > 0.0:
			clip_length = clip.length
		anim_player.seek(0.0, true)
	_occasional_remaining_seconds = clip_length
	_sync_custom_rest_alignment(rest_target)


func _is_occasional_clip_finished() -> bool:
	var anim_player := _get_npc_animation_player()
	if anim_player == null:
		return false
	var resolved := _resolve_npc_animation_name(_active_occasional_animation_name)
	if resolved == &"":
		return true
	return anim_player.current_animation == resolved and not anim_player.is_playing()


func _schedule_next_occasional_animation() -> void:
	if _active_occasional_animation_name == &"":
		_occasional_timer = 0.0
		return
	var raw_min := (
		couch_occasional_min_interval
		if _active_rest_pose_mode == &"couch"
		else occasional_animation_min_interval
	)
	var raw_max := (
		couch_occasional_max_interval
		if _active_rest_pose_mode == &"couch"
		else occasional_animation_max_interval
	)
	var min_interval := maxf(minf(raw_min, raw_max), 0.1)
	var max_interval := maxf(maxf(raw_min, raw_max), min_interval)
	_occasional_timer = choice_rng.randf_range(min_interval, max_interval)


func sync_visual_alignment() -> void:
	if _active_rest_pose_mode != &"" and active_rest_target != null and is_instance_valid(active_rest_target):
		_sync_custom_rest_alignment(active_rest_target)


func _sync_custom_rest_alignment(rest_target: Node2D) -> void:
	if npc == null or not is_instance_valid(npc) or rest_target == null or not is_instance_valid(rest_target):
		return
	var seat_x := roundf(rest_target.global_position.x)
	npc.global_position.x = seat_x

	if _active_rest_pose_mode == &"couch" or _active_rest_pose_mode == &"bench":
		if not _has_saved_npc_z_index or _z_adjusted_npc != npc:
			_saved_npc_z_index = npc.z_index
			_has_saved_npc_z_index = true
			_z_adjusted_npc = npc
		if npc.z_index != couch_rest_z_index:
			npc.z_index = couch_rest_z_index
	else:
		_restore_custom_rest_z_index()

	var sprite := _get_npc_sprite()
	if sprite == null:
		return
	if not _has_saved_sprite_offset or _aligned_sprite != sprite:
		_saved_sprite_offset = sprite.offset
		_has_saved_sprite_offset = true
		_aligned_sprite = sprite

	var anchor := Vector2(seat_x, rest_target.global_position.y)
	if _active_rest_pose_mode == &"bench" and rest_target.has_method("get_bench_sprite_center_y"):
		anchor = Vector2(seat_x, float(rest_target.call("get_bench_sprite_center_y")))
	elif rest_target.has_method("get_rest_sprite_center_global_position"):
		anchor = rest_target.call("get_rest_sprite_center_global_position") as Vector2

	var target_center := Vector2(
		roundf(anchor.x + _active_pose_sprite_offset.x),
		roundf(anchor.y + _active_pose_sprite_offset.y)
	)
	var delta_world := target_center - sprite.global_position
	var scale_x := sprite.global_scale.x
	var scale_y := sprite.global_scale.y
	sprite.offset = Vector2(
		roundf(delta_world.x / scale_x) if not is_zero_approx(scale_x) else 0.0,
		roundf(delta_world.y / scale_y) if not is_zero_approx(scale_y) else 0.0
	)


func _clear_custom_rest_presentation() -> void:
	if _has_saved_sprite_offset and _aligned_sprite != null and is_instance_valid(_aligned_sprite):
		_aligned_sprite.offset = _saved_sprite_offset
	_restore_custom_rest_z_index()
	_active_rest_pose_mode = &""
	_aligned_rest_target = null
	_active_loop_animation_name = &""
	_active_occasional_animation_name = &""
	_active_pose_sprite_offset = Vector2.ZERO
	_playing_occasional_animation = false
	_occasional_timer = 0.0
	_occasional_remaining_seconds = 0.0
	_has_saved_sprite_offset = false
	_saved_sprite_offset = Vector2.ZERO
	_aligned_sprite = null


func _restore_custom_rest_z_index() -> void:
	if _has_saved_npc_z_index and _z_adjusted_npc != null and is_instance_valid(_z_adjusted_npc):
		_z_adjusted_npc.z_index = _saved_npc_z_index
	_has_saved_npc_z_index = false
	_saved_npc_z_index = 0
	_z_adjusted_npc = null


func _lookup_pose_animation_entry(table: Dictionary, pose_name: StringName) -> StringName:
	if table.has(pose_name):
		return StringName(String(table[pose_name]).strip_edges())
	var text_key := String(pose_name)
	if table.has(text_key):
		return StringName(String(table[text_key]).strip_edges())
	return &""


func _lookup_pose_offset_entry(table: Dictionary, pose_name: StringName) -> Vector2:
	if table.has(pose_name) and table[pose_name] is Vector2:
		return table[pose_name] as Vector2
	var text_key := String(pose_name)
	if table.has(text_key) and table[text_key] is Vector2:
		return table[text_key] as Vector2
	return Vector2.ZERO


func _advance_animation_player_zero() -> void:
	var anim_player := _get_npc_animation_player()
	if anim_player != null:
		anim_player.advance(0.0)


func _get_npc_animation_controller() -> NpcAnimationController:
	if npc == null or not is_instance_valid(npc):
		return null
	return npc.get_node_or_null("NpcAnimationController") as NpcAnimationController


func _get_npc_animation_player() -> AnimationPlayer:
	var controller := _get_npc_animation_controller()
	if controller != null:
		if controller.animation_player == null:
			controller._resolve_nodes()
		if controller.animation_player != null:
			return controller.animation_player
	if npc == null or not is_instance_valid(npc):
		return null
	return npc.get_node_or_null("AnimationPlayer") as AnimationPlayer


func _get_npc_sprite() -> Sprite2D:
	var controller := _get_npc_animation_controller()
	if controller != null:
		if controller.sprite == null:
			controller._resolve_nodes()
		if controller.sprite != null:
			return controller.sprite
	if npc == null or not is_instance_valid(npc):
		return null
	return npc.get_node_or_null("Sprite2D") as Sprite2D


func _resolve_npc_animation_name(requested_name: StringName) -> StringName:
	if requested_name == &"":
		return &""
	var controller := _get_npc_animation_controller()
	if controller != null:
		return controller.resolve_animation_name(requested_name)
	var anim_player := _get_npc_animation_player()
	if anim_player != null and anim_player.has_animation(requested_name):
		return requested_name
	return &""
