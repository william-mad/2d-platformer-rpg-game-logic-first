class_name MagicLessonSpot
extends CrossSceneInteractionSpot

signal lesson_invitation_started(mom: Node2D, player: Node2D)
signal lesson_declined(mom: Node2D, player: Node2D)
signal lesson_cancelled(reason: StringName)
signal lesson_started(mom: Node2D, player: Node2D)
signal lesson_completed(mom: Node2D, player: Node2D)
signal lesson_score_finalized(mom: Node2D, player: Node2D, score: float, result: Dictionary)

@export_range(0.5, 120.0, 0.1, "suffix:s") var lesson_duration_seconds: float = 6.0
@export_range(0.05, 24.0, 0.05, "suffix:h") var fallback_lesson_game_hours: float = 1.0
@export_range(0.0, 10000.0, 0.1, "suffix:/h") var lesson_progress_per_game_hour: float = 100.0
@export_range(0.0, 10000.0, 0.1) var lesson_progress_max: float = 100.0
@export_range(0.0, 20.0, 0.01) var lesson_progress_multiplier: float = 1.0
@export var lesson_zone_half_extents: Vector2 = Vector2(256.0, 88.0)
@export var require_player_in_lesson_zone: bool = true
@export var label_prefix: String = "Magic Lesson"
@export var show_owner_debug_label: bool = true
@export var ready_color: Color = Color(0.18, 0.82, 0.28, 0.46)
@export var busy_color: Color = Color(0.95, 0.12, 0.08, 0.54)
@export var unavailable_color: Color = Color(0.45, 0.45, 0.45, 0.32)
@export_group("Interactive Activity")
@export var interactive_activity_definitions: Array[InteractiveActivityDefinition] = []
@export var interactive_activity_launch_options: InteractiveActivityLaunchOptions
@export var interactive_activity_host_scene: PackedScene = preload(
	"res://scenes/activities/interactive_activity_host.tscn"
)
@export var interactive_presentation_parent_path: NodePath
@export var interactive_world_anchor_path: NodePath

var lesson_id: StringName:
	get:
		return interaction_id
	set(value):
		interaction_id = value

var lesson_enabled: bool:
	get:
		return interaction_enabled
	set(value):
		interaction_enabled = value

var mom_marker_path: NodePath:
	get:
		return npc_marker_path
	set(value):
		npc_marker_path = value

var lock_player_during_lesson: bool:
	get:
		return lock_player_during_interaction
	set(value):
		lock_player_during_interaction = value

var mom_reward_delta: Dictionary:
	get:
		return npc_reward_delta
	set(value):
		npc_reward_delta = value

var active_mom: Node2D:
	get:
		return active_npc
	set(value):
		active_npc = value

var active_mom_id: String:
	get:
		return active_npc_id
	set(value):
		active_npc_id = value

var last_lesson_result: Dictionary:
	get:
		return last_interaction_result
	set(value):
		last_interaction_result = value

var lesson_timer: float = 0.0
var lesson_progress: float = 0.0
var interactive_activity_runner: InteractiveActivityRunner
var interactive_activity_active: bool = false
var _interactive_prepared: bool = false
var _pushed_lesson_music: bool = false
var zone_visual: Polygon2D
var label: Label


func _init() -> void:
	spot_id = &"mom_magic_lesson"
	interaction_id = &"mom_magic_lesson"
	prompt_title = "Study magic with Mom?"
	invitation_portrait_expression = MagicLessonInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION
	npc_marker_path = NodePath("MomLessonPosition")
	player_marker_path = NodePath("PlayerLessonPosition")
	player_action_id = &"magic_lesson"
	player_reward_meta = &"magic_xp"
	player_reward_amount = 1.0
	npc_reward_delta = {
		"trust": 2.0,
		"boredom": -8.0,
	}
	npc_reward_event_reason = "magic_lesson_reward"


func can_start_lesson(mom: Node2D, player: Node2D) -> bool:
	return can_start_interaction(mom, player)


