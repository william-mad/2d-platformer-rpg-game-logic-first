class_name DummyPracticeProgression extends Node2D

## Yard practice belongs to the save, not the dummy's temporary health/reset
## cycle. Dad's witnessed total is separate: unsupervised work still earns the
## small ten-hit reward, but cannot unlock a conversation he did not observe.
const TOTAL_HITS_KEY: StringName = &"dummy_practice_total_hits"
const WITNESSED_HITS_KEY: StringName = &"dummy_practice_dad_witnessed_hits"
const CLAIMED_MILESTONES_KEY: StringName = &"dummy_practice_dad_claimed_milestones"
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


func _ready() -> void:
	get_node("/root/SaveSystem").load_finished.connect(_on_load_finished)
	get_node("/root/GameplayFlow").world_progression_lock_changed.connect(_on_world_lock_changed)
	get_node("/root/DialogueController").dialogue_session_finished.connect(_on_dialogue_finished)
	call_deferred("_restore")


func _restore() -> void:
	if _exiting or not is_inside_tree():
		return
	_player = get_tree().get_first_node_in_group(&"player") as Player
	_dummy = get_node_or_null(dummy_path) as PracticeDummy if not dummy_path.is_empty() else null
	_training_spot = get_node_or_null(training_spot_path) as NpcNeedSpot if not training_spot_path.is_empty() else null
	if is_instance_valid(_dummy) and not _dummy.player_struck.is_connected(_on_dummy_struck):
		_dummy.player_struck.connect(_on_dummy_struck)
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
	if not definition.is_active_at(get_node("/root/WorldTime").get_total_hours()):
		return false
	if _dad.global_position.distance_to(_dummy.global_position) > maximum_watching_distance:
		return false
	if _dad.global_position.distance_to(_training_spot.global_position) > maximum_spot_distance:
		return false
	var machine := _dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
	if machine == null or machine.current_state == null:
		return false
	if flow.is_npc_control_claimed(_dad) or machine.has_scripted_control_claim():
		return false
	if machine.get_value(&"hp", 100.0) <= 0.0 or machine.get_value(&"knockout", 0.0) >= 100.0:
		return false
	if _dad is SocialNpc and _dad.is_downed:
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
	_refresh_presentation()


func _process(delta: float) -> void:
	if _exiting or get_node("/root/GameplayFlow").is_world_progression_locked():
		return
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
	var milestone := get_pending_milestone()
	var definition := DIALOGUES[MILESTONES.find(milestone)]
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
				presentation.set_message("Training session: %d hits • %s" % [get_total_hits(), status])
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
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
			return OS.get_keycode_string(key)
	return String(action).capitalize()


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
	presentation.set_reward_text("")
	_restore()


func _exit_tree() -> void:
	_exiting = true
	for binding in [
		["/root/SaveSystem", &"load_finished", _on_load_finished],
		["/root/GameplayFlow", &"world_progression_lock_changed", _on_world_lock_changed],
		["/root/DialogueController", &"dialogue_session_finished", _on_dialogue_finished],
	]:
		var source := get_node_or_null(binding[0])
		if source != null and source.is_connected(binding[1], binding[2]):
			source.disconnect(binding[1], binding[2])
	if is_instance_valid(_dummy) and _dummy.player_struck.is_connected(_on_dummy_struck):
		_dummy.player_struck.disconnect(_on_dummy_struck)
	if is_instance_valid(_player):
		_player.unregister_interaction_candidate(self)
	var dialogue := get_node_or_null("/root/DialogueController")
	if dialogue != null and _session_id != &"" and dialogue.current_session_id == _session_id:
		dialogue.cancel_dialogue("practice_progression_scene_exit")
