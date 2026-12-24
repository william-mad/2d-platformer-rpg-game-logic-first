extends Node2D

## Opt-in, saved first-day lesson. Daily Dad scheduling lives independently in
## dad_training.tres; completing this controller never removes that activity.
## Its Presentation instance sits below the original PC knockout meter, which
## must remain readable while this lesson asks a downed player to try again.
const SAVE_KEY: StringName = &"first_combat_tutorial_phase"
const HITS_KEY: StringName = &"first_combat_tutorial_hits"
const RETRY_KEY: StringName = &"first_combat_tutorial_spacing_retry"
const TALK: StringName = &"talk_to_dad"
const HITS: StringName = &"hit_dummy"
const SPACE: StringName = &"make_space"
const REPORT: StringName = &"report_to_dad"
const COMPLETE: StringName = &"complete"
const HOME := "res://scenes/testscenes/realhometest.tscn"
const YARD := "res://scenes/testscenes/realtest1.tscn"
const LESSON := preload("res://data/dialogue/dad_first_combat.tres")
const CONCLUSION := preload("res://data/dialogue/dad_first_combat_complete.tres")

@export_group("Lesson Targets")
## Only set the dummy in the yard instance; the home instance points to its exit.
@export var dummy_path: NodePath
@export var exit_door_path: NodePath
@export_range(1, 10, 1) var required_hits := 3
@export_range(80.0, 240.0, 5.0, "suffix:px") var retreat_distance := 140.0
@export_range(1.0, 20.0, 0.5, "suffix:s") var reward_display_seconds := 8.0

@onready var presentation: TutorialPresentation = $Presentation

var _clock_token := 0
var _session_id: StringName = &""
var _session_phase: StringName = &""
var _player: Player
var _dummy: PracticeDummy
var _dad: Node2D
var _refresh_elapsed := 0.0
var _reward_remaining := 0.0
var _exiting := false
var _conclusion_auto_started := false
var _pushed_tutorial_music := false


func _ready() -> void:
	get_node("/root/SaveSystem").load_finished.connect(_on_load_finished)
	get_node("/root/GameplayFlow").world_progression_lock_changed.connect(_on_world_lock_changed)
	get_node("/root/DialogueController").dialogue_session_finished.connect(_on_dialogue_finished)
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_signal(&"input_bindings_changed"):
		game_settings.connect(&"input_bindings_changed", _on_input_bindings_changed)
	# Acquire during scene readiness, before the travel transaction can release
	# its own lock. Target binding may wait a frame; the 07:40 hold must not.
	if is_active():
		_clock_token = get_node("/root/WorldTime").acquire_clock_hold(self)
	call_deferred("_restore")


func _phase() -> StringName:
	return StringName(get_node("/root/SaveSystem").get_value(SAVE_KEY, &""))


func is_active() -> bool:
	return not _exiting and is_inside_tree() and _phase() in [TALK, HITS, SPACE, REPORT]


func begin_after_breakfast() -> void:
	var saves := get_node("/root/SaveSystem")
	if StringName(saves.get_value(SAVE_KEY, &"")) == &"":
		saves.set_value(SAVE_KEY, TALK)
		saves.set_value(HITS_KEY, 0)
		saves.set_value(RETRY_KEY, false)
	_restore()


func _restore() -> void:
	if _exiting or not is_inside_tree():
		return
	_player = get_tree().get_first_node_in_group(&"player") as Player
	_dummy = get_node_or_null(dummy_path) as PracticeDummy if not dummy_path.is_empty() else null
	if _dummy != null and not _dummy.player_struck.is_connected(_on_dummy_struck):
		_dummy.player_struck.connect(_on_dummy_struck)
	if _dummy != null and not _dummy.player_knocked_out.is_connected(_on_dummy_knocked_out):
		_dummy.player_knocked_out.connect(_on_dummy_knocked_out)
	if is_active():
		if _clock_token == 0:
			_clock_token = get_node("/root/WorldTime").acquire_clock_hold(self)
		if _player != null:
			_player.register_interaction_candidate(self)
		# Keep the first-day route within the two scenes that own this saved lesson.
		# Home <-> yard stays open; optional side trips become available afterward.
		for door in get_parent().find_children("*", "NpcTravelDoor", true, false):
			if door.target_scene_path not in [HOME, YARD]:
				door.set_player_story_lock(self, "Finish Dad's first lesson by the dummy first.")
	else:
		_release()
	_refresh_presentation()