func accept_lesson(mom: Node2D, player: Node2D, prompt_id: StringName = &"") -> bool:
	return accept_invitation(mom, player, prompt_id)


func decline_lesson(mom: Node2D, player: Node2D, prompt_id: StringName = &"") -> void:
	decline_invitation(mom, player, prompt_id)


func start_lesson(
	mom: Node2D,
	player: Node2D,
	expected_session_id: String = ""
) -> Dictionary:
	return start_interaction(mom, player, expected_session_id)


func complete_lesson(expected_session_id: String = "") -> bool:
	return complete_interaction(expected_session_id)


func cancel_lesson(reason: StringName, expected_session_id: String = "") -> bool:
	return cancel_interaction(reason, expected_session_id)


func is_lesson_active_for(mom: Node2D, player: Node2D) -> bool:
	return is_interaction_active_for(mom, player)


func is_accepted_lesson_pending_for(mom: Node2D, player: Node2D) -> bool:
	return is_accepted_interaction_pending_for(mom, player)


func can_defer_lesson_start_for_player(player: Node2D) -> Dictionary:
	return can_defer_interaction_start_for_player(player)


func lesson_is_done_for(mom: Node2D, player: Node2D) -> bool:
	return interaction_is_done_for(mom, player)


func get_lesson_state() -> StringName:
	return get_interaction_state()


func get_active_lesson_session_id() -> String:
	return get_active_interaction_session_id()


func get_lesson_progress() -> float:
	return lesson_progress


func get_last_lesson_result() -> Dictionary:
	return get_last_interaction_result()


func is_lesson_spot_enabled() -> bool:
	return is_interaction_spot_enabled()


func get_interactive_activity_runner() -> InteractiveActivityRunner:
	return interactive_activity_runner


func is_interactive_lesson_active() -> bool:
	return (
		interactive_activity_active
		and interactive_activity_runner != null
		and interactive_activity_runner.is_active()
	)


func _get_default_prompt_title() -> String:
	return "Study magic with Mom?"


func _get_fallback_speaker_id() -> StringName:
	return &"mom"


func _get_default_npc_display_name() -> String:
	return "Mom"


func _get_reward_source_tag() -> String:
	return "magic_lesson"


func _get_completion_action_reason() -> StringName:
	return &"magic_lesson_completed"


func _get_cancel_action_reason() -> StringName:
	return &"magic_lesson_cancelled"


func _get_log_scope_label() -> String:
	return "Magic lesson local"


func _get_breadcrumb_prefix() -> String:
	return "magic_lesson"


func _on_spot_ready() -> void:
	add_to_group("magic_lesson_spot")
	_ensure_visual_nodes()
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression != null and progression.has_signal(&"mana_awakened"):
		var callback := Callable(self, "_on_progression_mana_awakened")
		if not progression.is_connected(&"mana_awakened", callback):
			progression.connect(&"mana_awakened", callback)
	lesson_progress = _get_lesson_progress_floor()
	lesson_timer = 0.0


func _on_spot_exit_tree() -> void:
	_pop_lesson_music_layer()
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression != null and progression.has_signal(&"mana_awakened"):
		var callback := Callable(self, "_on_progression_mana_awakened")
		if progression.is_connected(&"mana_awakened", callback):
			progression.disconnect(&"mana_awakened", callback)
	if state == STATE_RUNNING and OS.is_debug_build():
		print("Magic lesson controller unloaded resumably: npc=%s session=%s phase=running" % [
			active_npc_id, active_action_session_id
		])


func _requires_player_ready_before_start() -> bool:
	return not _get_valid_interactive_activity_definitions().is_empty()


func _prepare_destination_interaction(
	npc: Node2D,
	player: Node2D,
	expected_session_id: String
) -> Dictionary:
	_interactive_prepared = false
	var valid_activity_definitions := _get_valid_interactive_activity_definitions()
	if valid_activity_definitions.is_empty():
		return {"accepted": true}
	var prepare_result := _prepare_interactive_activity(
		npc,
		player,
		expected_session_id,
		valid_activity_definitions
	)
	if not bool(prepare_result.get("accepted", false)):
		return {
			"accepted": false,
			"reason": String(prepare_result.get(
				"reason", "interactive_activity_prepare_rejected"
			)),
		}
	_interactive_prepared = true
	return {"accepted": true}


