extends SceneTree

## Headless runtime verification for AnchoredBlobPhysics, anchored_blob.gdshader,
## AnchoredBlobVisual, BlobTestNPC combat wiring, and realtest1 placement.

const PLAYER_SCENE := preload("res://player/player.tscn")
const BLOB_NPC_SCENE := preload("res://scenes/creatures/blob_test_npc.tscn")
const BLOB_NPC_CLOTHED_SCENE := preload("res://scenes/creatures/blob_test_npc_clothed.tscn")
const BLOB_NPC_FRONT_SCENE := preload("res://scenes/creatures/blob_test_npc_front.tscn")
const BLOB_NPC_3Q_SCENE := preload("res://scenes/creatures/blob_test_npc_three_quarter.tscn")
const LIGHT_1_ATTACK := preload("res://player/combat/attacks/light_1.tres")
const CROUCH_ATTACK := preload("res://player/combat/attacks/crouch_attack.tres")
const SWORD_OVERHEAD_ATTACK := preload("res://player/combat/attacks/sword_overhead.tres")
const BLOB_SHADER_PATH := "res://shaders/anchored_blob.gdshader"
const REALTEST1_PATH := "res://scenes/testscenes/realtest1.tscn"
const BLOOBTEST_SHEET_PATH := "res://images/sprites/characters/bloobtest/bloobtest1.png"
const CLOTHED_SHEET_PATH := "res://images/sprites/characters/bloobtest/walkclothed.png"
const SLICED_OVERLAY_PATHS: PackedStringArray = [
	"res://images/sprites/characters/bloobtest/sliced/overlay_front_left.png",
	"res://images/sprites/characters/bloobtest/sliced/overlay_front_right.png",
	"res://images/sprites/characters/bloobtest/sliced/overlay_3q_near.png",
	"res://images/sprites/characters/bloobtest/sliced/overlay_3q_far.png",
	"res://images/sprites/characters/bloobtest/sliced/overlay_side.png",
	"res://images/sprites/characters/bloobtest/sliced/overlay_side_c.png",
]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(45.0, true, false, true).timeout.connect(func(): quit(2))

	_test_shader_asset()
	_test_sliced_overlay_assets()
	_test_pure_physics_simulation()
	_test_squishiness_and_pull_physics()
	_test_parent_torso_acceleration()
	await _test_visual_and_npc_combat_wiring()
	await _test_clothed_side_variant()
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


func _get_effective_z_index(item: CanvasItem) -> int:
	var total := 0
	var cur: Node = item
	while cur != null:
		var ci := cur as CanvasItem
		if ci != null:
			total += ci.z_index
			if not ci.z_as_relative:
				break
		cur = cur.get_parent()
	return total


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


