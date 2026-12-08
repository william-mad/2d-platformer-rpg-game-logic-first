class_name IntroBedArrival
extends CanvasLayer

const DEFAULT_MOM_WAKEUP_DIALOGUE := preload("res://data/dialogue/intro_mom_wakeup.tres")
# Bed footboard right edge in realhometest.tscn sits at x = -798; keep Mom
# standing cleanly right beside the foot of the bed without overlapping it.
const MOM_BED_FOOTBOARD_CLEAR_X: float = -772.0

enum WakeupPhase {
	INACTIVE,
	FADING_IN,
	THOUGHTS,
	MOM_ENTERING,
	MOM_TALKING,
	MOM_LEAVING,
	DONE,
}

@export var arrival_spawn_id: StringName = &"intro_bed"
@export_range(0.1, 6.0, 0.1, "suffix:s") var room_fade_seconds: float = 3.5
@export_range(0.0, 3.0, 0.1, "suffix:s") var player_fade_delay_seconds: float = 0.6
@export_range(0.1, 6.0, 0.1, "suffix:s") var player_fade_seconds: float = 3.0
@export_range(0.1, 10.0, 0.1, "suffix:s") var birds_fade_out_seconds: float = 6.0
@export_range(-80.0, -20.0, 1.0, "suffix:dB") var silent_volume_db: float = -60.0
@export_category("Wakeup Thoughts")
@export var wakeup_thought_lines: PackedStringArray = PackedStringArray([
	"I wonder why I feel so weird",
	"I must have had a weird dream",
	"Breakfast smells nice",
])
@export_range(0.0, 2.0, 0.05, "suffix:s") var wakeup_lead_in_seconds: float = 0.25
@export_range(1.0, 2000.0, 1.0, "suffix:chars/s") var wakeup_chars_per_second: float = 28.0
@export_range(0.0, 5.0, 0.05, "suffix:s") var wakeup_line_hold_seconds: float = 1.35
@export_range(0.0, 2.0, 0.05, "suffix:s") var wakeup_line_fade_seconds: float = 0.35
@export_range(0.0, 2.0, 0.05, "suffix:s") var wakeup_line_gap_seconds: float = 0.2
@export_category("Mom Wakeup Visit")
@export var mom_wakeup_visit_enabled: bool = true
@export var wakeup_dialogue_definition: DialogueDefinition = DEFAULT_MOM_WAKEUP_DIALOGUE
@export var wakeup_speaker_names: Dictionary = {
	&"mom": "Mom",
	&"player": "Player",
}
@export_range(2.0, 20.0, 0.5, "suffix:s") var mom_walk_timeout_seconds: float = 10.0
@export_category("Post-arrival Dialogue")
@export var epilogue_dialogue_definition: DialogueDefinition
@export var epilogue_speaker_names: Dictionary = {
	&"mom": "Mom",
	&"player": "Player",
}

@onready var overlay: ColorRect = %IntroBedArrivalOverlay
@onready var birds: AudioStreamPlayer = %IntroBedArrivalBirds

var current_phase: WakeupPhase = WakeupPhase.INACTIVE
var _player: Player
var last_dialogue_result: Dictionary = {}
var wakeup_caption: IntroTypewriterCaption
var _wakeup_caption_screen: Control
var _dialogue_session_id: StringName = &""
var _arrival_tween: Tween
var _birds_tween: Tween
var _mom_claim_token: int = 0
var _mom_stage_pos: Vector2 = Vector2.ZERO
var _mom_talk_pos: Vector2 = Vector2.ZERO
var _mom_exit_pos: Vector2 = Vector2.ZERO
var _mom_enter_marker: Marker2D
var _mom_exit_marker: Marker2D
var _mom_walk_requested: bool = false
var _mom_phase_elapsed: float = 0.0


