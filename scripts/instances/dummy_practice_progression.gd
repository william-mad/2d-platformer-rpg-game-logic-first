class_name DummyPracticeProgression extends Node2D

## Yard practice belongs to the save, not the dummy's temporary health/reset
## cycle. Dad's witnessed total is separate: unsupervised work still earns the
## small ten-hit reward, but cannot unlock a conversation he did not observe.
const TOTAL_HITS_KEY: StringName = &"dummy_practice_total_hits"
const WITNESSED_HITS_KEY: StringName = &"dummy_practice_dad_witnessed_hits"
const CLAIMED_MILESTONES_KEY: StringName = &"dummy_practice_dad_claimed_milestones"
const RUN_UNLOCKED_KEY: StringName = &"day1_run_unlocked"
const DAY1_OVERTIME_TRIGGER_HOUR: float = 9.48
const DAY1_OVERTIME_END_HOUR: float = 10.0
const DAD_KNOCKDOWN_LINES: Array[String] = [
	"MOVE BACK!",
	"I told your mother you weren't going to be good at this.",
	"Are you even trying?",
]
const FIRST_LESSON_KEY: StringName = &"first_combat_tutorial_phase"
const MILESTONES: Array[int] = [100, 200, 300, 400, 500]
const DIALOGUES: Array[DialogueDefinition] = [
	preload("res://data/dialogue/dad_practice_100.tres"),
	preload("res://data/dialogue/dad_practice_200.tres"),
	preload("res://data/dialogue/dad_practice_300.tres"),
	preload("res://data/dialogue/dad_practice_400.tres"),
	preload("res://data/dialogue/dad_practice_500.tres"),
]

@export_group("Practice Targets")
@export var dummy_path: NodePath
@export var training_spot_path: NodePath
## Optional: prevents our notices from covering the first lesson's XP panel.
@export var first_lesson_path: NodePath = NodePath("../FirstCombatTutorial")
@export_range(40.0, 300.0, 5.0, "suffix:px") var maximum_watching_distance := 220.0
@export_range(20.0, 100.0, 5.0, "suffix:px") var maximum_spot_distance := 40.0
@export_range(40.0, 160.0, 5.0, "suffix:px") var conversation_distance := 100.0

@export_group("Practice Rewards")
@export_range(1, 100, 1) var hits_per_small_reward := 10
## XP increment per lifetime milestone: 1 gives +1 at 10, +2 at 20, +3 at 30.
@export_range(0, 20, 1) var small_reward_xp := 1
@export_range(0, 100, 1) var milestone_dialogue_xp := 10
@export_range(1.0, 12.0, 0.5, "suffix:s") var reward_display_seconds := 3.0

@onready var presentation: TutorialPresentation = $Presentation
@onready var hit_count: Label = $Presentation/HitCount

var _dummy: PracticeDummy
var _training_spot: NpcNeedSpot
var _player: Player
var _dad: Node2D
var _session_id: StringName = &""
var _session_milestone := 0
var _refresh_elapsed := 0.0
var _reward_remaining := 0.0
var _exiting := false
var _day1_overtime_active := false
var _day1_overtime_granted := false
var _dad_overtime_claim_token := 0
var _knockdown_bark_index := 0
var _dad_bark_panel: PanelContainer
var _dad_bark_label: Label
var _dad_bark_remaining := 0.0
var _auto_triggered_milestone := 0


func _ready() -> void:
	get_node("/root/SaveSystem").load_finished.connect(_on_load_finished)
	get_node("/root/GameplayFlow").world_progression_lock_changed.connect(_on_world_lock_changed)
	get_node("/root/DialogueController").dialogue_session_finished.connect(_on_dialogue_finished)
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_signal(&"input_bindings_changed"):
		game_settings.connect(&"input_bindings_changed", _on_input_bindings_changed)
	call_deferred("_restore")