func _abort_prepared_destination_interaction(reason: StringName) -> void:
	if _interactive_prepared:
		_shutdown_interactive_activity_local(reason)
	_interactive_prepared = false


func _begin_destination_interaction(
	_npc: Node2D,
	_player: Node2D,
	_expected_session_id: String
) -> Dictionary:
	lesson_progress = _get_lesson_progress_floor()
	lesson_timer = _get_lesson_real_seconds()
	interactive_activity_active = _interactive_prepared
	_interactive_prepared = false
	if interactive_activity_active:
		if (
			interactive_activity_runner == null
			or not interactive_activity_runner.commit_activity()
		):
			return {
				"accepted": false,
				"reason": "interactive_activity_commit_rejected",
			}
		return {"accepted": true}
	_lock_participants()
	return {"accepted": true}


func _process_destination_interaction(delta: float) -> void:
	lesson_timer -= delta
	if _schedule_fallback_timer_is_done():
		complete_interaction()
		return

	if _participants_are_counting_progress():
		_apply_lesson_progress(delta)
	else:
		_update_visual()


func _finish_destination_interaction(_reason: StringName) -> Dictionary:
	return _finish_interactive_activity(&"lesson_completed")


func _finalize_destination_result(
	npc: Node2D,
	player: Node2D,
	destination_result: Dictionary
) -> void:
	last_interaction_result = {
		"lesson_id": String(lesson_id),
		"spot_id": String(spot_id),
		"score": lesson_progress,
		"completed_day": _get_current_day(),
		"completed_total_hours": _get_current_total_hours(),
		"progress_multiplier": _get_lesson_progress_multiplier(),
	}
	if not destination_result.is_empty():
		last_interaction_result["interactive_activity"] = destination_result.duplicate(true)
	if player != null and is_instance_valid(player):
		player.set_meta("last_magic_lesson_score", lesson_progress)
		player.set_meta("last_magic_lesson_result", last_interaction_result.duplicate(true))
	if npc != null and is_instance_valid(npc):
		npc.set_meta("last_magic_lesson_score", lesson_progress)
		_set_activity_lesson_score(lesson_progress)

	_award_lesson_completion_progression(destination_result)

	var result_text := JSON.stringify(last_interaction_result)
	print("magic_lesson_result: %s" % result_text)
	_breadcrumb("magic_lesson:score", result_text)
	if npc != null and is_instance_valid(npc) and player != null and is_instance_valid(player):
		lesson_score_finalized.emit(npc, player, lesson_progress, last_interaction_result.duplicate(true))


func _cancel_destination_interaction(reason: StringName) -> void:
	_cancel_interactive_activity(reason)


func _shutdown_destination_interaction_local(reason: StringName) -> void:
	_shutdown_interactive_activity_local(reason)


func _on_destination_state_changed() -> void:
	_update_visual()


func _on_participants_cleared() -> void:
	_pop_lesson_music_layer()
	lesson_timer = 0.0
	interactive_activity_active = false
	_interactive_prepared = false


func _on_invitation_started(npc: Node2D, player: Node2D) -> void:
	lesson_invitation_started.emit(npc, player)


func _on_interaction_started(npc: Node2D, player: Node2D) -> void:
	_push_lesson_music_layer()
	lesson_started.emit(npc, player)


func _on_interaction_completed(
	npc: Node2D,
	player: Node2D,
	_result: Dictionary
) -> void:
	_pop_lesson_music_layer()
	lesson_completed.emit(npc, player)


func _on_interaction_declined(npc: Node2D, player: Node2D) -> void:
	lesson_declined.emit(npc, player)


func _on_interaction_cancelled(reason: StringName) -> void:
	_pop_lesson_music_layer()
	lesson_cancelled.emit(reason)


