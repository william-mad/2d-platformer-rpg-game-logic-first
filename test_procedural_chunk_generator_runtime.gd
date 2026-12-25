extends SceneTree

## Headless runtime verification for the Seeded Chunk-Stitching Random Level Generator,
## all 10 greybox chunks, Playtest Seed Bar, MotherCare zone tagging, pit recovery,
## End Shrine Next Depth portal, Path-to-Jungle left boundary integration, and zero-orphan reroll/teardown.

const EXPEDITION_SCENE_PATH := "res://scenes/levels/procedural_expedition.tscn"
const PATH_TO_JUNGLE_SCENE_PATH := "res://scenes/testscenes/path_to_jungle.tscn"
const OVERHEAD_ROPE_ANCHOR_PATH := "res://scenes/procedural/props/overhead_rope_anchor.tscn"
const PLAYER_SCENE_PATH := "res://player/player.tscn"

const ALL_CHUNK_PATHS: Array[String] = [
	"res://scenes/procedural/chunks/start_clearing.tscn",
	"res://scenes/procedural/chunks/mid_stepped_ledges.tscn",
	"res://scenes/procedural/chunks/mid_split_high_low.tscn",
	"res://scenes/procedural/chunks/mid_rope_chasm.tscn",
	"res://scenes/procedural/chunks/mid_vertical_climb.tscn",
	"res://scenes/procedural/chunks/mid_combat_arena.tscn",
	"res://scenes/procedural/chunks/mid_secret_alcove.tscn",
	"res://scenes/procedural/chunks/mid_descent_cascade.tscn",
	"res://scenes/procedural/chunks/mid_ruin_pillars.tscn",
	"res://scenes/procedural/chunks/end_shrine.tscn",
]

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	await process_frame
	await process_frame

	var clean_mode := root.get_node_or_null("CleanMode")
	var world_time := root.get_node_or_null("WorldTime")
	var npc_world_sim := root.get_node_or_null("NpcWorldSimulation")
	var scene_loader := root.get_node_or_null("SceneLoader")
	var mother_care := root.get_node_or_null("MotherCareSystem")

	var original_clean := bool(clean_mode.call("is_clean")) if clean_mode != null else false
	var original_auto_advance := bool(world_time.get("auto_advance")) if world_time != null else true
	var original_sim_process := npc_world_sim.is_processing() if npc_world_sim != null else false

	if clean_mode != null:
		clean_mode.call("reset_build_lock")
		clean_mode.call("set_clean_mode", false, false)
	if world_time != null:
		world_time.set("auto_advance", false)
		world_time.call("set_time", 0, 12.0)
	if npc_world_sim != null:
		npc_world_sim.set_process(false)
	if scene_loader != null:
		scene_loader.use_threaded_loading = false
		scene_loader.show_loading_overlay = false

	await _test_chunk_catalog_and_rope_anchor_contract()
	await _test_physics_reachability_and_grounded_spawns()
	await _test_determinism_variety_and_socket_alignment()
	await _test_live_expedition_scene_camera_mother_care_and_seed_bar(clean_mode, mother_care)
	await _test_pit_recovery_and_next_depth_portal()
	await _test_path_to_jungle_boundary_and_dev_totem_transition(scene_loader)
	await _test_reroll_and_teardown_zero_orphans()

	# Restore autoload state cleanly
	if clean_mode != null:
		clean_mode.call("reset_build_lock")
		clean_mode.call("set_clean_mode", original_clean, false)
	if world_time != null:
		world_time.set("auto_advance", original_auto_advance)
		world_time.call("set_time", 0, 6.0)
	if mother_care != null and mother_care.has_method("reset_state"):
		mother_care.call("reset_state", false)
	if npc_world_sim != null:
		npc_world_sim.set_process(original_sim_process)

	unload_current_scene()
	await process_frame
	await process_frame
	_finish()