func _ready() -> void:
	set_physics_process(false)
	_player = get_tree().get_first_node_in_group(&"player") as Player
	if (
		_player == null
		or StringName(_player.get_meta(&"arrival_spawn_id", &"")) != arrival_spawn_id
	):
		visible = false
		return
	_player.remove_meta(&"arrival_spawn_id")
	_compute_mom_visit_positions()
	var breakfast := get_parent().get_node_or_null("FirstBreakfast")
	if breakfast != null:
		breakfast.begin_from_intro(mom_wakeup_visit_enabled, _mom_stage_pos)
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if dialogue_controller != null:
		dialogue_controller.dialogue_session_finished.connect(_on_dialogue_session_finished)
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow != null and gameplay_flow.has_signal(&"world_progression_lock_changed"):
		gameplay_flow.world_progression_lock_changed.connect(_on_world_lock_changed)
	_ensure_wakeup_caption()
	var room_animation := get_parent().get_node_or_null("RoomVisibilityAnimation") as AnimationPlayer
	if room_animation != null and room_animation.has_animation(&"bedroom"):
		room_animation.play(&"bedroom")

	_lock_player_movement()
	var has_bed_visual := _get_house_layer_controller() != null
	if has_bed_visual:
		_player.modulate.a = 1.0
		_set_intro_bed_frame(RealHomeHouseLayers.BED_FRAME_ASLEEP)
	else:
		_player.modulate.a = 0.0
	overlay.modulate.a = 1.0
	visible = true
	current_phase = WakeupPhase.FADING_IN
	set_physics_process(mom_wakeup_visit_enabled)
	birds.play()

	_arrival_tween = create_tween()
	_arrival_tween.set_parallel(true)
	_arrival_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_arrival_tween.tween_property(
		overlay, "modulate:a", 0.0, room_fade_seconds
	)
	if has_bed_visual:
		var open_eyes_delay := player_fade_delay_seconds + player_fade_seconds * 0.5
		_arrival_tween.tween_callback(_open_eyes_in_bed).set_delay(open_eyes_delay)
		var arrival_finish_delay := player_fade_delay_seconds + player_fade_seconds
		_arrival_tween.tween_callback(_finish_player_arrival).set_delay(arrival_finish_delay)
	else:
		var player_track := _arrival_tween.tween_property(
			_player, "modulate:a", 1.0, player_fade_seconds
		)
		player_track.set_delay(player_fade_delay_seconds)
		player_track.finished.connect(_finish_player_arrival, CONNECT_ONE_SHOT)

	_birds_tween = create_tween()
	_birds_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_birds_tween.tween_property(
		birds, "volume_db", silent_volume_db, birds_fade_out_seconds
	)
	_birds_tween.finished.connect(birds.stop, CONNECT_ONE_SHOT)


func _physics_process(delta: float) -> void:
	if not mom_wakeup_visit_enabled or current_phase in [WakeupPhase.INACTIVE, WakeupPhase.DONE]:
		set_physics_process(false)
		return
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if (
		gameplay_flow != null
		and gameplay_flow.has_method("is_world_progression_locked")
		and bool(gameplay_flow.call("is_world_progression_locked"))
	):
		return

	if current_phase in [WakeupPhase.FADING_IN, WakeupPhase.THOUGHTS]:
		_ensure_mom_staged_outside_room()
		return

	if current_phase == WakeupPhase.MOM_ENTERING:
		_step_mom_entering(delta)
	elif current_phase == WakeupPhase.MOM_LEAVING:
		_step_mom_leaving(delta)


func _exit_tree() -> void:
	_clear_intro_bed_visual()
	_cancel_owned_dialogue()
	_release_mom_wakeup_claim()
	_cleanup_mom_markers()
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if (
		dialogue_controller != null
		and dialogue_controller.has_signal(&"dialogue_session_finished")
		and dialogue_controller.dialogue_session_finished.is_connected(_on_dialogue_session_finished)
	):
		dialogue_controller.dialogue_session_finished.disconnect(_on_dialogue_session_finished)
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if (
		gameplay_flow != null
		and gameplay_flow.has_signal(&"world_progression_lock_changed")
		and gameplay_flow.world_progression_lock_changed.is_connected(_on_world_lock_changed)
	):
		gameplay_flow.world_progression_lock_changed.disconnect(_on_world_lock_changed)
	if wakeup_caption != null and is_instance_valid(wakeup_caption):
		wakeup_caption.clear()
	if _arrival_tween != null and _arrival_tween.is_valid():
		_arrival_tween.kill()
	if _birds_tween != null and _birds_tween.is_valid():
		_birds_tween.kill()


func _finish_player_arrival() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_set_intro_bed_frame(RealHomeHouseLayers.BED_FRAME_DROWSY)
	overlay.visible = false
	var breakfast := get_parent().get_node_or_null("FirstBreakfast")
	if breakfast != null and breakfast.is_active():
		if not wakeup_thought_lines.is_empty():
			current_phase = WakeupPhase.THOUGHTS
			_start_wakeup_thoughts()
		else:
			_after_wakeup_thoughts()
		return
	_start_epilogue_dialogue()


