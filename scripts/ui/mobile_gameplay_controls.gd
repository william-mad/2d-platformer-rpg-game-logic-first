class_name MobileGameplayControls
extends Control

const REFERENCE_PHONE_SURFACE := Vector2(754.0, 496.0)
const JOYSTICK_RADIUS := 76.0
const JOYSTICK_DEADZONE := 0.20
const JOYSTICK_RELEASE_DEADZONE := 0.12
const JUMP_PRESS_THRESHOLD := 0.50
const JUMP_RELEASE_THRESHOLD := 0.25
const CROUCH_PRESS_THRESHOLD := 0.62
const CROUCH_RELEASE_THRESHOLD := 0.38
const BUTTON_RADIUS := 42.0
const MENU_TOUCH_SIZE := Vector2(104.0, 48.0)
const MOBILE_INTERACTION_MENU_POSITION := Vector2(18.0, 100.0)
const MOBILE_INTERACTION_MENU_MIN_SIZE := Vector2(380.0, 310.0)
const MOBILE_INTERACTION_OPTION_HEIGHT := 48.0
const MOBILE_INTERACTION_TITLE_FONT_SIZE := 20
const MOBILE_INTERACTION_OPTION_FONT_SIZE := 18
const MOBILE_INTERACTION_FEEDBACK_FONT_SIZE := 14
const MOBILE_MENU_EDGE_MARGIN := 12.0
const ACTION_LABELS := {
	&"attack": "ATTACK",
	&"dash": "DASH",
	&"charm": "[C]",
	&"up": "DOOR",
}
const ACTION_CAPTIONS := {
	&"attack": "HOLD: MAGIC",
	&"dash": "",
	&"charm": "",
	&"up": "",
}

@export var force_enabled := false
@export var show_on_desktop := false

var _joystick_touch_id := -1
var _joystick_vector := Vector2.ZERO
var _touch_actions: Dictionary = {}
var _action_touch_counts: Dictionary = {}
var _interaction_interactor_ref: WeakRef
var _intro_movement_only: bool = false
var _input_generation: int = 0
var _world_input_blocked: bool = false
var _player_input_claimed: bool = false
var _interactive_activity_claimed: bool = false
var _player_claim_token: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)
	visibility_changed.connect(_on_visibility_changed)
	resized.connect(_on_surface_changed)
	if not get_viewport().size_changed.is_connected(_on_surface_changed):
		get_viewport().size_changed.connect(_on_surface_changed)
	var flow := get_node_or_null("/root/GameplayFlow")
	if flow != null:
		flow.world_progression_lock_changed.connect(_on_world_input_lock_changed)
		flow.player_control_claim_changed.connect(_on_player_control_claim_changed)
		_on_world_input_lock_changed(flow.is_world_progression_locked())
		var player := get_tree().get_first_node_in_group("player")
		if player != null:
			var claim: Dictionary = flow.get_player_control_claim(player)
			if not claim.is_empty():
				_on_player_control_claim_changed(player, true, int(claim.get("token_id", 0)))
	var loader := get_node_or_null("/root/SceneLoader")
	if loader != null:
		loader.scene_load_started.connect(_on_scene_load_started)
	var pause_system := get_node_or_null("/root/PauseSystem")
	if pause_system != null:
		pause_system.hit_stop_finished.connect(_on_hit_stop_finished)
	_configure_mobile_window_scaling()
	_refresh_visibility()