func _restore() -> void:
	if _exiting or not is_inside_tree():
		return
	_player = get_tree().get_first_node_in_group(&"player") as Player
	_dummy = get_node_or_null(dummy_path) as PracticeDummy if not dummy_path.is_empty() else null
	_training_spot = get_node_or_null(training_spot_path) as NpcNeedSpot if not training_spot_path.is_empty() else null
	if is_instance_valid(_dummy) and not _dummy.player_struck.is_connected(_on_dummy_struck):
		_dummy.player_struck.connect(_on_dummy_struck)
	if is_instance_valid(_dummy) and not _dummy.player_knocked_out.is_connected(_on_dummy_knocked_player_out):
		_dummy.player_knocked_out.connect(_on_dummy_knocked_player_out)
	if is_instance_valid(_player):
		_player.register_interaction_candidate(self)
	_refresh_presentation()


func get_total_hits() -> int:
	return maxi(0, int(get_node("/root/SaveSystem").get_value(TOTAL_HITS_KEY, 0)))


func get_witnessed_hits() -> int:
	return maxi(0, int(get_node("/root/SaveSystem").get_value(WITNESSED_HITS_KEY, 0)))


func get_pending_milestone() -> int:
	var claimed: Array = get_node("/root/SaveSystem").get_value(CLAIMED_MILESTONES_KEY, [])
	var witnessed := get_witnessed_hits()
	for milestone in MILESTONES:
		if witnessed >= milestone and not claimed.has(milestone):
			return milestone
	return 0


func is_dad_watching() -> bool:
	if _exiting or not is_inside_tree() or not is_instance_valid(_dummy) or not is_instance_valid(_training_spot):
		return false
	var flow := get_node("/root/GameplayFlow")
	if flow.is_world_progression_locked():
		return false
	_dad = get_node("/root/NpcLocations").get_live_npc("dad") as Node2D
	if not is_instance_valid(_dad) or not _dad.is_inside_tree():
		return false
	var definition: NpcSpotDefinition = _training_spot.world_definition
	if definition == null or definition.spot_id != &"dad_training":
		return false
	var world_time := get_node("/root/WorldTime")
	var in_day1_overtime := (
		_day1_overtime_active
		and _dad_overtime_claim_token != 0
		and int(world_time.get("day")) == 0
		and float(world_time.get("time_of_day_hours")) < DAY1_OVERTIME_END_HOUR
	)
	if not in_day1_overtime and not definition.is_active_at(world_time.get_total_hours()):
		return false
	if _dad.global_position.distance_to(_dummy.global_position) > maximum_watching_distance:
		return false
	if _dad.global_position.distance_to(_training_spot.global_position) > maximum_spot_distance:
		return false
	var machine := _dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
	if machine == null or machine.current_state == null:
		return false
	if machine.get_value(&"hp", 100.0) <= 0.0 or machine.get_value(&"knockout", 0.0) >= 100.0:
		return false
	if _dad is SocialNpc and _dad.is_downed:
		return false
	if in_day1_overtime:
		return true
	if flow.is_npc_control_claimed(_dad) or machine.has_scripted_control_claim():
		return false
	# Being nearby is not enough: he must have reached his ordinary scheduled
	# coaching task, not be walking past, fighting, eating, talking or recovering.
	var action := machine.get_active_action_descriptor()
	return (
		machine.current_state.name == &"RoutineTask" and machine.get_routine_task_target() == _training_spot
		and String(action.get("source", "")) == "schedule"
		and String(action.get("spot_id", "")) == "dad_training"
	)