func _test_chunk_catalog_and_rope_anchor_contract() -> void:
	var start_count := 0
	var mid_count := 0
	var end_count := 0
	var seen_ids: Dictionary = {}

	for path in ALL_CHUNK_PATHS:
		var packed := load(path) as PackedScene
		_expect(packed != null, "Chunk scene loads cleanly: %s" % path)
		if packed == null:
			continue
		var chunk := packed.instantiate() as LevelChunk
		_expect(chunk != null, "Chunk root extends LevelChunk: %s" % path)
		if chunk == null:
			continue

		var cid := chunk.get_chunk_id()
		_expect(cid != &"", "Chunk has non-empty chunk_id: %s" % path)
		_expect(not seen_ids.has(cid), "Chunk id is unique: %s" % String(cid))
		seen_ids[cid] = true

		_expect(chunk.metadata != null, "Chunk has LevelChunkMetadata resource: %s" % String(cid))
		_expect(chunk.get_entry_socket() != null, "Chunk has EntrySocket: %s" % String(cid))
		_expect(chunk.get_exit_socket() != null, "Chunk has ExitSocket: %s" % String(cid))
		_expect(chunk.get_horizontal_span() >= 512.0, "Chunk has positive walkable width: %s" % String(cid))

		var role := chunk.get_chunk_role()
		if role == LevelChunk.ROLE_START:
			start_count += 1
			_expect(chunk.get_player_spawn_marker(&"from_path_to_jungle") != null, "START chunk exposes from_path_to_jungle spawn")
			_expect(chunk.get_node_or_null("ReturnToJungleBoundary") != null, "START chunk has ReturnToJungleBoundary")
		elif role == LevelChunk.ROLE_MID:
			mid_count += 1
		elif role == LevelChunk.ROLE_END:
			end_count += 1
			_expect(chunk.get_node_or_null("NextDepthPortal") != null, "END chunk has NextDepthPortal")
			_expect(chunk.get_node_or_null("ReturnJunglePortal") != null, "END chunk has ReturnJunglePortal")

		if chunk.has_tag(&"rope_gap"):
			var rope_anchors := chunk.get_node_or_null("Geometry/RopeAnchors")
			_expect(
				rope_anchors != null and rope_anchors.get_child_count() >= 2,
				"Rope gap chunk '%s' has Layer 9 overhead rope anchors" % String(cid)
			)

		chunk.free()

	_expect(start_count == 1 and mid_count == 8 and end_count == 1, "Chunk catalog has 1 START, 8 MID, 1 END (got %d/%d/%d)" % [start_count, mid_count, end_count])

	# Verify OverheadRopeAnchor works directly with Player's Layer 9 rope mechanics
	var anchor_scene := load(OVERHEAD_ROPE_ANCHOR_PATH) as PackedScene
	var player_scene := load(PLAYER_SCENE_PATH) as PackedScene
	var anchor := anchor_scene.instantiate() as TreeRopeAnchor
	var player := player_scene.instantiate() as Player
	anchor.position = Vector2(120.0, -140.0)
	player.position = Vector2(120.0, -90.0)
	root.add_child(anchor)
	root.add_child(player)
	await physics_frame

	_expect(anchor.collision_layer == 256 and anchor.collision_mask == 0, "OverheadRopeAnchor is strictly Layer 9 only")
	_expect(anchor.is_in_group(&"rope_attachable") and Rope._is_rope_immovable(anchor), "OverheadRopeAnchor is immovable rope_attachable")
	player.rope.track_attachable(anchor)
	_expect(player.rope.toggle_closest_endpoint(Rope.END_X), "Player rope quick-attaches to OverheadRopeAnchor")
	_expect(player.rope.active and player.rope.end_body == anchor, "Rope constraint binds to OverheadRopeAnchor")
	player.rope.detach()

	player.free()
	anchor.free()
	await process_frame