func _exit_tree() -> void:
	_release_all_actions()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var pause_system := get_node_or_null("/root/PauseSystem")
	var hit_stop_only := pause_system != null and bool(pause_system.call("is_hit_stop_only"))
	if get_tree().paused and not hit_stop_only:
		_release_all_actions()
		return
	var dialogue := get_node_or_null("/root/DialogueController")
	var intro_dialogue_active := (
		_intro_movement_only
		and dialogue != null
		and bool(dialogue.call("is_dialogue_active"))
	)
	if (_world_input_blocked and not _intro_movement_only) or _player_input_claimed or intro_dialogue_active:
		return

	var touch := event as InputEventScreenTouch
	if touch != null:
		# NPC interaction menus remain in viewport/canvas coordinates and get first
		# chance at the touch before gameplay controls.
		if (
			touch.pressed
			and not touch.canceled
			and not _intro_movement_only
			and _handle_interaction_menu_touch(touch.position)
		):
			get_viewport().set_input_as_handled()
			return

		if (
			touch.pressed
			and not touch.canceled
			and not _intro_movement_only
			and _is_menu_touch(touch.position)
		):
			_request_pause_menu()
			get_viewport().set_input_as_handled()
			return

		var consumed := false
		if touch.pressed and not touch.canceled:
			consumed = _begin_touch(touch.index, touch.position)
		else:
			consumed = _end_touch(touch.index, touch.canceled)
		# Leave unowned touches available to dialogue, inventory, intro minigames,
		# pause UI and other touchscreen interfaces.
		if consumed:
			get_viewport().set_input_as_handled()
		return

	var drag := event as InputEventScreenDrag
	if drag != null and _touch_actions.has(drag.index):
		if drag.index == _joystick_touch_id:
			_update_joystick(drag.position)
		# Action fingers keep their original button until lifted. Drifting while
		# charging magic must not release an attack or slide onto another action.
		get_viewport().set_input_as_handled()


func refresh_for_platform() -> void:
	_configure_mobile_window_scaling()
	_refresh_visibility()
	refresh_interaction_menu_mobile_ui()
	queue_redraw()


func set_intro_movement_only(enabled: bool) -> void:
	if _intro_movement_only == enabled:
		return
	_release_all_actions()
	_intro_movement_only = enabled
	if not enabled:
		refresh_interaction_menu_mobile_ui()
	queue_redraw()


func is_intro_movement_only() -> bool:
	return _intro_movement_only


func _on_surface_changed() -> void:
	_release_all_actions()
	queue_redraw()
	refresh_interaction_menu_mobile_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all_actions()


func _on_world_input_lock_changed(locked: bool) -> void:
	var pause_system := get_node_or_null("/root/PauseSystem")
	var hit_stop_only: bool = pause_system != null and pause_system.is_hit_stop_only()
	_world_input_blocked = locked and not hit_stop_only
	if _world_input_blocked and not _intro_movement_only:
		_release_all_actions()


func _on_hit_stop_finished() -> void:
	var flow := get_node_or_null("/root/GameplayFlow")
	if flow != null:
		_on_world_input_lock_changed(flow.is_world_progression_locked())


func _on_player_control_claim_changed(_player: Node, claimed: bool, token: int) -> void:
	if not claimed and token != _player_claim_token:
		return
	_player_claim_token = token if claimed else 0
	var claim_reason := &""
	if claimed and _player != null:
		var flow := get_node_or_null("/root/GameplayFlow")
		if flow != null and flow.has_method("get_player_control_claim"):
			var claim: Dictionary = flow.call("get_player_control_claim", _player)
			claim_reason = StringName(claim.get("reason", &""))
	_interactive_activity_claimed = claimed and claim_reason == &"interactive_activity"
	_player_input_claimed = claimed and not _interactive_activity_claimed
	if claimed:
		_release_all_actions()
	queue_redraw()


func _on_scene_load_started(_path: String) -> void:
	_player_input_claimed = false
	_interactive_activity_claimed = false
	_player_claim_token = 0
	_interaction_interactor_ref = null
	_release_all_actions()


func _get_control_scale() -> float:
	if size.y <= 0.0:
		return 1.0
	return clampf(size.y / REFERENCE_PHONE_SURFACE.y, 0.82, 1.35)


func get_joystick_center() -> Vector2:
	var ui_scale := _get_control_scale()
	return Vector2(
		size.x - 96.0 * ui_scale,
		size.y - 104.0 * ui_scale
	)


