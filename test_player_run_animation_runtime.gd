extends SceneTree

var _failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var player_scene := load("res://player/player.tscn") as PackedScene
	var player := player_scene.instantiate() as Player
	root.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)

	var animation_player := player.animation_player
	animation_player.play(&"run")
	_expect(
		is_equal_approx(animation_player.speed_scale, 0.65),
		"Run begins below its old 1.0 playback speed"
	)
	_expect(
		is_equal_approx(player._get_run_animation_target_scale(260.0), 1.0),
		"level-one run speed targets normal playback"
	)
	_expect(
		is_equal_approx(player._get_run_animation_target_scale(520.0), 1.65),
		"faster actual movement remains capped at 1.65 playback"
	)

	player.velocity = Vector2(260.0, 0.0)
	player.move_and_slide()
	player._update_run_animation_playback(0.1)
	_expect(
		animation_player.speed_scale > 0.65
		and animation_player.speed_scale < 1.0,
		"Run playback accelerates smoothly toward the actual-speed target"
	)
	animation_player.play(&"idle")
	_expect(
		is_equal_approx(animation_player.speed_scale, 1.0),
		"leaving Run resets shared AnimationPlayer speed"
	)
	_expect(
		player.idle_sprite.visible and not player.movement_sprite.visible and not player.sprite_2d.visible,
		"stopping replaces movement with only the new idle sprite"
	)
	_expect(player.get_active_visual_sprite() == player.idle_sprite, "effects resolve the idle sprite")
	_expect(player.idle_sprite.texture.get_size() == Vector2(600, 100), "idle texture imports at native size")
	animation_player.seek(2.7, true)
	_expect(player.idle_sprite.frame == 4, "the brief closed-eye frame plays at its authored time")
	player.apply_facing_left(true)
	_expect(player.idle_sprite.flip_h, "idle follows the player's left-facing direction")
	animation_player.play(&"walk")
	_expect(
		player.movement_sprite.visible and not player.idle_sprite.visible and player.movement_sprite.flip_h,
		"walking resumes in the same direction without a second visible sprite"
	)
	animation_player.play(&"attack_1")
	_expect(
		player.combat_sprite.visible and not player.sprite_2d.visible and not player.idle_sprite.visible and not player.movement_sprite.visible,
		"attacks use only the matching combat sprite"
	)
	player.change_state(player.get_node("States/Hidden") as PlayerState)
	_expect(
		not player.sprite_2d.visible and not player.idle_sprite.visible and not player.movement_sprite.visible and not player.combat_sprite.visible,
		"hiding suppresses all player visuals"
	)
	player.change_state(player.get_node("States/Idle") as PlayerState)
	_expect(player.idle_sprite.visible and not player.sprite_2d.visible, "exiting hiding restores idle cleanly")
	player._play_damage_feedback()
	_expect(player.idle_sprite.material is ShaderMaterial, "damage feedback reaches the idle sprite")
	player._stop_damage_flash()
	_expect(player.idle_sprite.material == null, "damage feedback restores the idle sprite material")

	player.queue_free()
	await process_frame
	if _failures.is_empty():
		print("PLAYER_RUN_ANIMATION_RUNTIME_OK")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