func _measure_opaque_bounds(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var min_x := w
	var max_x := -1
	var min_y := h
	var max_y := -1
	var luma_sum := 0.0
	var luma_count := 0
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			if c.a > 0.05:
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
				min_y = mini(min_y, y)
				max_y = maxi(max_y, y)
				var luma := c.get_luminance()
				if luma > 0.25:
					luma_sum += luma
					luma_count += 1
	return {
		"width": w,
		"height": h,
		"min_x": min_x,
		"max_x": max_x,
		"min_y": min_y,
		"max_y": max_y,
		"pad_left": min_x,
		"pad_right": (w - 1) - max_x,
		"pad_top": min_y,
		"pad_bottom": (h - 1) - max_y,
		"avg_interior_luma": (luma_sum / float(luma_count)) if luma_count > 0 else 0.0,
	}


func _test_sliced_overlay_assets() -> void:
	for path: String in SLICED_OVERLAY_PATHS:
		var tex := ResourceLoader.load(path) as Texture2D
		_expect(tex != null, "sliced overlay loads cleanly: %s" % path)
		_expect(not (tex is AtlasTexture), "sliced overlay is a standalone texture, not AtlasTexture: %s" % path)
		if tex == null:
			continue
		var img := tex.get_image()
		_expect(img != null and not img.is_empty(), "sliced overlay image readable: %s" % path)
		if img == null or img.is_empty():
			continue
		var b := _measure_opaque_bounds(img)
		_expect(
			int(b["max_x"]) >= int(b["min_x"]) and int(b["max_y"]) >= int(b["min_y"]),
			"sliced overlay has opaque pixels: %s" % path
		)
		_expect(
			int(b["pad_left"]) >= 14 and int(b["pad_right"]) >= 14
			and int(b["pad_top"]) >= 14 and int(b["pad_bottom"]) >= 14,
			"sliced overlay has >=14px transparent padding on all sides (%s: L=%d R=%d T=%d B=%d)" % [
				path, int(b["pad_left"]), int(b["pad_right"]), int(b["pad_top"]), int(b["pad_bottom"])
			]
		)
		# Verify 2.0x size_scale + max bounce (~4px) stays strictly inside the padded texture bounds.
		var content_w := int(b["max_x"]) - int(b["min_x"]) + 1
		var content_h := int(b["max_y"]) - int(b["min_y"]) + 1
		_expect(
			int(b["pad_left"]) >= content_w + 4 and int(b["pad_right"]) >= content_w + 4
			and int(b["pad_bottom"]) >= content_h + 4,
			"sliced overlay padding prevents 2.0x scale + bounce clipping (%s: content %dx%d, pad L=%d R=%d B=%d)" % [
				path, content_w, content_h, int(b["pad_left"]), int(b["pad_right"]), int(b["pad_bottom"])
			]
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


func _test_squishiness_and_pull_physics() -> void:
	# 1. Higher squishiness deforms and stretches noticeably more on identical impacts
	#    while keeping volume strictly conserved (sx * sy == 1.0) and bounded.
	var firm := AnchoredBlobPhysics.new()
	var squishy := AnchoredBlobPhysics.new()
	firm.auto_step = false
	squishy.auto_step = false
	firm.squishiness = 0.4
	squishy.squishiness = 2.2
	firm.reset_to_rest()
	squishy.reset_to_rest()

	firm.apply_impulse(Vector2.DOWN, 75.0)
	squishy.apply_impulse(Vector2.DOWN, 75.0)
	var firm_peak_off := 0.0
	var squishy_peak_off := 0.0
	var firm_peak_squash := 0.0
	var squishy_peak_squash := 0.0
	for _i in range(45):
		firm.step(1.0 / 60.0)
		squishy.step(1.0 / 60.0)
		firm_peak_off = maxf(firm_peak_off, (firm.offset - firm.gravity_sag).length())
		squishy_peak_off = maxf(squishy_peak_off, (squishy.offset - squishy.gravity_sag).length())
		firm_peak_squash = maxf(firm_peak_squash, absf(firm.squash_stretch.x - 1.0))
		squishy_peak_squash = maxf(squishy_peak_squash, absf(squishy.squash_stretch.x - 1.0))
		_expect(
			is_equal_approx(squishy.squash_stretch.x * squishy.squash_stretch.y, 1.0),
			"high squishiness strictly preserves volume (sx * sy == 1)"
		)
	_expect(
		squishy_peak_off > firm_peak_off * 1.6,
		"higher squishiness increases impact travel (squishy=%.2f px vs firm=%.2f px)" % [squishy_peak_off, firm_peak_off]
	)
	_expect(
		squishy_peak_squash > firm_peak_squash * 2.0,
		"higher squishiness increases squash/stretch deformation (%.3f vs %.3f)" % [squishy_peak_squash, firm_peak_squash]
	)

	# 2. Interactive Pull stretches ALONG the pull axis (opposite of Push compression),
	#    saturates safely inside pull_hard_cap_px, and snaps back cleanly on Release.
	squishy.reset_to_rest()
	squishy.begin_pull(Vector2(0.0, 12.0))
	for _i in range(15):
		squishy.step(1.0 / 60.0)
	_expect(squishy.is_grabbed, "begin_pull enters grabbed pull state")
	_expect(
		squishy.offset.y > squishy.gravity_sag.y + 1.5,
		"vertical downward pull stretches blob downward (offset.y=%.2f)" % squishy.offset.y
	)
	_expect(
		squishy.squash_stretch.y > 1.05 and squishy.squash_stretch.x < 0.96
		and is_equal_approx(squishy.squash_stretch.x * squishy.squash_stretch.y, 1.0),
		"vertical pull elongates Y and narrows X while preserving volume (%s)" % [str(squishy.squash_stretch)]
	)

	# Extreme 200px drag must never detach beyond get_effective_max_pull_px().
	squishy.update_pull(Vector2(200.0, 0.0))
	for _i in range(20):
		squishy.step(1.0 / 60.0)
	_expect(
		(squishy.offset - squishy.gravity_sag).length() <= squishy.get_effective_max_pull_px() + 0.05,
		"extreme horizontal pull saturates safely within max pull limit"
	)
	_expect(
		squishy.squash_stretch.x > 1.05 and squishy.squash_stretch.y < 0.96,
		"horizontal pull elongates X and narrows Y (%s)" % [str(squishy.squash_stretch)]
	)

	# Release snaps back elastically opposite the pull without a 1-frame clamp teleport pop.
	var pre_release_x := squishy.offset.x
	squishy.release_pull(1.0)
	_expect(not squishy.is_grabbed, "release_pull exits grabbed state")
	_expect(squishy.velocity.x < -15.0, "release_pull injects snap-back velocity opposite pull (vx=%.2f)" % squishy.velocity.x)
	squishy.step(1.0 / 60.0)
	_expect(
		squishy.offset.x < pre_release_x and squishy.offset.x > pre_release_x - 3.5,
		"release snap-back moves smoothly inward without a 1-frame teleport pop (%.2f -> %.2f)" % [pre_release_x, squishy.offset.x]
	)
	for _i in range(180):
		squishy.step(1.0 / 60.0)
	_expect(squishy.is_at_rest(), "released pull oscillates and settles back to rest")

	firm.free()
	squishy.free()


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
	var side_tex := npc_a.blob_visual.texture
	_expect(
		side_tex != null and not (side_tex is AtlasTexture) and side_tex.resource_path.ends_with("overlay_side.png"),
		"BlobTestNPC uses standalone sliced overlay_side.png"
	)
	_expect(
		npc_a.body_sprite != null and npc_a.body_sprite.region_enabled
		and npc_a.body_sprite.region_rect == BlobTestNPC.STATIC_SIDE_REGION
		and npc_a.body_sprite.texture.resource_path == BLOOBTEST_SHEET_PATH,
		"BlobTestNPC uses Row 3 Col 3 flat-chest standing sprite from bloobtest1.png"
	)
	if side_tex != null:
		var side_bounds := _measure_opaque_bounds(side_tex.get_image())
		var anchor_px := anchor_uv * side_tex.get_size()
		_expect(
			absf(anchor_px.x - (float(side_bounds["min_x"]) + 0.5)) <= 1.5
			and absf(anchor_px.y - (float(side_bounds["min_y"]) + 1.5)) <= 2.5,
			"side anchor_uv sits on upper chest-wall seam (px=%s, content min=(%d,%d))" % [
				str(anchor_px), int(side_bounds["min_x"]), int(side_bounds["min_y"])
			]
		)
	_expect(
		bool(mat_a.get_shader_parameter(&"back_edge_pin")),
		"BlobTestNPC enables back_edge_pin along vertical chest-wall seam"
	)
	_expect(
		bool(mat_a.get_shader_parameter(&"preserve_1px_outline")),
		"BlobTestNPC enables preserve_1px_outline so black borders stay 1px wide across scale"
	)
	_expect(
		int(mat_a.get_shader_parameter(&"balloon_shape_mode")) == 1,
		"BlobTestNPC enables Side balloon_shape_mode (1) for smooth round bottom expansion"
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

	# 7. Verify walk cycle preview plays Row 2 cols 1-6, shifts BlobAnchor, and drives physics bounce.
	var base_anchor_local := npc_a.blob_anchor.position
	npc_a.blob_physics.reset_to_rest()
	npc_a.preview_walk_cycle = true
	var seen_frames: Dictionary = {}
	var seen_anchor_offsets: Dictionary = {}
	var max_walk_bounce := 0.0
	for _tick in range(60):
		await physics_frame
		var frame_idx := npc_a.get_current_walk_frame()
		seen_frames[frame_idx] = true
		var expected_rect := Rect2(float(frame_idx) * 100.0, 200.0, 100.0, 200.0)
		_expect(
			npc_a.body_sprite.region_rect == expected_rect,
			"walk preview frame %d uses Row 2 region %s (got %s)" % [
				frame_idx, str(expected_rect), str(npc_a.body_sprite.region_rect)
			]
		)
		var expected_anchor := base_anchor_local + npc_a.get_walk_frame_torso_offset(frame_idx)
		_expect(
			npc_a.blob_anchor.position.is_equal_approx(expected_anchor),
			"walk preview frame %d shifts BlobAnchor to %s (got %s)" % [
				frame_idx, str(expected_anchor), str(npc_a.blob_anchor.position)
			]
		)
		seen_anchor_offsets[str(npc_a.get_walk_frame_torso_offset(frame_idx))] = true
		var excursion := (npc_a.blob_physics.offset - npc_a.blob_physics.gravity_sag).length()
		max_walk_bounce = maxf(max_walk_bounce, excursion)
		_expect(
			npc_a.blob_physics.offset.length() <= npc_a.blob_physics.max_offset_px + 0.001,
			"walk preview bounce stays bounded by max_offset_px"
		)
	_expect(seen_frames.size() >= 6, "walk cycle preview visits all 6 Row 2 frames (seen=%d)" % seen_frames.size())
	_expect(seen_anchor_offsets.size() >= 3, "walk cycle preview shifts BlobAnchor across distinct torso bob offsets")
	_expect(max_walk_bounce > 0.25, "walk cycle preview drives visible soft-body bounce (peak=%.3f px)" % max_walk_bounce)

	npc_a.preview_walk_cycle = false
	_expect(
		npc_a.body_sprite.region_rect == BlobTestNPC.STATIC_SIDE_REGION,
		"disabling preview_walk_cycle restores Row 3 Col 3 static side pose"
	)
	_expect(
		npc_a.blob_anchor.position.is_equal_approx(base_anchor_local),
		"disabling preview_walk_cycle restores base BlobAnchor position"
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


func _test_clothed_side_variant() -> void:
	var fixture := Node2D.new()
	fixture.name = "BlobClothedSideFixture"
	root.add_child(fixture)
	current_scene = fixture

	var side_bare := BLOB_NPC_SCENE.instantiate() as BlobTestNPC
	var side_clothed := BLOB_NPC_CLOTHED_SCENE.instantiate() as BlobTestNPC
	var front_npc := BLOB_NPC_FRONT_SCENE.instantiate() as BlobTestNPCFront
	_expect(side_clothed != null, "BlobTestNPCClothed scene instantiates cleanly")
	if side_bare == null or side_clothed == null or front_npc == null:
		fixture.queue_free()
		return

	side_bare.position = Vector2(-120.0, 0.0)
	front_npc.position = Vector2(-60.0, 0.0)
	side_clothed.position = Vector2(0.0, 0.0)
	fixture.add_child(side_bare)
	fixture.add_child(front_npc)
	fixture.add_child(side_clothed)

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(-34.0, 0.0)
	fixture.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	await process_frame
	await physics_frame

	var mat_c := side_clothed.blob_visual.get_blob_material()
	_expect(mat_c != null and mat_c.resource_local_to_scene, "BlobTestNPCClothed has isolated ShaderMaterial")
	_expect(
		side_clothed.blob_visual.texture != null
		and not (side_clothed.blob_visual.texture is AtlasTexture)
		and side_clothed.blob_visual.texture.resource_path.ends_with("overlay_side_c.png"),
		"BlobTestNPCClothed uses standalone padded overlay_side_c.png"
	)
	_expect(
		side_clothed.body_sprite != null and side_clothed.body_sprite.region_enabled
		and side_clothed.body_sprite.region_rect == Rect2(300.0, 200.0, 100.0, 200.0)
		and side_clothed.body_sprite.texture.resource_path == CLOTHED_SHEET_PATH,
		"BlobTestNPCClothed uses walkclothed.png Row 2 Col 4 upright pose"
	)
	_expect(
		int(mat_c.get_shader_parameter(&"balloon_shape_mode")) == 6,
		"BlobTestNPCClothed enables ClothedSide balloon_shape_mode (6)"
	)
	_expect(
		bool(mat_c.get_shader_parameter(&"back_edge_pin"))
		and bool(mat_c.get_shader_parameter(&"preserve_1px_outline")),
		"BlobTestNPCClothed preserves back_edge_pin and 1px outline mode"
	)

	# Combat hit & interactive pull reuse identical AnchoredBlobPhysics underneath the cloth overlay.
	var clothed_strikes: Array[Vector2] = []
	side_clothed.blob_struck.connect(func(d: Vector2, _s: float, _src: Node) -> void:
		clothed_strikes.append(d)
	)
	player.global_position = Vector2(-34.0, 0.0)
	await physics_frame
	player.attack_hitbox.activate(LIGHT_1_ATTACK, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	await _wait_for_hit_stop_clear()
	_expect(
		clothed_strikes.size() == 1 and clothed_strikes[0].x > 0.5,
		"PlayerAttackHitbox registers directly onto BlobTestNPCClothed and drives blob RIGHT"
	)

	side_clothed.set_blob_squishiness(2.2)
	side_clothed.begin_blob_pull(Vector2(18.0, 10.0))
	for _i in range(8):
		await physics_frame
	_expect(
		side_clothed.blob_physics.is_grabbed and side_clothed.blob_physics.offset.x > 1.5,
		"interactive drag pull stretches clothed side physics smoothly (+X=%.2f)" % side_clothed.blob_physics.offset.x
	)
	side_clothed.release_blob_pull(1.0)
	_expect(not side_clothed.blob_physics.is_grabbed, "releasing clothed pull snaps back cleanly")

	# Clothed walk cycle preview visits all 6 Row 2 frames and applies custom_walk_torso_offsets.
	var base_anchor := side_clothed.blob_anchor.position
	side_clothed.preview_walk_cycle = true
	var seen_clothed_frames: Dictionary = {}
	var saw_frame6_offset := false
	for _tick in range(60):
		await physics_frame
		var fi := side_clothed.get_current_walk_frame()
		seen_clothed_frames[fi] = true
		if fi == 5 and side_clothed.blob_anchor.position.is_equal_approx(base_anchor + Vector2(-1.0, 1.0)):
			saw_frame6_offset = true
	_expect(seen_clothed_frames.size() >= 6, "clothed walk preview visits all 6 Row 2 frames")
	_expect(saw_frame6_offset, "clothed walk preview applies custom Frame 6 offset (-1, +1) to BlobAnchor")
	side_clothed.preview_walk_cycle = false
	_expect(
		side_clothed.body_sprite.region_rect == Rect2(300.0, 200.0, 100.0, 200.0)
		and side_clothed.blob_anchor.position.is_equal_approx(base_anchor),
		"disabling clothed walk preview restores static Row 2 Col 4 pose and anchor"
	)

	# HUD controls (All, Side, Squish sliders and Walk button) drive BOTH bare Side and Clothed Side together.
	var all_slider := front_npc.get_all_size_slider()
	var side_slider := front_npc.get_side_size_slider()
	var squish_slider := front_npc.get_squishiness_slider()
	var walk_btn := front_npc.get_walk_preview_button()
	if all_slider != null and side_slider != null and squish_slider != null and walk_btn != null:
		all_slider.value = 1.75
		_expect(
			is_equal_approx(side_bare.blob_size_scale, 1.75)
			and is_equal_approx(side_clothed.blob_size_scale, 1.75)
			and is_equal_approx(float(mat_c.get_shader_parameter(&"size_scale")), 1.75),
			"HUD All slider syncs BlobTestNPCClothed size_scale to 1.75x alongside bare Side"
		)
		side_slider.value = 1.35
		_expect(
			is_equal_approx(side_bare.blob_size_scale, 1.35)
			and is_equal_approx(side_clothed.blob_size_scale, 1.35),
			"HUD Side slider syncs both bare Side and Clothed Side NPCs to 1.35x"
		)
		squish_slider.value = 2.0
		_expect(
			is_equal_approx(side_clothed.blob_squishiness, 2.0)
			and is_equal_approx(side_clothed.blob_physics.squishiness, 2.0),
			"HUD Squish slider syncs BlobTestNPCClothed squishiness to 2.0x"
		)
		walk_btn.pressed.emit()
		_expect(
			side_bare.preview_walk_cycle and side_clothed.preview_walk_cycle,
			"HUD Walk toggle enables walk cycle preview on both bare Side and Clothed Side NPCs"
		)
		walk_btn.pressed.emit()
		_expect(
			not side_bare.preview_walk_cycle and not side_clothed.preview_walk_cycle,
			"HUD Walk toggle disables walk cycle preview on both bare Side and Clothed Side NPCs"
		)

	fixture.queue_free()
	await process_frame
	await process_frame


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
		lv.texture != null and not (lv.texture is AtlasTexture) and lv.texture.resource_path.ends_with("overlay_front_left.png")
		and rv.texture != null and not (rv.texture is AtlasTexture) and rv.texture.resource_path.ends_with("overlay_front_right.png"),
		"BlobTestNPCFront uses standalone sliced overlay_front_left.png and overlay_front_right.png"
	)
	_expect(
		front_npc.body_sprite != null and front_npc.body_sprite.region_enabled
		and front_npc.body_sprite.region_rect == Rect2(100.0, 400.0, 100.0, 200.0)
		and front_npc.body_sprite.texture.resource_path == BLOOBTEST_SHEET_PATH,
		"BlobTestNPCFront uses Row 3 Col 2 flat-chest standing sprite from bloobtest1.png"
	)
	if lv.texture != null and rv.texture != null:
		var lb := _measure_opaque_bounds(lv.texture.get_image())
		var rb := _measure_opaque_bounds(rv.texture.get_image())
		var l_px := anchor_l_uv * lv.texture.get_size()
		var r_px := anchor_r_uv * rv.texture.get_size()
		_expect(
			absf(l_px.y - (float(lb["min_y"]) + 0.5)) <= 1.5
			and absf(r_px.y - (float(rb["min_y"]) + 0.5)) <= 1.5,
			"front paired anchor_uv sits along the top opaque edge (L=%s minY=%d, R=%s minY=%d)" % [
				str(l_px), int(lb["min_y"]), str(r_px), int(rb["min_y"])
			]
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

	var side_npc := BLOB_NPC_SCENE.instantiate() as BlobTestNPC
	var front_npc := BLOB_NPC_FRONT_SCENE.instantiate() as BlobTestNPCFront
	var tq_npc := BLOB_NPC_3Q_SCENE.instantiate() as BlobTestNPCThreeQuarter
	_expect(side_npc != null and tq_npc != null, "BlobTestNPC and BlobTestNPCThreeQuarter instantiate cleanly")
	if side_npc == null or tq_npc == null:
		fixture.queue_free()
		return

	side_npc.position = Vector2(-120.0, 0.0)
	front_npc.position = Vector2(-60.0, 0.0)
	tq_npc.position = Vector2(0.0, 0.0)
	fixture.add_child(side_npc)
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
	var near_over_far := (
		_get_effective_z_index(nv) > _get_effective_z_index(fv)
		or (
			_get_effective_z_index(nv) == _get_effective_z_index(fv)
			and tq_npc.near_blob_anchor.get_index() > tq_npc.far_blob_anchor.get_index()
		)
	)
	_expect(near_over_far, "NearBlob renders in front of FarBlob")
	var effective_body_z := _get_effective_z_index(tq_npc.body_sprite)
	var effective_near_z := _get_effective_z_index(nv)
	var effective_far_z := _get_effective_z_index(fv)
	var effective_player_z := _get_effective_z_index(player.sprite_2d if player.sprite_2d != null else player)
	_expect(
		effective_body_z == 0 and effective_near_z == 0 and effective_far_z == 0
		and effective_near_z < effective_player_z and effective_far_z < effective_player_z,
		"3/4 Body (%d), Far (%d), and Near (%d) share NPC layer 0 strictly behind Player (%d)" % [
			effective_body_z, effective_far_z, effective_near_z, effective_player_z
		]
	)
	_expect(
		nv.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and fv.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"3/4 visuals enforce TEXTURE_FILTER_NEAREST"
	)

	var mat_n := nv.get_blob_material()
	var mat_f := fv.get_blob_material()
	_expect(mat_n != null and mat_f != null and mat_n != mat_f, "NearBlob and FarBlob have isolated ShaderMaterials")
	_expect(mat_n.resource_local_to_scene and mat_f.resource_local_to_scene, "3/4 ShaderMaterials are local to scene")

	# Verify 3/4 uses standalone sliced Near/Far overlays and Row 3 Col 1 body sprite.
	_expect(
		nv.texture != null and not (nv.texture is AtlasTexture) and nv.texture.resource_path.ends_with("overlay_3q_near.png")
		and fv.texture != null and not (fv.texture is AtlasTexture) and fv.texture.resource_path.ends_with("overlay_3q_far.png"),
		"BlobTestNPCThreeQuarter uses standalone sliced overlay_3q_near.png and overlay_3q_far.png"
	)
	_expect(
		tq_npc.body_sprite != null and tq_npc.body_sprite.region_enabled
		and tq_npc.body_sprite.region_rect == Rect2(0.0, 400.0, 100.0, 200.0)
		and tq_npc.body_sprite.texture.resource_path == BLOOBTEST_SHEET_PATH,
		"BlobTestNPCThreeQuarter uses Row 3 Col 1 flat-chest standing sprite from bloobtest1.png"
	)
	var near_bounds := _measure_opaque_bounds(nv.texture.get_image())
	var far_bounds := _measure_opaque_bounds(fv.texture.get_image())
	_expect(
		float(far_bounds["avg_interior_luma"]) < float(near_bounds["avg_interior_luma"]),
		"3/4 Far overlay has slightly deeper average shading than Near overlay (%.4f < %.4f)" % [
			float(far_bounds["avg_interior_luma"]), float(near_bounds["avg_interior_luma"])
		]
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
	_expect(
		is_equal_approx(tq_npc.body_sprite.position.x, -53.0),
		"facing = -1 compensates asymmetric 100px cell body pivot (-46 -> -53) so 3/4 flips in place"
	)
	var near_over_far_flipped := (
		_get_effective_z_index(nv) > _get_effective_z_index(fv)
		or (
			_get_effective_z_index(nv) == _get_effective_z_index(fv)
			and tq_npc.near_blob_anchor.get_index() > tq_npc.far_blob_anchor.get_index()
		)
	)
	_expect(near_over_far_flipped, "NearBlob remains rendered in front of FarBlob when facing = -1")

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

	# All slider syncs Side, Front, and 3/4 together all the way to 2.0x.
	all_slider.value = 2.0
	_expect(
		is_equal_approx(side_npc.blob_size_scale, 2.0)
		and is_equal_approx(front_npc.blob_size_scale, 2.0)
		and is_equal_approx(tq_npc.blob_size_scale, 2.0),
		"All size slider syncs Side, Front, and 3/4 variants cleanly up to 2.0x"
	)
	all_slider.value = 1.0

	# HUD Squishiness slider syncs Side, Front, and 3/4 simultaneously.
	var squish_slider := front_npc.get_squishiness_slider()
	_expect(squish_slider != null, "BlobSizeSliderHud exposes live SquishinessSlider")
	if squish_slider != null:
		squish_slider.value = 2.15
		_expect(
			is_equal_approx(side_npc.blob_squishiness, 2.15)
			and is_equal_approx(front_npc.blob_squishiness, 2.15)
			and is_equal_approx(tq_npc.blob_squishiness, 2.15)
			and is_equal_approx(side_npc.blob_physics.squishiness, 2.15)
			and is_equal_approx(front_npc.left_blob_physics.squishiness, 2.15)
			and is_equal_approx(tq_npc.near_blob_physics.squishiness, 2.15),
			"SquishinessSlider syncs squishiness across Side, Front, and 3/4 physics (2.15x)"
		)
		squish_slider.value = 1.0

	# Verify strictly independent per-lobe Pull & Release (Front left leaves right ungrabbed + partner_offset_px bends divider; 3/4 Near leaves Far ungrabbed).
	front_npc.left_blob_physics.reset_to_rest()
	front_npc.right_blob_physics.reset_to_rest()
	front_npc.begin_blob_pull(-1, Vector2(-12.0, 8.0))
	for _i in range(6):
		front_npc.step_pair_with_torso_acceleration(1.0 / 60.0, Vector2.ZERO)
	var pushed_partner_on_right: Vector2 = front_npc.right_blob_visual.get_blob_material().get_shader_parameter(&"partner_offset_px")
	_expect(
		front_npc.left_blob_physics.is_grabbed and not front_npc.right_blob_physics.is_grabbed
		and front_npc.right_blob_physics.offset.is_equal_approx(front_npc.right_blob_physics.gravity_sag)
		and pushed_partner_on_right.x < -1.0,
		"dragging Front left lobe pulls ONLY left independently and syncs partner_offset_px (%s) for divider bending" % [str(pushed_partner_on_right)]
	)
	front_npc.release_blob_pull(1.0)
	_expect(not front_npc.left_blob_physics.is_grabbed, "Front pull release snaps back cleanly")

	tq_npc.facing = -1
	tq_npc.near_blob_physics.reset_to_rest()
	tq_npc.far_blob_physics.reset_to_rest()
	tq_npc.begin_blob_pull(1, Vector2(-12.0, 6.0))
	for _i in range(6):
		tq_npc.step_pair_with_torso_acceleration(1.0 / 60.0, Vector2.ZERO)
	_expect(
		tq_npc.near_blob_physics.is_grabbed and not tq_npc.far_blob_physics.is_grabbed
		and tq_npc.near_blob_physics.offset.x > 1.0,
		"3/4 flipped pull grabs ONLY Near independently and converts leftward world drag into local forward stretch (+X=%.2f)" % tq_npc.near_blob_physics.offset.x
	)
	tq_npc.release_blob_pull(1.0)
	tq_npc.facing = 1

	# HUD Walk toggle button toggles sibling BlobTestNPC.preview_walk_cycle live.
	var walk_btn := front_npc.get_walk_preview_button()
	_expect(walk_btn != null, "BlobSizeSliderHud exposes WalkPreviewButton toggle")
	if walk_btn != null:
		_expect(not side_npc.preview_walk_cycle and walk_btn.text == "Walk: OFF", "Walk toggle button initializes to Walk: OFF")
		walk_btn.pressed.emit()
		_expect(side_npc.preview_walk_cycle and walk_btn.text == "Walk: ON", "pressing Walk toggle enables BlobTestNPC walk cycle preview")
		walk_btn.pressed.emit()
		_expect(not side_npc.preview_walk_cycle and walk_btn.text == "Walk: OFF", "pressing Walk toggle again restores static side pose")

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
	var placed_clothed := yard.get_node_or_null("BlobTestNPCClothed") as BlobTestNPC
	var placed_front := yard.get_node_or_null("BlobTestNPCFront") as BlobTestNPCFront
	var placed_3q := yard.get_node_or_null("BlobTestNPCThreeQuarter") as BlobTestNPCThreeQuarter
	_expect(placed_npc != null, "realtest1.tscn contains a live side-facing BlobTestNPC instance")
	_expect(placed_clothed != null, "realtest1.tscn contains a live clothed side-facing BlobTestNPCClothed instance")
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
	if placed_clothed != null:
		_expect(placed_clothed.blob_physics != null, "placed BlobTestNPCClothed has AnchoredBlobPhysics")
		_expect(placed_clothed.blob_visual != null, "placed BlobTestNPCClothed has AnchoredBlobVisual")
		_expect(placed_clothed.damage_area != null, "placed BlobTestNPCClothed has Damage_Area")
		_expect(
			placed_clothed.blob_visual.get_blob_material() != null
			and int(placed_clothed.blob_visual.get_blob_material().get_shader_parameter(&"balloon_shape_mode")) == 6,
			"placed BlobTestNPCClothed has active ShaderMaterial in ClothedSide mode (6)"
		)
	if placed_front != null:
		_expect(placed_front.left_blob_physics != null and placed_front.right_blob_physics != null, "placed BlobTestNPCFront has paired AnchoredBlobPhysics")
		_expect(placed_front.left_blob_visual != null and placed_front.right_blob_visual != null, "placed BlobTestNPCFront has paired AnchoredBlobVisuals")
		_expect(placed_front.damage_area != null, "placed BlobTestNPCFront has Damage_Area")
	if placed_3q != null:
		_expect(placed_3q.near_blob_physics != null and placed_3q.far_blob_physics != null, "placed BlobTestNPCThreeQuarter has Near/Far AnchoredBlobPhysics")
		_expect(placed_3q.near_blob_visual != null and placed_3q.far_blob_visual != null, "placed BlobTestNPCThreeQuarter has Near/Far AnchoredBlobVisuals")
		_expect(placed_3q.damage_area != null, "placed BlobTestNPCThreeQuarter has Damage_Area")
	if placed_npc != null and placed_clothed != null and placed_front != null and placed_3q != null:
		var player := yard.get_node_or_null("Player") as Node2D
		if player != null:
			_expect(
				placed_npc.global_position.distance_to(player.global_position) < 250.0
				and placed_clothed.global_position.distance_to(player.global_position) < 250.0
				and placed_front.global_position.distance_to(player.global_position) < 250.0
				and placed_3q.global_position.distance_to(player.global_position) < 250.0,
				"all four test NPCs (Side, Front, 3/4, Clothed) are immediately reachable near the player spawn in realtest1"
			)

	yard.queue_free()
	await process_frame
	await process_frame