func _ensure_wakeup_caption() -> void:
	if wakeup_caption != null and is_instance_valid(wakeup_caption):
		return
	_wakeup_caption_screen = Control.new()
	_wakeup_caption_screen.name = "WakeupThoughtsScreen"
	_wakeup_caption_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wakeup_caption_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wakeup_caption_screen)

	wakeup_caption = IntroTypewriterCaption.new()
	wakeup_caption.name = "WakeupThoughtCaption"
	wakeup_caption.anchor_left = 0.0
	wakeup_caption.anchor_right = 1.0
	wakeup_caption.anchor_top = 0.0
	wakeup_caption.anchor_bottom = 0.0
	wakeup_caption.offset_top = 86.0
	wakeup_caption.offset_bottom = 142.0
	wakeup_caption.font_size = 16
	wakeup_caption.show_backdrop = true
	wakeup_caption.backdrop_color = Color(0.05, 0.05, 0.08, 0.66)
	wakeup_caption.sequence_finished.connect(_on_wakeup_thoughts_finished)
	_wakeup_caption_screen.add_child(wakeup_caption)


func _start_wakeup_thoughts() -> void:
	_ensure_wakeup_caption()
	_refresh_wakeup_caption_visibility()
	wakeup_caption.play_sequence(
		wakeup_thought_lines,
		wakeup_chars_per_second,
		wakeup_line_hold_seconds,
		wakeup_line_fade_seconds,
		wakeup_line_gap_seconds,
		wakeup_lead_in_seconds
	)


func _on_wakeup_thoughts_finished() -> void:
	if not is_inside_tree() or current_phase != WakeupPhase.THOUGHTS:
		return
	_after_wakeup_thoughts()


func _after_wakeup_thoughts() -> void:
	if mom_wakeup_visit_enabled and wakeup_dialogue_definition != null:
		_begin_mom_enter()
		return
	_complete_wakeup_and_reveal_breakfast()


func _compute_mom_visit_positions() -> void:
	var door := get_parent().get_node_or_null("BedroomClassroomInteriorDoor") as Node2D
	if door != null and _player != null and _player.global_position.x < door.global_position.x:
		var outside_x := door.global_position.x + 96.0
		var desired_talk_x := maxf(_player.global_position.x + 144.0, MOM_BED_FOOTBOARD_CLEAR_X)
		var talk_x := clampf(
			desired_talk_x,
			_player.global_position.x + 56.0,
			door.global_position.x - 84.0
		)
		_mom_stage_pos = Vector2(outside_x, 376.0)
		_mom_talk_pos = Vector2(talk_x, 376.0)
		_mom_exit_pos = Vector2(outside_x, 376.0)
	elif _player != null:
		_mom_stage_pos = Vector2(_player.global_position.x + 116.0, 376.0)
		_mom_talk_pos = Vector2(_player.global_position.x + 72.0, 376.0)
		_mom_exit_pos = Vector2(_player.global_position.x + 116.0, 376.0)


func _ensure_mom_markers() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	if _mom_enter_marker == null or not is_instance_valid(_mom_enter_marker):
		_mom_enter_marker = Marker2D.new()
		_mom_enter_marker.name = "IntroMomWakeupTalkSpot"
		parent_node.add_child(_mom_enter_marker)
	_mom_enter_marker.global_position = _mom_talk_pos

	if _mom_exit_marker == null or not is_instance_valid(_mom_exit_marker):
		_mom_exit_marker = Marker2D.new()
		_mom_exit_marker.name = "IntroMomWakeupExitSpot"
		parent_node.add_child(_mom_exit_marker)
	_mom_exit_marker.global_position = _mom_exit_pos


func _cleanup_mom_markers() -> void:
	for marker in [_mom_enter_marker, _mom_exit_marker]:
		if marker != null and is_instance_valid(marker):
			marker.queue_free()
	_mom_enter_marker = null
	_mom_exit_marker = null


func _get_live_mom() -> Node2D:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null:
		return null
	return locations.get_live_npc("mom") as Node2D


func _ensure_mom_staged_outside_room() -> bool:
	if _mom_claim_token != 0:
		return true
	var mom := _get_live_mom()
	if mom == null or not is_instance_valid(mom):
		return false
	var flow := get_node_or_null("/root/GameplayFlow")
	if flow == null:
		return false
	_mom_claim_token = int(flow.acquire_npc_control_claim(self, mom, &"intro_mom_wakeup", false))
	if _mom_claim_token == 0:
		return false
	if mom.has_method("set_npc_location_position"):
		mom.call("set_npc_location_position", _mom_stage_pos)
	else:
		mom.global_position = _mom_stage_pos
	var machine := mom.get_node_or_null("NpcStateMachine")
	if machine != null:
		machine.request_scripted_state(_mom_claim_token, &"ScriptedHold")
		machine.set_scripted_hold_animation(_mom_claim_token, &"idle")
	return true