func _push_lesson_music_layer() -> void:
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director != null and audio_director.has_method("push_music_layer"):
		audio_director.call("push_music_layer", &"activity_minigame", &"music.magic_class")
		_pushed_lesson_music = true


func _pop_lesson_music_layer() -> void:
	if not _pushed_lesson_music:
		return
	_pushed_lesson_music = false
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director != null and audio_director.has_method("pop_music_layer"):
		audio_director.call("pop_music_layer", &"activity_minigame")


func _set_activity_lesson_score(score: float) -> void:
	_transition_activity({
		"expected_interaction_phases": ["running"],
		"expected_lesson_phases": ["running"],
		"interaction_score": score,
		"lesson_score": score,
		"last_total_hours": _get_current_total_hours(),
	})


func _apply_lesson_progress(delta: float) -> void:
	var game_hours := _get_game_hours_for_real_seconds(delta)
	if game_hours <= 0.0:
		return

	var delta_value := _get_lesson_delta_per_game_hour() * game_hours
	if is_equal_approx(delta_value, 0.0):
		return

	lesson_progress = _clamp_lesson_progress(lesson_progress + delta_value)
	_award_lesson_time_xp(delta)
	_update_visual()


func _award_lesson_time_xp(delta: float) -> void:
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression == null or not progression.has_method("add_time_xp"):
		return

	progression.call("add_time_xp", &"class.magic_basics", delta, {
		"lesson_id": String(lesson_id),
		"spot_id": String(spot_id),
	})


func _award_lesson_completion_progression(destination_result: Dictionary) -> void:
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression == null:
		return

	var context := {
		"lesson_id": String(lesson_id),
		"spot_id": String(spot_id),
		"score": lesson_progress,
		"activity_id": String(destination_result.get("activity_id", "")),
	}
	if progression.has_method("award_reward"):
		progression.call("award_reward", ProgressionIds.REWARD_MAGIC_CLASS_COMPLETION, context)

	# Reward extra mana practice when the student stabilizes mana during Mana Balance.
	if (
		String(destination_result.get("activity_id", "")) == "mana_balance"
		and progression.has_method("add_skill_xp")
	):
		var successes := maxi(int(destination_result.get("successes", 0)), 0)
		var bonus_mana_xp := mini(successes * 5, 25)
		if bonus_mana_xp > 0:
			progression.call("add_skill_xp", ProgressionIds.DOMAIN_MANA, bonus_mana_xp, &"class.mana_balance", context)


func _get_valid_interactive_activity_definitions() -> Array[InteractiveActivityDefinition]:
	var valid: Array[InteractiveActivityDefinition] = []
	for definition in interactive_activity_definitions:
		if definition != null and definition.is_valid_definition():
			valid.append(definition)
	return valid


func _prepare_interactive_activity(
	mom: Node2D,
	player: Node2D,
	expected_session_id: String,
	definitions: Array[InteractiveActivityDefinition]
) -> Dictionary:
	var runner := _get_or_create_interactive_activity_runner()
	if runner == null:
		return {"accepted": false, "reason": "interactive_activity_runner_missing"}
	var progression := get_node_or_null("/root/ProgressionSystem")
	var mana_awakening_pending := (
		progression != null
		and progression.has_method("is_mana_awakened")
		and not bool(progression.call("is_mana_awakened"))
	)
	var context := {
		"session_id": expected_session_id,
		"owner_kind": "magic_lesson",
		"lesson_id": String(lesson_id),
		"spot_id": String(spot_id),
		"npc_id": _get_npc_id(mom),
		"scene_path": _get_current_scene_path(),
		"mana_awakening_pending": mana_awakening_pending,
	}
	return runner.prepare_activity(
		player,
		definitions,
		context,
		_get_interactive_presentation_parent(),
		_get_interactive_world_anchor(),
		interactive_activity_launch_options
	)


func _on_progression_mana_awakened() -> void:
	if not is_interactive_lesson_active():
		return
	var host := interactive_activity_runner.get_presentation_host()
	if host == null:
		return
	var active_module := host.get_active_module()
	if active_module != null and active_module.has_method("trigger_awakening_flourish"):
		active_module.call("trigger_awakening_flourish")


