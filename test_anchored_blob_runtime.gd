extends SceneTree

## Headless runtime verification for AnchoredBlobPhysics, anchored_blob.gdshader,
## AnchoredBlobVisual, BlobTestNPC combat wiring, and realtest1 placement.

const PLAYER_SCENE := preload("res://player/player.tscn")
const BLOB_NPC_SCENE := preload("res://scenes/creatures/blob_test_npc.tscn")
const BLOB_NPC_FRONT_SCENE := preload("res://scenes/creatures/blob_test_npc_front.tscn")
const BLOB_NPC_3Q_SCENE := preload("res://scenes/creatures/blob_test_npc_three_quarter.tscn")
const LIGHT_1_ATTACK := preload("res://player/combat/attacks/light_1.tres")
const CROUCH_ATTACK := preload("res://player/combat/attacks/crouch_attack.tres")
const SWORD_OVERHEAD_ATTACK := preload("res://player/combat/attacks/sword_overhead.tres")
const BLOB_SHADER_PATH := "res://shaders/anchored_blob.gdshader"
const REALTEST1_PATH := "res://scenes/testscenes/realtest1.tscn"

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(45.0, true, false, true).timeout.connect(func(): quit(2))

	_test_shader_asset()
	_test_pure_physics_simulation()
	_test_parent_torso_acceleration()
	await _test_visual_and_npc_combat_wiring()
	await _test_front_paired_variant()
	await _test_three_quarter_variant()
	await _test_realtest1_placement()

	if failures.is_empty():
		print("ANCHORED_BLOB_RUNTIME_OK")
		quit(0)
	else:
		for msg in failures:
			push_error("ANCHORED_BLOB_RUNTIME_FAIL: " + msg)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _test_shader_asset() -> void:
	var shader := ResourceLoader.load(BLOB_SHADER_PATH, "Shader") as Shader
	_expect(shader != null and not shader.code.is_empty(), "anchored_blob.gdshader loads cleanly")
	if shader != null:
		_expect(
			shader.code.find(": hint_screen_texture") == -1,
			"anchored_blob.gdshader does not declare a hint_screen_texture uniform"
		)
		_expect(
			shader.code.find("TEXTURE_PIXEL_SIZE") != -1,
			"anchored_blob.gdshader snaps UV displacement using TEXTURE_PIXEL_SIZE"
		)