func _begin_mom_enter() -> void:
	current_phase = WakeupPhase.MOM_ENTERING
	_set_intro_bed_frame(RealHomeHouseLayers.BED_FRAME_AWAKE)
	_mom_walk_requested = false
	_mom_phase_elapsed = 0.0
	_ensure_mom_markers()
	set_physics_process(true)
	_try_request_mom_enter_walk()


func _try_request_mom_enter_walk() -> void:
	if _mom_walk_requested or not _ensure_mom_staged_outside_room():
		return
	var mom := _get_live_mom()
	if mom == null or _mom_enter_marker == null:
		return
	var machine := mom.get_node_or_null("NpcStateMachine")
	if machine == null:
		return
	machine.set_scripted_facing_target(_mom_claim_token, _player)
	machine.set_scripted_hold_animation(_mom_claim_token, &"idle")
	_mom_walk_requested = bool(machine.request_scripted_state(
		_mom_claim_token,
		&"MoveToTarget",
		_mom_enter_marker,
		&"ScriptedHold",
		&"intro_mom_wakeup_enter"
	))


func _step_mom_entering(delta: float) -> void:
	_mom_phase_elapsed += delta
	if not _mom_walk_requested:
		_try_request_mom_enter_walk()
		if _mom_phase_elapsed >= mom_walk_timeout_seconds:
			_begin_mom_talk()
		return
	var mom := _get_live_mom()
	if mom == null:
		if _mom_phase_elapsed >= mom_walk_timeout_seconds:
			_complete_wakeup_and_reveal_breakfast()
		return
	var machine := mom.get_node_or_null("NpcStateMachine")
	var arrived := absf(mom.global_position.x - _mom_talk_pos.x) <= 22.0
	if not arrived and _mom_phase_elapsed >= 0.15 and machine != null and machine.current_state != null:
		arrived = machine.current_state.name == &"ScriptedHold"
	if arrived or _mom_phase_elapsed >= mom_walk_timeout_seconds:
		if machine != null:
			machine.set_scripted_facing_target(_mom_claim_token, _player)
			machine.request_scripted_state(_mom_claim_token, &"ScriptedHold")
		_begin_mom_talk()


func _begin_mom_talk() -> void:
	current_phase = WakeupPhase.MOM_TALKING
	_mom_phase_elapsed = 0.0
	var mom := _get_live_mom()
	if mom != null and _mom_claim_token != 0:
		var machine := mom.get_node_or_null("NpcStateMachine")
		if machine != null:
			machine.set_scripted_facing_target(_mom_claim_token, _player)
			machine.set_scripted_hold_animation(_mom_claim_token, &"talk")
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if (
		dialogue_controller == null
		or not dialogue_controller.has_method("begin_modal_dialogue")
		or wakeup_dialogue_definition == null
	):
		_begin_mom_leave()
		return
	var result = dialogue_controller.call(
		"begin_modal_dialogue",
		self,
		wakeup_dialogue_definition,
		wakeup_speaker_names
	)
	if not (result is Dictionary) or not bool(result.get("accepted", false)):
		push_warning("Intro Mom wakeup dialogue was rejected.")
		_begin_mom_leave()
		return
	_dialogue_session_id = StringName(result.get("session_id", &""))


func _begin_mom_leave() -> void:
	current_phase = WakeupPhase.MOM_LEAVING
	_mom_walk_requested = false
	_mom_phase_elapsed = 0.0
	_ensure_mom_markers()
	set_physics_process(true)
	_try_request_mom_leave_walk()


func _try_request_mom_leave_walk() -> void:
	if _mom_walk_requested or _mom_claim_token == 0:
		return
	var mom := _get_live_mom()
	if mom == null or _mom_exit_marker == null:
		return
	var machine := mom.get_node_or_null("NpcStateMachine")
	if machine == null:
		return
	machine.set_scripted_facing_target(_mom_claim_token, null)
	machine.set_scripted_hold_animation(_mom_claim_token, &"idle")
	_mom_walk_requested = bool(machine.request_scripted_state(
		_mom_claim_token,
		&"MoveToTarget",
		_mom_exit_marker,
		&"ScriptedHold",
		&"intro_mom_wakeup_leave"
	))