func _process(delta: float) -> void:
	if _exiting or get_node("/root/GameplayFlow").is_world_progression_locked():
		return
	if _reward_remaining > 0.0:
		_reward_remaining = maxf(0.0, _reward_remaining - delta)
		if _reward_remaining == 0.0:
			presentation.set_reward_text("")
			presentation.clear_target()
	if not is_active():
		return
	_refresh_elapsed += delta
	if _refresh_elapsed < 0.15:
		return
	_refresh_elapsed = 0.0
	_dad = get_node("/root/NpcLocations").get_live_npc("dad") as Node2D
	if is_instance_valid(_dad):
		global_position = _dad.global_position
	if _phase() == SPACE and is_instance_valid(_dummy) and is_instance_valid(_player):
		# A successful retreat includes waiting out the physical rebound. Being
		# knocked down outside the range is not the same as avoiding the dummy.
		var clearance := maxf(retreat_distance, _dummy.get_swing_danger_radius())
		if (
			_player.is_on_floor() and not _player.is_downed and not _player.dead
			and not _dummy.is_swinging()
			and not bool(get_node("/root/SaveSystem").get_value(RETRY_KEY, false))
			and absf(_player.global_position.x - _dummy.global_position.x) >= clearance
		):
			get_node("/root/SaveSystem").set_value(SAVE_KEY, REPORT)
			_conclusion_auto_started = false
	if _phase() == REPORT and not _conclusion_auto_started:
		_try_auto_start_conclusion()
	_sync_tutorial_music_layer()
	_refresh_presentation()


func can_interact(actor: Node) -> bool:
	return (
		is_active() and _phase() in [TALK, REPORT] and _session_id == &""
		and is_instance_valid(_dummy) and is_instance_valid(_dad)
		and actor == _player and is_instance_valid(_player)
		and not _player.dead and not _player.is_downed
		and _player.global_position.distance_to(_dad.global_position) <= 100.0
	)


func get_interaction_action(_actor: Node) -> StringName:
	return &"charm"


func get_interaction_priority(_actor: Node) -> int:
	return 250


func get_interaction_prompt(_actor: Node) -> String:
	return "Talk to Dad about training"


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	return _begin_phase_dialogue(_phase())


func _try_auto_start_conclusion() -> void:
	if (
		_exiting
		or _session_id != &""
		or _phase() != REPORT
		or not is_instance_valid(_dummy)
		or not is_instance_valid(_dad)
		or not is_instance_valid(_player)
		or _player.dead
		or _player.is_downed
	):
		return
	var dialogue := get_node_or_null("/root/DialogueController")
	if dialogue != null and dialogue.has_method("is_dialogue_active") and bool(dialogue.call("is_dialogue_active")):
		return
	if _begin_phase_dialogue(REPORT):
		_conclusion_auto_started = true


func _begin_phase_dialogue(phase: StringName) -> bool:
	_session_phase = phase
	var definition := LESSON if _session_phase == TALK else CONCLUSION
	var result: Dictionary = get_node("/root/DialogueController").begin_modal_dialogue(
		self, definition, {&"dad": "Dad", &"player": "Player"}, _player
	)
	if not bool(result.get("accepted", false)):
		_session_phase = &""
		return false
	_session_id = StringName(result.get("session_id", &""))
	_refresh_presentation()
	return true


func _on_dummy_struck(damage: float, tags: Array[StringName]) -> void:
	if not is_active() or _phase() not in [HITS, SPACE] or damage <= 0.0 or not tags.has(&"melee"):
		return
	if get_node("/root/GameplayFlow").is_world_progression_locked():
		return
	var saves := get_node("/root/SaveSystem")
	if _phase() == SPACE:
		# A caught rebound asks for one fresh strike and a clean retreat, without
		# deleting legitimate lifetime hits or any already-earned practice XP.
		saves.set_value(RETRY_KEY, false)
		_refresh_presentation()
		return
	var hits := mini(int(saves.get_value(HITS_KEY, 0)) + 1, required_hits)
	# Record actual damaging player contacts, not input presses or practice time.
	# Progress survives scene transitions/reloads; pre-lesson hits never count.
	saves.set_value(HITS_KEY, hits)
	if hits >= required_hits:
		saves.set_value(SAVE_KEY, SPACE)
	_refresh_presentation()


func _on_dummy_knocked_out(player: Player) -> void:
	if is_active() and _phase() == SPACE and player == _player:
		get_node("/root/SaveSystem").set_value(RETRY_KEY, true)
		_refresh_presentation()


func _on_dialogue_finished(result: Dictionary) -> void:
	if _exiting or _session_id == &"" or StringName(result.get("session_id", &"")) != _session_id:
		return
	_session_id = &""
	if bool(result.get("completed", false)) and is_active() and _phase() == _session_phase:
		if _session_phase == TALK:
			get_node("/root/SaveSystem").set_value(SAVE_KEY, HITS)
		elif _session_phase == REPORT:
			_complete_lesson()
	_session_phase = &""
	_refresh_presentation()