func get_action_button_center(action: StringName) -> Vector2:
	var ui_scale := _get_control_scale()
	match action:
		&"attack":
			return Vector2(58.0 * ui_scale, size.y - 66.0 * ui_scale)
		&"dash":
			return Vector2(152.0 * ui_scale, size.y - 66.0 * ui_scale)
		&"charm":
			return Vector2(58.0 * ui_scale, size.y - 154.0 * ui_scale)
		&"up":
			return Vector2(152.0 * ui_scale, size.y - 154.0 * ui_scale)
		_:
			return Vector2.ZERO


func get_menu_button_center() -> Vector2:
	var ui_scale := _get_control_scale()
	return Vector2(size.x * 0.5, 34.0 * ui_scale)


func get_action_button_radius(action: StringName) -> float:
	return (BUTTON_RADIUS if action == &"attack" else 36.0) * _get_control_scale()


func get_joystick_vector() -> Vector2:
	return _joystick_vector


func _configure_mobile_window_scaling() -> void:
	if not OS.has_feature("mobile"):
		return
	var window := get_tree().root
	# EXPAND makes the virtual canvas adopt the phone's aspect ratio instead of
	# letterboxing the 754x496 PC viewport. FRACTIONAL fills the available phone
	# surface, while nearest-neighbour texture filtering preserves hard pixel-art
	# edges and the aspect ratio remains unchanged.
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL


func _refresh_visibility() -> void:
	visible = force_enabled or show_on_desktop or OS.has_feature("mobile")
	if not visible:
		_release_all_actions()
	queue_redraw()


func _is_menu_touch(position: Vector2) -> bool:
	if _intro_movement_only:
		return false
	var ui_scale := _get_control_scale()
	var touch_size := MENU_TOUCH_SIZE * ui_scale
	var center := get_menu_button_center()
	return Rect2(center - touch_size * 0.5, touch_size).has_point(position)


func _request_pause_menu() -> void:
	_release_all_actions()
	var pause_system := get_node_or_null("/root/PauseSystem")
	if pause_system != null and pause_system.has_method("open_pause_menu"):
		pause_system.call("open_pause_menu")


func _get_npc_talk_interactor() -> PlayerNpcTalkInteractor:
	if _interaction_interactor_ref != null:
		var cached := _interaction_interactor_ref.get_ref() as PlayerNpcTalkInteractor
		if cached != null and is_instance_valid(cached) and cached.is_inside_tree():
			return cached

	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		_interaction_interactor_ref = null
		return null
	var found := _find_npc_talk_interactor(player)
	_interaction_interactor_ref = weakref(found) if found != null else null
	return found


func _find_npc_talk_interactor(node: Node) -> PlayerNpcTalkInteractor:
	if node is PlayerNpcTalkInteractor:
		return node as PlayerNpcTalkInteractor
	for child in node.get_children():
		var found := _find_npc_talk_interactor(child)
		if found != null:
			return found
	return null


