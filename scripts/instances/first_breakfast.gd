extends Node2D

## Only the intro opts into this saved opening. Existing free-play saves are unaffected.
const SAVE_KEY: StringName = &"first_breakfast_phase"
const ACTIVE: StringName = &"join_family"
const COMPLETE: StringName = &"complete"
const WAKE_HOUR := 7.0 + 20.0 / 60.0
const HOME := "res://scenes/testscenes/realhometest.tscn"
const FAMILY := {"mom": "MomMealSeat", "dad": "DadMealSeat", "maid": "MaidMealSeat"}
const BREAKFAST_DIALOGUE := preload("res://data/dialogue/first_breakfast.tres")
# PC integration: use the existing desktop fonts, without touch-menu styling.
const PC_THEME: Theme = preload("res://ui/themes/sunlit_village_theme.tres")

var _clock_token: int = 0
var _npc_tokens: Dictionary = {}
var _session_id: StringName = &""
var _player: Player
var _objective_revealed := false
var _banner: Panel
var _label: Label
var _exiting := false


func _ready() -> void:
	_create_banner()
	get_node("/root/SaveSystem").load_finished.connect(_on_load_finished)
	get_node("/root/NpcLocations").npc_spawned.connect(_on_npc_spawned)
	get_node("/root/DialogueController").dialogue_session_finished.connect(_on_dialogue_finished)
	get_node("/root/GameplayFlow").world_progression_lock_changed.connect(_on_world_lock_changed)
	get_viewport().size_changed.connect(_layout_banner)
	if is_active():
		_acquire_clock()
		_objective_revealed = true
		call_deferred("_restore_opening")


func is_active() -> bool:
	if _exiting or not is_inside_tree():
		return false
	var saves := get_node_or_null("/root/SaveSystem")
	return saves != null and StringName(saves.get_value(SAVE_KEY, &"")) == ACTIVE


func begin_from_intro() -> void:
	get_node("/root/SaveSystem").set_value(SAVE_KEY, ACTIVE)
	_objective_revealed = false
	_acquire_clock()
	# A tiny rounding allowance keeps floor-based clock displays at 7:20, not 7:19.
	get_node("/root/WorldTime").set_time(0, WAKE_HOUR + 0.00000001)
	call_deferred("_initialize_breakfast")


func _initialize_breakfast() -> void:
	if not is_active():
		return
	if not get_node("/root/NpcWorldSimulation").prepare_first_breakfast():
		push_error("First breakfast could not prepare the household meal.")
		get_node("/root/SaveSystem").erase_value(SAVE_KEY)
		_release_opening()
		return
	_restore_opening()


func reveal_objective() -> void:
	_objective_revealed = true
	_refresh_banner()


func _acquire_clock() -> void:
	if _clock_token == 0:
		_clock_token = get_node("/root/WorldTime").acquire_clock_hold(self)


func _restore_opening() -> void:
	if not is_active():
		return
	_acquire_clock()
	_player = get_tree().get_first_node_in_group(&"player") as Player
	global_position = get_parent().get_node("PlayerMealSeat").global_position
	if _player != null:
		_player.register_interaction_candidate(self)
	for door in get_parent().find_children("*", "NpcTravelDoor", true, false):
		door.set_player_story_lock(self, "Join your family for breakfast first.")
	var locations := get_node("/root/NpcLocations")
	for npc_id in FAMILY:
		var record: Dictionary = locations.get_record_snapshot(npc_id)
		if record.is_empty():
			# Use the location tracker as the sole spawner, preserving stable IDs.
			locations.apply_simulated_record(npc_id, {
				"npc_id": npc_id, "node_name": npc_id.capitalize() + "Npc",
				"npc_scene_path": "res://scenes/creatures/%s_npc.tscn" % npc_id,
				"scene_path": HOME, "home_scene_path": HOME,
				"last_position": _seat_position(npc_id),
				"home_position": _seat_position(npc_id), "spawn_random": false,
				"last_simulated_total_hours": get_node("/root/WorldTime").get_total_hours(),
			})
		elif String(record.get("scene_path", "")) != HOME:
			# Finish through the existing transaction path so old reservations are released.
			locations.finish_scheduled_activity(npc_id, HOME, _seat_position(npc_id), "", _seat_position(npc_id))
		var npc: Node = locations.get_live_npc(npc_id)
		if npc != null:
			_seat_family_member(npc_id, npc)
	_refresh_banner()


func _seat_position(npc_id: String) -> Vector2:
	var seat := get_parent().get_node(FAMILY[npc_id]) as Node2D
	return Vector2(seat.global_position.x, 376.0)


func _on_npc_spawned(npc_id: String, npc: Node, scene_path: String) -> void:
	if scene_path == HOME and FAMILY.has(npc_id) and is_active():
		_seat_family_member(npc_id, npc)


func _seat_family_member(npc_id: String, npc: Node) -> void:
	var flow := get_node("/root/GameplayFlow")
	var token: int = flow.acquire_npc_control_claim(self, npc, &"first_breakfast", false)
	if token == 0:
		return
	_npc_tokens[npc_id] = token
	npc.set_npc_location_position(_seat_position(npc_id))
	var machine := npc.get_node("NpcStateMachine")
	machine.request_scripted_state(token, &"ScriptedHold")
	machine.set_scripted_hold_animation(token, &"eat")


func can_interact(actor: Node) -> bool:
	return (
		is_active() and _objective_revealed and _session_id == &""
		and actor == _player and is_instance_valid(_player)
		and _player.global_position.distance_to(global_position) <= 85.0
		and _npc_tokens.size() == FAMILY.size()
	)