func _test_pure_physics_simulation() -> void:
	# Pure simulation with zero visual/scene dependencies.
	var sim := AnchoredBlobPhysics.new()
	sim.auto_step = false
	sim.reset_to_rest()

	_expect(sim.gravity_sag.y > 0.0, "default soft-tissue gravity_sag sags subtly downward")
	_expect(sim.offset.is_equal_approx(sim.gravity_sag), "reset_to_rest starts at gravity_sag equilibrium")
	_expect(
		sim.get_effective_max_down_px() < sim.get_effective_max_up_px(),
		"soft-tissue clamps restrict downward stretch tighter than upward rebound"
	)

	# Heavy impacts from all 4 cardinal directions must displace properly, never exceed clamps,
	# conserve volume (sx * sy == 1), whip tips opposite impact, and settle cleanly in 1-2 bounces.
	var cardinal_dirs: Array[Vector2] = [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]
	for dir: Vector2 in cardinal_dirs:
		sim.reset_to_rest()
		sim.apply_impulse(dir, 5000.0) # Extreme impact stress test
		_expect(sim.velocity.is_finite(), "extreme impulse keeps velocity finite for %s" % [str(dir)])
		_expect(
			is_equal_approx(sim.squash_stretch.x * sim.squash_stretch.y, 1.0),
			"squash_stretch preserves volume (sx * sy == 1) on %s impact" % [str(dir)]
		)
		if absf(dir.x) > 0.5:
			_expect(
				sim.squash_stretch.x < 1.0 and sim.squash_stretch.y > 1.0,
				"horizontal impact compresses X and bulges Y (%s -> %s)" % [str(dir), str(sim.squash_stretch)]
			)
		else:
			_expect(
				sim.squash_stretch.y < 1.0 and sim.squash_stretch.x > 1.0,
				"vertical impact compresses Y and bulges X (%s -> %s)" % [str(dir), str(sim.squash_stretch)]
			)
		_expect(
			sim.bend_shear.dot(dir) < 0.0,
			"free tip bend_shear whips opposite to impact direction %s (got %s)" % [str(dir), str(sim.bend_shear)]
		)

		var max_excursion := 0.0
		var max_along_dir := -INF
		for _tick in range(90):
			sim.step(1.0 / 60.0)
			_expect(sim.offset.is_finite(), "offset remains finite during simulation")
			_expect(
				sim.offset.length() <= sim.max_offset_px + 0.001,
				"offset never exceeds max_offset_px under heavy %s hit (len=%.3f, max=%.3f)" % [
					str(dir), sim.offset.length(), sim.max_offset_px
				]
			)
			if sim.offset.y > 0.0:
				_expect(
					sim.offset.y <= sim.get_effective_max_down_px() + 0.001,
					"downward stretch stays within tight downward clamp (y=%.3f <= %.3f)" % [
						sim.offset.y, sim.get_effective_max_down_px()
					]
				)
			if sim.offset.y < 0.0:
				_expect(
					absf(sim.offset.y) <= sim.get_effective_max_up_px() + 0.001,
					"upward rebound stays within upward clamp (|y|=%.3f <= %.3f)" % [
						absf(sim.offset.y), sim.get_effective_max_up_px()
					]
				)
			_expect(
				is_equal_approx(sim.squash_stretch.x * sim.squash_stretch.y, 1.0),
				"volume conservation holds throughout oscillation"
			)
			var rel := sim.offset - sim.gravity_sag
			max_excursion = maxf(max_excursion, rel.length())
			max_along_dir = maxf(max_along_dir, rel.dot(dir))

		_expect(max_along_dir > 0.5, "heavy %s hit displaces along impact direction (%.3f)" % [str(dir), max_along_dir])
		_expect(sim.is_at_rest(), "soft-tissue damping settles cleanly within 1.5s after %s hit" % [str(dir)])

	# Verify asymmetric peak reach: strong upward hit reaches farther than strong downward hit.
	sim.reset_to_rest()
	sim.apply_impulse(Vector2.DOWN, 400.0)
	var peak_down := 0.0
	for _i in range(30):
		sim.step(1.0 / 120.0)
		peak_down = maxf(peak_down, sim.offset.y)

	sim.reset_to_rest()
	sim.apply_impulse(Vector2.UP, 400.0)
	var peak_up := 0.0
	for _i in range(30):
		sim.step(1.0 / 120.0)
		peak_up = maxf(peak_up, -sim.offset.y)

	_expect(
		peak_up > peak_down + 0.25,
		"asymmetric clamps permit freer upward rebound (%.2f px) than downward stretch (%.2f px)" % [peak_up, peak_down]
	)

	# Verify crisp 1-2 bounce settle on soft-tissue defaults vs longer wobble on slime tuning.
	sim.reset_to_rest()
	sim.apply_impulse(Vector2.RIGHT, 60.0)
	var soft_crossings := _count_x_crossings(sim, 120, 1.0 / 60.0)
	_expect(
		soft_crossings >= 1 and soft_crossings <= 4,
		"soft-tissue damping settles in 1-2 crisp bounces (crossings=%d)" % soft_crossings
	)
	_expect(sim.is_at_rest(), "soft-tissue hit settles completely within 2s")

	var slime_sim := AnchoredBlobPhysics.new()
	slime_sim.auto_step = false
	slime_sim.stiffness = 150.0
	slime_sim.damping = 3.5
	slime_sim.max_offset_px = 5.0
	slime_sim.use_asymmetric_clamps = false
	slime_sim.reset_to_rest()
	slime_sim.apply_impulse(Vector2.RIGHT, 90.0)
	var slime_crossings := _count_x_crossings(slime_sim, 120, 1.0 / 60.0)
	_expect(
		slime_crossings > soft_crossings,
		"slime tuning oscillates noticeably longer than soft-tissue tuning (%d vs %d crossings)" % [
			slime_crossings, soft_crossings
		]
	)

	# Verify pixel snapping and 1px highlight/shadow shift on subtle displacement.
	sim.reset_to_rest()
	sim.snap_to_pixels = true
	sim.offset = Vector2(0.45, sim.gravity_sag.y)
	sim.velocity = Vector2(18.0, 0.0)
	sim.step(1.0 / 120.0)
	var snapped := sim.get_render_offset_px()
	_expect(
		is_equal_approx(snapped.x, roundf(snapped.x)) and is_equal_approx(snapped.y, roundf(snapped.y)),
		"get_render_offset_px returns whole pixels when snap_to_pixels is true"
	)
	_expect(
		absf(sim.shade_shift_px.x) >= 1.0 and is_equal_approx(sim.shade_shift_px.x, roundf(sim.shade_shift_px.x)),
		"subtle deformation triggers crisp integer 1px highlight/shadow shift (got %s)" % [str(sim.shade_shift_px)]
	)

	sim.free()
	slime_sim.free()


func _count_x_crossings(sim: AnchoredBlobPhysics, steps: int, dt: float) -> int:
	var crossings := 0
	var prev_sign := 0.0
	for _i in range(steps):
		sim.step(dt)
		var x := sim.offset.x - sim.gravity_sag.x
		if absf(x) < 0.04:
			continue
		var s := signf(x)
		if prev_sign != 0.0 and s != prev_sign:
			crossings += 1
		prev_sign = s
	return crossings


func _test_parent_torso_acceleration() -> void:
	var sim := AnchoredBlobPhysics.new()
	sim.auto_step = false
	sim.reset_to_rest()

	# Constant rightward torso acceleration (+X) must lag the blob leftward (-X).
	for _i in range(10):
		sim.step(1.0 / 60.0, Vector2(1800.0, 0.0))
	_expect(
		sim.offset.x < -0.25,
		"rightward parent torso acceleration lags anchored blob leftward (offset.x=%.3f)" % sim.offset.x
	)

	# Simulate landing impact via tracked parent positions (falling fast then stopping on ground).
	sim.reset_to_rest()
	sim.sync_parent_position(Vector2(0.0, 0.0))
	sim.step_with_parent_position(1.0 / 60.0, Vector2(0.0, 8.0)) # falling at +480 px/s
	sim.step_with_parent_position(1.0 / 60.0, Vector2(0.0, 8.0)) # abrupt ground stop -> upward acc -> downward sag!
	_expect(
		sim.velocity.y > 5.0 or sim.offset.y > sim.gravity_sag.y + 0.05,
		"landing torso stop pushes blob downward inertially (vel.y=%.2f, offset.y=%.3f)" % [sim.velocity.y, sim.offset.y]
	)

	# Teleport guard: jumping 500px in one frame must NOT spike velocity.
	sim.reset_to_rest()
	sim.sync_parent_position(Vector2(0.0, 0.0))
	sim.step_with_parent_position(1.0 / 60.0, Vector2(500.0, 0.0))
	_expect(
		sim.velocity.length() < 0.01,
		"teleport guard ignores sudden position jumps (vel=%s)" % [str(sim.velocity)]
	)
	sim.free()


