extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _run() -> void:
	var home := load("res://scenes/testscenes/realhometest.tscn").instantiate() as Node2D
	root.add_child(home)
	current_scene = home
	await process_frame
	await process_frame

	var mom_seat := home.get_node_or_null("MomMealSeat") as NpcMealPhaseSpot
	var player_seat := home.get_node_or_null("PlayerMealSeat") as NpcMealPhaseSpot
	var oc1 := home.get_node_or_null("HouseInteractableOC1") as Sprite2D
	var chairs := home.get_node_or_null("HouseInteractable2") as Sprite2D
	var layers := home.get_node_or_null("HouseLayerController") as RealHomeHouseLayers
	var player := home.get_node_or_null("Player") as Player

	var initial_player_z := player.z_index
	var mom := home.get_node_or_null("MomNpc") as CharacterBody2D
	if mom == null:
		var mom_scene := load("res://scenes/creatures/mom_npc.tscn") as PackedScene
		mom = mom_scene.instantiate() as CharacterBody2D
		mom.position = Vector2(49.0, 373.0)
		home.add_child(mom)
		await process_frame
		await process_frame

	_expect(
		mom_seat != null and player_seat != null and oc1 != null and chairs != null and layers != null and player != null and mom != null,
		"Required table eating nodes exist in realhometest"
	)
	if mom_seat == null or player_seat == null or oc1 == null or chairs == null or layers == null or player == null or mom == null:
		_finish(home)
		return

	# 1. Verify chair positions for Mom (left chair x=49) and Player (middle chair x=110).
	_expect(mom_seat.position == Vector2(49.0, 347.0) and mom_seat.is_table_eat_seat(), "MomMealSeat sits on left dining chair (49, 347)")
	_expect(player_seat.position == Vector2(110.0, 347.0) and player_seat.is_table_eat_seat(), "PlayerMealSeat sits on middle dining chair (110, 347)")

	# 2. Verify frame 42 normal map mask parity and indoor CanvasTexture binding on Sprite2D + TopOverlaySprite2D.
	var diff_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/mom/mom_actions_1.png"))
	var norm_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/mom/mom_actions_1_n.png"))
	_expect(diff_img != null and norm_img != null, "mom_actions_1.png and mom_actions_1_n.png load")
	if diff_img != null and norm_img != null:
		@warning_ignore("integer_division")
		var r := 42 / 8
		var c := 42 % 8
		var diff_px := 0
		var norm_px := 0
		for y in range(r * 128, (r + 1) * 128):
			for x in range(c * 128, (c + 1) * 128):
				if diff_img.get_pixel(x, y).a > 0.0:
					diff_px += 1
				if norm_img.get_pixel(x, y).a > 0.0:
					norm_px += 1
		_expect(diff_px > 0 and norm_px == diff_px, "frame 42 normal mask matches diffuse (%d vs %d)" % [norm_px, diff_px])

	var anim_player := mom.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var sprite := mom.get_node_or_null("Sprite2D") as Sprite2D
	var top_overlay := sprite.get_node_or_null("TopOverlaySprite2D") as Sprite2D if sprite != null else null
	var anim_ctrl := mom.get_node_or_null("NpcAnimationController") as NpcAnimationController
	var machine := mom.get_node_or_null("NpcStateMachine") as NpcStateMachine
	var eat_state := machine.get_state(&"Eat") as NpcStateEat if machine != null else null

	_expect(
		anim_player != null and sprite != null and top_overlay != null and anim_ctrl != null and machine != null and eat_state != null,
		"Mom has TopOverlaySprite2D and eat state components"
	)
	if anim_player == null or sprite == null or top_overlay == null or anim_ctrl == null or machine == null or eat_state == null:
		_finish(home)
		return

	var overlay_tex := top_overlay.texture as CanvasTexture
	_expect(
		overlay_tex != null and overlay_tex.normal_texture != null and overlay_tex.normal_texture.resource_path.ends_with("mom_actions_1_n.png"),
		"TopOverlaySprite2D binds mom_actions_1_n.png CanvasTexture indoors"
	)

	var eat_anim := anim_player.get_animation(&"eat")
	_expect(eat_anim != null and eat_anim.loop_mode == Animation.LOOP_LINEAR, "Mom eat animation loops")
	if eat_anim != null:
		_expect(_extract_frame_values(eat_anim) == [14, 15, 16, 17, 18], "Mom eat animation loops reading frames 14..18")
		_expect(_animation_has_bound_normal_map(eat_anim), "Mom eat animation binds mom_actions_1_n.png CanvasTexture")

	# 3. Prepare meal food so MomMealSeat can serve Eat, then put Mom into Eat at MomMealSeat.
	var world := root.get_node_or_null("NpcWorldSimulation")
	if world != null and world.has_method("prepare_first_breakfast"):
		world.call("prepare_first_breakfast")
	await physics_frame
	await process_frame

	machine.set_value(&"hunger", 80.0, null, false)
	mom.global_position = Vector2(54.0, 373.0)
	mom.velocity = Vector2.ZERO
	await physics_frame
	var accepted := machine.assign_eat_target(mom_seat, 60)
	_expect(accepted, "Mom accepts Eat assignment on MomMealSeat")
	await physics_frame
	await process_frame
	layers.refresh_oc1_now()

	_expect(machine.current_state == eat_state, "Mom enters Eat state at MomMealSeat")
	_expect(eat_state.is_table_eat_aligned(), "Mom activates table eat alignment")
	_expect(absf(mom.global_position.x - 49.0) < 0.5, "Mom snaps to left chair x=49 (got %.1f)" % mom.global_position.x)
	_expect(anim_player.current_animation == &"eat", "Mom plays eat animation (got %s)" % anim_player.current_animation)
	_expect(sprite.frame in [14, 15, 16, 17, 18], "Mom base sprite displays reading loop frame (got %d)" % sprite.frame)
	_expect(top_overlay.visible and top_overlay.frame == 42, "Mom top overlay displays frame 42 while eating")
	var mom_visual_center := sprite.global_position + Vector2(sprite.offset.x * sprite.global_scale.x, sprite.offset.y * sprite.global_scale.y)
	_expect(
		mom_visual_center.distance_to(Vector2(49.0, 313.0)) <= 0.5,
		"Mom eating visual center aligns 4px higher on left chair (49, 313) (got %s)" % mom_visual_center
	)
	_expect(top_overlay.offset == sprite.offset, "TopOverlaySprite2D mirrors Sprite2D.offset cleanly")
	anim_ctrl.face_x_direction(-1.0)
	_expect(not sprite.flip_h and not top_overlay.flip_h, "Mom stays unflipped while seated eating")
	_expect(
		mom.z_index == -7 and mom.z_index < oc1.z_index and mom.z_index > chairs.z_index,
		"Eating Mom renders behind table (z=-6) and in front of left chair (z=-8) (got z=%d)" % mom.z_index
	)

	# Leaving Eat hides top overlay and resets offsets & z_index cleanly.
	machine.set_value(&"hunger", 0.0, null, false)
	await physics_frame
	await process_frame
	layers.refresh_oc1_now()
	_expect(machine.current_state != eat_state, "Mom exits Eat when sated")
	_expect(not top_overlay.visible, "TopOverlaySprite2D hides immediately when leaving Eat")
	_expect(sprite.offset == Vector2.ZERO and top_overlay.offset == Vector2.ZERO, "Offsets reset cleanly on Eat exit")
	_expect(mom.z_index == 0, "Mom restores z_index=0 after leaving table")

	# 4. Verify Player FIRST eat via InteractionRouter at x=98 (overlapping MealTableCleanupSpot at 105)
	# routes to PlayerMealSeat (110), immediately enters sitting pose behind table, and raises the food badge above his head!
	var cleanup_spot := home.get_node_or_null("MealTableCleanupSpot") as NpcMealPhaseSpot
	_expect(cleanup_spot != null and not cleanup_spot.has_food_available(), "MealTableCleanupSpot does not advertise food during Eat phase")
	player.hunger = 80.0
	player.global_position = Vector2(98.0, 373.0)
	player.velocity = Vector2.ZERO
	for _step in range(4):
		await physics_frame
		await process_frame
	_expect(not cleanup_spot.can_interact(player), "MealTableCleanupSpot does not steal Eat interaction from PlayerMealSeat")
	var router := player.get_node_or_null("InteractionRouter") as InteractionRouter
	var eat_press := InputEventAction.new()
	eat_press.action = &"charm"
	eat_press.pressed = true
	_expect(router != null and router.route_input(eat_press), "Pressing charm at x=98 routes directly to PlayerMealSeat on the first eat")
	await physics_frame
	await process_frame
	layers.refresh_oc1_now()

	_expect(player.active_spot == player_seat and player.active_spot_action == &"eat", "First eat targets PlayerMealSeat (got %s)" % [player.active_spot])
	_expect(player.is_seated_at_table(), "Player activates table eating seat on PlayerMealSeat")
	_expect(absf(player.global_position.x - 110.0) < 0.5, "Player snaps to middle chair x=110 (got %.1f)" % player.global_position.x)
	_expect(player.sit_sprite != null and player.sit_sprite.visible, "Player uses sitting down sprite on the very first eat")
	_expect(not player.idle_sprite.visible and not player.movement_sprite.visible, "Standing player sprites hide while seated eating")
	if player.sit_sprite != null:
		_expect(not player.sit_sprite.flip_h, "Player sitting sprite stays unflipped at dining table")
		_expect(
			player.sit_sprite.global_position.distance_to(Vector2(100.0, 289.0)) <= 0.5,
			"Player sitting sprite aligns cleanly on middle chair (100, 289) (got %s)" % player.sit_sprite.global_position
		)
	_expect(
		player.z_index == -7 and player.z_index < oc1.z_index and player.z_index > chairs.z_index,
		"Eating Player renders behind table (z=-6) and in front of middle chair (z=-8) (got z=%d)" % player.z_index
	)

	var mood_indicator := player.get_node_or_null("PlayerMoodStateIndicator")
	_expect(mood_indicator != null, "Player has PlayerMoodStateIndicator")
	if mood_indicator != null and player.sit_sprite != null:
		mood_indicator.call("refresh_now")
		var badge_visual := mood_indicator.call("get_visual_node") as Node2D
		_expect(badge_visual != null and badge_visual.visible, "Eating food badge is visible while eating")
		if badge_visual != null:
			var badge_bottom_y := badge_visual.global_position.y + 14.0
			var head_top_y := player.sit_sprite.global_position.y
			_expect(
				badge_bottom_y <= head_top_y - 4.0,
				"Food badge raises cleanly above seated player's face (badge_bottom=%.1f vs head_top=%.1f)" % [badge_bottom_y, head_top_y]
			)

	# Ending eating stands Player cleanly back up.
	player.end_spot_action(player_seat, &"eat", true)
	await physics_frame
	await process_frame
	layers.refresh_oc1_now()
	_expect(not player.is_seated_at_table(), "Player leaves table eating seat when eating finishes")
	_expect(player.sit_sprite != null and not player.sit_sprite.visible, "Player SitSprite hides when standing back up")
	_expect(player.sit_sprite.position == Vector2(-10.0, -71.0), "Player SitSprite restores default local position")
	_expect(player.z_index == initial_player_z, "Player restores z_index=%d after leaving dining table (got %d)" % [initial_player_z, player.z_index])

	_finish(home)


func _extract_frame_values(animation: Animation) -> Array[int]:
	var frames: Array[int] = []
	for track_idx in animation.get_track_count():
		if String(animation.track_get_path(track_idx)) == "Sprite2D:frame":
			for key_idx in animation.track_get_key_count(track_idx):
				frames.append(int(animation.track_get_key_value(track_idx, key_idx)))
	return frames


func _animation_has_bound_normal_map(animation: Animation) -> bool:
	for track_idx in animation.get_track_count():
		if String(animation.track_get_path(track_idx)) == "Sprite2D:texture":
			var tex := animation.track_get_key_value(track_idx, 0) as CanvasTexture
			if tex != null and tex.normal_texture != null:
				return tex.normal_texture.resource_path.ends_with("mom_actions_1_n.png")
	return false


func _finish(home: Node) -> void:
	if current_scene == home:
		current_scene = null
	if is_instance_valid(home):
		home.free()
	await process_frame
	if failures.is_empty():
		print("TABLE_EAT_ALIGNMENT_RUNTIME_OK")
		quit(0)
	else:
		quit(1)