## Called when menu content is shown or the viewport changes, never every frame.
func refresh_interaction_menu_mobile_ui(interactor: PlayerNpcTalkInteractor = null) -> void:
	if _intro_movement_only or not (force_enabled or OS.has_feature("mobile")):
		return
	if interactor == null:
		interactor = _get_npc_talk_interactor()
	if interactor == null or not is_instance_valid(interactor) or not interactor.is_inside_tree():
		return
	_interaction_interactor_ref = weakref(interactor)
	if interactor.active_menu == &"":
		return
	var panel := interactor.menu_panel
	if panel == null or not is_instance_valid(panel) or not panel.visible:
		return

	# Unlike portraits, menus must remain completely visible. Fit the interaction
	# menu inside the expanded mobile viewport and only shrink it when absolutely
	# necessary for a smaller screen.
	var screen_rect := get_viewport().get_visible_rect()
	if screen_rect.size.x <= 0.0 or screen_rect.size.y <= 0.0:
		return
	var available_size := Vector2(
		maxf(screen_rect.size.x - MOBILE_MENU_EDGE_MARGIN * 2.0, 1.0),
		maxf(screen_rect.size.y - MOBILE_MENU_EDGE_MARGIN * 2.0, 1.0)
	)
	var fit_scale := minf(
		1.0,
		minf(
			available_size.x / MOBILE_INTERACTION_MENU_MIN_SIZE.x,
			available_size.y / MOBILE_INTERACTION_MENU_MIN_SIZE.y
		)
	)
	var target_size := MOBILE_INTERACTION_MENU_MIN_SIZE * fit_scale
	var minimum_position := screen_rect.position + Vector2.ONE * MOBILE_MENU_EDGE_MARGIN
	var maximum_position := (
		screen_rect.position + screen_rect.size
		- Vector2.ONE * MOBILE_MENU_EDGE_MARGIN
		- target_size
	)
	var preferred_position := screen_rect.position + MOBILE_INTERACTION_MENU_POSITION * fit_scale
	var target_position := Vector2(
		clampf(preferred_position.x, minimum_position.x, maximum_position.x),
		clampf(preferred_position.y, minimum_position.y, maximum_position.y)
	)

	interactor.menu_position = target_position
	interactor.menu_minimum_size = target_size

	panel.position = target_position
	panel.custom_minimum_size = target_size
	panel.size = target_size

	var margin := panel.get_child(0) as MarginContainer if panel.get_child_count() > 0 else null
	if margin != null:
		margin.add_theme_constant_override("margin_left", maxi(8, roundi(16.0 * fit_scale)))
		margin.add_theme_constant_override("margin_top", maxi(6, roundi(12.0 * fit_scale)))
		margin.add_theme_constant_override("margin_right", maxi(8, roundi(16.0 * fit_scale)))
		margin.add_theme_constant_override("margin_bottom", maxi(6, roundi(12.0 * fit_scale)))
		var stack := margin.get_child(0) as VBoxContainer if margin.get_child_count() > 0 else null
		if stack != null:
			stack.add_theme_constant_override("separation", maxi(3, roundi(6.0 * fit_scale)))

	if interactor.menu_title_label != null:
		interactor.menu_title_label.add_theme_font_size_override(
			"font_size", maxi(14, roundi(MOBILE_INTERACTION_TITLE_FONT_SIZE * fit_scale))
		)
		interactor.menu_title_label.custom_minimum_size.y = maxf(22.0, 28.0 * fit_scale)
		interactor.menu_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	for option_label in interactor.menu_option_labels:
		if option_label == null:
			continue
		option_label.custom_minimum_size.y = maxf(34.0, MOBILE_INTERACTION_OPTION_HEIGHT * fit_scale)
		option_label.add_theme_font_size_override(
			"font_size", maxi(14, roundi(MOBILE_INTERACTION_OPTION_FONT_SIZE * fit_scale))
		)
		option_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	if interactor.menu_feedback_label != null:
		interactor.menu_feedback_label.add_theme_font_size_override(
			"font_size", maxi(11, roundi(MOBILE_INTERACTION_FEEDBACK_FONT_SIZE * fit_scale))
		)


func _handle_interaction_menu_touch(position: Vector2) -> bool:
	var interactor := _get_npc_talk_interactor()
	if interactor == null or interactor.active_menu == &"":
		return false

	var panel := interactor.menu_panel
	if panel == null or not is_instance_valid(panel) or not panel.visible:
		return false
	var panel_rect := panel.get_global_rect()
	if not panel_rect.has_point(position):
		return false

	var option_count := mini(
		interactor.current_menu_option_count,
		interactor.menu_option_labels.size()
	)
	for index in range(option_count):
		var option_label := interactor.menu_option_labels[index]
		if option_label == null or not option_label.visible:
			continue
		var label_rect := option_label.get_global_rect()
		var touch_rect := Rect2(
			Vector2(panel_rect.position.x, label_rect.position.y - 3.0),
			Vector2(panel_rect.size.x, label_rect.size.y + 6.0)
		)
		if touch_rect.has_point(position):
			_select_interaction_menu_option(interactor, index)
			return true

	return true


func _select_interaction_menu_option(
	interactor: PlayerNpcTalkInteractor,
	selected_index: int
) -> void:
	if selected_index < 0 or selected_index >= interactor.current_menu_option_count:
		return
	match interactor.active_menu:
		&"interaction":
			interactor.call("_handle_interaction_option", selected_index)
		&"talk":
			interactor.call("_handle_talk_option", selected_index)
		&"gossip":
			interactor.call("_handle_gossip_option", selected_index)
		&"npc_prompt":
			interactor.call("_handle_npc_prompt_option", selected_index)