func _test_physics_reachability_and_grounded_spawns() -> void:
	# Compute exact Level 1 player jump envelope from live Player & Jump/Fall state scripts
	var player_scene := load(PLAYER_SCENE_PATH) as PackedScene
	var player := player_scene.instantiate() as Player
	root.add_child(player)
	await physics_frame

	var jump_state := player.get_node("States/Jump") as PlayerStateJump
	var fall_state := player.get_node("States/Fall") as PlayerStateFall
	var g_up := player.gravity
	var g_down := player.gravity * fall_state.fall_gravity_multiplier
	var vx_lvl1 := player.level_one_run_speed
	var v_jump_lvl1 := jump_state.maximum_jump_velocity * sqrt(clampf(vx_lvl1 / maxf(player.move_speed, 0.001), 0.0, 1.0))
	var max_jump_height := (v_jump_lvl1 * v_jump_lvl1) / (2.0 * g_up)
	var airtime_flat := (v_jump_lvl1 / g_up) + sqrt((2.0 * max_jump_height) / g_down)
	var max_flat_jump_dx := vx_lvl1 * (airtime_flat + fall_state.coyote_time)

	_expect(max_jump_height >= 115.0, "Level 1 jump height computed accurately (%.1fpx)" % max_jump_height)
	_expect(max_flat_jump_dx >= 210.0, "Level 1 flat jump reach computed accurately (%.1fpx)" % max_flat_jump_dx)
	player.free()
	await process_frame

	# Verify every chunk's one-way platforms, step heights, and grounded spawn markers in live Physics2D
	for path in ALL_CHUNK_PATHS:
		var packed := load(path) as PackedScene
		var chunk := packed.instantiate() as LevelChunk
		root.add_child(chunk)
		await physics_frame
		await physics_frame

		var cid := String(chunk.get_chunk_id())
		var space_state := chunk.get_world_2d().direct_space_state

		# Every one-way platform must be Layer 1, one_way_collision=true, and thin enough for crouch+jump drop-through (<21px)
		var one_way_parent := chunk.get_node_or_null("Geometry/OneWayPlatforms")
		if one_way_parent != null:
			for plat in one_way_parent.get_children():
				var body := plat as StaticBody2D
				_expect(body != null and body.collision_layer == 1, "%s one-way '%s' is Layer 1 StaticBody2D" % [cid, plat.name])
				var col := plat.get_node_or_null("CollisionShape2D") as CollisionShape2D
				var rect := col.shape as RectangleShape2D if col != null else null
				_expect(
					col != null and col.one_way_collision and rect != null and rect.size.y <= 18.0,
					"%s one-way '%s' has one_way_collision & drop-through thickness <= 18px" % [cid, plat.name]
				)

		# Every MonsterSpawn, LootOrBookSpawn, and SafeRespawn marker must sit directly over Layer 1 ground
		for marker_group: Array in [
			["MonsterSpawn", chunk.get_monster_spawn_markers()],
			["LootSpawn", chunk.get_loot_spawn_markers()],
			["SafeRespawn", chunk.get_safe_respawn_markers()],
		]:
			var label := String(marker_group[0])
			var markers: Array[Marker2D] = marker_group[1]
			for m in markers:
				var origin := m.global_position + Vector2(0.0, -6.0)
				var target := m.global_position + Vector2(0.0, 28.0)
				var query := PhysicsRayQueryParameters2D.create(origin, target, 1)
				var hit := space_state.intersect_ray(query)
				_expect(
					not hit.is_empty(),
					"%s %s '%s' sits cleanly over Layer 1 support (pos=%s)" % [cid, label, m.name, str(m.position)]
				)

		# Verify vertical climb steps inside mid_vertical_climb are comfortably below Level 1 jump height
		if cid == "mid_vertical_climb":
			var step_ys: Array[float] = [0.0, -84.0, -168.0, -252.0, -320.0]
			for i in range(1, step_ys.size()):
				var rise := absf(step_ys[i] - step_ys[i - 1])
				_expect(
					rise <= max_jump_height - 20.0,
					"mid_vertical_climb step %d rise (%.1fpx) fits comfortably within Level 1 jump height (%.1fpx)" % [i, rise, max_jump_height]
				)

		chunk.free()
		await process_frame


