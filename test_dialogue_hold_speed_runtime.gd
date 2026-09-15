extends SceneTree

var failures: Array[String] = []
var advances := 0
var choices := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ui: ModalDialogueUI = load("res://scenes/ui/modal_dialogue_ui.tscn").instantiate()
	root.add_child(ui)
	ui.set_process(false)
	ui.advance_requested.connect(func(_id: StringName): advances += 1)
	ui.choice_requested.connect(func(_id: StringName, _choice: StringName): choices += 1)
	var line := DialogueNode.new()
	line.node_id = &"hold_test"
	line.speaker_text = "Readable letters should accelerate without advancing this conversation. ".repeat(8)
	ui.display_node(&"normal", "Mom", line)
	ui._process(0.1)
	var normal_count := ui.dialogue_label.visible_characters
	ui.display_node(&"fast", "Mom", line)
	ui._input(_event(true))
	Input.action_press(&"attack")
	ui._process(0.1)
	_expect(ui.dialogue_label.visible_characters > normal_count * 4, "holding Z speeds up letter reveal")
	_expect(ui.dialogue_label.visible_characters < line.speaker_text.length(), "holding does not instantly reveal the whole line")
	ui._process(10.0)
	_expect(advances == 0 and ui.input_enabled, "finishing text while held never advances")
	Input.action_release(&"attack")
	ui._input(_event(false))
	_expect(advances == 0, "releasing a reveal hold never advances")
	ui._input(_event(true))
	ui._input(_event(false))
	_expect(advances == 1, "a fresh tap on a completed line still advances")

	var choice := DialogueChoice.new()
	choice.choice_id = &"continue"
	choice.text = "Continue"
	line.choices = [choice]
	ui.display_node(&"choice", "Mom", line)
	ui._input(_event(true))
	Input.action_press(&"attack")
	ui._process(10.0)
	await process_frame
	await process_frame
	_expect(ui.choice_container.visible, "choices become visible after the fast reveal")
	# Deliver a real repeated Z to the viewport: it must not reach the focused
	# Button's ui_accept handler, the path that bypassed _unhandled_input.
	var repeat := InputEventKey.new()
	repeat.physical_keycode = KEY_Z
	repeat.keycode = KEY_Z
	repeat.pressed = true
	repeat.echo = true
	Input.parse_input_event(repeat)
	await process_frame
	_expect(choices == 0, "held-key repeats cannot accept newly focused answers")
	Input.action_release(&"attack")
	ui._input(_event(false))
	_expect(choices == 0, "hold release cannot select an answer")
	ui._input(_event(true))
	ui._advance_press_started -= 1000
	ui._input(_event(false))
	_expect(choices == 0, "a long hold starting on an already-finished line also does not select")
	ui._input(_event(true))
	ui._input(_event(false))
	_expect(choices == 1, "fresh intentional tap can select the focused answer")
	ui.free()
	Input.action_release(&"attack")
	await process_frame
	if failures.is_empty(): print("DIALOGUE_HOLD_SPEED_RUNTIME_OK")
	quit(0 if failures.is_empty() else 1)

func _event(pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"attack"
	event.pressed = pressed
	return event

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
