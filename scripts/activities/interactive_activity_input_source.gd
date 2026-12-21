class_name InteractiveActivityInputSource extends Node

const ANALOG_DEADZONE: float = 0.2

var profile: InteractiveActivityInputProfile
var _accepting_input: bool = false
var _release_only: bool = false
var _held_actions: Dictionary = {}
var _action_strengths: Dictionary = {}
var _pressed_actions: Dictionary = {}
var _released_actions: Dictionary = {}
var _joypad_stick_vector: Vector2 = Vector2.ZERO
var _joypad_dpad_held: Dictionary = {}
var _joypad_confirm_held: bool = false
var _transient_process_frame: int = -1


func _ready() -> void:
	set_process_input(true)
	set_process(true)


func _process(_delta: float) -> void:
	if (
		_transient_process_frame >= 0
		and Engine.get_process_frames() > _transient_process_frame
	):
		clear_one_frame_states()


func _input(event: InputEvent) -> void:
	if not _accepting_input and not _release_only:
		return
	if event is InputEventKey and event.echo:
		return
	if profile == null:
		return

	var captured := false
	for action in profile.get_captured_actions():
		var pressed := event.is_action_pressed(action)
		var released := event.is_action_released(action)
		if not pressed and not released:
			if event is InputEventJoypadMotion and event.is_action(action):
				var motion_strength := clampf(event.get_action_strength(action), 0.0, 1.0)
				if motion_strength > 0.0 and _accepting_input:
					_held_actions[action] = true
					_action_strengths[action] = motion_strength
					captured = true
				elif motion_strength <= 0.0 and _held_actions.has(action):
					_held_actions.erase(action)
					_action_strengths.erase(action)
					_released_actions[action] = true
					_transient_process_frame = Engine.get_process_frames()
					captured = true
			continue
		captured = true
		if released:
			_held_actions.erase(action)
			_action_strengths.erase(action)
			_released_actions[action] = true
			_transient_process_frame = Engine.get_process_frames()
		elif _accepting_input:
			_held_actions[action] = true
			var strength := clampf(event.get_action_strength(action), 0.0, 1.0)
			_action_strengths[action] = strength if strength > 0.0 else 1.0
			_pressed_actions[action] = true
			_transient_process_frame = Engine.get_process_frames()
		if captured and is_inside_tree():
			get_viewport().set_input_as_handled()

	if not captured:
		captured = _handle_direct_gamepad_event(event)
		if captured and is_inside_tree():
			get_viewport().set_input_as_handled()


func _handle_direct_gamepad_event(event: InputEvent) -> bool:
	var joy_motion := event as InputEventJoypadMotion
	if joy_motion != null:
		if joy_motion.axis == JOY_AXIS_LEFT_X:
			var value := joy_motion.axis_value
			if absf(value) < ANALOG_DEADZONE:
				value = 0.0
			elif not _accepting_input:
				value = 0.0
			else:
				value = signf(value) * clampf(
					(absf(value) - ANALOG_DEADZONE) / (1.0 - ANALOG_DEADZONE),
					0.0,
					1.0
				)
			_joypad_stick_vector.x = value
			return true
		if joy_motion.axis == JOY_AXIS_LEFT_Y:
			var value := joy_motion.axis_value
			if absf(value) < ANALOG_DEADZONE:
				value = 0.0
			elif not _accepting_input:
				value = 0.0
			else:
				value = signf(value) * clampf(
					(absf(value) - ANALOG_DEADZONE) / (1.0 - ANALOG_DEADZONE),
					0.0,
					1.0
				)
			_joypad_stick_vector.y = value
			return true
		return false

	var joy_button := event as InputEventJoypadButton
	if joy_button == null:
		return false
	var mapped_role := &""
	match joy_button.button_index:
		JOY_BUTTON_DPAD_LEFT:
			mapped_role = &"left"
		JOY_BUTTON_DPAD_RIGHT:
			mapped_role = &"right"
		JOY_BUTTON_DPAD_UP:
			mapped_role = &"up"
		JOY_BUTTON_DPAD_DOWN:
			mapped_role = &"down"
		JOY_BUTTON_A:
			mapped_role = &"confirm"
		_:
			return false

	var action := profile.get_action_for_role(mapped_role)
	if action == &"":
		return false
	if joy_button.pressed:
		if not _accepting_input:
			return true
		if mapped_role == &"confirm":
			_joypad_confirm_held = true
		else:
			_joypad_dpad_held[mapped_role] = true
		_held_actions[action] = true
		_action_strengths[action] = 1.0
		_pressed_actions[action] = true
		_transient_process_frame = Engine.get_process_frames()
	else:
		if mapped_role == &"confirm":
			_joypad_confirm_held = false
		else:
			_joypad_dpad_held.erase(mapped_role)
		_held_actions.erase(action)
		_action_strengths.erase(action)
		_released_actions[action] = true
		_transient_process_frame = Engine.get_process_frames()
	return true