func _complete_lesson() -> void:
	if _phase() != REPORT:
		return
	var progression := get_node("/root/ProgressionSystem")
	var old_level: int = progression.get_global_level()
	var award := maxi(0, int(progression.get_xp_required_for_level(2)) - int(progression.get_global_xp()))
	# Mark complete synchronously before the XP signal can call other systems.
	# Top up to level 2 without resetting existing XP or farming repeat rewards.
	get_node("/root/SaveSystem").set_value(SAVE_KEY, COMPLETE)
	progression.add_global_xp(award, &"dad_first_combat", {"tutorial": true})
	_release()
	_reward_remaining = reward_display_seconds
	var text := "First combat lesson complete!"
	if award > 0:
		text += "\n+%d XP" % award
	if old_level < 2 and progression.get_global_level() >= 2:
		text += " — Level 2 reached!"
	presentation.set_reward_text(text)
	var hud := get_node_or_null("/root/PlayerHud")
	if hud != null and is_instance_valid(hud.level_label):
		# The XP message already names the reward; a second caption over the
		# top-edge level widget would obscure the established desktop HUD.
		presentation.show_target(hud.level_label)
	else:
		presentation.show_target(presentation.reward_panel, "Lesson earned")


func _refresh_presentation() -> void:
	if _exiting or not is_inside_tree() or not is_instance_valid(presentation):
		return
	presentation.visible = not get_node("/root/GameplayFlow").is_world_progression_locked() and _session_id == &""
	if not is_active():
		presentation.set_message("")
		if _reward_remaining == 0.0:
			presentation.clear_target()
		return
	if not is_instance_valid(_dummy):
		presentation.set_message("7:40 — Breakfast is over. Go outside and talk to Dad by the dummy.")
		presentation.show_target(get_node_or_null(exit_door_path), "Go outside")
		return
	var phase := _phase()
	if phase == TALK or phase == REPORT:
		var instruction := "Talk to Dad by the dummy" if phase == TALK else "Good spacing! Talk to Dad to finish your lesson"
		presentation.set_message("%s [%s]" % [instruction, _action_label(&"charm")])
		# NPC roots also contain sight/debug polygons. Focus the existing body
		# visual so the cue outlines Dad, not the entire area he can perceive.
		var dad_visual: Node = _dad.get_node_or_null("BodyVisual") if is_instance_valid(_dad) else null
		# Dad already has a name label above his body; the banner supplies the
		# instruction, so a duplicate floating caption would overlap that label.
		presentation.show_target(dad_visual)
	elif phase == HITS:
		var hits: int = get_node("/root/SaveSystem").get_value(HITS_KEY, 0)
		presentation.set_message("Attack [%s], then watch the rebound! Land %d hits: %d/%d" % [_action_label(&"attack"), required_hits, hits, required_hits])
		presentation.show_target(_dummy, "Practice dummy")
	elif phase == SPACE:
		if bool(get_node("/root/SaveSystem").get_value(RETRY_KEY, false)):
			presentation.set_message("Rebound caught you! Get up, strike again, then retreat.")
		else:
			presentation.set_message("Step out of reach and wait for the dummy to stop swinging.")
		presentation.show_target(_dummy, "Make space")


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
	_session_id = &""
	_session_phase = &""
	_conclusion_auto_started = false
	_reward_remaining = 0.0
	presentation.set_reward_text("")
	_release()
	_restore()


func _release() -> void:
	_pop_tutorial_music_layer()
	var clock := get_node_or_null("/root/WorldTime")
	if clock != null:
		clock.release_clock_hold(_clock_token, self)
	_clock_token = 0
	if is_instance_valid(_player):
		_player.unregister_interaction_candidate(self)
	for door in get_parent().find_children("*", "NpcTravelDoor", true, false):
		door.clear_player_story_lock(self)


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
	if is_instance_valid(_dummy) and _dummy.player_struck.is_connected(_on_dummy_struck):
		_dummy.player_struck.disconnect(_on_dummy_struck)
	if is_instance_valid(_dummy) and _dummy.player_knocked_out.is_connected(_on_dummy_knocked_out):
		_dummy.player_knocked_out.disconnect(_on_dummy_knocked_out)
	var dialogue := get_node_or_null("/root/DialogueController")
	if dialogue != null and _session_id != &"" and dialogue.current_session_id == _session_id:
		dialogue.cancel_dialogue("combat_tutorial_scene_exit")
	_release()


func _is_within_dad_training_hours() -> bool:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_method("get_total_hours"):
		return false
	return DadTrainingSpot.TRAINING_DEFINITION.is_active_at(float(world_time.call("get_total_hours")))


func _sync_tutorial_music_layer() -> void:
	var wants_music := (
		is_active()
		and is_instance_valid(_dummy)
		and _phase() in [HITS, SPACE]
		and _is_within_dad_training_hours()
	)
	if wants_music and not _pushed_tutorial_music:
		var audio_director := get_node_or_null("/root/AudioDirector")
		if audio_director != null and audio_director.has_method("push_music_layer"):
			audio_director.call("push_music_layer", &"activity_minigame", &"music.combat")
			_pushed_tutorial_music = true
	elif not wants_music and _pushed_tutorial_music:
		_pop_tutorial_music_layer()


func _pop_tutorial_music_layer() -> void:
	if not _pushed_tutorial_music:
		return
	_pushed_tutorial_music = false
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director != null and audio_director.has_method("pop_music_layer"):
		audio_director.call("pop_music_layer", &"activity_minigame")