func _on_dummy_struck(damage: float, _tags: Array[StringName]) -> void:
	if _exiting or damage <= 0.0 or get_node("/root/GameplayFlow").is_world_progression_locked():
		return
	var saves := get_node("/root/SaveSystem")
	var total := get_total_hits() + 1
	saves.set_value(TOTAL_HITS_KEY, total)
	if is_dad_watching():
		saves.set_value(WITNESSED_HITS_KEY, get_witnessed_hits() + 1)
	# Commit the counter before emitting progression signals. Only the newly
	# reached boundary pays; resetting health, travelling or loading never does.
	if total % maxi(hits_per_small_reward, 1) == 0 and small_reward_xp > 0:
		# Scale from saved lifetime hits, not session hits. Loading never pays old
		# milestones again; the next boundary continues the escalating reward.
		@warning_ignore("integer_division")
		var reward_xp: int = (total / maxi(hits_per_small_reward, 1)) * small_reward_xp
		get_node("/root/ProgressionSystem").add_global_xp(
			reward_xp, &"dummy_practice_ten_hits", {"practice_hits": total}
		)
		_show_reward("+%d XP — %d practice hits" % [reward_xp, total])
	_try_auto_start_milestone_dialogue()
	_refresh_presentation()


func _process(delta: float) -> void:
	if _exiting:
		return
	_update_dad_bark(delta)
	if get_node("/root/GameplayFlow").is_world_progression_locked():
		return
	_update_day1_overtime()
	_try_auto_start_milestone_dialogue()
	if _reward_remaining > 0.0:
		_reward_remaining = maxf(0.0, _reward_remaining - delta)
		if _reward_remaining == 0.0:
			presentation.set_reward_text("")
	_refresh_elapsed += delta
	if _refresh_elapsed >= 0.15:
		_refresh_elapsed = 0.0
		_refresh_presentation()


func _first_lesson_has_priority() -> bool:
	var phase := StringName(get_node("/root/SaveSystem").get_value(FIRST_LESSON_KEY, &""))
	if phase in [&"talk_to_dad", &"hit_dummy", &"make_space", &"report_to_dad"]:
		return true
	# Empty phase is an older/ordinary save, not an unfinished intro. Such saves
	# can still use repeatable practice without replaying the new first-day story.
	var lesson := get_node_or_null(first_lesson_path) if not first_lesson_path.is_empty() else null
	var lesson_presentation := lesson.get_node_or_null("Presentation") as TutorialPresentation if is_instance_valid(lesson) else null
	return is_instance_valid(lesson_presentation) and lesson_presentation.reward_panel.visible


func can_interact(actor: Node) -> bool:
	return (
		_session_id == &"" and not _first_lesson_has_priority() and get_pending_milestone() > 0
		and is_dad_watching() and is_instance_valid(_player) and actor == _player
		and not _player.dead and not _player.is_downed
		and _player.global_position.distance_to(_dad.global_position) <= conversation_distance
	)


func get_interaction_action(_actor: Node) -> StringName:
	return &"charm"


func get_interaction_priority(_actor: Node) -> int:
	# FirstCombatTutorial owns 250; its essential first lesson always wins.
	return 240


func get_interaction_prompt(_actor: Node) -> String:
	return "Hear Dad's %d-hit lesson" % get_pending_milestone()


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	return _begin_milestone_dialogue(get_pending_milestone())


func _try_auto_start_milestone_dialogue() -> void:
	if _exiting or _session_id != &"" or _first_lesson_has_priority():
		return
	var milestone := get_pending_milestone()
	if milestone <= 0 or milestone == _auto_triggered_milestone:
		return
	if not is_dad_watching() or not is_instance_valid(_player) or _player.dead or _player.is_downed:
		return
	var dialogue := get_node_or_null("/root/DialogueController")
	if dialogue != null and dialogue.has_method("is_dialogue_active") and bool(dialogue.call("is_dialogue_active")):
		return
	if _begin_milestone_dialogue(milestone):
		_auto_triggered_milestone = milestone


func _begin_milestone_dialogue(milestone: int) -> bool:
	var idx := MILESTONES.find(milestone)
	if idx < 0:
		return false
	var definition := DIALOGUES[idx]
	var result: Dictionary = get_node("/root/DialogueController").begin_modal_dialogue(
		self, definition, {&"dad": "Dad", &"player": "Player"}, _player
	)
	if not bool(result.get("accepted", false)):
		return false
	_session_id = StringName(result.get("session_id", &""))
	_session_milestone = milestone
	_refresh_presentation()
	return true