func _begin_touch(touch_id: int, position: Vector2) -> bool:
	if _touch_actions.has(touch_id):
		return true

	var ui_scale := _get_control_scale()
	var joystick_radius := JOYSTICK_RADIUS * ui_scale
	if position.distance_to(get_joystick_center()) <= joystick_radius * 1.30:
		_touch_actions[touch_id] = []
		# A second finger in the pad cannot steal or strand the first one's input.
		if _joystick_touch_id < 0:
			_joystick_touch_id = touch_id
			_update_joystick(position)
		return true
	if _intro_movement_only:
		return false

	# Expanded targets can overlap slightly; choose the closest button instead
	# of dictionary order deciding what a near-edge tap means.
	var closest_action: StringName = &""
	var closest_distance := INF
	for action in ACTION_LABELS:
		var distance := position.distance_to(get_action_button_center(action))
		if distance <= get_action_button_radius(action) + 7.0 * ui_scale and distance < closest_distance:
			closest_action = action
			closest_distance = distance
	if closest_action != &"":
		_touch_actions[touch_id] = [closest_action]
		_press_action(closest_action)
		queue_redraw()
		return true
	return false


func _end_touch(touch_id: int, canceled: bool = false) -> bool:
	if not _touch_actions.has(touch_id) and touch_id != _joystick_touch_id:
		return false
	if touch_id == _joystick_touch_id:
		_joystick_touch_id = -1
		_joystick_vector = Vector2.ZERO
	var previous_actions: Array = _touch_actions.get(touch_id, [])
	_touch_actions.erase(touch_id)
	for action in previous_actions:
		_release_action(StringName(action), canceled)
	queue_redraw()
	return true


func _update_joystick(position: Vector2) -> void:
	if _joystick_touch_id < 0:
		return
	var joystick_radius := JOYSTICK_RADIUS * _get_control_scale()
	var offset := position - get_joystick_center()
	_joystick_vector = offset.limit_length(joystick_radius) / joystick_radius
	# Resolve axes independently: a long upward swipe must not dilute the
	# horizontal component and stop a running jump. The visual knob stays round.
	var axes := offset / joystick_radius
	var previous_actions: Array = _touch_actions.get(_joystick_touch_id, [])
	var next_actions: Array[StringName] = []
	if axes.x <= -JOYSTICK_DEADZONE:
		next_actions.append(&"left")
	elif axes.x >= JOYSTICK_DEADZONE:
		next_actions.append(&"right")
	elif axes.x < -JOYSTICK_RELEASE_DEADZONE and previous_actions.has(&"left"):
		next_actions.append(&"left")
	elif axes.x > JOYSTICK_RELEASE_DEADZONE and previous_actions.has(&"right"):
		next_actions.append(&"right")
	if _interactive_activity_claimed:
		if axes.y <= -JOYSTICK_DEADZONE:
			next_actions.append(&"up")
		elif axes.y >= JOYSTICK_DEADZONE:
			next_actions.append(&"crouch")
		elif axes.y < -JOYSTICK_RELEASE_DEADZONE and previous_actions.has(&"up"):
			next_actions.append(&"up")
		elif axes.y > JOYSTICK_RELEASE_DEADZONE and previous_actions.has(&"crouch"):
			next_actions.append(&"crouch")
	elif not _intro_movement_only:
		var jump_threshold := JUMP_RELEASE_THRESHOLD if previous_actions.has(&"jump") else JUMP_PRESS_THRESHOLD
		var crouch_threshold := CROUCH_RELEASE_THRESHOLD if previous_actions.has(&"crouch") else CROUCH_PRESS_THRESHOLD
		if axes.y <= -jump_threshold:
			next_actions.append(&"jump")
		elif axes.y >= crouch_threshold:
			next_actions.append(&"crouch")

	var generation := _input_generation
	_touch_actions[_joystick_touch_id] = next_actions
	for action in previous_actions:
		if not next_actions.has(StringName(action)):
			_release_action(StringName(action))
			if generation != _input_generation:
				return
	for action in next_actions:
		if not previous_actions.has(action):
			_press_action(action)
			if generation != _input_generation:
				return
	queue_redraw()


