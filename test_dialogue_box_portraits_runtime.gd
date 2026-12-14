extends SceneTree

const CONTROLLER_SCRIPT := preload("res://scripts/systems/dialogue_controller.gd")
const CATALOG := preload("res://data/dialogue/portraits/catalog.tres")
var failures: Array[String] = []
var capture := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	capture = OS.get_cmdline_user_args().has("--capture")
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var backdrop := ColorRect.new()
	backdrop.color = Color("53695d")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	var controller := root.get_node("DialogueController")
	var ui := controller.get_node("ModalDialogueUI") as ModalDialogueUI
	var original_catalog := ui.portrait_catalog
	ui.portrait_catalog = original_catalog.duplicate(true)
	var definition := DialogueDefinition.new()
	definition.dialogue_id = &"portrait_cast_test"
	definition.entry_node_id = &"line_0"
	var speakers: Array[StringName] = [&"mom", &"player", &"maid", &"dad", &"bob", &"caller", &"memory"]
	var names := {&"mom": "Mom", &"player": "Player", &"maid": "Maid", &"dad": "Dad", &"bob": "Bob", &"caller": "Mom", &"memory": "Goddess"}
	for index in speakers.size():
		var line := DialogueNode.new()
		line.node_id = StringName("line_%d" % index)
		line.speaker_id = speakers[index]
		line.speaker_text = "Good morning. There is still time to sit together before the day begins. What would you like to do?"
		line.terminal = index == speakers.size() - 1
		if not line.terminal:
			line.next_node_id = StringName("line_%d" % (index + 1))
		definition.nodes.append(line)
	_expect(bool(controller.begin_modal_dialogue(self, definition, names).get("accepted", false)), "multi-speaker dialogue starts")
	for index in speakers.size():
		ui._process(100.0)
		await _settle()
		var expected := ui.portrait_catalog.get_portrait(speakers[index])
		_expect(ui.box_portrait.visible and ui.box_portrait.image.texture == expected.texture, "%s displays its own picture" % speakers[index])
		_check_layout(ui, speakers[index] == &"player")
		if index < 2:
			await _capture("player-left" if index == 1 else "mom-right")
		controller.advance()
	_expect(not ui.box_portrait.visible and ui.box_portrait.image.texture == null, "session completion clears the picture")
	_expect(CATALOG.get_portrait(&"caller") != CATALOG.get_portrait(&"mom"), "both Moms resolve separately despite sharing a display name")
	var template := definition.instantiate_with_context()
	template.nodes[0].portrait_character_id = &"real_mom"
	template.nodes[0].portrait_side = DialogueNode.BoxPortraitSide.HIDDEN
	var session_copy := template.instantiate_with_context()
	_expect(session_copy.nodes[0].portrait_character_id == &"real_mom", "runtime dialogue copies preserve portrait identity overrides")
	_expect(session_copy.nodes[0].portrait_side == DialogueNode.BoxPortraitSide.HIDDEN, "runtime dialogue copies preserve portrait side and visibility overrides")

	# Generic dialogue roles must follow the actual live participant identity.
	var isolated_controller := CONTROLLER_SCRIPT.new()
	var actor := Node2D.new()
	var generic_line := DialogueNode.new()
	generic_line.speaker_id = &"npc"
	isolated_controller.current_node = generic_line
	isolated_controller.current_npc = actor
	for id in [&"maid", &"dad", &"bob"]:
		actor.set_meta(&"npc_location_id", id)
		_expect(isolated_controller._get_current_portrait_character_id() == id, "generic NPC role resolves to %s" % id)
	actor.free()
	isolated_controller.free()

	var sample := definition.nodes[0].duplicate() as DialogueNode
	sample.portrait_side = 1 as DialogueNode.BoxPortraitSide
	ui.display_node(&"preview", "Mom", sample)
	ui._process(100.0)
	await _settle()
	_check_layout(ui, true)
	sample.portrait_side = 3 as DialogueNode.BoxPortraitSide
	ui.display_node(&"preview", "Mom", sample)
	ui._process(100.0)
	await _settle()
	_expect(not ui.box_portrait.visible and ui.box_portrait.image.texture == null, "line override removes the portrait without stale art")
	var text_only_width := ui.dialogue_label.size.x
	await _capture("portrait-hidden")
	sample.portrait_side = 2 as DialogueNode.BoxPortraitSide
	ui.display_node(&"preview", "Mom", sample)
	await _settle()
	_expect(ui.dialogue_label.size.x < text_only_width, "hidden portrait returns its space to the text")
	_check_layout(ui, false)
	var mom_entry := ui.portrait_catalog.get_portrait(&"mom")
	mom_entry.enabled = false
	ui.display_node(&"preview", "Mom", sample)
	_expect(not ui.box_portrait.visible, "character switch hides only this portrait")
	mom_entry.enabled = true
	ui.display_node(&"preview", "Mom", sample)
	_expect(ui.box_portrait.visible, "character switch restores its saved image")
	ui.portrait_catalog.enabled = false
	ui.display_node(&"preview", "Mom", sample)
	_expect(not ui.box_portrait.visible, "catalog switch removes all box portraits")
	ui.portrait_catalog.enabled = true
	var saved_texture := mom_entry.texture
	mom_entry.texture = null
	ui.display_node(&"preview", "Mom", sample)
	_expect(not ui.box_portrait.visible, "empty image leaves clean text instead of stale art")
	mom_entry.texture = saved_texture
	sample.portrait_character_id = &"new_character"
	ui.display_node(&"preview", "New character", sample)
	_expect(ui.box_portrait.image.texture == ui.portrait_catalog.get_portrait(&"npc").texture, "unknown characters get the generic placeholder")
	var new_entry := DialogueBoxPortrait.new()
	new_entry.character_id = &"new_character"
	new_entry.texture = saved_texture
	ui.portrait_catalog.portraits.append(new_entry)
	ui.display_node(&"preview", "New character", sample)
	_expect(ui.box_portrait.image.texture == saved_texture, "adding a catalog entry is enough to support a new character")

	# Long text and four answers retain their font size and separate geometry.
	sample.portrait_character_id = &"maid"
	sample.speaker_text = "The table is ready, and everyone has a place. Before you head outside, take a moment to decide how you would like to spend the morning. There is work to finish in the kitchen, a path to explore beyond the garden, and a chance to speak with the family before the day carries everyone in a different direction."
	for index in 4:
		var choice := DialogueChoice.new()
		choice.choice_id = StringName("answer_%d" % index)
		choice.text = ["Stay a little longer and ask everyone about their plans for the morning.", "Offer to help with the dishes before leaving the house.", "Ask about the path beyond the garden and what might be waiting there.", "Thank everyone for breakfast and get ready for the day."][index]
		sample.choices.append(choice)
	ui.display_node(&"preview", "Maid", sample)
	ui._process(100.0)
	await _settle()
	_check_layout(ui, false)
	_expect(ui.choice_container.size.x > ui.dialogue_label.size.x, "choices use the full box width")
	for button in ui.choice_container.get_children():
		_expect(not button.disabled, "choices remain clickable after text reveal")
		_expect(ui.panel.get_global_rect().encloses(button.get_global_rect()), "choice stays inside the panel")
	await _capture("maid-long-choices")

	# Consecutive short lines across left/right portraits must keep full panel width.
	var short_lines := DialogueDefinition.new()
	short_lines.dialogue_id = &"short_line_layout_regression"
	short_lines.entry_node_id = &"s1"
	var s1 := DialogueNode.new()
	s1.node_id = &"s1"
	s1.speaker_id = &"player"
	s1.speaker_text = "Mom."
	s1.next_node_id = &"s2"
	var s2 := DialogueNode.new()
	s2.node_id = &"s2"
	s2.speaker_id = &"caller"
	s2.speaker_text = "Ok."
	s2.next_node_id = &"s3"
	var s3 := DialogueNode.new()
	s3.node_id = &"s3"
	s3.speaker_id = &"player"
	s3.speaker_text = "Sorry."
	s3.terminal = true
	short_lines.nodes = [s1, s2, s3]
	_expect(bool(controller.begin_modal_dialogue(self, short_lines, names).get("accepted", false)), "short-line regression dialogue starts")
	for expected_left in [true, false, true]:
		await _settle()
		_check_layout(ui, expected_left)
		ui._process(100.0)
		await _settle()
		_check_layout(ui, expected_left)
		controller.advance()

	ui.box_portrait.free()
	ui.display_node(&"preview", "Maid", sample)
	_expect(ui.visible and ui.input_enabled, "removing the optional portrait scene leaves dialogue functional")
	ui.hide_and_clear()
	ui.portrait_catalog = original_catalog
	backdrop.free()
	if failures.is_empty():
		print("DIALOGUE_BOX_PORTRAITS_RUNTIME_OK")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _check_layout(ui: ModalDialogueUI, on_left: bool) -> void:
	var portrait := ui.box_portrait.get_global_rect()
	var text_rect := ui.dialogue_label.get_global_rect()
	_expect(is_equal_approx(portrait.size.x, portrait.size.y), "portrait remains square")
	_expect(not portrait.intersects(text_rect), "portrait never overlaps dialogue text")
	_expect(portrait.end.x < text_rect.position.x if on_left else portrait.position.x > text_rect.end.x, "portrait is on the requested side")
	_expect(ui.panel.get_global_rect().encloses(portrait), "portrait stays inside the dialog box")
	_expect(ui.panel.get_global_rect().encloses(text_rect), "text stays inside the dialog box")
	_expect(root.get_visible_rect().encloses(ui.panel.get_global_rect()), "dialog box fits the game viewport")
	_expect(text_rect.size.x >= 470.0, "portrait preserves at least the former dialogue text width")


func _settle() -> void:
	for frame in 5:
		await process_frame


func _capture(file_name: String) -> void:
	if not capture:
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://test_artifacts/dialogue_box_portraits")
	root.get_texture().get_image().save_png("res://test_artifacts/dialogue_box_portraits/%s.png" % file_name)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