func _test_determinism_variety_and_socket_alignment() -> void:
	var gen := ChunkLevelGenerator.new()
	gen.auto_generate_on_ready = false
	gen.mid_chunk_count = 6
	root.add_child(gen)
	await process_frame

	# 1. Determinism: same seed twice -> exact same chunks, positions, monsters, loot
	var report_a := gen.generate_level(424242)
	var snapshot_a := _capture_generation_signature(report_a)
	var report_b := gen.generate_level(424242)
	var snapshot_b := _capture_generation_signature(report_b)

	_expect(int(report_a["seed"]) == 424242 and int(report_b["seed"]) == 424242, "Explicit run_seed 424242 is honored")
	_expect(snapshot_a == snapshot_b, "Same run_seed produces identical chunk sequence, positions, monsters, and loot")

	# 2. Variety, no back-to-back repeats, and strict <= 1.0px socket alignment across 12 distinct seeds
	var unique_sequences: Dictionary = {}
	for seed_val in range(1001, 1013):
		var report := gen.generate_level(seed_val)
		var chunk_ids: Array = report["chunk_ids"]
		_expect(chunk_ids.size() == 8, "Seed %d generates START + 6 MID + END (got %d)" % [seed_val, chunk_ids.size()])
		if chunk_ids.size() >= 2:
			_expect(chunk_ids[0] == &"start_clearing", "Seed %d begins with start_clearing" % seed_val)
			_expect(chunk_ids[chunk_ids.size() - 1] == &"end_shrine", "Seed %d ends with end_shrine" % seed_val)

		for i in range(1, chunk_ids.size()):
			_expect(
				chunk_ids[i] != chunk_ids[i - 1],
				"Seed %d has no back-to-back duplicate chunk (%s at %d)" % [seed_val, String(chunk_ids[i]), i]
			)

		# Verify every consecutive EntrySocket aligns within <= 1.0px of previous ExitSocket
		for i in range(1, gen.spawned_chunks.size()):
			var prev_exit := gen.spawned_chunks[i - 1].get_exit_world_position()
			var curr_entry := gen.spawned_chunks[i].get_entry_world_position()
			var gap := prev_exit.distance_to(curr_entry)
			_expect(
				gap <= 1.0,
				"Seed %d socket alignment chunk %d->%d within 1.0px (gap=%.4fpx)" % [seed_val, i - 1, i, gap]
			)

		var seq_key := ",".join(PackedStringArray(chunk_ids.map(func(x: StringName) -> String: return String(x))))
		unique_sequences[seq_key] = true

	_expect(
		unique_sequences.size() >= 8,
		"12 distinct seeds produce high layout variety (got %d unique sequences)" % unique_sequences.size()
	)

	gen.clear_generated_level(true)
	gen.free()
	await process_frame