func _press_action(action: StringName) -> void:
	var touch_count := int(_action_touch_counts.get(action, 0)) + 1
	_action_touch_counts[action] = touch_count
	if touch_count == 1:
		_emit_action(action, true)


func _release_action(action: StringName, canceled: bool = false) -> void:
	if not _action_touch_counts.has(action):
		return
	var touch_count := maxi(int(_action_touch_counts.get(action, 0)) - 1, 0)
	if touch_count > 0:
		_action_touch_counts[action] = touch_count
		return
	_action_touch_counts.erase(action)
	if canceled:
		_cancel_action(action)
	else:
		_emit_action(action, false)


func _cancel_action(action: StringName) -> void:
	if action != &"attack":
		_emit_action(action, false)
		return
	# A canceled touch, app switch or modal handoff is not an intentional
	# attack release. Discard the charge without firing a punch or spell.
	Input.action_release(action)
	if not is_inside_tree():
		return
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("clear_mana_charge"):
		player.clear_mana_charge()


func _emit_action(action: StringName, pressed: bool) -> void:
	if not InputMap.has_action(action):
		return
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
	var action_event := InputEventAction.new()
	action_event.action = action
	action_event.pressed = pressed
	action_event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(action_event)


func _release_all_actions() -> void:
	_input_generation += 1
	var actions := _action_touch_counts.keys()
	_action_touch_counts.clear()
	_touch_actions.clear()
	_joystick_touch_id = -1
	_joystick_vector = Vector2.ZERO
	# Input dispatch can synchronously open dialogue or remove this scene.
	# Clear ownership first, so those callbacks cannot restore stale touches.
	for action in actions:
		_cancel_action(StringName(action))
	queue_redraw()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_release_all_actions()
	else:
		refresh_interaction_menu_mobile_ui()


func _draw() -> void:
	if not visible:
		return

	var ui_scale := _get_control_scale()
	var guide_color := Color(0.82, 0.9, 1.0, 0.34)
	var label_color := Color(0.94, 0.97, 1.0, 0.86)
	var caption_color := Color(0.86, 0.91, 0.98, 0.68)
	var active_color := Color(0.38, 0.78, 1.0, 0.98)
	var joystick_center := get_joystick_center()
	var joystick_radius := JOYSTICK_RADIUS * ui_scale
	if _intro_movement_only:
		_draw_direction_markers(joystick_center, label_color, ui_scale, true)
		return
	draw_circle(joystick_center, joystick_radius, Color(0.035, 0.065, 0.10, 0.20))
	draw_arc(joystick_center, joystick_radius, 0.0, TAU, 64, guide_color, maxf(2.0, 2.0 * ui_scale), true)
	_draw_direction_markers(joystick_center, label_color, ui_scale, false)

	var thumb_center := joystick_center + _joystick_vector * (joystick_radius * 0.52)
	draw_arc(
		thumb_center,
		22.0 * ui_scale,
		0.0,
		TAU,
		32,
		active_color if _joystick_touch_id >= 0 else guide_color,
		maxf(2.0, 2.0 * ui_scale),
		true
	)

	var font := ThemeDB.fallback_font
	var action_font_size := maxi(11, roundi(13.0 * ui_scale))
	var caption_font_size := maxi(9, roundi(10.0 * ui_scale))
	_draw_centered_label("UP" if _interactive_activity_claimed else "JUMP", joystick_center + Vector2(0.0, -86.0 * ui_scale), caption_font_size, caption_color)
	for action in ACTION_LABELS:
		var center := get_action_button_center(action)
		var is_active := int(_action_touch_counts.get(action, 0)) > 0
		var radius := get_action_button_radius(action)
		var ink := active_color if is_active else label_color
		draw_circle(center, radius, Color(0.06, 0.14, 0.21, 0.64) if is_active else Color(0.035, 0.065, 0.10, 0.32))
		draw_arc(center, radius, 0.0, TAU, 48, ink if is_active else guide_color, 2.0 * ui_scale, true)
		_draw_action_icon(action, center + Vector2(0.0, -10.0 * ui_scale), ink, ui_scale)
		var label: String = ACTION_LABELS[action]
		_draw_centered_label(label, center + Vector2(0.0, 22.0 * ui_scale), action_font_size, ink)
		var caption: String = ACTION_CAPTIONS[action]
		if not caption.is_empty():
			_draw_centered_label(caption, center + Vector2(0.0, radius + 14.0 * ui_scale), caption_font_size, caption_color)

	var menu_center := get_menu_button_center()
	var menu_label := "MENU"
	var menu_font_size := maxi(13, roundi(15.0 * ui_scale))
	var menu_size := font.get_string_size(menu_label, HORIZONTAL_ALIGNMENT_LEFT, -1, menu_font_size)
	draw_string(
		font,
		menu_center - menu_size * 0.5 + Vector2(0.0, 5.0 * ui_scale),
		menu_label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		menu_font_size,
		label_color
	)