func configure(new_profile: InteractiveActivityInputProfile) -> bool:
	if new_profile == null or not new_profile.is_valid_profile():
		return false
	profile = new_profile
	clear_all_states()
	return true


func set_activity_input_enabled(enabled: bool) -> void:
	_accepting_input = enabled
	_release_only = false
	if not enabled:
		_joypad_stick_vector = Vector2.ZERO
		clear_one_frame_states()


func begin_neutral_handoff() -> void:
	_accepting_input = false
	_release_only = true
	_joypad_stick_vector = Vector2.ZERO
	clear_one_frame_states()


func force_neutral() -> void:
	_accepting_input = false
	_release_only = false
	clear_all_states()


func is_accepting_input() -> bool:
	return _accepting_input


func get_movement_vector() -> Vector2:
	if profile == null:
		return Vector2.ZERO
	var movement := Vector2(
		_get_role_strength(&"right") - _get_role_strength(&"left"),
		_get_role_strength(&"down") - _get_role_strength(&"up")
	)
	if movement.is_zero_approx() and not _joypad_stick_vector.is_zero_approx():
		movement = _joypad_stick_vector
	return movement.normalized() if movement.length_squared() > 1.0 else movement


func is_role_held(role: StringName) -> bool:
	return _action_state(_held_actions, role)


func was_role_pressed(role: StringName) -> bool:
	return _action_state(_pressed_actions, role)


func was_role_released(role: StringName) -> bool:
	return _action_state(_released_actions, role)


func get_snapshot() -> Dictionary:
	var held := {}
	var pressed := {}
	var released := {}
	if profile != null:
		for role_value in profile.get_role_actions().keys():
			var role := StringName(role_value)
			held[String(role)] = is_role_held(role)
			pressed[String(role)] = was_role_pressed(role)
			released[String(role)] = was_role_released(role)
	return {
		"movement": get_movement_vector(),
		"held": held,
		"pressed": pressed,
		"released": released,
	}


func is_neutral() -> bool:
	return (
		_held_actions.is_empty()
		and _joypad_dpad_held.is_empty()
		and not _joypad_confirm_held
		and _joypad_stick_vector.is_zero_approx()
	)


func consume_player_interaction_input(_player: Node) -> bool:
	if profile == null or (not _accepting_input and not _release_only):
		return false
	var up_action := profile.get_action_for_role(&"up")
	return bool(_held_actions.get(up_action, false)) or bool(
		_pressed_actions.get(up_action, false)
	)


func clear_one_frame_states() -> void:
	_pressed_actions.clear()
	_released_actions.clear()
	_transient_process_frame = -1


func clear_all_states() -> void:
	_held_actions.clear()
	_action_strengths.clear()
	_joypad_stick_vector = Vector2.ZERO
	_joypad_dpad_held.clear()
	_joypad_confirm_held = false
	clear_one_frame_states()


func _get_role_strength(role: StringName) -> float:
	if profile == null:
		return 0.0
	var action := profile.get_action_for_role(role)
	if action == &"" or not bool(_held_actions.get(action, false)):
		return 0.0
	return clampf(float(_action_strengths.get(action, 1.0)), 0.0, 1.0)


func _action_state(states: Dictionary, role: StringName) -> bool:
	if profile == null:
		return false
	var action := profile.get_action_for_role(role)
	return action != &"" and bool(states.get(action, false))