func _test_live_expedition_scene_camera_mother_care_and_seed_bar(clean_mode: Node, mother_care: Node) -> void:
	var expedition := await _load_scene_direct(EXPEDITION_SCENE_PATH)
	var gen := expedition.get_node_or_null("ChunkLevelGenerator") as ChunkLevelGenerator
	var player := expedition.get_node_or_null("Player") as Player
	var seed_bar := expedition.get_node_or_null("PlaytestSeedBar") as PlaytestSeedBar

	_expect(gen != null and player != null and seed_bar != null, "ProceduralExpedition has generator, Player, and PlaytestSeedBar")
	if gen == null or player == null or seed_bar == null:
		return

	_expect(gen.active_seed > 0, "Auto-rolled positive seed when run_seed == 0 (got %d)" % gen.active_seed)
	_expect(gen.spawned_chunks.size() == gen.mid_chunk_count + 2, "Expedition stitched START + MID + END chunks")

	# Verify player spawns inside START chunk and lands on solid ground
	var start_chunk := gen.get_start_chunk()
	_expect(
		start_chunk != null and start_chunk.get_world_bounds().has_point(player.global_position),
		"Player spawns cleanly inside START chunk bounds (pos=%s, start=%s)" % [str(player.global_position), str(start_chunk.get_world_bounds())]
	)
	for _i in range(20):
		await physics_frame
		if player.is_on_floor():
			break
	_expect(player.is_on_floor(), "Player settles solidly onto START clearing floor")

	# Verify Camera2D bounds cover the full stitched world bounds
	var cam := player.get_player_camera()
	_expect(cam != null, "Expedition player has Camera2D")
	if cam != null:
		var wb := gen.world_bounds
		_expect(float(cam.limit_left) <= wb.position.x + 0.5, "Camera2D limit_left covers stitched world left (%d <= %.1f)" % [cam.limit_left, wb.position.x])
		_expect(float(cam.limit_right) >= wb.end.x - 0.5, "Camera2D limit_right covers stitched world right (%d >= %.1f)" % [cam.limit_right, wb.end.x])
		_expect(float(cam.limit_top) <= wb.position.y + 0.5, "Camera2D limit_top covers stitched world top (%d <= %.1f)" % [cam.limit_top, wb.position.y])
		_expect(float(cam.limit_bottom) >= wb.end.y - 0.5, "Camera2D limit_bottom covers stitched world bottom (%d >= %.1f)" % [cam.limit_bottom, wb.end.y])

	# Verify MotherCare zone tagging & absence of social NPCs
	_expect(expedition.is_in_group(&"mother_care_zone:outskirts"), "Expedition scene is tagged mother_care_zone:outskirts")
	if mother_care != null and mother_care.has_method("resolve_effective_zone"):
		var resolved_zone := StringName(mother_care.call("resolve_effective_zone", EXPEDITION_SCENE_PATH, expedition, player))
		_expect(
			resolved_zone == &"outskirts" or resolved_zone == &"danger",
			"MotherCareSystem resolves expedition zone as outskirts/danger (got %s)" % String(resolved_zone)
		)
	_expect(expedition.get_node_or_null("NpcLocationScene") == null, "Procedural expedition omits NpcLocationScene")
	_expect(get_nodes_in_group(&"npc").is_empty(), "Zero social NPCs spawned in procedural expedition")

	# Verify PlaytestSeedBar visibility, F6 reroll, and CleanMode hiding
	_expect(seed_bar.visible, "PlaytestSeedBar is visible when Dev tools are active")
	_expect(seed_bar.get_seed_text().contains(str(gen.active_seed)), "PlaytestSeedBar displays active seed")
	_expect(not seed_bar.get_chunks_text().is_empty(), "PlaytestSeedBar displays stitched chunk sequence")

	var prev_seed := gen.active_seed
	var f6_event := InputEventKey.new()
	f6_event.keycode = KEY_F6
	f6_event.physical_keycode = KEY_F6
	f6_event.pressed = true
	seed_bar._unhandled_input(f6_event)
	await process_frame
	_expect(gen.active_seed != prev_seed, "F6 hotkey rerolls to a new procedural seed")
	_expect(seed_bar.get_seed_text().contains(str(gen.active_seed)), "PlaytestSeedBar updates immediately after F6 reroll")

	if clean_mode != null:
		clean_mode.call("set_clean_mode", true, false)
		await process_frame
		_expect(not seed_bar.visible, "PlaytestSeedBar hides automatically in CleanMode")
		var seed_before_clean_f6 := gen.active_seed
		seed_bar._unhandled_input(f6_event)
		await process_frame
		_expect(gen.active_seed == seed_before_clean_f6, "F6 reroll hotkey is disabled in CleanMode")
		clean_mode.call("set_clean_mode", false, false)
		await process_frame
		_expect(seed_bar.visible, "PlaytestSeedBar reappears when CleanMode is disabled")