func get_interaction_action(_actor: Node) -> StringName:
	return &"charm"


func get_interaction_priority(_actor: Node) -> int:
	return 250


func get_interaction_prompt(_actor: Node) -> String:
	return "Join breakfast"


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	var result: Dictionary = get_node("/root/DialogueController").begin_modal_dialogue(
		self, BREAKFAST_DIALOGUE, {&"player": "Player", &"mom": "Mom", &"dad": "Dad", &"maid": "Maid"}
	)
	if not bool(result.get("accepted", false)):
		return false
	_session_id = StringName(result.get("session_id", &""))
	_refresh_banner()
	return true


func _on_dialogue_finished(result: Dictionary) -> void:
	if _exiting or not is_inside_tree():
		return
	if _session_id == &"" or StringName(result.get("session_id", &"")) != _session_id:
		return
	_session_id = &""
	if bool(result.get("completed", false)):
		get_node("/root/SaveSystem").set_value(SAVE_KEY, COMPLETE)
		_release_opening()
		# Rejoin the real meal; Eat owns reservations, consumption and completion.
		for npc_id in FAMILY:
			var npc: Node = get_node("/root/NpcLocations").get_live_npc(npc_id)
			if npc != null:
				npc.get_node("NpcStateMachine").assign_eat_target(get_parent().get_node(FAMILY[npc_id]))
	_refresh_banner()


func _on_load_finished(success: bool, _path: String) -> void:
	if not success or _exiting or not is_inside_tree():
		return
	_release_opening()
	_session_id = &""
	if is_active():
		_acquire_clock()
		_objective_revealed = true
		call_deferred("_restore_opening")
	_refresh_banner()


func _release_opening() -> void:
	var flow := get_node_or_null("/root/GameplayFlow")
	if flow != null:
		for token in _npc_tokens.values():
			flow.release_npc_control_claim(token, self)
	_npc_tokens.clear()
	var clock := get_node_or_null("/root/WorldTime")
	if clock != null:
		clock.release_clock_hold(_clock_token, self)
	_clock_token = 0
	if is_instance_valid(_player):
		_player.unregister_interaction_candidate(self)
	for door in get_parent().find_children("*", "NpcTravelDoor", true, false):
		door.clear_player_story_lock(self)


func _exit_tree() -> void:
	# Autoload signals outlive this scene. Disconnect before releasing claims,
	# which can synchronously emit more signals during a scene transition.
	_exiting = true
	for binding in [
		["/root/SaveSystem", &"load_finished", _on_load_finished],
		["/root/NpcLocations", &"npc_spawned", _on_npc_spawned],
		["/root/DialogueController", &"dialogue_session_finished", _on_dialogue_finished],
		["/root/GameplayFlow", &"world_progression_lock_changed", _on_world_lock_changed],
	]:
		var source := get_node_or_null(binding[0])
		if source != null and source.is_connected(binding[1], binding[2]):
			source.disconnect(binding[1], binding[2])
	if get_viewport().size_changed.is_connected(_layout_banner):
		get_viewport().size_changed.disconnect(_layout_banner)
	var dialogue := get_node_or_null("/root/DialogueController")
	if dialogue != null and _session_id != &"" and dialogue.current_session_id == _session_id:
		dialogue.cancel_dialogue("first_breakfast_scene_exit")
	_release_opening()


func _create_banner() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	# A wrapped Label inside a zero-height Container can cache a very tall
	# minimum size before receiving its width. Own these two small rects directly.
	_banner = Panel.new()
	_banner.name = "BreakfastObjective"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.theme = PC_THEME
	layer.add_child(_banner)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.10, 0.075, 0.88)
	style.border_color = Color(0.65, 0.51, 0.30, 0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	_banner.add_theme_stylebox_override("panel", style)
	_label = Label.new()
	_label.text = "Leave the room. Let's get some breakfast."
	_label.clip_text = true
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.77))
	_banner.add_child(_label)
	_layout_banner()
	_refresh_banner()


func _layout_banner() -> void:
	if _exiting or not is_inside_tree() or not is_instance_valid(_banner) or not is_instance_valid(_label):
		return
	var safe: Rect2 = get_viewport().get_visible_rect().grow(-12.0)
	var width := minf(480.0, safe.size.x)
	var text_width := maxf(width - 32.0, 1.0)
	var font := _label.get_theme_font("font")
	var font_size := _label.get_theme_font_size("font_size")
	var text_height := font.get_multiline_string_size(
		_label.text, HORIZONTAL_ALIGNMENT_LEFT, text_width, font_size
	).y
	# Establish the width before wrapping: a width of zero shapes one character
	# per line and its cached minimum height otherwise survives later resizing.
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.position = Vector2(16.0, 10.0)
	_label.size = Vector2(text_width, ceilf(text_height))
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# PC integration: leave space below the original HP/MP and needs icons.
	# Only this new objective moves; the established desktop HUD stays untouched.
	_banner.position = Vector2(safe.get_center().x - width * 0.5, safe.position.y + 84.0)
	_banner.size = Vector2(width, ceilf(text_height) + 20.0)


func _on_world_lock_changed(_locked: bool) -> void:
	_refresh_banner()


func _refresh_banner() -> void:
	if _exiting or not is_inside_tree() or not is_instance_valid(_banner):
		return
	_banner.visible = (
		is_active() and _objective_revealed and _session_id == &""
		and not get_node("/root/GameplayFlow").is_world_progression_locked()
	)