func _get_or_create_interactive_activity_runner() -> InteractiveActivityRunner:
	if (
		interactive_activity_runner != null
		and is_instance_valid(interactive_activity_runner)
	):
		interactive_activity_runner.host_scene = interactive_activity_host_scene
		return interactive_activity_runner
	interactive_activity_runner = InteractiveActivityRunner.new()
	interactive_activity_runner.name = "InteractiveActivityRunner"
	interactive_activity_runner.host_scene = interactive_activity_host_scene
	add_child(interactive_activity_runner)
	return interactive_activity_runner


func _get_interactive_presentation_parent() -> Node:
	var configured_parent := get_node_or_null(interactive_presentation_parent_path)
	if (
		configured_parent != null
		and configured_parent != self
		and not is_ancestor_of(configured_parent)
	):
		return configured_parent
	return get_tree().current_scene


func _get_interactive_world_anchor() -> Vector2:
	var anchor := get_node_or_null(interactive_world_anchor_path) as Node2D
	return anchor.global_position if anchor != null else global_position


func _finish_interactive_activity(reason: StringName) -> Dictionary:
	if not interactive_activity_active or interactive_activity_runner == null:
		return {}
	return interactive_activity_runner.finish_activity(reason)


func _cancel_interactive_activity(reason: StringName) -> void:
	if not interactive_activity_active or interactive_activity_runner == null:
		return
	interactive_activity_runner.cancel_activity(reason)


func _shutdown_interactive_activity_local(reason: StringName) -> void:
	if interactive_activity_runner == null or not is_instance_valid(interactive_activity_runner):
		interactive_activity_active = false
		return
	interactive_activity_runner.shutdown_local(reason)
	interactive_activity_active = false


func _get_lesson_progress_floor() -> float:
	return 0.0


func _get_lesson_progress_ceiling() -> float:
	return maxf(lesson_progress_max, _get_lesson_progress_floor())


func _get_lesson_delta_per_game_hour() -> float:
	return lesson_progress_per_game_hour * _get_lesson_progress_multiplier()


func _get_lesson_progress_multiplier() -> float:
	var multiplier := maxf(lesson_progress_multiplier, 0.0)
	if active_npc != null and is_instance_valid(active_npc):
		if active_npc.has_method("get_magic_lesson_progress_multiplier"):
			multiplier *= maxf(float(active_npc.call("get_magic_lesson_progress_multiplier")), 0.0)
	if active_player != null and is_instance_valid(active_player):
		if active_player.has_method("get_magic_lesson_progress_multiplier"):
			multiplier *= maxf(float(active_player.call("get_magic_lesson_progress_multiplier")), 0.0)
	return multiplier


func _clamp_lesson_progress(value: float) -> float:
	return clampf(value, _get_lesson_progress_floor(), _get_lesson_progress_ceiling())


func _get_lesson_real_seconds() -> float:
	var game_hours := _get_lesson_game_hours()
	var real_seconds_per_day := _get_real_seconds_per_day()
	if game_hours > 0.0 and real_seconds_per_day > 0.0:
		return maxf(real_seconds_per_day * (game_hours / 24.0), 0.001)

	return maxf(lesson_duration_seconds, 0.1)


func _get_lesson_game_hours() -> float:
	return maxf(fallback_lesson_game_hours, 0.001)


func _get_game_hours_for_real_seconds(real_seconds: float) -> float:
	if real_seconds <= 0.0:
		return 0.0

	var real_seconds_per_day := _get_real_seconds_per_day()
	if real_seconds_per_day > 0.0:
		return (real_seconds / real_seconds_per_day) * 24.0

	return (real_seconds / maxf(lesson_duration_seconds, 0.001)) * _get_lesson_game_hours()


func _schedule_fallback_timer_is_done() -> bool:
	if _schedule_controls_interaction():
		return false

	return lesson_timer <= 0.0