func _step_mom_leaving(delta: float) -> void:
	_mom_phase_elapsed += delta
	if not _mom_walk_requested:
		_try_request_mom_leave_walk()
		if _mom_phase_elapsed >= mom_walk_timeout_seconds:
			_complete_wakeup_and_reveal_breakfast()
		return
	var mom := _get_live_mom()
	if mom == null:
		_complete_wakeup_and_reveal_breakfast()
		return
	var machine := mom.get_node_or_null("NpcStateMachine")
	var exited := mom.global_position.x >= _mom_exit_pos.x - 16.0
	if not exited and _mom_phase_elapsed >= 0.15 and machine != null and machine.current_state != null:
		exited = machine.current_state.name == &"ScriptedHold"
	if exited or _mom_phase_elapsed >= mom_walk_timeout_seconds:
		_complete_wakeup_and_reveal_breakfast()


func _complete_wakeup_and_reveal_breakfast() -> void:
	if current_phase == WakeupPhase.DONE:
		return
	current_phase = WakeupPhase.DONE
	set_physics_process(false)
	_release_mom_wakeup_claim()
	_cleanup_mom_markers()
	var breakfast := get_parent().get_node_or_null("FirstBreakfast")
	if breakfast != null and breakfast.is_active():
		breakfast.complete_mom_wakeup_visit()
		_restore_player_control()
		breakfast.reveal_objective()
	else:
		_restore_player_control()


func _release_mom_wakeup_claim() -> void:
	if _mom_claim_token == 0:
		return
	var flow := get_node_or_null("/root/GameplayFlow")
	if flow != null and flow.has_method("release_npc_control_claim"):
		flow.release_npc_control_claim(_mom_claim_token, self)
	_mom_claim_token = 0


func _on_world_lock_changed(_locked: bool) -> void:
	_refresh_wakeup_caption_visibility()


func _refresh_wakeup_caption_visibility() -> void:
	if _wakeup_caption_screen == null or not is_instance_valid(_wakeup_caption_screen):
		return
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	var locked := (
		gameplay_flow != null
		and gameplay_flow.has_method("is_world_progression_locked")
		and bool(gameplay_flow.call("is_world_progression_locked"))
	)
	_wakeup_caption_screen.visible = not locked


func _start_epilogue_dialogue() -> void:
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if (
		dialogue_controller == null
		or not dialogue_controller.has_method("begin_modal_dialogue")
		or epilogue_dialogue_definition == null
	):
		_restore_player_control()
		return
	var result = dialogue_controller.call(
		"begin_modal_dialogue",
		self,
		epilogue_dialogue_definition,
		epilogue_speaker_names
	)
	if not (result is Dictionary) or not bool(result.get("accepted", false)):
		push_warning("Intro post-arrival dialogue was rejected.")
		_restore_player_control()
		return
	_dialogue_session_id = StringName(result.get("session_id", &""))


func _on_dialogue_session_finished(result: Dictionary) -> void:
	if StringName(result.get("session_id", &"")) != _dialogue_session_id:
		return
	_dialogue_session_id = &""
	last_dialogue_result = result.duplicate(true)
	if current_phase == WakeupPhase.MOM_TALKING:
		_begin_mom_leave()
		return
	_restore_player_control()


func _lock_player_movement() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_player.set_process(false)
	_player.set_physics_process(false)
	_player.set_process_unhandled_input(false)
	_player.velocity = Vector2.ZERO
	if _player.has_method("apply_facing_left"):
		_player.apply_facing_left(false)


func _restore_player_control() -> void:
	_clear_intro_bed_visual()
	if _player == null or not is_instance_valid(_player):
		return
	_player.set_process(true)
	_player.set_physics_process(true)
	_player.set_process_unhandled_input(true)


func _get_house_layer_controller() -> RealHomeHouseLayers:
	var parent_node := get_parent()
	if parent_node == null:
		return null
	return parent_node.get_node_or_null("HouseLayerController") as RealHomeHouseLayers


func _set_intro_bed_frame(frame_idx: int) -> void:
	var house_layers := _get_house_layer_controller()
	if house_layers != null:
		house_layers.set_intro_bed_frame(frame_idx, _player)


func _clear_intro_bed_visual() -> void:
	var house_layers := _get_house_layer_controller()
	if house_layers != null:
		house_layers.clear_intro_bed_state()


func _open_eyes_in_bed() -> void:
	if current_phase == WakeupPhase.FADING_IN:
		_set_intro_bed_frame(RealHomeHouseLayers.BED_FRAME_DROWSY)


func _cancel_owned_dialogue() -> void:
	if _dialogue_session_id == &"":
		return
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if (
		dialogue_controller != null
		and dialogue_controller.has_method("is_dialogue_active")
		and bool(dialogue_controller.call("is_dialogue_active"))
		and StringName(dialogue_controller.get("current_session_id")) == _dialogue_session_id
	):
		dialogue_controller.call("cancel_dialogue", "intro_bed_arrival_removed")
	_dialogue_session_id = &""