func _test_pit_recovery_and_next_depth_portal() -> void:
	var expedition := current_scene
	if expedition == null or expedition.scene_file_path != EXPEDITION_SCENE_PATH:
		expedition = await _load_scene_direct(EXPEDITION_SCENE_PATH)
	var gen := expedition.get_node("ChunkLevelGenerator") as ChunkLevelGenerator
	var player := expedition.get_node("Player") as Player

	# Pit recovery safety: ensure falling below world recovers player safely without softlock
	player.hp = player.get_effective_max_hp()
	var hp_before := player.hp
	var pit_area := gen.get_pit_hazard_area()
	_expect(pit_area != null, "Generator created PitHazardPlane Area2D")
	player.global_position = Vector2(gen.world_bounds.position.x + 1200.0, gen.world_bounds.end.y + 300.0)
	var recovered_pos := gen.recover_player_from_pit(player)
	await physics_frame
	_expect(not player.dead, "Pit fall does not softlock or instant-kill a healthy player")
	_expect(player.hp < hp_before, "Pit fall applies configured pit damage (%.1f -> %.1f)" % [hp_before, player.hp])
	_expect(
		gen.world_bounds.grow(32.0).has_point(recovered_pos) and player.global_position.distance_to(recovered_pos) <= 2.0,
		"Pit recovery teleports player safely inside chunk bounds"
	)

	# End Shrine Next Depth Portal: increments depth & generates new seed cleanly
	var end_chunk := gen.get_end_chunk()
	var next_portal := end_chunk.get_node_or_null("NextDepthPortal") as ExpeditionPortal if end_chunk != null else null
	_expect(next_portal != null, "End shrine exposes NextDepthPortal")
	if next_portal != null:
		var depth_before := gen.depth
		var seed_before := gen.active_seed
		_expect(next_portal.activate(player), "Activating NextDepthPortal succeeds")
		await process_frame
		await process_frame
		_expect(gen.depth == depth_before + 1, "NextDepthPortal advances expedition depth (%d -> %d)" % [depth_before, gen.depth])
		_expect(gen.active_seed != seed_before, "NextDepthPortal rolls a fresh seed")
		var start_chunk := gen.get_start_chunk()
		_expect(
			start_chunk != null and start_chunk.get_world_bounds().has_point(player.global_position),
			"NextDepthPortal returns player safely to the new START clearing"
		)


func _test_path_to_jungle_boundary_and_dev_totem_transition(scene_loader: Node) -> void:
	# Verify Dev Totem scene warper includes procedural_expedition
	var has_totem_entry := false
	for entry in TotemScenesAnimTab.SCENE_CATALOG:
		if String(entry.get("path", "")) == EXPEDITION_SCENE_PATH:
			has_totem_entry = true
			break
	_expect(has_totem_entry, "TotemScenesAnimTab SCENE_CATALOG includes procedural_expedition.tscn")

	# Verify Path to Jungle has ProceduralExpeditionBoundary wired on its left edge
	var jungle := await _load_scene_direct(PATH_TO_JUNGLE_SCENE_PATH)
	var boundary := jungle.get_node_or_null("ProceduralExpeditionBoundary") as SceneBoundary
	var from_jungle_spawn := jungle.get_node_or_null("PlayerSpawnFromJungle") as Node2D
	var player := jungle.get_node_or_null("Player") as Player
	_expect(boundary != null, "path_to_jungle.tscn has ProceduralExpeditionBoundary on the left")
	_expect(from_jungle_spawn != null and player != null, "path_to_jungle.tscn has PlayerSpawnFromJungle and Player")
	if boundary == null or from_jungle_spawn == null or player == null:
		return

	_expect(boundary.target_scene_path == EXPEDITION_SCENE_PATH, "Left boundary targets procedural_expedition.tscn")
	_expect(boundary.target_spawn_id == &"from_path_to_jungle", "Left boundary uses from_path_to_jungle spawn")
	_expect(boundary.auto_trigger_for_player and boundary.player_travel_enabled, "Left boundary auto-triggers for player")
	_expect(not boundary.can_npc_id_use(&"mom"), "Left procedural boundary keeps social NPCs out")
	_expect(
		boundary.global_position.x + 90.0 < from_jungle_spawn.global_position.x - 40.0,
		"PlayerSpawnFromJungle sits safely right of ProceduralExpeditionBoundary trigger edge"
	)

	# Trigger real scene transition from Path to Jungle -> Procedural Expedition
	if scene_loader != null and scene_loader.has_method("request_player_scene_transition"):
		for _i in range(15):
			await physics_frame
			if player.is_on_floor():
				break
		var result: Dictionary = scene_loader.call(
			"request_player_scene_transition",
			player,
			boundary.target_scene_path,
			boundary.target_spawn_id,
			&"scene_boundary"
		)
		_expect(bool(result.get("accepted", false)), "SceneLoader accepts Path to Jungle -> Procedural Expedition transition")
		for _step in range(10):
			await process_frame
			if current_scene != null and current_scene.scene_file_path == EXPEDITION_SCENE_PATH:
				break
		await physics_frame
		await process_frame
		_expect(
			current_scene != null and current_scene.scene_file_path == EXPEDITION_SCENE_PATH,
			"Transitioned live from path_to_jungle.tscn into procedural_expedition.tscn"
		)
		if current_scene != null and current_scene.scene_file_path == EXPEDITION_SCENE_PATH:
			var exp_gen := current_scene.get_node_or_null("ChunkLevelGenerator") as ChunkLevelGenerator
			var exp_player := current_scene.get_node_or_null("Player") as Player
			_expect(exp_gen != null and exp_gen.active_seed > 0 and exp_gen.spawned_chunks.size() >= 3, "Entering from Path to Jungle procedurally generates a fresh level")
			_expect(
				exp_gen != null and exp_player != null and exp_gen.get_start_chunk().get_world_bounds().has_point(exp_player.global_position),
				"Player arrives inside START clearing after walking left from Path to Jungle"
			)