func _participants_are_counting_progress() -> bool:
	if not _participants_valid():
		return false
	if not require_player_in_lesson_zone:
		return true

	return _participant_is_in_lesson_zone(active_npc) and _participant_is_in_lesson_zone(active_player)


func _participant_is_in_lesson_zone(participant: Node2D) -> bool:
	if participant == null or not is_instance_valid(participant):
		return false
	if not participant.is_inside_tree() or not is_inside_tree():
		return false
	if participant.get_tree() != get_tree():
		return false

	var local_position := to_local(participant.global_position)
	return (
		absf(local_position.x) <= lesson_zone_half_extents.x
		and absf(local_position.y) <= lesson_zone_half_extents.y
	)


func _ensure_visual_nodes() -> void:
	zone_visual = get_node_or_null("ZoneVisual") as Polygon2D
	if zone_visual == null:
		zone_visual = Polygon2D.new()
		zone_visual.name = "ZoneVisual"
		zone_visual.color = ready_color
		add_child(zone_visual)
		move_child(zone_visual, 0)
	_update_zone_polygon()

	label = get_node_or_null("Label") as Label
	if label == null:
		label = Label.new()
		label.name = "Label"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_shadow_color", Color.BLACK)
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 1)
		add_child(label)
	_update_label_layout()


func _update_zone_polygon() -> void:
	if zone_visual == null:
		return

	var half_width := maxf(lesson_zone_half_extents.x, 1.0)
	var half_height := maxf(lesson_zone_half_extents.y, 1.0)
	zone_visual.polygon = PackedVector2Array([
		Vector2(-half_width, -half_height),
		Vector2(half_width, -half_height),
		Vector2(half_width, half_height),
		Vector2(-half_width, half_height),
	])


func _update_label_layout() -> void:
	if label == null:
		return

	label.offset_left = -lesson_zone_half_extents.x
	label.offset_top = -lesson_zone_half_extents.y - 44.0
	label.offset_right = lesson_zone_half_extents.x
	label.offset_bottom = -lesson_zone_half_extents.y + 4.0


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_update_visual()


func _update_visual() -> void:
	var show_debug := not CleanModeSystem.is_clean_active(self)
	if zone_visual != null:
		zone_visual.visible = show_debug
		if state == STATE_RUNNING:
			zone_visual.color = ready_color.lerp(busy_color, _get_lesson_progress_ratio())
		elif _is_spot_disabled():
			zone_visual.color = unavailable_color
		elif _interaction_attempt_is_unavailable():
			zone_visual.color = unavailable_color
		else:
			zone_visual.color = ready_color

	if label == null:
		return
	label.visible = show_debug
	if not show_debug:
		return

	var value_text := str(int(round(lesson_progress)))
	if state == STATE_INVITING:
		value_text = "%s | inviting" % value_text
	elif state == STATE_RUNNING:
		if _participants_are_counting_progress():
			value_text = "%s | class" % value_text
		else:
			value_text = "%s | waiting" % value_text
	elif _is_spot_disabled():
		value_text = "off"
	elif _interaction_attempt_is_unavailable():
		value_text = "done"

	var lines: Array[String] = []
	if show_owner_debug_label:
		lines.append(_format_owner_debug_label())
	lines.append(label_prefix)
	lines.append(value_text)
	label.text = "\n".join(lines)


func _format_owner_debug_label() -> String:
	if world_definition != null:
		var owner_ids := world_definition.get_owner_ids()
		if not owner_ids.is_empty():
			var owner_parts: Array[String] = []
			for owner_id in owner_ids:
				owner_parts.append(String(owner_id))
			return "owners:%s" % ",".join(owner_parts)
	return "owners:mom,player"


func _get_lesson_progress_ratio() -> float:
	var floor_value := _get_lesson_progress_floor()
	var ceiling_value := _get_lesson_progress_ceiling()
	if is_equal_approx(floor_value, ceiling_value):
		return 0.0

	return clampf(inverse_lerp(floor_value, ceiling_value, lesson_progress), 0.0, 1.0)
