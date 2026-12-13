class_name SceneBoundary extends NpcTravelDoor

enum BlockPhase {
	IDLE,
	SETTLING_TO_FLOOR,
	DIALOGUE,
	WALKING_BACK,
}

@export_group("Blocked Boundary Dialogue")
@export var block_player_with_dialogue: bool = false
@export var blocked_dialogue_definition: DialogueDefinition
@export var blocked_speaker_names: Dictionary = {
	&"mom": "Mom",
	&"player": "Player",
}
## +1.0 pushes/walks the player right (for a left-side map boundary); -1.0 pushes/walks left.
@export var blocked_walk_back_direction: float = 1.0
@export_range(40.0, 480.0, 4.0, "suffix:px") var blocked_walk_back_distance: float = 180.0
@export_range(40.0, 260.0, 5.0, "suffix:px/s") var blocked_walk_back_speed: float = 120.0
@export_range(20.0, 240.0, 4.0, "suffix:px") var blocked_safe_margin_past_trigger: float = 140.0

var _block_phase: BlockPhase = BlockPhase.IDLE
var _blocked_player: CharacterBody2D
var _blocked_session_id: StringName = &""
var _walk_back_target_x: float = 0.0
var _phase_elapsed: float = 0.0
var _previous_player_process: bool = true
var _previous_player_physics_process: bool = true
var _previous_player_unhandled_input: bool = true


func _init() -> void:
	auto_trigger_for_player = true
	hide_door_visual = true


func _ready() -> void:
	auto_trigger_for_player = true
	hide_door_visual = true
	add_to_group(&"scene_boundary")
	super._ready()
	set_physics_process(block_player_with_dialogue)


func _exit_tree() -> void:
	_disconnect_dialogue_finished()
	if _block_phase != BlockPhase.IDLE:
		_restore_player_control()
		_block_phase = BlockPhase.IDLE
		_blocked_player = null
		_blocked_session_id = &""


func _on_body_entered(body: Node2D) -> void:
	if _should_intercept_player_boundary(body):
		_begin_blocked_dialogue_sequence(body as CharacterBody2D)
		return
	super._on_body_entered(body)


func _physics_process(delta: float) -> void:
	if not block_player_with_dialogue:
		return

	match _block_phase:
		BlockPhase.IDLE:
			_poll_continuous_player_barrier()
		BlockPhase.SETTLING_TO_FLOOR:
			_step_settling_to_floor(delta)
		BlockPhase.DIALOGUE:
			_step_dialogue_hold(delta)
		BlockPhase.WALKING_BACK:
			_step_walking_back(delta)


func _poll_continuous_player_barrier() -> void:
	if not is_inside_tree():
		return
	var players := get_tree().get_nodes_in_group(String(player_group))
	for candidate in players:
		var player := candidate as CharacterBody2D
		if not _should_intercept_player_boundary(player):
			continue
		if _has_crossed_trigger_edge(player.global_position.x):
			_begin_blocked_dialogue_sequence(player)
			return


func _should_intercept_player_boundary(body: Node) -> bool:
	if not block_player_with_dialogue or blocked_dialogue_definition == null:
		return false
	if _block_phase != BlockPhase.IDLE:
		return false
	if body == null or not is_instance_valid(body) or not (body is CharacterBody2D):
		return false
	if not body.is_in_group(String(player_group)):
		return false
	if bool(body.get("dead")) or bool(body.get("is_downed")):
		return false
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader != null and scene_loader.has_method("is_transition_in_progress"):
		if bool(scene_loader.call("is_transition_in_progress")):
			return false
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if dialogue_controller != null and dialogue_controller.has_method("is_dialogue_active"):
		if bool(dialogue_controller.call("is_dialogue_active")):
			return false
	return true


func _get_walk_back_sign() -> float:
	return -1.0 if blocked_walk_back_direction < 0.0 else 1.0


func _get_trigger_half_width() -> float:
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision != null and collision.shape is RectangleShape2D:
		var rect := collision.shape as RectangleShape2D
		return absf(rect.size.x * collision.global_scale.x) * 0.5
	return 90.0


func _get_trigger_edge_x() -> float:
	var dir_sign := _get_walk_back_sign()
	return global_position.x + dir_sign * _get_trigger_half_width()


func _get_hard_barrier_x() -> float:
	# Keep the player visibly well inside the playable map, never touching the invisible wall.
	var dir_sign := _get_walk_back_sign()
	return _get_trigger_edge_x() - dir_sign * 16.0


