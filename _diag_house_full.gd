extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var out_dir := "C:/Users/USUARIO/.gemini/antigravity/brain/a91aed29-ecaa-4043-86d2-93d982d79878/scratch"
	var scene := load("res://scenes/testscenes/realhometest.tscn") as PackedScene
	var world := scene.instantiate()
	var player := world.get_node("Player") as Player
	player.set_meta(&"arrival_spawn_id", &"intro_bed")
	var arrival := world.get_node("IntroBedArrival")
	arrival.room_fade_seconds = 0.01
	arrival.player_fade_delay_seconds = 0.0
	arrival.player_fade_seconds = 0.01
	root.add_child(world)
	current_scene = world
	await create_timer(0.35).timeout

	root.size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size = Vector2i(960, 496)

	var cam := player.get_node("Camera2D") as Camera2D
	cam.zoom = Vector2(2, 2)
	cam.position = Vector2(0, -110)
	cam.limit_top = -125
	cam.limit_bottom = 408
	await process_frame
	await process_frame
	cam.force_update_scroll()
	await process_frame
	root.get_texture().get_image().save_png("%s/house_inspect_bedroom_breakfast.png" % out_dir)

	# Pause menu at 960x496
	var ps := root.get_node("PauseSystem")
	ps.call("set_paused", true, true)
	var menu: PauseMenu = ps.call("get_pause_menu")
	menu.show_characters_page()
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("%s/house_inspect_pausemenu_960.png" % out_dir)
	ps.call("set_paused", false, false)

	# Dialogue UI at 960x496
	var dlg := root.get_node("DialogueController")
	var ui: ModalDialogueUI = dlg.get_node("ModalDialogueUI")
	var node_res := DialogueNode.new()
	node_res.speaker_id = &"mom"
	node_res.text = "Good morning. The whole table is waiting for you in the kitchen."
	ui.display_node(&"house_preview", "Mom", node_res)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("%s/house_inspect_dialogue_960.png" % out_dir)
	ui.hide_and_clear()

	# Classroom & 2nd floor
	var anim := world.get_node("RoomVisibilityAnimation") as AnimationPlayer
	anim.play(&"classroom")
	player.global_position = Vector2(-301, 376)
	await process_frame
	await process_frame
	cam.force_update_scroll()
	await process_frame
	root.get_texture().get_image().save_png("%s/house_inspect_classroom_960.png" % out_dir)

	anim.play(&"second_floor")
	player.global_position = Vector2(-200, 117)
	await process_frame
	await process_frame
	cam.force_update_scroll()
	await process_frame
	root.get_texture().get_image().save_png("%s/house_inspect_secondfloor_960.png" % out_dir)

	quit(0)
