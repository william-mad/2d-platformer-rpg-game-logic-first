extends SceneTree

## The same authored cue must follow world actors and desktop HUD controls
## without changing their geometry, consuming input or depending on gameplay.
const PRESENTATION := preload("res://scenes/ui/tutorial_presentation.tscn")
const HIGHLIGHT := preload("res://scenes/ui/tutorial_highlight.tscn")
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var level := Node2D.new()
	root.add_child(level)
	current_scene = level
	var camera := Camera2D.new()
	camera.position = Vector2(200.0, 240.0)
	camera.zoom = Vector2(1.5, 1.5)
	level.add_child(camera)
	camera.make_current()
	var actor := Node2D.new()
	actor.position = Vector2(230.0, 280.0)
	level.add_child(actor)
	var body := Polygon2D.new()
	body.polygon = PackedVector2Array([Vector2(-20, -100), Vector2(20, -100), Vector2(20, 0), Vector2(-20, 0)])
	actor.add_child(body)
	var diagnostic := Label.new()
	diagnostic.position = Vector2(-500, -500)
	diagnostic.size = Vector2(1000, 1000)
	actor.add_child(diagnostic)
	var presentation: TutorialPresentation = PRESENTATION.instantiate()
	level.add_child(presentation)
	presentation.set_message("Talk to Dad, then practice your attacks on the training dummy.")
	presentation.show_target(actor, "Talk to Dad")
	presentation.set_reward_text("Level 2 reached!")
	await process_frame
	await process_frame
	var cue := presentation.highlight
	var original_position := actor.position
	var original_scale := actor.scale
	var rect := cue.get_highlight_rect()
	_expect(rect.size.is_equal_approx(Vector2(74.0, 164.0)), "world outline fits art at camera zoom and ignores debug Controls")
	var expected_center := actor.get_global_transform_with_canvas() * Vector2(0, -50)
	_expect(rect.get_center().is_equal_approx(expected_center), "world highlight follows the Camera2D transform")
	camera.position.x += 60.0
	await process_frame
	await process_frame
	_expect(cue.get_highlight_rect().position.x < rect.position.x - 80.0, "world outline follows camera movement")
	_expect(actor.position == original_position and actor.scale == original_scale, "highlight never modifies actor geometry")
	_expect(cue.mouse_filter == Control.MOUSE_FILTER_IGNORE and cue.focus_mode == Control.FOCUS_NONE, "highlight cannot intercept PC input")
	_expect(presentation.objective_panel.position.y == 96.0, "objective remains below the original desktop HUD")
	_expect(root.get_visible_rect().encloses(presentation.objective_panel.get_global_rect()), "wrapped objective fits the PC viewport")
	_expect(presentation.reward_panel.visible and presentation.reward_label.text == "Level 2 reached!", "reward presentation has its own visible message")
	_expect(presentation.objective_label.get_theme_font_size("font_size") == 14, "presentation keeps the desktop theme font size")
	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 50
	hud_layer.offset = Vector2(30, 20)
	hud_layer.scale = Vector2(1.2, 1.2)
	level.add_child(hud_layer)
	var hud_control := Control.new()
	hud_control.position = Vector2(50, 40)
	hud_control.size = Vector2(120, 24)
	hud_layer.add_child(hud_control)
	presentation.show_target(hud_control, "Your level")
	await process_frame
	var hud_rect := cue.get_highlight_rect()
	_expect(hud_rect.position.is_equal_approx(Vector2(83, 61)), "HUD target includes its CanvasLayer offset and scale")
	_expect(hud_rect.size.is_equal_approx(Vector2(158, 42.8)), "HUD target uses unchanged Control dimensions plus screen-space padding")
	# Independent scene authoring uses a NodePath and optional local rectangle.
	var authored: TutorialHighlight = HIGHLIGHT.instantiate()
	presentation.add_child(authored)
	authored.target_path = authored.get_path_to(actor)
	authored.use_explicit_bounds = true
	authored.target_local_bounds = Rect2(-10, -40, 20, 40)
	authored.padding = 0.0
	await process_frame
	_expect(authored.get_highlight_rect().size.is_equal_approx(Vector2(30, 60)), "Inspector bounds are in target-local coordinates")
	hud_control.queue_free()
	await process_frame
	await process_frame
	_expect(not cue.get_highlight_rect().has_area(), "freed targets clear safely during scene or NPC transitions")
	presentation.clear_target()
	presentation.set_message("")
	presentation.set_reward_text("")
	_expect(not presentation.objective_panel.visible and not presentation.reward_panel.visible, "empty messages remove tutorial panels")
	_expect(not cue.get_highlight_rect().has_area(), "clearing the cue removes its outline")
	# A ready @tool node stays ready after removal, but loses its viewport.
	# Editor teardown, property edits and queued resize callbacks must be safe.
	_expect(root.size_changed.is_connected(presentation._refresh), "presentation observes its live viewport")
	level.remove_child(presentation)
	_expect(not root.size_changed.is_connected(presentation._refresh), "detaching disconnects the old viewport resize callback")
	presentation.set_message("A message edited while detached")
	presentation.set_reward_text("A reward edited while detached")
	presentation._refresh()
	root.size_changed.emit()
	await process_frame
	_expect(presentation.objective_label.text.is_empty(), "detached edits are stored without attempting layout")
	var alternate_viewport := SubViewport.new()
	alternate_viewport.size = Vector2i(600, 400)
	level.add_child(alternate_viewport)
	alternate_viewport.add_child(presentation)
	await process_frame
	await process_frame
	_expect(alternate_viewport.size_changed.is_connected(presentation._refresh), "re-entering binds the new viewport even without a second ready notification")
	_expect(presentation.objective_label.text == "A message edited while detached" and presentation.reward_label.text == "A reward edited while detached", "re-entering applies pending editor text")
	_expect(is_equal_approx(presentation.objective_panel.get_rect().get_center().x, 300.0), "reparented layout uses its new viewport")
	alternate_viewport.size = Vector2i(400, 300)
	await process_frame
	_expect(presentation.objective_panel.size.x == 376.0, "new viewport resize still updates the safe width")
	alternate_viewport.remove_child(presentation)
	_expect(not alternate_viewport.size_changed.is_connected(presentation._refresh), "second detach also disconnects its viewport")
	level.add_child(presentation)
	await process_frame
	_expect(root.size_changed.is_connected(presentation._refresh), "returning to the original scene reconnects safely")
	presentation.queue_free()
	presentation._refresh()
	level.queue_free()
	await process_frame
	if failures.is_empty():
		print("Tutorial highlight runtime tests passed.")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