func _has_crossed_trigger_edge(player_x: float) -> bool:
	var edge_x := _get_trigger_edge_x()
	if _get_walk_back_sign() > 0.0:
		return player_x <= edge_x
	return player_x >= edge_x


func _clamp_player_away_from_wall(player: CharacterBody2D) -> void:
	if player == null or not is_instance_valid(player):
		return
	var hard_x := _get_hard_barrier_x()
	if _get_walk_back_sign() > 0.0:
		if player.global_position.x < hard_x:
			player.global_position.x = hard_x
	else:
		if player.global_position.x > hard_x:
			player.global_position.x = hard_x


func _begin_blocked_dialogue_sequence(player: CharacterBody2D) -> void:
	if player == null or not is_instance_valid(player):
		return
	_blocked_player = player
	_blocked_session_id = &""
	_phase_elapsed = 0.0

	_reset_player_to_idle_state(player)
	_clamp_player_away_from_wall(player)
	player.velocity.x = 0.0
	if player.velocity.y < 0.0:
		player.velocity.y = 0.0

	_previous_player_process = player.is_processing()
	_previous_player_physics_process = player.is_physics_processing()
	_previous_player_unhandled_input = player.is_processing_unhandled_input()
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	if player.is_on_floor():
		_start_blocked_dialogue()
	else:
		_block_phase = BlockPhase.SETTLING_TO_FLOOR
		_play_player_animation(player, &"fall")


func _step_settling_to_floor(delta: float) -> void:
	if _blocked_player == null or not is_instance_valid(_blocked_player):
		_finish_blocked_dialogue_sequence()
		return
	_phase_elapsed += delta
	var gravity_value := float(_blocked_player.get("gravity"))
	if gravity_value <= 0.0:
		gravity_value = 1500.0
	_blocked_player.velocity.x = 0.0
	_blocked_player.velocity.y += gravity_value * delta
	_blocked_player.move_and_slide()
	_clamp_player_away_from_wall(_blocked_player)

	if _blocked_player.is_on_floor() or _phase_elapsed >= 2.5:
		_blocked_player.velocity = Vector2.ZERO
		_start_blocked_dialogue()


func _start_blocked_dialogue() -> void:
	if _blocked_player == null or not is_instance_valid(_blocked_player):
		_finish_blocked_dialogue_sequence()
		return
	_block_phase = BlockPhase.DIALOGUE
	_phase_elapsed = 0.0
	_blocked_player.velocity = Vector2.ZERO
	_play_player_animation(_blocked_player, &"idle")

	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if dialogue_controller == null or not dialogue_controller.has_method("begin_modal_dialogue"):
		_begin_walk_back()
		return

	_connect_dialogue_finished()
	var result: Dictionary = dialogue_controller.call(
		"begin_modal_dialogue",
		self,
		blocked_dialogue_definition,
		blocked_speaker_names,
		null
	)
	if not bool(result.get("accepted", false)):
		_disconnect_dialogue_finished()
		_begin_walk_back()
		return

	_blocked_session_id = StringName(result.get("session_id", &""))


func _step_dialogue_hold(delta: float) -> void:
	if _blocked_player == null or not is_instance_valid(_blocked_player):
		_finish_blocked_dialogue_sequence()
		return
	_phase_elapsed += delta
	_blocked_player.velocity.x = 0.0
	if not _blocked_player.is_on_floor():
		var gravity_value := float(_blocked_player.get("gravity"))
		if gravity_value <= 0.0:
			gravity_value = 1500.0
		_blocked_player.velocity.y += gravity_value * delta
		_blocked_player.move_and_slide()
	_clamp_player_away_from_wall(_blocked_player)

	# Safety fallback if DialogueController ended without matching callback.
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if (
		_phase_elapsed > 0.25
		and dialogue_controller != null
		and dialogue_controller.has_method("is_dialogue_active")
		and not bool(dialogue_controller.call("is_dialogue_active"))
	):
		_disconnect_dialogue_finished()
		_blocked_session_id = &""
		_begin_walk_back()


func _on_blocked_dialogue_finished(result: Dictionary) -> void:
	if _block_phase != BlockPhase.DIALOGUE:
		return
	var finished_id := StringName(result.get("session_id", &""))
	if _blocked_session_id != &"" and finished_id != _blocked_session_id:
		return
	_disconnect_dialogue_finished()
	_blocked_session_id = &""
	_begin_walk_back()