func _on_dialogue_finished(result: Dictionary) -> void:
	if _exiting or _session_id == &"" or StringName(result.get("session_id", &"")) != _session_id:
		return
	var milestone := _session_milestone
	_session_id = &""
	_session_milestone = 0
	if bool(result.get("completed", false)) and MILESTONES.has(milestone):
		var saves := get_node("/root/SaveSystem")
		var claimed: Array = saves.get_value(CLAIMED_MILESTONES_KEY, []).duplicate()
		if not claimed.has(milestone) and get_witnessed_hits() >= milestone:
			# One saved claim per conversation, written before XP signals. Cancelled
			# talks stay pending; later lessons collect any owed talks in order.
			claimed.append(milestone)
			saves.set_value(CLAIMED_MILESTONES_KEY, claimed)
			if milestone_dialogue_xp > 0:
				get_node("/root/ProgressionSystem").add_global_xp(
					milestone_dialogue_xp, &"dad_practice_milestone", {"witnessed_milestone": milestone}
				)
			if milestone == 100:
				saves.set_value(RUN_UNLOCKED_KEY, true)
				if is_instance_valid(_player) and _player.has_method("sync_story_run_unlock"):
					_player.call("sync_story_run_unlock")
				_release_day1_overtime()
				_show_reward("Dad's 100-hit lesson complete!\nRun unlocked! +%d XP" % milestone_dialogue_xp)
			else:
				_show_reward("Dad's %d-hit lesson complete!\n+%d XP" % [milestone, milestone_dialogue_xp])
	_refresh_presentation()


func _show_reward(text: String) -> void:
	if _first_lesson_has_priority():
		return
	_reward_remaining = reward_display_seconds
	presentation.set_reward_text(text)


func _refresh_presentation() -> void:
	if _exiting or not is_inside_tree() or not is_instance_valid(presentation):
		return
	presentation.visible = not _first_lesson_has_priority() and _session_id == &"" and not get_node("/root/GameplayFlow").is_world_progression_locked()
	# Solo practice gets only a small hit counter. Keep it under Presentation so
	# the first lesson, modal dialogue and world locks hide both modes together.
	hit_count.hide()
	var milestone := get_pending_milestone()
	var watching := is_dad_watching()
	if milestone <= 0 or not watching:
		presentation.clear_target()
		if is_instance_valid(_dummy) and _dummy.player_practice_active and is_instance_valid(_player) and _player.global_position.distance_to(_dummy.global_position) < 300.0:
			if watching:
				var witnessed := get_witnessed_hits()
				@warning_ignore("integer_division")
				var next := mini((witnessed / 100 + 1) * 100, 500)
				var status := "Dad watched %d/%d" % [witnessed, next] if witnessed < 500 else "Dad watched %d" % witnessed
				var prefix := "Overtime until 10:00" if _day1_overtime_active else "Training session"
				presentation.set_message("%s: %d hits • %s" % [prefix, get_total_hits(), status])
			else:
				presentation.set_message("")
				hit_count.text = "%d hits" % get_total_hits()
				hit_count.show()
		else:
			presentation.set_message("")
		return
	global_position = _dad.global_position
	presentation.set_message("Training session • Dad's %d-hit lesson is ready [%s]." % [milestone, _action_label(&"charm")])
	# The body excludes Dad's wide debugging/sight polygons and leaves his name
	# label unobstructed. The same Inspector-editable highlight scene is reused.
	presentation.show_target(_dad.get_node_or_null("BodyVisual"))


func _action_label(action: StringName) -> String:
	if InputMap.has_action(action):
		var events := InputMap.action_get_events(action)
		if not events.is_empty():
			return GameSettingsSystem.format_event_label_static(events[0])
	return String(action).capitalize()


func _on_input_bindings_changed(_action_name: StringName) -> void:
	_refresh_presentation()


func _on_world_lock_changed(_locked: bool) -> void:
	_refresh_presentation()


