extends SceneTree

const SLIME_SCENE := preload("res://scenes/monsters/slime.tscn")
const SLIME_SHADER_PATH := "res://shaders/slime_blob.gdshader"


class MockPlayerBody extends CharacterBody2D:
	var bounced_speeds: Array[float] = []
	var damage_events: int = 0

	func launch_from_trampoline(upward_speed: float) -> bool:
		bounced_speeds.append(upward_speed)
		velocity.y = -absf(upward_speed)
		return true

	func take_damage(_amount: float, _source_pos: Vector2, _source: Node = null, _ko: float = 0.0) -> void:
		damage_events += 1


func _initialize() -> void:
	call_deferred("_run_checks")


func _fail(message: String) -> void:
	push_error("TEST_SLIME_BLOB_VISUAL_FAIL: " + message)
	quit(1)


func _build_floor(parent: Node2D, y_top: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(1400.0, 40.0)
	shape.shape = rect
	shape.position = Vector2(0.0, y_top + 20.0)
	body.add_child(shape)
	parent.add_child(body)
	return body


func _build_mock_player(parent: Node2D, pos: Vector2) -> MockPlayerBody:
	var player := MockPlayerBody.new()
	player.add_to_group(&"player")
	player.collision_layer = 2
	player.collision_mask = 1
	player.position = pos
	var col := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = 12.0
	cap.height = 62.0
	col.shape = cap
	col.position = Vector2(0.0, -31.0)
	player.add_child(col)
	parent.add_child(player)
	return player


func _run_checks() -> void:
	# 1. Shader loads cleanly and has non-empty source code.
	var shader := ResourceLoader.load(SLIME_SHADER_PATH, "Shader") as Shader
	if shader == null or shader.code.is_empty():
		_fail("Failed to load res://shaders/slime_blob.gdshader.")

	var root := Node2D.new()
	self.root.add_child(root)
	_build_floor(root, 0.0)

	# 2. Spawn two Slime instances and confirm isolated ShaderMaterials & scene structure.
	var slime_a := SLIME_SCENE.instantiate() as Slime
	var slime_b := SLIME_SCENE.instantiate() as Slime
	if slime_a == null or slime_b == null:
		_fail("Failed to instantiate Slime scenes.")

	slime_a.position = Vector2(-120.0, 0.0)
	slime_b.position = Vector2(120.0, 0.0)
	slime_b.show_eyes = false
	root.add_child(slime_a)
	root.add_child(slime_b)

	await process_frame
	await physics_frame

	# Verify preserved gameplay nodes & replaced polygon nodes.
	for required_path in [
		"CollisionShape2D",
		"Damage_Area",
		"TouchDamageArea",
		"RopeAttachPoint",
		"HPBar",
		"AnimationPlayer",
		"BodyVisual/Shadow",
		"BodyVisual/BlobSprite",
	]:
		if slime_a.get_node_or_null(required_path) == null:
			_fail("Missing expected node on Slime: " + required_path)

	if slime_a.get_node_or_null("BodyVisual/Body") != null or slime_a.get_node_or_null("BodyVisual/Highlight") != null:
		_fail("Legacy Body/Highlight Polygon2Ds should be replaced by BlobSprite.")

	var blob_a := slime_a.get_node("BodyVisual/BlobSprite") as CanvasItem
	var blob_b := slime_b.get_node("BodyVisual/BlobSprite") as CanvasItem
	var mat_a := blob_a.material as ShaderMaterial
	var mat_b := blob_b.material as ShaderMaterial
	if mat_a == null or mat_b == null:
		_fail("BlobSprite ShaderMaterial missing on instantiated slimes.")
	if mat_a == mat_b:
		_fail("Multiple Slime instances share the same ShaderMaterial instance.")
	if not mat_a.resource_local_to_scene or not mat_b.resource_local_to_scene:
		_fail("Slime ShaderMaterial should have resource_local_to_scene = true.")

	# 3. Verify show_eyes dual-mode toggle isolates per instance (before & after _ready).
	if bool(mat_a.get_shader_parameter(&"show_eyes")) != true:
		_fail("Expected slime_a show_eyes uniform to default to true.")
	if bool(mat_b.get_shader_parameter(&"show_eyes")) != false:
		_fail("Expected slime_b show_eyes uniform to reflect false.")

	slime_a.show_eyes = false
	if bool(mat_a.get_shader_parameter(&"show_eyes")) != false:
		_fail("Runtime toggle of slime_a.show_eyes did not update shader uniform.")
	slime_a.show_eyes = true
	if bool(mat_a.get_shader_parameter(&"show_eyes")) != true:
		_fail("Runtime toggle back of slime_a.show_eyes did not update shader uniform.")
	if bool(mat_b.get_shader_parameter(&"show_eyes")) != false:
		_fail("Toggling slime_a.show_eyes affected slime_b's uniform.")

	# 4. Verify windup compression & eye_squint.
	slime_a.state_transition_timer = 0.0
	slime_a.windup_timer = 0.25
	slime_a._windup_total_seconds = 0.42
	slime_a.pending_jump_velocity = Vector2(220.0, -380.0)
	for _i in range(12):
		slime_a._physics_process(0.016)
	var windup_ss: Vector2 = mat_a.get_shader_parameter(&"squash_stretch")
	var windup_squint: float = float(mat_a.get_shader_parameter(&"eye_squint"))
	if windup_ss.y >= 0.90 or windup_ss.x <= 1.06:
		_fail("Expected progressive windup squash; got squash_stretch=%s" % [str(windup_ss)])
	if windup_squint <= 0.2:
		_fail("Expected eye_squint during windup; got %.3f" % windup_squint)

	# 5. Let windup finish naturally inside _physics_process so jump launches + lifts off floor.
	slime_a.windup_timer = 0.01
	slime_a._physics_process(0.016)
	var launch_ss: Vector2 = mat_a.get_shader_parameter(&"squash_stretch")
	if launch_ss.y <= 1.05:
		_fail("Expected vertical stretch on jump launch; got %s" % [str(launch_ss)])

	var shadow_a := slime_a.get_node("BodyVisual/Shadow") as Polygon2D
	var wave_phase_before: float = float(mat_a.get_shader_parameter(&"air_wave_phase"))
	for _i in range(8):
		slime_a._physics_process(0.016)
	var air_lean: float = float(mat_a.get_shader_parameter(&"lean_x"))
	var air_amount: float = float(mat_a.get_shader_parameter(&"airborne_amount"))
	var air_wave_str: float = float(mat_a.get_shader_parameter(&"air_wave_strength"))
	var wave_phase_after: float = float(mat_a.get_shader_parameter(&"air_wave_phase"))
	if absf(air_lean) <= 0.02:
		_fail("Expected non-zero airborne lean_x following horizontal velocity; got %.4f" % air_lean)
	if shadow_a.scale.x >= 0.99:
		_fail("Expected airborne ground shadow to shrink slightly; got scale=%s" % [str(shadow_a.scale)])
	if air_amount <= 0.5:
		_fail("Expected airborne circular morph (airborne_amount > 0.5); got %.3f" % air_amount)
	if air_wave_str <= 0.35 or wave_phase_after <= wave_phase_before:
		_fail("Expected active passing ((CCc air waves; strength=%.3f, phase %.2f -> %.2f" % [air_wave_str, wave_phase_before, wave_phase_after])

	# 6. Verify gentle player stomp bounce + touch-damage grace + slime squish.
	var mock_player := _build_mock_player(root, Vector2(-120.0, -48.0))
	mock_player.velocity = Vector2(0.0, 180.0)
	slime_a.position = Vector2(-120.0, 0.0)
	slime_a.velocity = Vector2.ZERO
	await physics_frame

	# Descending player above the slime should NOT be interrupted by touch damage before stomp bounce.
	slime_a._try_touch_damage(mock_player)
	if mock_player.damage_events != 0:
		_fail("Expected stomp-entry from above to skip touch damage; got %d hits." % mock_player.damage_events)

	var did_bounce := slime_a.bounce_player_from_cap(mock_player)
	if not did_bounce or mock_player.bounced_speeds.is_empty():
		_fail("Expected Slime.bounce_player_from_cap to launch player upward gently.")
	if not is_equal_approx(mock_player.bounced_speeds[0], slime_a.player_bounce_speed):
		_fail("Expected bounce speed %.1f; got %.1f" % [slime_a.player_bounce_speed, mock_player.bounced_speeds[0]])
	if float((mat_a.get_shader_parameter(&"squash_stretch") as Vector2).y) >= 0.85:
		_fail("Expected Slime to squish flat when bounced on by player.")

	# Touch damage stays suppressed during bounce-off grace window.
	slime_a._try_touch_damage(mock_player)
	if mock_player.damage_events != 0:
		_fail("Expected touch damage grace window after player bounce.")

	# 7. Verify slime bounces UP then falls back DOWN when landing on player's head (default allow_head_perch = false).
	var head_player := _build_mock_player(root, Vector2(360.0, 0.0))
	var head_slime := SLIME_SCENE.instantiate() as Slime
	head_slime.position = Vector2(360.0, -82.0)
	head_slime.velocity = Vector2(0.0, 120.0)
	head_slime.allow_head_perch = false
	head_slime.touch_damage_enabled = false
	root.add_child(head_slime)
	await physics_frame

	var bounced_up_from_head := false
	var landed_back_on_floor := false
	for _step in range(95):
		head_slime._physics_process(0.016)
		if head_slime.velocity.y < -150.0:
			bounced_up_from_head = true
		if bounced_up_from_head and head_slime.is_on_floor() and absf(head_slime.global_position.y) < 6.0:
			landed_back_on_floor = true
			break
	if not bounced_up_from_head:
		_fail("Expected slime landing on player's head to bounce back UP instead of standing on head.")
	if not landed_back_on_floor:
		_fail("Expected slime to arc back down onto ground after bouncing off player's head (pos=%s)." % [str(head_slime.global_position)])

	# 8. Verify allow_head_perch = true variant hook does NOT force head bounce.
	var perch_slime := SLIME_SCENE.instantiate() as Slime
	perch_slime.position = Vector2(360.0, -64.0)
	perch_slime.velocity = Vector2.ZERO
	perch_slime.allow_head_perch = true
	perch_slime.touch_damage_enabled = false
	root.add_child(perch_slime)
	await physics_frame
	perch_slime.bump_away_from_player(head_player)
	if perch_slime.velocity.y < -50.0:
		_fail("Expected allow_head_perch=true variant to allow head perching without forced bounce.")

	# 9. Verify horizontal rebound away from player on side collision.
	var side_slime := SLIME_SCENE.instantiate() as Slime
	side_slime.position = Vector2(315.0, 0.0)
	side_slime.velocity = Vector2(260.0, -20.0)
	side_slime.touch_damage_enabled = false
	root.add_child(side_slime)
	await physics_frame
	var bounced_back_side := false
	for _step in range(18):
		side_slime._physics_process(0.016)
		if side_slime.velocity.x < -60.0 and side_slime.velocity.y < -40.0:
			bounced_back_side = true
			break
	if not bounced_back_side:
		_fail("Expected slime bumping into player from the left to rebound leftward & up (vel=%s)." % [str(side_slime.velocity)])

	# 10. Verify landing squish scales with pre-landing speed (chase splat > idle splat).
	slime_a._squish_y = 1.0
	slime_a._squish_velocity = 0.0
	slime_a._trigger_landing_squish_impulse(200.0)
	var idle_land_y: float = float((mat_a.get_shader_parameter(&"squash_stretch") as Vector2).y)

	slime_a._squish_y = 1.0
	slime_a._squish_velocity = 0.0
	slime_a._trigger_landing_squish_impulse(560.0)
	var chase_land_y: float = float((mat_a.get_shader_parameter(&"squash_stretch") as Vector2).y)
	var chase_wobble: float = float(mat_a.get_shader_parameter(&"wobble_amplitude"))
	if chase_land_y >= idle_land_y:
		_fail("Expected faster fall to splat flatter (chase %.3f vs idle %.3f)." % [chase_land_y, idle_land_y])
	if chase_wobble <= 0.25:
		_fail("Expected landing wobble impulse; got %.3f" % chase_wobble)

	# 7. Verify hurt impulse direction, wobble, squint, and null-safe legacy helpers.
	slime_a._on_damaged(2.0, slime_a.global_position + Vector2(-40.0, 0.0), null, 0.0)
	var hurt_wobble: float = float(mat_a.get_shader_parameter(&"wobble_amplitude"))
	var hurt_impact: float = float(mat_a.get_shader_parameter(&"impact_dir"))
	var hurt_squint: float = float(mat_a.get_shader_parameter(&"eye_squint"))
	if hurt_wobble < 0.7:
		_fail("Expected strong hurt wobble spike; got %.3f" % hurt_wobble)
	if hurt_impact <= 0.0:
		_fail("Expected positive impact_dir when hit from the left; got %.3f" % hurt_impact)
	if hurt_squint < 0.8:
		_fail("Expected high eye_squint on hurt; got %.3f" % hurt_squint)

	slime_a._apply_visual_squish(1.12, 0.86, slime_a.alert_color)
	slime_a._restore_visual_shape()

	# 8. Verify death melt tween smoothly advances melt_amount toward 1.0 without null errors.
	slime_b.death_fade_delay_seconds = 0.12
	slime_b.death_fade_seconds = 0.15
	slime_b._on_died()
	await create_timer(0.18).timeout
	if is_instance_valid(slime_b):
		var melt_mid: float = float(mat_b.get_shader_parameter(&"melt_amount"))
		if melt_mid <= 0.45:
			_fail("Expected death melt_amount to increase smoothly; got %.3f" % melt_mid)

	root.queue_free()
	await process_frame
	print("SLIME_BLOB_VISUAL_RUNTIME_OK")
	quit(0)