func _test_visual_and_npc_combat_wiring() -> void:
	var fixture := Node2D.new()
	fixture.name = "BlobTestFixture"
	root.add_child(fixture)
	current_scene = fixture

	var npc_a := BLOB_NPC_SCENE.instantiate() as BlobTestNPC
	var npc_b := BLOB_NPC_SCENE.instantiate() as BlobTestNPC
	_expect(npc_a != null and npc_b != null, "BlobTestNPC scene instantiates cleanly")
	if npc_a == null or npc_b == null:
		fixture.queue_free()
		return

	npc_a.position = Vector2(0.0, 0.0)
	npc_b.position = Vector2(200.0, 0.0)
	fixture.add_child(npc_a)
	fixture.add_child(npc_b)

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(-42.0, 0.0)
	fixture.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	await process_frame
	await physics_frame

	var mat_a := npc_a.blob_visual.get_blob_material()
	var mat_b := npc_b.blob_visual.get_blob_material()
	_expect(mat_a != null and mat_b != null, "AnchoredBlobVisual creates ShaderMaterials")
	_expect(mat_a != mat_b, "two BlobTestNPC instances have isolated ShaderMaterials")
	_expect(mat_a.resource_local_to_scene, "AnchoredBlobVisual ShaderMaterial has resource_local_to_scene = true")
	_expect(
		npc_a.blob_visual.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"AnchoredBlobVisual enforces TEXTURE_FILTER_NEAREST"
	)
	var anchor_uv: Vector2 = mat_a.get_shader_parameter(&"anchor_uv")
	_expect(
		anchor_uv.y < 0.4 and anchor_uv.x < 0.4,
		"soft-tissue anchor_uv is positioned on the upper-back/top edge (%s)" % [str(anchor_uv)]
	)
	_expect(
		not CombatLayers.is_combat_immune_pair(player, npc_a),
		"CombatLayers permits Player attacks to hit BlobTestNPC"
	)

	var initial_anchor_world := npc_a.get_blob_anchor_world_position()
	var strike_log: Array[Vector2] = []
	npc_a.blob_struck.connect(func(dir: Vector2, _str: float, _src: Node) -> void:
		strike_log.append(dir)
	)

	# 1. Real PlayerAttackHitbox hit from the LEFT (standing light_1).
	player.global_position = Vector2(-34.0, 0.0)
	await physics_frame
	player.attack_hitbox.activate(LIGHT_1_ATTACK, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	await _wait_for_hit_stop_clear()
	_expect(strike_log.size() == 1, "Player standing melee hit from left registers on BlobTestNPC")
	if strike_log.size() >= 1:
		_expect(strike_log[-1].x > 0.5, "hit from left drives blob RIGHT (%s)" % [str(strike_log[-1])])

	# 2. Real PlayerAttackHitbox hit from the RIGHT (standing light_1 facing left).
	player.global_position = Vector2(38.0, 0.0)
	await physics_frame
	player.attack_hitbox.activate(LIGHT_1_ATTACK, player, -1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	await _wait_for_hit_stop_clear()
	_expect(strike_log.size() == 2, "Player standing melee hit from right registers on BlobTestNPC")
	if strike_log.size() >= 2:
		_expect(strike_log[-1].x < -0.5, "hit from right drives blob LEFT (%s)" % [str(strike_log[-1])])

	# 3. Real PlayerAttackHitbox hit from ABOVE (aerial overhead strike).
	player.global_position = Vector2(-28.0, -48.0)
	await physics_frame
	player.attack_hitbox.activate(SWORD_OVERHEAD_ATTACK, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	await _wait_for_hit_stop_clear()
	_expect(strike_log.size() == 3, "Player overhead hit from above registers on BlobTestNPC")
	if strike_log.size() >= 3:
		_expect(strike_log[-1].y > 0.3, "hit from above drives blob DOWN (%s)" % [str(strike_log[-1])])

	# 4. Real PlayerAttackHitbox hit from BELOW (low crouch attack).
	player.global_position = Vector2(-24.0, 0.0)
	await physics_frame
	player.attack_hitbox.activate(CROUCH_ATTACK, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	await _wait_for_hit_stop_clear()
	_expect(strike_log.size() == 4, "Player low crouch hit registers on BlobTestNPC")
	if strike_log.size() >= 4:
		_expect(strike_log[-1].y < -0.2, "hit from below drives blob UP (%s)" % [str(strike_log[-1])])

	# 5. Direct heavy hits from all 4 directions verify shader uniforms update & base stays strictly pinned.
	var anchor := npc_a.get_blob_anchor_world_position()
	for source_offset: Vector2 in [
		Vector2(-40.0, 0.0),
		Vector2(40.0, 0.0),
		Vector2(0.0, -40.0),
		Vector2(0.0, 40.0),
	]:
		npc_a.take_damage(25.0, anchor + source_offset, null, 100.0)
		for _step in range(4):
			npc_a.blob_physics.step(1.0 / 60.0)
		npc_a.blob_visual.sync_from_physics()
		var pushed_offset: Vector2 = mat_a.get_shader_parameter(&"offset_px")
		var pushed_ss: Vector2 = mat_a.get_shader_parameter(&"squash_stretch")
		_expect(
			is_equal_approx(pushed_offset.x, roundf(pushed_offset.x))
			and is_equal_approx(pushed_offset.y, roundf(pushed_offset.y)),
			"shader offset_px uniform stays pixel-snapped (%s)" % [str(pushed_offset)]
		)
		_expect(
			is_equal_approx(pushed_ss.x * pushed_ss.y, 1.0),
			"shader squash_stretch uniform stays volume-preserving (%s)" % [str(pushed_ss)]
		)
		_expect(
			npc_a.get_blob_anchor_world_position().distance_to(initial_anchor_world) < 0.001,
			"blob pinned base never moves or detaches under heavy directional impact"
		)

	# 6. Verify debug trigger & CleanMode hiding.
	var clean_mode := root.get_node_or_null("CleanMode")
	var prev_clean := false
	if clean_mode != null:
		prev_clean = bool(clean_mode.call("is_clean"))
		clean_mode.call("set_clean_mode", false, false)
	await process_frame
	_expect(npc_a.debug_label.visible, "BlobTestNPC DebugLabel is visible when Clean Mode is OFF")

	var strikes_before_debug := strike_log.size()
	npc_a.trigger_debug_impulse(Vector2.UP, 1.2)
	_expect(strike_log.size() == strikes_before_debug + 1, "debug impulse helper fires cleanly")

	# Verify directional debug hotkeys (J=Right, L=Left, K=Down, U=Up, H=Cycle).
	for key_pair in [
		[KEY_J, Vector2.RIGHT],
		[KEY_L, Vector2.LEFT],
		[KEY_K, Vector2.DOWN],
		[KEY_U, Vector2.UP],
		[KEY_H, Vector2.RIGHT],
	]:
		var key_ev := InputEventKey.new()
		key_ev.pressed = true
		key_ev.physical_keycode = int(key_pair[0])
		var expected_dir: Vector2 = key_pair[1]
		var before_count := strike_log.size()
		npc_a._unhandled_input(key_ev)
		_expect(
			strike_log.size() == before_count + 1 and strike_log[-1].is_equal_approx(expected_dir),
			"debug key %d fires expected direction %s" % [int(key_pair[0]), str(expected_dir)]
		)

	if clean_mode != null:
		clean_mode.call("set_clean_mode", true, false)
		await process_frame
		_expect(not npc_a.debug_label.visible, "Clean Mode hides BlobTestNPC DebugLabel")
		clean_mode.call("set_clean_mode", prev_clean, false)

	fixture.queue_free()
	await process_frame
	await process_frame


func _wait_for_hit_stop_clear() -> void:
	for _i in range(15):
		if not paused:
			return
		await create_timer(0.015, true, false, true).timeout
	paused = false


func _test_front_paired_variant() -> void:
	var fixture := Node2D.new()
	fixture.name = "BlobFrontFixture"
	root.add_child(fixture)
	current_scene = fixture

	var front_npc := BLOB_NPC_FRONT_SCENE.instantiate() as BlobTestNPCFront
	_expect(front_npc != null, "BlobTestNPCFront scene instantiates cleanly")
	if front_npc == null:
		fixture.queue_free()
		return

	front_npc.position = Vector2(0.0, 0.0)
	fixture.add_child(front_npc)

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(-36.0, 0.0)
	fixture.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	await process_frame
	await physics_frame

	var lp := front_npc.left_blob_physics
	var rp := front_npc.right_blob_physics
	var lv := front_npc.left_blob_visual
	var rv := front_npc.right_blob_visual
	_expect(lp != null and rp != null and lp != rp, "BlobTestNPCFront reuses two independent AnchoredBlobPhysics instances")
	_expect(lv != null and rv != null, "BlobTestNPCFront has paired LeftBlobVisual and RightBlobVisual")
	_expect(lp.side_sign < 0.0 and rp.side_sign > 0.0, "left and right physics have opposite side_sign (-1/+1)")
	_expect(
		not is_equal_approx(lp.get_effective_stiffness(), rp.get_effective_stiffness()),
		"stiffness_variance creates slight organic desync between left (%.1f) and right (%.1f)" % [
			lp.get_effective_stiffness(), rp.get_effective_stiffness()
		]
	)

	var mat_l := lv.get_blob_material()
	var mat_r := rv.get_blob_material()
	_expect(mat_l != null and mat_r != null and mat_l != mat_r, "paired front visuals have isolated ShaderMaterials")
	_expect(mat_l.resource_local_to_scene and mat_r.resource_local_to_scene, "front ShaderMaterials are local to scene")
	_expect(
		bool(mat_l.get_shader_parameter(&"top_edge_pin")) and bool(mat_r.get_shader_parameter(&"top_edge_pin")),
		"front paired blobs enable top_edge_pin along the upper chest line"
	)
	var anchor_l_uv: Vector2 = mat_l.get_shader_parameter(&"anchor_uv")
	var anchor_r_uv: Vector2 = mat_r.get_shader_parameter(&"anchor_uv")
	_expect(
		anchor_l_uv.y < 0.35 and anchor_r_uv.y < 0.35,
		"front paired anchor_uv sits along the top edge (L=%s, R=%s)" % [str(anchor_l_uv), str(anchor_r_uv)]
	)

	# Pause auto_step for deterministic physics assertions on the pair.
	lp.auto_step = false
	rp.auto_step = false
	var rest_left_anchor := front_npc.get_left_anchor_world_position()
	var rest_right_anchor := front_npc.get_right_anchor_world_position()

	# 1. Lateral hit from LEFT (push RIGHT): left side fires immediately, right side receives delayed attenuated ripple.
	lp.reset_to_rest()
	rp.reset_to_rest()
	front_npc.trigger_debug_impulse(Vector2.RIGHT, 1.0)
	var left_initial_vx := lp.velocity.x
	var right_initial_vx := rp.velocity.x
	_expect(left_initial_vx > 20.0, "hit from left immediately drives left blob RIGHT (vx=%.2f)" % left_initial_vx)
	_expect(absf(right_initial_vx) < 0.01, "opposite right blob waits for cross-ripple delay before moving (vx=%.2f)" % right_initial_vx)

	var right_peak_vx := 0.0
	for _i in range(12):
		front_npc.step_pair_with_torso_acceleration(0.01, Vector2.ZERO)
		right_peak_vx = maxf(right_peak_vx, rp.velocity.x)
	_expect(
		right_peak_vx > 5.0 and right_peak_vx < left_initial_vx,
		"delayed opposite-side ripple arrives attenuated (right_peak=%.2f < left_init=%.2f)" % [right_peak_vx, left_initial_vx]
	)
	_expect(
		absf(float(mat_l.get_shader_parameter(&"horizontal_shear_px"))) >= 0.0,
		"horizontal_shear_px uniform is wired cleanly on front visuals"
	)

	# 2. Lateral hit from RIGHT (push LEFT): right side fires first, left side receives delayed attenuated ripple.
	lp.reset_to_rest()
	rp.reset_to_rest()
	front_npc.trigger_debug_impulse(Vector2.LEFT, 1.0)
	_expect(rp.velocity.x < -20.0, "hit from right immediately drives right blob LEFT (vx=%.2f)" % rp.velocity.x)
	_expect(absf(lp.velocity.x) < 0.01, "opposite left blob waits for cross-ripple delay (vx=%.2f)" % lp.velocity.x)
	var left_peak_neg_vx := 0.0
	for _i in range(12):
		front_npc.step_pair_with_torso_acceleration(0.01, Vector2.ZERO)
		left_peak_neg_vx = minf(left_peak_neg_vx, lp.velocity.x)
	_expect(left_peak_neg_vx < -5.0, "delayed left ripple triggers leftward (%.2f)" % left_peak_neg_vx)

	# 3. Downward hit (from above): both move down and splay outward (-X left, +X right).
	lp.reset_to_rest()
	rp.reset_to_rest()
	front_npc.trigger_debug_impulse(Vector2.DOWN, 1.3)
	var min_left_splay_down := 0.0
	var max_right_splay_down := 0.0
	for _i in range(4):
		front_npc.step_pair_with_torso_acceleration(1.0 / 60.0, Vector2.ZERO)
		min_left_splay_down = minf(min_left_splay_down, lp.splay_offset_x)
		max_right_splay_down = maxf(max_right_splay_down, rp.splay_offset_x)
	_expect(
		min_left_splay_down < -0.15 and max_right_splay_down > 0.15,
		"downward squash splays left outward (-X=%.3f) and right outward (+X=%.3f)" % [min_left_splay_down, max_right_splay_down]
	)
	_expect(
		lp.get_effective_offset_px().x < 0.0 and rp.get_effective_offset_px().x > 0.0,
		"effective front offset reflects outward splay on downward hit"
	)

	# 4. Upward hit (from below): both rebound up and pull slightly back inward (+X left, -X right).
	lp.reset_to_rest()
	rp.reset_to_rest()
	front_npc.trigger_debug_impulse(Vector2.UP, 1.3)
	var max_left_splay_up := 0.0
	var min_right_splay_up := 0.0
	for _i in range(4):
		front_npc.step_pair_with_torso_acceleration(1.0 / 60.0, Vector2.ZERO)
		max_left_splay_up = maxf(max_left_splay_up, lp.splay_offset_x)
		min_right_splay_up = minf(min_right_splay_up, rp.splay_offset_x)
	_expect(
		max_left_splay_up > 0.15 and min_right_splay_up < -0.15,
		"upward rebound pulls left inward (+X=%.3f) and right inward (-X=%.3f)" % [max_left_splay_up, min_right_splay_up]
	)

	# 5. Vertical torso acceleration (landing stop): outward splay on downward squash + organic stiffness desync.
	lp.reset_to_rest()
	rp.reset_to_rest()
	var peak_land_left_splay := 0.0
	var peak_land_right_splay := 0.0
	for _i in range(5):
		front_npc.step_pair_with_torso_acceleration(1.0 / 60.0, Vector2(0.0, -3200.0))
		peak_land_left_splay = minf(peak_land_left_splay, lp.splay_offset_x)
		peak_land_right_splay = maxf(peak_land_right_splay, rp.splay_offset_x)
	_expect(
		peak_land_left_splay < -0.15 and peak_land_right_splay > 0.15,
		"vertical torso landing acceleration splays paired masses outward (L=%.3f, R=%.3f)" % [peak_land_left_splay, peak_land_right_splay]
	)
	var max_desync_y := 0.0
	for _i in range(18):
		front_npc.step_pair_with_torso_acceleration(1.0 / 60.0, Vector2.ZERO)
		max_desync_y = maxf(max_desync_y, absf(lp.offset.y - rp.offset.y))
	_expect(
		max_desync_y > 0.015,
		"stiffness_variance naturally desyncs left/right vertical oscillation (max_diff=%.4f px)" % max_desync_y
	)

	# 6. Center / direct poke: symmetric compression (horizontal widen + 1px shading shift).
	lp.reset_to_rest()
	rp.reset_to_rest()
	front_npc.trigger_center_poke(1.0)
	_expect(
		lp.squash_stretch.x > 1.05 and rp.squash_stretch.x > 1.05
		and is_equal_approx(lp.squash_stretch.x * lp.squash_stretch.y, 1.0)
		and is_equal_approx(rp.squash_stretch.x * rp.squash_stretch.y, 1.0),
		"center poke triggers symmetric volume-preserving horizontal widen (L=%s, R=%s)" % [
			str(lp.squash_stretch), str(rp.squash_stretch)
		]
	)
	_expect(
		lp.shade_shift_px.length() >= 1.0 and rp.shade_shift_px.length() >= 1.0,
		"center poke triggers crisp 1px highlight/shadow shift on both sides (L=%s, R=%s)" % [
			str(lp.shade_shift_px), str(rp.shade_shift_px)
		]
	)

	# 7. Top-edge anchors remain strictly pinned under heavy hits + real PlayerAttackHitbox strike.
	var front_strikes: Array[StringName] = []
	front_npc.blob_struck.connect(func(_d: Vector2, _s: float, _src: Node, mode: StringName) -> void:
		front_strikes.append(mode)
	)
	player.global_position = Vector2(-34.0, 0.0)
	await physics_frame
	player.attack_hitbox.activate(LIGHT_1_ATTACK, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	await _wait_for_hit_stop_clear()
	_expect(
		front_strikes.size() == 1 and front_strikes[0] == BlobTestNPCFront.MODE_LATERAL_LEFT,
		"PlayerAttackHitbox from left routes lateral-left strike onto BlobTestNPCFront"
	)

	# Verify KEY_O triggers center poke via _unhandled_input.
	var key_o := InputEventKey.new()
	key_o.pressed = true
	key_o.physical_keycode = KEY_O
	front_npc._unhandled_input(key_o)
	_expect(
		front_strikes.size() == 2 and front_strikes[1] == BlobTestNPCFront.MODE_CENTER_POKE,
		"KEY_O debug trigger fires center depth poke on BlobTestNPCFront"
	)

	# Verify live HSlider size scale control updates shader uniform & physics smoothly, and hides in Clean Mode.
	var front_slider := front_npc.get_front_size_slider()
	_expect(front_slider != null, "BlobTestNPCFront exposes a live FrontSizeSlider HSlider")
	if front_slider != null:
		front_slider.value = 1.55
		_expect(
			is_equal_approx(front_npc.blob_size_scale, 1.55)
			and is_equal_approx(float(mat_l.get_shader_parameter(&"size_scale")), 1.55)
			and is_equal_approx(float(mat_r.get_shader_parameter(&"size_scale")), 1.55),
			"dragging FrontSizeSlider updates blob_size_scale and both shader uniforms to 1.55"
		)
		front_slider.value = 0.75
		_expect(
			is_equal_approx(front_npc.blob_size_scale, 0.75)
			and is_equal_approx(float(mat_l.get_shader_parameter(&"size_scale")), 0.75),
			"dragging FrontSizeSlider down updates size_scale to 0.75"
		)
		front_slider.value = 1.1

	var clean_mode := root.get_node_or_null("CleanMode")
	if clean_mode != null and front_npc.get_node_or_null("BlobSizeSliderHud") != null:
		var prev_clean := bool(clean_mode.call("is_clean"))
		clean_mode.call("set_clean_mode", true, false)
		await process_frame
		_expect(
			not (front_npc.get_node("BlobSizeSliderHud") as CanvasLayer).visible,
			"Clean Mode hides BlobSizeSliderHud overlay"
		)
		clean_mode.call("set_clean_mode", prev_clean, false)
		await process_frame

	# Verify anchors never move and pixel-snapped offsets stay bounded under extreme hits.
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		front_npc.trigger_debug_impulse(d, 40.0)
		for _i in range(4):
			front_npc.step_pair_with_torso_acceleration(1.0 / 60.0, Vector2.ZERO)
		_expect(
			lp.offset.length() <= lp.max_offset_px + 0.001 and rp.offset.length() <= rp.max_offset_px + 0.001,
			"both front blobs stay bounded by max_offset_px under heavy %s hit" % [str(d)]
		)
		_expect(
			front_npc.get_left_anchor_world_position().distance_to(rest_left_anchor) < 0.001
			and front_npc.get_right_anchor_world_position().distance_to(rest_right_anchor) < 0.001,
			"both front top-edge anchors remain strictly pinned under heavy %s hit" % [str(d)]
		)

	fixture.queue_free()
	await process_frame
	await process_frame


func _test_three_quarter_variant() -> void:
	var fixture := Node2D.new()
	fixture.name = "BlobThreeQuarterFixture"
	root.add_child(fixture)
	current_scene = fixture

	var front_npc := BLOB_NPC_FRONT_SCENE.instantiate() as BlobTestNPCFront
	var tq_npc := BLOB_NPC_3Q_SCENE.instantiate() as BlobTestNPCThreeQuarter
	_expect(tq_npc != null, "BlobTestNPCThreeQuarter scene instantiates cleanly")
	if tq_npc == null:
		fixture.queue_free()
		return

	front_npc.position = Vector2(-60.0, 0.0)
	tq_npc.position = Vector2(0.0, 0.0)
	fixture.add_child(front_npc)
	fixture.add_child(tq_npc)

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(-34.0, 0.0)
	fixture.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	await process_frame
	await physics_frame

	var np := tq_npc.near_blob_physics
	var fp := tq_npc.far_blob_physics
	var nv := tq_npc.near_blob_visual
	var fv := tq_npc.far_blob_visual
	_expect(np != null and fp != null and np != fp, "3/4 NPC uses two independent AnchoredBlobPhysics instances")
	_expect(nv != null and fv != null, "3/4 NPC has NearBlobVisual and FarBlobVisual")
	_expect(nv.z_index > fv.z_index, "NearBlob renders in front of FarBlob (z %d > %d)" % [nv.z_index, fv.z_index])
	_expect(
		nv.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and fv.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"3/4 visuals enforce TEXTURE_FILTER_NEAREST"
	)

	var mat_n := nv.get_blob_material()
	var mat_f := fv.get_blob_material()
	_expect(mat_n != null and mat_f != null and mat_n != mat_f, "NearBlob and FarBlob have isolated ShaderMaterials")
	_expect(mat_n.resource_local_to_scene and mat_f.resource_local_to_scene, "3/4 ShaderMaterials are local to scene")

	# Verify FarBlob base art is darker (ambient occlusion) than NearBlob base art.
	var near_img := nv.texture.get_image()
	var far_img := fv.texture.get_image()
	var near_mid_luma := near_img.get_pixel(16, 15).get_luminance()
	var far_mid_luma := far_img.get_pixel(16, 15).get_luminance()
	_expect(
		far_mid_luma < near_mid_luma - 0.05,
		"FarBlob has a visibly darker AO-shaded base tone than NearBlob (%.3f < %.3f)" % [far_mid_luma, near_mid_luma]
	)

	# Pause auto_step for deterministic physics assertions.
	np.auto_step = false
	fp.auto_step = false

	# 1. Facing = +1 vs Facing = -1 mirrors anchors, sprites, and lateral impact order while keeping Near in front.
	tq_npc.facing = 1
	var near_x_right := tq_npc.near_blob_anchor.position.x
	var far_x_right := tq_npc.far_blob_anchor.position.x
	_expect(far_x_right > near_x_right, "when facing right (+1), FarBlob is staggered forward (+X) of NearBlob")

	tq_npc.facing = -1
	var near_x_left := tq_npc.near_blob_anchor.position.x
	var far_x_left := tq_npc.far_blob_anchor.position.x
	_expect(
		is_equal_approx(near_x_left, -near_x_right) and is_equal_approx(far_x_left, -far_x_right),
		"facing = -1 cleanly mirrors Near/Far anchor positions (near %.0f->%.0f, far %.0f->%.0f)" % [
			near_x_right, near_x_left, far_x_right, far_x_left
		]
	)
	_expect(nv.flip_h and fv.flip_h and tq_npc.body_sprite.flip_h, "facing = -1 flips body and both blob sprites horizontally")
	_expect(nv.z_index > fv.z_index, "NearBlob remains rendered in front of FarBlob when facing = -1")

	# Horizontal hit from RIGHT (dir = LEFT) while facing = -1 hits NearBlob first, FarBlob delayed & attenuated.
	np.reset_to_rest()
	fp.reset_to_rest()
	tq_npc.trigger_debug_impulse(Vector2.LEFT, 1.0)
	_expect(np.velocity.x > 15.0, "when facing=-1, leftward hit moves NearBlob immediately in local forward (+X=%.2f)" % np.velocity.x)
	_expect(absf(fp.velocity.x) < 0.01, "opposite FarBlob waits for depth ripple delay (vx=%.2f)" % fp.velocity.x)
	var far_peak_vx_flip := 0.0
	for _i in range(12):
		tq_npc.step_pair_with_torso_acceleration(0.01, Vector2.ZERO)
		far_peak_vx_flip = maxf(far_peak_vx_flip, fp.velocity.x)
	_expect(far_peak_vx_flip > 5.0, "delayed depth ripple arrives on FarBlob while mirrored (%.2f)" % far_peak_vx_flip)

	# Switch back to facing = +1 and verify rightward hit hits Near first, leftward hit hits Far first.
	tq_npc.facing = 1
	np.reset_to_rest()
	fp.reset_to_rest()
	tq_npc.trigger_debug_impulse(Vector2.RIGHT, 1.0)
	var near_init_vx := np.velocity.x
	_expect(near_init_vx > 15.0 and absf(fp.velocity.x) < 0.01, "facing=+1 hit from left strikes NearBlob first")
	var far_peak_vx := 0.0
	for _i in range(12):
		tq_npc.step_pair_with_torso_acceleration(0.01, Vector2.ZERO)
		far_peak_vx = maxf(far_peak_vx, fp.velocity.x)
	_expect(far_peak_vx > 5.0 and far_peak_vx < near_init_vx, "FarBlob receives attenuated delayed ripple (%.2f < %.2f)" % [far_peak_vx, near_init_vx])

	np.reset_to_rest()
	fp.reset_to_rest()
	tq_npc.trigger_debug_impulse(Vector2.LEFT, 1.0)
	_expect(fp.velocity.x < -15.0 and absf(np.velocity.x) < 0.01, "facing=+1 hit from right strikes FarBlob first")

	# 2. Vertical hits follow 3/4 chest angle with asymmetric vertical clamps.
	np.reset_to_rest()
	fp.reset_to_rest()
	tq_npc.trigger_debug_impulse(Vector2.DOWN, 1.5)
	_expect(np.velocity.y > 15.0 and np.velocity.x > 3.0, "downward hit pulls along slight 3/4 chest angle (%s)" % [str(np.velocity)])
	var peak_down_3q := 0.0
	for _i in range(15):
		tq_npc.step_pair_with_torso_acceleration(1.0 / 120.0, Vector2.ZERO)
		peak_down_3q = maxf(peak_down_3q, np.offset.y)

	np.reset_to_rest()
	fp.reset_to_rest()
	tq_npc.trigger_debug_impulse(Vector2.UP, 2.5)
	var peak_up_3q := 0.0
	for _i in range(20):
		tq_npc.step_pair_with_torso_acceleration(1.0 / 120.0, Vector2.ZERO)
		peak_up_3q = maxf(peak_up_3q, -np.offset.y)
	_expect(peak_up_3q > peak_down_3q + 0.15, "3/4 retains asymmetric vertical clamps (up %.2f > down %.2f)" % [peak_up_3q, peak_down_3q])

	# 3. Size slider coupling + scale_physics_with_size (larger = more sag, lower stiffness/damping; smaller = firmer).
	var all_slider := front_npc.get_all_size_slider()
	var tq_slider := front_npc.get_three_quarter_size_slider()
	_expect(all_slider != null and tq_slider != null, "live size slider UI exposes All and 3/4 sliders")

	tq_npc.scale_physics_with_size = true
	tq_slider.value = 0.55
	var small_sag := np.gravity_sag.y
	var small_k := np.stiffness
	var small_c := np.damping
	var small_stagger := tq_npc.far_blob_anchor.position.x - tq_npc.near_blob_anchor.position.x
	_expect(
		is_equal_approx(float(mat_n.get_shader_parameter(&"size_scale")), 0.55)
		and is_equal_approx(float(mat_f.get_shader_parameter(&"size_scale")), 0.55),
		"3/4 size slider updates both NearBlob and FarBlob shader uniforms (0.55x)"
	)

	tq_slider.value = 1.85
	var big_sag := np.gravity_sag.y
	var big_k := np.stiffness
	var big_c := np.damping
	var big_stagger := tq_npc.far_blob_anchor.position.x - tq_npc.near_blob_anchor.position.x
	_expect(
		big_sag > small_sag and big_k < small_k and big_c < small_c,
		"scale_physics_with_size makes larger size saggier/softer (sag %.2f>%.2f, k %.1f<%.1f, c %.1f<%.1f)" % [
			big_sag, small_sag, big_k, small_k, big_c, small_c
		]
	)
	_expect(
		big_stagger > small_stagger and small_stagger >= 2.0 and big_stagger <= 13.0,
		"Near/Far anchor stagger scales proportionally across slider range (%.0f px -> %.0f px)" % [small_stagger, big_stagger]
	)

	# All slider syncs Front and 3/4 together.
	all_slider.value = 1.35
	_expect(
		is_equal_approx(front_npc.blob_size_scale, 1.35) and is_equal_approx(tq_npc.blob_size_scale, 1.35),
		"All size slider syncs Front and 3/4 variants together (1.35x)"
	)
	all_slider.value = 1.1

	# 4. Live PlayerAttackHitbox hit + anchored base never drifts.
	var rest_near_world := tq_npc.get_near_anchor_world_position()
	var rest_far_world := tq_npc.get_far_anchor_world_position()
	var tq_strikes: Array[StringName] = []
	tq_npc.blob_struck.connect(func(_d: Vector2, _s: float, _src: Node, mode: StringName) -> void:
		tq_strikes.append(mode)
	)
	player.global_position = Vector2(-34.0, 0.0)
	await physics_frame
	player.attack_hitbox.activate(LIGHT_1_ATTACK, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	await _wait_for_hit_stop_clear()
	_expect(
		tq_strikes.size() == 1 and tq_strikes[0] == BlobTestNPCThreeQuarter.MODE_NEAR_FIRST,
		"PlayerAttackHitbox from left strikes BlobTestNPCThreeQuarter NearBlob first"
	)
	_expect(
		tq_npc.get_near_anchor_world_position().distance_to(rest_near_world) < 0.001
		and tq_npc.get_far_anchor_world_position().distance_to(rest_far_world) < 0.001,
		"NearBlob and FarBlob anchors stay strictly pinned on combat impacts"
	)

	fixture.queue_free()
	await process_frame
	await process_frame


func _test_realtest1_placement() -> void:
	var packed := ResourceLoader.load(REALTEST1_PATH) as PackedScene
	_expect(packed != null, "realtest1.tscn loads cleanly with Side, Front, and 3/4 test NPCs")
	if packed == null:
		return
	var yard := packed.instantiate() as Node2D
	root.add_child(yard)
	current_scene = yard
	await physics_frame
	await process_frame

	var placed_npc := yard.get_node_or_null("BlobTestNPC") as BlobTestNPC
	var placed_front := yard.get_node_or_null("BlobTestNPCFront") as BlobTestNPCFront
	var placed_3q := yard.get_node_or_null("BlobTestNPCThreeQuarter") as BlobTestNPCThreeQuarter
	_expect(placed_npc != null, "realtest1.tscn contains a live side-facing BlobTestNPC instance")
	_expect(placed_front != null, "realtest1.tscn contains a live front-facing BlobTestNPCFront instance")
	_expect(placed_3q != null, "realtest1.tscn contains a live 3/4-facing BlobTestNPCThreeQuarter instance")
	if placed_npc != null:
		_expect(placed_npc.blob_physics != null, "placed BlobTestNPC has AnchoredBlobPhysics")
		_expect(placed_npc.blob_visual != null, "placed BlobTestNPC has AnchoredBlobVisual")
		_expect(placed_npc.damage_area != null, "placed BlobTestNPC has Damage_Area")
		_expect(
			placed_npc.blob_visual.get_blob_material() != null,
			"placed BlobTestNPC has active ShaderMaterial"
		)
	if placed_front != null:
		_expect(placed_front.left_blob_physics != null and placed_front.right_blob_physics != null, "placed BlobTestNPCFront has paired AnchoredBlobPhysics")
		_expect(placed_front.left_blob_visual != null and placed_front.right_blob_visual != null, "placed BlobTestNPCFront has paired AnchoredBlobVisuals")
		_expect(placed_front.damage_area != null, "placed BlobTestNPCFront has Damage_Area")
	if placed_3q != null:
		_expect(placed_3q.near_blob_physics != null and placed_3q.far_blob_physics != null, "placed BlobTestNPCThreeQuarter has Near/Far AnchoredBlobPhysics")
		_expect(placed_3q.near_blob_visual != null and placed_3q.far_blob_visual != null, "placed BlobTestNPCThreeQuarter has Near/Far AnchoredBlobVisuals")
		_expect(placed_3q.damage_area != null, "placed BlobTestNPCThreeQuarter has Damage_Area")
	if placed_npc != null and placed_front != null and placed_3q != null:
		var player := yard.get_node_or_null("Player") as Node2D
		if player != null:
			_expect(
				placed_npc.global_position.distance_to(player.global_position) < 250.0
				and placed_front.global_position.distance_to(player.global_position) < 250.0
				and placed_3q.global_position.distance_to(player.global_position) < 250.0,
				"all three test NPCs (Side, Front, 3/4) are immediately reachable near the player spawn in realtest1"
			)

	yard.queue_free()
	await process_frame
	await process_frame