func _on_load_finished(success: bool, _path: String) -> void:
	if not success or _exiting:
		return
	var dialogue := get_node("/root/DialogueController")
	if _session_id != &"" and dialogue.current_session_id == _session_id:
		dialogue.cancel_dialogue("practice_progression_load")
	_session_id = &""
	_session_milestone = 0
	_reward_remaining = 0.0
	_release_day1_overtime()
	_day1_overtime_granted = false
	_auto_triggered_milestone = 0
	_clear_dad_bark()
	presentation.set_reward_text("")
	_restore()


func _exit_tree() -> void:
	_exiting = true
	for binding in [
		["/root/SaveSystem", &"load_finished", _on_load_finished],
		["/root/GameplayFlow", &"world_progression_lock_changed", _on_world_lock_changed],
		["/root/DialogueController", &"dialogue_session_finished", _on_dialogue_finished],
		["/root/GameSettings", &"input_bindings_changed", _on_input_bindings_changed],
	]:
		var source := get_node_or_null(binding[0])
		if source != null and source.is_connected(binding[1], binding[2]):
			source.disconnect(binding[1], binding[2])
	_release_day1_overtime()
	_clear_dad_bark()
	if is_instance_valid(_dummy) and _dummy.player_struck.is_connected(_on_dummy_struck):
		_dummy.player_struck.disconnect(_on_dummy_struck)
	if is_instance_valid(_dummy) and _dummy.player_knocked_out.is_connected(_on_dummy_knocked_player_out):
		_dummy.player_knocked_out.disconnect(_on_dummy_knocked_player_out)
	if is_instance_valid(_player):
		_player.unregister_interaction_candidate(self)
	var dialogue := get_node_or_null("/root/DialogueController")
	if dialogue != null and _session_id != &"" and dialogue.current_session_id == _session_id:
		dialogue.cancel_dialogue("practice_progression_scene_exit")
func _update_day1_overtime() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		return
	var current_day := int(world_time.get("day"))
	var current_hour := float(world_time.get("time_of_day_hours"))
	if _day1_overtime_active:
		var claimed: Array = get_node("/root/SaveSystem").get_value(CLAIMED_MILESTONES_KEY, [])
		if (
			current_day > 0
			or current_hour >= DAY1_OVERTIME_END_HOUR
			or (claimed.has(100) and _session_id == &"")
			or not is_instance_valid(_dad)
		):
			_release_day1_overtime()
			return
		var active_machine := _dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
		if active_machine != null and is_instance_valid(_dummy):
			active_machine.face_x_direction(_dummy.global_position.x - _dad.global_position.x)
		return

	if (
		_day1_overtime_granted
		or current_day != 0
		or current_hour < DAY1_OVERTIME_TRIGGER_HOUR
		or current_hour >= DAY1_OVERTIME_END_HOUR
		or get_witnessed_hits() >= 100
		or not is_dad_watching()
		or not is_instance_valid(_dad)
	):
		return

	var flow := get_node_or_null("/root/GameplayFlow")
	if flow == null or not flow.has_method("acquire_npc_control_claim"):
		return
	var token := int(flow.call("acquire_npc_control_claim", self, _dad, &"dad_day1_overtime", false))
	if token == 0:
		return
	_dad_overtime_claim_token = token
	_day1_overtime_active = true
	_day1_overtime_granted = true
	var machine := _dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
	if machine != null:
		machine.request_scripted_state(_dad_overtime_claim_token, &"ScriptedHold")
		machine.set_scripted_hold_animation(_dad_overtime_claim_token, &"sharpen_blade")
		if is_instance_valid(_dummy):
			machine.face_x_direction(_dummy.global_position.x - _dad.global_position.x)
	_show_dad_bark("Running behind? Fine, I'll give you until ten before work. Keep swinging!", 3.6)
	_refresh_presentation()