func _draw_centered_label(text: String, baseline: Vector2, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, baseline - Vector2(width * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_action_icon(action: StringName, center: Vector2, color: Color, ui_scale: float) -> void:
	var points := PackedVector2Array()
	match action:
		&"attack":
			points = PackedVector2Array([Vector2(-12, 8), Vector2(-12, -4), Vector2(-7, -4), Vector2(-7, -10), Vector2(11, -10), Vector2(14, -5), Vector2(12, 9), Vector2(-12, 8)])
		&"dash":
			points = PackedVector2Array([Vector2(-13, -10), Vector2(-2, 0), Vector2(-13, 10)])
		&"charm":
			points = PackedVector2Array([Vector2(-11, -11), Vector2(11, -11), Vector2(11, 11), Vector2(-11, 11), Vector2(-11, -11)])
		&"up":
			points = PackedVector2Array([Vector2(-10, 12), Vector2(-10, -13), Vector2(10, -13), Vector2(10, 12), Vector2(-10, 12)])
	var transformed := PackedVector2Array()
	for point in points:
		transformed.append(center + point * ui_scale)
	draw_polyline(transformed, color, 2.0 * ui_scale, true)
	if action == &"dash":
		for index in range(transformed.size()):
			transformed[index].x += 13.0 * ui_scale
		draw_polyline(transformed, color, 2.0 * ui_scale, true)
	elif action == &"charm":
		var c_points := PackedVector2Array([
			Vector2(4, -5), Vector2(-2, -5), Vector2(-5, -2),
			Vector2(-5, 2), Vector2(-2, 5), Vector2(4, 5),
		])
		var c_transformed := PackedVector2Array()
		for point in c_points:
			c_transformed.append(center + point * ui_scale)
		draw_polyline(c_transformed, color, 2.0 * ui_scale, true)
	elif action == &"up":
		draw_circle(center + Vector2(5, 1) * ui_scale, 2.0 * ui_scale, color)


func _draw_direction_markers(
	center: Vector2,
	color: Color,
	ui_scale: float,
	horizontal_only: bool = false
) -> void:
	var distance := 56.0 * ui_scale
	var half_width := 8.0 * ui_scale
	var depth := 10.0 * ui_scale
	if not horizontal_only:
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(0.0, -distance - depth),
			center + Vector2(-half_width, -distance + depth),
			center + Vector2(half_width, -distance + depth),
		]), color)
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(0.0, distance + depth),
			center + Vector2(-half_width, distance - depth),
			center + Vector2(half_width, distance - depth),
		]), color)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-distance - depth, 0.0),
		center + Vector2(-distance + depth, -half_width),
		center + Vector2(-distance + depth, half_width),
	]), color)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(distance + depth, 0.0),
		center + Vector2(distance - depth, -half_width),
		center + Vector2(distance - depth, half_width),
	]), color)