func _begin_walk_back() -> void:
	if _blocked_player == null or not is_instance_valid(_blocked_player):
		_finish_blocked_dialogue_sequence()
		return
	_block_phase = BlockPhase.WALKING_BACK
	_phase_elapsed = 0.0

	var dir_sign := _get_walk_back_sign()
	var safe_return_x := _get_trigger_edge_x() + dir_sign * blocked_safe_margin_past_trigger
	var offset_target_x := _blocked_player.global_position.x + dir_sign * blocked_walk_back_distance
	_walk_back_target_x = (
		maxf(offset_target_x, safe_return_x)
		if dir_sign > 0.0
		else minf(offset_target_x, safe_return_x)
	)

	_blocked_player.set("direction", Vector2(dir_sign, 0.0))
	if _blocked_player.has_method("apply_facing_left"):
		_blocked_player.call("apply_facing_left", dir_sign < 0.0)
	_play_player_animation(_blocked_player, &"walk")


func _step_walking_back(delta: float) -> void:
	if _blocked_player == null or not is_instance_valid(_blocked_player):
		_finish_blocked_dialogue_sequence()
		return
	_phase_elapsed += delta

	var dir_sign := _get_walk_back_sign()
	var gravity_value := float(_blocked_player.get("gravity"))
	if gravity_value <= 0.0:
		gravity_value = 1500.0

	_blocked_player.velocity.x = dir_sign * blocked_walk_back_speed
	_blocked_player.velocity.y += gravity_value * delta
	_blocked_player.move_and_slide()

	var animation_player := _blocked_player.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation_player != null and animation_player.has_animation(&"walk") and not animation_player.is_playing():
		_play_player_animation(_blocked_player, &"walk")

	var reached_target := (
		_blocked_player.global_position.x >= _walk_back_target_x
		if dir_sign > 0.0
		else _blocked_player.global_position.x <= _walk_back_target_x
	)
	var hit_blocking_wall := _phase_elapsed > 0.2 and _blocked_player.is_on_wall()
	if reached_target or hit_blocking_wall or _phase_elapsed >= 3.5:
		_finish_blocked_dialogue_sequence()


func _finish_blocked_dialogue_sequence() -> void:
	_disconnect_dialogue_finished()
	_blocked_session_id = &""
	if _blocked_player != null and is_instance_valid(_blocked_player):
		_blocked_player.velocity = Vector2.ZERO
		_play_player_animation(_blocked_player, &"idle")
		_reset_player_to_idle_state(_blocked_player)
		_restore_player_control()
	_blocked_player = null
	_block_phase = BlockPhase.IDLE
	_phase_elapsed = 0.0


func _restore_player_control() -> void:
	if _blocked_player == null or not is_instance_valid(_blocked_player):
		return
	_blocked_player.set_process(_previous_player_process)
	_blocked_player.set_physics_process(_previous_player_physics_process)
	_blocked_player.set_process_unhandled_input(_previous_player_unhandled_input)


func _reset_player_to_idle_state(player: CharacterBody2D) -> void:
	if player == null or not is_instance_valid(player):
		return
	var states_node := player.get_node_or_null("States")
	var idle_state := states_node.get_node_or_null("Idle") if states_node != null else null
	if idle_state != null and player.has_method("change_state"):
		player.call("change_state", idle_state)


func _play_player_animation(player: CharacterBody2D, animation_name: StringName) -> void:
	if player == null or not is_instance_valid(player):
		return
	var animation_player := player.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation_player == null:
		return
	var resolved := animation_name
	if not animation_player.has_animation(resolved):
		if resolved == &"walk" and animation_player.has_animation(&"run"):
			resolved = &"run"
		elif animation_player.has_animation(&"idle"):
			resolved = &"idle"
		else:
			return
	animation_player.speed_scale = 1.0
	animation_player.play(resolved)
	animation_player.advance(0.0)
	if player.has_method("_sync_player_animation_visual"):
		player.call("_sync_player_animation_visual", resolved)


func _connect_dialogue_finished() -> void:
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if dialogue_controller == null or not dialogue_controller.has_signal(&"dialogue_session_finished"):
		return
	var callback := Callable(self, "_on_blocked_dialogue_finished")
	if not dialogue_controller.is_connected(&"dialogue_session_finished", callback):
		dialogue_controller.connect(&"dialogue_session_finished", callback)


func _disconnect_dialogue_finished() -> void:
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if dialogue_controller == null or not dialogue_controller.has_signal(&"dialogue_session_finished"):
		return
	var callback := Callable(self, "_on_blocked_dialogue_finished")
	if dialogue_controller.is_connected(&"dialogue_session_finished", callback):
		dialogue_controller.disconnect(&"dialogue_session_finished", callback)