func _release_day1_overtime() -> void:
	if _dad_overtime_claim_token != 0:
		var flow := get_node_or_null("/root/GameplayFlow")
		if flow != null and flow.has_method("release_npc_control_claim"):
			flow.call("release_npc_control_claim", _dad_overtime_claim_token, self)
		_dad_overtime_claim_token = 0
	_day1_overtime_active = false


func _on_dummy_knocked_player_out(_knocked_player: Player) -> void:
	if _exiting or not is_inside_tree() or not is_instance_valid(_dummy):
		return
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null:
		return
	var dad := locations.call("get_live_npc", "dad") as Node2D
	if not is_instance_valid(dad) or not dad.is_inside_tree():
		return
	if dad.global_position.distance_to(_dummy.global_position) > maximum_watching_distance:
		return
	if dad is SocialNpc and dad.is_downed:
		return
	var machine := dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
	if machine != null and (machine.get_value(&"hp", 100.0) <= 0.0 or machine.get_value(&"knockout", 0.0) >= 100.0):
		return
	_dad = dad
	var line := DAD_KNOCKDOWN_LINES[_knockdown_bark_index % DAD_KNOCKDOWN_LINES.size()]
	_knockdown_bark_index += 1
	_show_dad_bark(line, 2.8)


func _ensure_dad_bark_bubble() -> void:
	if is_instance_valid(_dad_bark_panel):
		return
	_dad_bark_panel = PanelContainer.new()
	_dad_bark_panel.name = "DadTrainingBarkBubble"
	_dad_bark_panel.top_level = true
	_dad_bark_panel.z_index = 40
	_dad_bark_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.92, 0.85, 0.68, 0.96)
	style.border_color = Color(0.50, 0.40, 0.28, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(7)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	style.shadow_color = Color(0.10, 0.12, 0.11, 0.45)
	style.shadow_size = 4
	_dad_bark_panel.add_theme_stylebox_override("panel", style)
	_dad_bark_label = Label.new()
	_dad_bark_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dad_bark_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dad_bark_label.custom_minimum_size.x = 120.0
	_dad_bark_label.add_theme_color_override("font_color", Color(0.15, 0.19, 0.18, 1.0))
	_dad_bark_label.add_theme_font_size_override("font_size", 13)
	_dad_bark_panel.add_child(_dad_bark_label)
	add_child(_dad_bark_panel)
	_dad_bark_panel.visible = false


func _show_dad_bark(text: String, duration: float = 2.8) -> void:
	_ensure_dad_bark_bubble()
	_dad_bark_label.text = text
	_dad_bark_label.custom_minimum_size.x = minf(240.0, maxf(110.0, float(text.length()) * 7.5))
	_dad_bark_panel.reset_size()
	_dad_bark_panel.modulate.a = 1.0
	_dad_bark_panel.visible = true
	_dad_bark_remaining = duration
	_position_dad_bark()


func _position_dad_bark() -> void:
	if not is_instance_valid(_dad_bark_panel) or not _dad_bark_panel.visible:
		return
	if not is_instance_valid(_dad) or not _dad.is_inside_tree():
		_dad_bark_panel.visible = false
		return
	var bubble_size := _dad_bark_panel.get_combined_minimum_size()
	_dad_bark_panel.size = bubble_size
	_dad_bark_panel.global_position = _dad.global_position + Vector2(-bubble_size.x * 0.5, -138.0 - bubble_size.y)


func _update_dad_bark(delta: float) -> void:
	if not is_instance_valid(_dad_bark_panel) or not _dad_bark_panel.visible:
		return
	_dad_bark_remaining = maxf(0.0, _dad_bark_remaining - delta)
	if _dad_bark_remaining <= 0.0:
		_dad_bark_panel.visible = false
		return
	if _dad_bark_remaining < 0.4:
		_dad_bark_panel.modulate.a = _dad_bark_remaining / 0.4
	_position_dad_bark()


func _clear_dad_bark() -> void:
	_dad_bark_remaining = 0.0
	if is_instance_valid(_dad_bark_panel):
		_dad_bark_panel.visible = false