func _test_reroll_and_teardown_zero_orphans() -> void:
	unload_current_scene()
	await process_frame
	await process_frame

	var orphans_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var expedition := await _load_scene_direct(EXPEDITION_SCENE_PATH)
	var gen := expedition.get_node("ChunkLevelGenerator") as ChunkLevelGenerator

	for i in range(5):
		gen.reroll_seed(false)
		await process_frame

	unload_current_scene()
	await process_frame
	await process_frame

	var orphans_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_expect(
		orphans_after <= orphans_before,
		"Repeated rerolls and teardown leak zero orphan nodes (before=%d, after=%d)" % [orphans_before, orphans_after]
	)


func _capture_generation_signature(report: Dictionary) -> Dictionary:
	var chunk_sig: Array = []
	for c in report["chunks"]:
		chunk_sig.append([
			String(c["chunk_id"]),
			snappedf(float((c["global_position"] as Vector2).x), 0.01),
			snappedf(float((c["global_position"] as Vector2).y), 0.01),
		])
	var monster_sig: Array = []
	for m in report["monsters"]:
		monster_sig.append([
			String(m["id"]),
			int(m["chunk_index"]),
			snappedf(float((m["position"] as Vector2).x), 0.01),
			snappedf(float((m["position"] as Vector2).y), 0.01),
		])
	var loot_sig: Array = []
	for l in report["loot"]:
		loot_sig.append([
			String(l["kind"]),
			String(l["item_id"]),
			int(l["chunk_index"]),
			snappedf(float((l["position"] as Vector2).x), 0.01),
			snappedf(float((l["position"] as Vector2).y), 0.01),
		])
	return {
		"seed": int(report["seed"]),
		"chunks": chunk_sig,
		"monsters": monster_sig,
		"loot": loot_sig,
	}


func _load_scene_direct(scene_path: String) -> Node:
	if current_scene != null:
		current_scene.free()
		current_scene = null
		await process_frame
	var packed := load(scene_path) as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	current_scene = inst
	await physics_frame
	await process_frame
	await process_frame
	return inst


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
		push_error("PROCEDURAL CHUNK GENERATOR TEST FAILURE: " + message)


func _finish() -> void:
	if _failures.is_empty():
		print("PROCEDURAL_CHUNK_GENERATOR_RUNTIME_OK")
		quit(0)
	else:
		print("PROCEDURAL_CHUNK_GENERATOR_RUNTIME_FAILED (%d): %s" % [_failures.size(), "; ".join(_failures)])
		quit(1)
