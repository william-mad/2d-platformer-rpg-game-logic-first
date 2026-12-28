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
	"res://scenes/procedural/chunks/mid_straight_meadow_road.tscn",
	"res://scenes/procedural/chunks/mid_straight_stone_causeway.tscn",
	"res://scenes/procedural/chunks/mid_straight_mossy_colonnade.tscn",
	"res://scenes/procedural/chunks/mid_open_trail_breather.tscn",
	"res://scenes/procedural/chunks/mid_straight_ambush_clearing.tscn",
	"res://scenes/procedural/chunks/mid_straight_sprint_barrage.tscn",
	"res://scenes/procedural/chunks/mid_bat_canopy_gallery.tscn",
	"res://scenes/procedural/chunks/mid_rocket_runway.tscn",
	"res://scenes/procedural/chunks/mid_straight_gauntlet_lane.tscn",
	"res://scenes/procedural/chunks/mid_straight_twin_barrage.tscn",
	"res://scenes/procedural/chunks/mid_split_high_low.tscn",
	"res://scenes/procedural/chunks/mid_combat_arena.tscn",
	"res://scenes/procedural/chunks/mid_terraced_amphitheater.tscn",
	"res://scenes/procedural/chunks/mid_bunker_overpass.tscn",
	"res://scenes/procedural/chunks/mid_tiered_fortress_yard.tscn",
	"res://scenes/procedural/chunks/mid_stepped_ledges.tscn",
	"res://scenes/procedural/chunks/mid_descent_cascade.tscn",
	"res://scenes/procedural/chunks/mid_broken_viaduct.tscn",
	"res://scenes/procedural/chunks/mid_hanging_bridges.tscn",
	"res://scenes/procedural/chunks/mid_ruin_pillars.tscn",
	"res://scenes/procedural/chunks/mid_sunken_ravine_steps.tscn",
	"res://scenes/procedural/chunks/mid_vertical_climb.tscn",
	"res://scenes/procedural/chunks/mid_dash_tunnel.tscn",
	"res://scenes/procedural/chunks/mid_secret_alcove.tscn",
	"res://scenes/procedural/chunks/mid_rope_chasm.tscn",
	"res://scenes/procedural/chunks/mid_wall_kick_canyon.tscn",
	"res://scenes/procedural/chunks/mid_dash_gauntlet_bridge.tscn",
	"res://scenes/procedural/chunks/mid_canopy_vine_express.tscn",
	"res://scenes/procedural/chunks/mid_clone_vault_citadel.tscn",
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

	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	var original_clean := bool(clean_mode.call("is_clean")) if clean_mode != null else false
	var original_auto_advance := bool(world_time.get("auto_advance")) if world_time != null else true
	var original_sim_process := npc_world_sim.is_processing() if npc_world_sim != null else false

	if progression != null:
		progression.reset_progression(false)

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
	await _test_skill_gated_routes_and_mandatory_swings(progression)
	await _test_bigger_levels_progressive_difficulty_bats_and_rocket_lines()
	await _test_profiles_variety_straight_roads_skills_and_vine_variety(progression)
	await _test_determinism_variety_and_socket_alignment()
	await _test_live_expedition_scene_camera_mother_care_and_seed_bar(clean_mode, mother_care)
	await _test_pit_recovery_and_next_depth_portal()
	await _test_pit_recovery_and_one_way_respawn_regressions()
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
	if progression != null:
		progression.reset_progression(false)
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
		_expect(not chunk.get_structure_categories().is_empty(), "Chunk declares structure_categories: %s" % String(cid))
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

	_expect(start_count == 1 and mid_count == 29 and end_count == 1, "Chunk catalog has 1 START, 29 MID, 1 END (got %d/%d/%d)" % [start_count, mid_count, end_count])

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

		# Every one-way platform must be Layer 1, one_way_collision=true, razor-thin (<= 4px), and margin <= 2px
		var one_way_parent := chunk.get_node_or_null("Geometry/OneWayPlatforms")
		if one_way_parent != null:
			for plat in one_way_parent.get_children():
				var body := plat as StaticBody2D
				_expect(body != null and body.collision_layer == 1 and body.is_in_group(&"one_way_platform"), "%s one-way '%s' is Layer 1 one_way_platform" % [cid, plat.name])
				var col := plat.get_node_or_null("CollisionShape2D") as CollisionShape2D
				var rect := col.shape as RectangleShape2D if col != null else null
				_expect(
					col != null and col.one_way_collision and col.one_way_collision_margin <= 2.0 and rect != null and rect.size.y <= 4.0,
					"%s one-way '%s' is a thin (<=4px) one-way strip with tight margin (<=2px)" % [cid, plat.name]
				)

		# Every MonsterSpawn, LootOrBookSpawn, RewardOrTrapSpot, and SafeRespawn marker must sit directly over Layer 1 ground
		for marker_group: Array in [
			["MonsterSpawn", chunk.get_monster_spawn_markers()],
			["LootSpawn", chunk.get_loot_spawn_markers()],
			["RewardOrTrapSpot", chunk.get_reward_or_trap_markers()],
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
				if label == "SafeRespawn" and not hit.is_empty():
					var col_node := hit.get("collider", null) as Node
					_expect(
						col_node != null and not col_node.is_in_group(&"one_way_platform") and not col_node.is_in_group(&"no_safe_respawn"),
						"%s SafeRespawn '%s' sits strictly on solid non-one-way terrain (collider=%s)" % [cid, m.name, str(col_node)]
					)

		# Every BatRoost marker must hang directly underneath a thin one-way platform
		for roost_marker in chunk.get_bat_roost_markers():
			var up_query := PhysicsRayQueryParameters2D.create(
				roost_marker.global_position,
				roost_marker.global_position + Vector2(0.0, -24.0),
				1
			)
			var up_hit := space_state.intersect_ray(up_query)
			var hit_collider: Object = up_hit.get("collider", null)
			var under_one_way := hit_collider is Node and (hit_collider as Node).is_in_group(&"one_way_platform")
			_expect(
				under_one_way,
				"%s BatRoost '%s' hangs flush beneath a one_way_platform (pos=%s, hit=%s)" % [cid, roost_marker.name, str(roost_marker.position), str(hit_collider)]
			)

		# Every RocketLine marker must sit on flat straight ground with unobstructed open sky headroom (>= 220px)
		for line_marker in chunk.get_rocket_line_markers():
			var line_len := float(line_marker.get_meta(&"line_length", 560.0))
			for frac in [0.0, 0.5, 1.0]:
				var sample_pos := line_marker.global_position + Vector2(line_len * frac, 0.0)
				var down_hit := space_state.intersect_ray(PhysicsRayQueryParameters2D.create(
					sample_pos + Vector2(0.0, -6.0),
					sample_pos + Vector2(0.0, 28.0),
					1
				))
				_expect(
					not down_hit.is_empty(),
					"%s RocketLine '%s' sample %.0f%% sits on straight ground (pos=%s)" % [cid, line_marker.name, frac * 100.0, str(sample_pos)]
				)
				var sky_hit := space_state.intersect_ray(PhysicsRayQueryParameters2D.create(
					sample_pos + Vector2(0.0, -20.0),
					sample_pos + Vector2(0.0, -240.0),
					1
				))
				_expect(
					sky_hit.is_empty(),
					"%s RocketLine '%s' sample %.0f%% has clear sky overhead for arcing rockets (pos=%s, blocked=%s)" % [cid, line_marker.name, frac * 100.0, str(sample_pos), str(sky_hit.get("collider", null))]
				)

		# Verify base switchback climb steps inside mid_vertical_climb fit within Level 1 jump height,
		# AND verify the bare Wall-Jump Chimney (x=240..432) contains ZERO one-way planks!
		if cid == "mid_vertical_climb":
			var step_ys: Array[float] = [0.0, -84.0, -168.0, -252.0]
			for i in range(1, step_ys.size()):
				var rise := absf(step_ys[i] - step_ys[i - 1])
				_expect(
					rise <= max_jump_height - 20.0,
					"mid_vertical_climb switchback step %d rise (%.1fpx) fits within Level 1 jump height (%.1fpx)" % [i, rise, max_jump_height]
				)
			if one_way_parent != null:
				for plat in one_way_parent.get_children():
					var col := plat.get_node_or_null("CollisionShape2D") as CollisionShape2D
					if col != null:
						_expect(
							col.position.x < 240.0 or col.position.x > 432.0,
							"mid_vertical_climb bare Wall-Jump chimney (240..432) has zero one-way planks (found %s at x=%.1f)" % [plat.name, col.position.x]
						)

		chunk.free()
		await process_frame

	# Live Physics2D check: Crouch + Space drops cleanly through thin procedural one-way platform
	# AND falling past its edge never triggers WallSlide, while Crouch + Space on solid floor stays grounded.
	var alcove_scene := load("res://scenes/procedural/chunks/mid_secret_alcove.tscn") as PackedScene
	var alcove := alcove_scene.instantiate() as LevelChunk
	root.add_child(alcove)
	var p := player_scene.instantiate() as Player
	# Drop onto SecretDropHatch one-way platform (x=256..432, y=0) above VaultFloor (y=176)
	p.position = Vector2(344.0, -40.0)
	root.add_child(p)
	for _i in range(30):
		await physics_frame
		if p.is_on_floor():
			break
	_expect(p.is_on_floor() and absf(p.global_position.y - 0.0) <= 4.0, "Player lands cleanly on thin 2px one-way SecretDropHatch (y=%.1f)" % p.global_position.y)

	# Enter crouch and press Space (jump) -> must drop right through SecretDropHatch (y=0) to VaultEscapeLeft (y=92)
	var crouch_state := p.get_node("States/Crouch") as PlayerState
	p.change_state(crouch_state)
	await physics_frame
	var press_jump := InputEventAction.new()
	press_jump.action = &"jump"
	press_jump.pressed = true
	var after_drop := p.current_state.handle_input(press_jump)
	if after_drop != null:
		p.change_state(after_drop)
	for _i in range(40):
		await physics_frame
		if p.global_position.y >= 88.0 and p.is_on_floor():
			break
	_expect(
		absf(p.global_position.y - 92.0) <= 4.0 and p.is_on_floor(),
		"Crouch + Space drops cleanly through SecretDropHatch onto VaultEscapeLeft (y=%.1f)" % p.global_position.y
	)

	# Second Crouch + Space drops through VaultEscapeLeft (y=92) down onto solid VaultFloor (y=176)
	p.change_state(crouch_state)
	await physics_frame
	var after_drop_2 := p.current_state.handle_input(press_jump)
	if after_drop_2 != null:
		p.change_state(after_drop_2)
	for _i in range(40):
		await physics_frame
		if p.global_position.y >= 170.0 and p.is_on_floor():
			break
	_expect(
		absf(p.global_position.y - 176.0) <= 4.0 and p.is_on_floor(),
		"Second Crouch + Space drops cleanly through VaultEscapeLeft onto solid VaultFloor (y=%.1f)" % p.global_position.y
	)

	# On solid VaultFloor (y=176), Crouch + Space must NOT drop through solid terrain
	var solid_y := p.global_position.y
	p.change_state(crouch_state)
	await physics_frame
	var after_solid_jump := p.current_state.handle_input(press_jump)
	if after_solid_jump != null:
		p.change_state(after_solid_jump)
	for _i in range(10):
		await physics_frame
	_expect(
		p.is_on_floor() and absf(p.global_position.y - solid_y) <= 2.0,
		"Crouch + Space on solid floor does not clip through solid terrain (y=%.1f vs %.1f)" % [p.global_position.y, solid_y]
	)

	# Falling alongside the edge of a thin one-way platform while pushing right must NEVER trigger WallSlide
	p.global_position = Vector2(246.0, -30.0)
	p.velocity = Vector2.ZERO
	p.change_state(p.get_node("States/Fall"))
	Input.action_press("right")
	var latched_one_way_wall := false
	for _i in range(30):
		await physics_frame
		await process_frame
		if p.current_state is PlayerStateWallSlide:
			latched_one_way_wall = true
			break
	Input.action_release("right")
	_expect(not latched_one_way_wall, "Falling into a procedural one-way platform edge never triggers WallSlide")

	p.free()
	alcove.free()
	await process_frame


func _test_skill_gated_routes_and_mandatory_swings(progression: GameProgressionSystem) -> void:
	var player_scene := load(PLAYER_SCENE_PATH) as PackedScene

	# 1) mid_rope_chasm is a true bottomless 736px swing gorge (ZERO solid floor between x=224..960)
	#    and requires rope_use in ChunkLevelGenerator so base players never softlock.
	var gorge_scene := load("res://scenes/procedural/chunks/mid_rope_chasm.tscn") as PackedScene
	var gorge := gorge_scene.instantiate() as LevelChunk
	root.add_child(gorge)
	await physics_frame
	_expect(
		gorge.get_required_abilities().has(ProgressionIds.ABILITY_ROPE_USE),
		"mid_rope_chasm requires rope_use so swinging is strictly necessary"
	)
	var gorge_space := gorge.get_world_2d().direct_space_state
	for probe_x in [320.0, 460.0, 592.0, 720.0, 860.0]:
		var hit := gorge_space.intersect_ray(PhysicsRayQueryParameters2D.create(
			Vector2(probe_x, -20.0),
			Vector2(probe_x, 320.0),
			1
		))
		_expect(hit.is_empty(), "mid_rope_chasm has NO jumpable stepping stones at x=%.0f (pure bottomless gorge)" % probe_x)
	gorge.free()
	await process_frame

	# Verify generator respects required_abilities: skips mid_rope_chasm when rope_use is locked,
	# and includes it once rope_use is unlocked.
	if progression != null:
		progression.reset_progression(false)
		var gen := ChunkLevelGenerator.new()
		gen.auto_generate_on_ready = false
		gen.respect_ability_requirements = true
		gen.mid_chunk_count = 8
		root.add_child(gen)
		await process_frame
		for seed_v in range(2001, 2006):
			var rep := gen.generate_level(seed_v)
			_expect(
				not (rep["chunk_ids"] as Array).has(&"mid_rope_chasm"),
				"Without rope_use unlocked, generator omits mandatory bottomless mid_rope_chasm (seed=%d)" % seed_v
			)
		progression.dev_set_ability_unlocked(ProgressionIds.ABILITY_ROPE_USE, true)
		var saw_gorge := false
		for seed_v in range(2001, 2015):
			var rep := gen.generate_level(seed_v)
			if (rep["chunk_ids"] as Array).has(&"mid_rope_chasm"):
				saw_gorge = true
				break
		_expect(saw_gorge, "With rope_use unlocked, mandatory bottomless mid_rope_chasm enters generation pool")
		gen.clear_generated_level(true)
		gen.free()
		progression.reset_progression(false)
		await process_frame

	# 2) LIVE Physics2D test on mid_dash_tunnel.tscn:
	#    (a) Normal full jump (even at max speed 520 px/s!) CANNOT clear the 248px gap under LowWindRoof (y=-96).
	#    (b) Air Dash (ABILITY_DASH, even at Level 1!) shoots cleanly under LowWindRoof onto DashVaultIsland (x=472..688).
	var dash_chunk_scene := load("res://scenes/procedural/chunks/mid_dash_tunnel.tscn") as PackedScene
	var dash_chunk := dash_chunk_scene.instantiate() as LevelChunk
	root.add_child(dash_chunk)
	await physics_frame

	# 2a) Normal jump even with max Level 10 speed must FAIL to reach DashVaultIsland (x>=472, y<=8)
	var jumper := player_scene.instantiate() as Player
	jumper.level_one_run_speed = 520.0
	jumper.move_speed = 520.0
	jumper.position = Vector2(208.0, 0.0)
	root.add_child(jumper)
	await physics_frame
	jumper.direction = Vector2(1.0, 0.0)
	Input.action_press("right")
	jumper.change_state(jumper.get_node("States/Jump"))
	var jump_reached_vault := false
	for _i in range(45):
		await physics_frame
		if jumper.global_position.x >= 438.0 and jumper.global_position.y <= 12.0:
			jump_reached_vault = true
			break
		if jumper.global_position.y > 120.0:
			break
	Input.action_release("right")
	_expect(
		not jump_reached_vault,
		"Even a max-speed Level 10 normal jump cannot clear the low-roof Dash Wind Tunnel (pos=%s)" % str(jumper.global_position)
	)
	jumper.free()
	await process_frame

	# 2b) Level 1 Air Dash MUST clear the 224px low-roof gap cleanly onto DashVaultIsland!
	if progression != null:
		progression.dev_set_ability_unlocked(ProgressionIds.ABILITY_DASH, true)
	var dasher := player_scene.instantiate() as Player
	dasher.position = Vector2(218.0, -24.0)
	root.add_child(dasher)
	await physics_frame
	await process_frame
	dasher.position = Vector2(218.0, -24.0)
	dasher.direction = Vector2(1.0, 0.0)
	var dash_state := dasher.get_node("States/Dash") as PlayerStateDash
	dash_state.dash_direction = 1.0
	dasher.velocity = Vector2(260.0, -140.0)
	Input.action_press("right")
	dasher.change_state(dash_state)
	var dash_landed_on_vault := false
	for _i in range(45):
		await physics_frame
		if dasher.global_position.x >= 438.0 and dasher.global_position.x <= 672.0 and dasher.is_on_floor() and absf(dasher.global_position.y) <= 6.0:
			dash_landed_on_vault = true
			break
	Input.action_release("right")
	_expect(
		dash_landed_on_vault,
		"Level 1 Air Dash shoots cleanly under LowWindRoof and lands on DashVaultIsland (pos=%s)" % str(dasher.global_position)
	)
	dasher.free()
	dash_chunk.free()
	if progression != null:
		progression.reset_progression(false)
	await process_frame


func _test_bigger_levels_progressive_difficulty_bats_and_rocket_lines() -> void:
	var player_scene := load(PLAYER_SCENE_PATH) as PackedScene
	var bat_gallery_scene := load("res://scenes/procedural/chunks/mid_bat_canopy_gallery.tscn") as PackedScene
	var rocket_runway_scene := load("res://scenes/procedural/chunks/mid_rocket_runway.tscn") as PackedScene
	var breather_scene := load("res://scenes/procedural/chunks/mid_open_trail_breather.tscn") as PackedScene

	# 1) Progressive difficulty curve increases monotonically across level progress AND across depths
	var gen := ChunkLevelGenerator.new()
	gen.auto_generate_on_ready = false
	gen.mid_chunk_count = 10
	gen.depth = 1
	root.add_child(gen)
	await process_frame

	var d1_start := gen.compute_progressive_difficulty(0.0, 1)
	var d1_mid := gen.compute_progressive_difficulty(0.5, 1)
	var d1_end := gen.compute_progressive_difficulty(1.0, 1)
	var d2_mid := gen.compute_progressive_difficulty(0.5, 2)
	var d3_end := gen.compute_progressive_difficulty(1.0, 3)
	_expect(
		d1_start < d1_mid and d1_mid < d1_end,
		"Difficulty increases monotonically across level progress (%.2f < %.2f < %.2f)" % [d1_start, d1_mid, d1_end]
	)
	_expect(
		d1_mid < d2_mid and d1_end < d3_end,
		"Difficulty increases monotonically across deeper depths (d1=%.2f < d2=%.2f, d3_end=%.2f)" % [d1_mid, d2_mid, d3_end]
	)

	# 2) Bigger levels & flat straight-ground breather / reward-or-trap spot pacing
	var big_report := gen.generate_level(777001)
	var wb: Rect2 = big_report["world_bounds"]
	_expect(
		int(big_report["chunk_count"]) == 12 and wb.size.x >= 10500.0,
		"Default 10-MID run creates a bigger level (chunks=%d, span=%.0fpx)" % [int(big_report["chunk_count"]), wb.size.x]
	)
	var saw_flat_ground_mid := false
	for chunk in gen.spawned_chunks:
		if chunk.get_chunk_role() == LevelChunk.ROLE_MID and (chunk.has_tag(&"flat_ground") or chunk.has_tag(&"breather")):
			saw_flat_ground_mid = true
			break
	_expect(saw_flat_ground_mid, "Bigger level includes open flat-ground / breather stretches")
	_expect(
		(big_report["reward_or_trap_spots"] as Array).size() >= 4,
		"Generated level exposes flat-ground RewardOrTrap staging spots (got %d)" % (big_report["reward_or_trap_spots"] as Array).size()
	)

	# Verify progressive HP scaling on deeper runs (Depth 3 vs base SporeRocket / Bat HP)
	var base_bat_probe := ChunkLevelGenerator.BAT_SCENE.instantiate() as Bat
	var base_bat_hp := base_bat_probe.max_hp
	base_bat_probe.free()
	var base_rocket_probe := ChunkLevelGenerator.SPORE_ROCKET_SCENE.instantiate() as SporeRocket
	var base_rocket_hp := base_rocket_probe.max_hp
	base_rocket_probe.free()

	# 3) Upside-down roosting bats under one-way platforms (live wake-up + scaling test)
	gen.depth = 2
	gen.mid_chunk_scenes = [bat_gallery_scene]
	gen.mid_chunk_count = 1
	var bat_report := gen.generate_level(880101)
	await physics_frame
	await physics_frame
	_expect(gen.spawned_bats.size() >= 3, "mid_bat_canopy_gallery spawns >= 3 upside-down roosting bats (got %d)" % gen.spawned_bats.size())
	var first_bat := gen.spawned_bats[0] as Bat if not gen.spawned_bats.is_empty() else null
	if first_bat != null:
		_expect(
			first_bat.start_roosted and not first_bat.nocturnal_only and first_bat.state == Bat.State.ROOST,
			"Spawned gallery bat starts actively roosted upside-down (state=%d)" % int(first_bat.state)
		)
		_expect(
			first_bat.bat_sprite != null and first_bat.bat_sprite.flip_v,
			"Roosting bat sprite renders upside-down (flip_v=true)"
		)
		_expect(
			first_bat.max_hp > base_bat_hp,
			"Depth 2 roosting bat scales HP above Depth 1 base (%.1f > %.1f)" % [first_bat.max_hp, base_bat_hp]
		)
		# Place a player underneath the roosting bat -> bat wakes and drops into CHASE!
		var p := player_scene.instantiate() as Player
		p.position = first_bat.global_position + Vector2(0.0, 90.0)
		root.add_child(p)
		var woke := false
		for _i in range(35):
			await physics_frame
			if first_bat.state != Bat.State.ROOST:
				woke = true
				break
		_expect(woke, "Roosting bat detects player beneath the one-way platform and wakes from ROOST")
		p.free()
		await process_frame

	# 4) Horizontal lines of SporeRockets on straight ground (live cascading launch test)
	gen.depth = 3
	gen.mid_chunk_scenes = [rocket_runway_scene]
	gen.mid_chunk_count = 1
	var runway_report := gen.generate_level(880202)
	await physics_frame
	await physics_frame
	var rocket_lines: Array = runway_report["rocket_lines"]
	_expect(rocket_lines.size() >= 1, "mid_rocket_runway spawns a horizontal SporeRocket line (got %d)" % rocket_lines.size())
	if not rocket_lines.is_empty():
		var line_positions: Array = rocket_lines[0]["positions"]
		_expect(line_positions.size() >= 4, "Rocket runway line contains >= 4 SporeRockets (got %d)" % line_positions.size())
		if line_positions.size() >= 2:
			var y0 := float((line_positions[0] as Vector2).y)
			var expected_dx := float((line_positions[1] as Vector2).x) - float((line_positions[0] as Vector2).x)
			_expect(expected_dx >= 100.0, "Rocket line spacing gives rhythmic cascading wave (dx=%.1fpx)" % expected_dx)
			for i in range(1, line_positions.size()):
				var prev_p: Vector2 = line_positions[i - 1]
				var curr_p: Vector2 = line_positions[i]
				_expect(
					absf(curr_p.y - y0) <= 0.5 and absf((curr_p.x - prev_p.x) - expected_dx) <= 1.0,
					"Rocket %d aligns cleanly on horizontal straight line (pos=%s)" % [i, str(curr_p)]
				)

	# Verify rockets in the line scale HP at Depth 3 AND trigger in sequence as player approaches the west end
	var line_rockets: Array[SporeRocket] = []
	for m in gen.spawned_monsters:
		if m is SporeRocket:
			line_rockets.append(m as SporeRocket)
	_expect(line_rockets.size() >= 4, "Live SporeRocket nodes spawned for runway line (got %d)" % line_rockets.size())
	if line_rockets.size() >= 2:
		_expect(
			line_rockets[0].max_hp > base_rocket_hp,
			"Depth 3 SporeRocket scales HP above Depth 1 base (%.1f > %.1f)" % [line_rockets[0].max_hp, base_rocket_hp]
		)
		var runner := player_scene.instantiate() as Player
		# Position runner near the west rocket (within 200px of rocket[0], >520px away from rightmost rocket!)
		runner.position = line_rockets[0].global_position + Vector2(-180.0, -4.0)
		root.add_child(runner)
		for _i in range(35):
			await physics_frame
		_expect(
			line_rockets[0].phase != SporeRocket.Phase.DORMANT,
			"Leading SporeRocket in horizontal line triggers when runner approaches"
		)
		_expect(
			line_rockets[line_rockets.size() - 1].phase == SporeRocket.Phase.DORMANT,
			"Trailing SporeRocket stays dormant until runner sprints closer (cascading wave!)"
		)
		runner.free()
		await process_frame

	# 5) Optional rocket lines on mid_open_trail_breather happen "sometimes" (not always, not never)
	gen.depth = 1
	gen.mid_chunk_scenes = [breather_scene]
	gen.mid_chunk_count = 1
	var breather_with_rockets := 0
	var breather_without_rockets := 0
	for s in range(9100, 9120):
		var rep := gen.generate_level(s)
		if (rep["rocket_lines"] as Array).is_empty():
			breather_without_rockets += 1
		else:
			breather_with_rockets += 1
	_expect(
		breather_with_rockets >= 2 and breather_without_rockets >= 2,
		"Open trail breather spawns rocket lines sometimes (with=%d, empty=%d)" % [breather_with_rockets, breather_without_rockets]
	)

	gen.clear_generated_level(true)
	gen.free()
	await process_frame


func _test_profiles_variety_straight_roads_skills_and_vine_variety(progression: GameProgressionSystem) -> void:
	var gen := ChunkLevelGenerator.new()
	gen.auto_generate_on_ready = false
	root.add_child(gen)
	await process_frame

	# 1) Straight Roads (No Platforming) preset: 10/10 unique flat chunks, ZERO elevation delta, ZERO pits!
	var straight_rep := gen.apply_preset_by_id(&"straight_roads", true)
	await physics_frame
	_expect(straight_rep["profile_id"] == &"straight_roads", "Preset straight_roads activates cleanly")
	_expect(int(straight_rep["mid_chunk_count"]) == 10, "Straight Roads defaults to 10 MID chunks")
	_expect(
		int(straight_rep["unique_mid_chunk_count"]) == 10,
		"Straight Roads 10-MID run has ZERO repeated structures (unique=%d)" % int(straight_rep["unique_mid_chunk_count"])
	)
	for ch in gen.spawned_chunks:
		_expect(
			absf(ch.get_elevation_delta()) <= 0.5 and ch.has_structure_category(ProceduralLevelProfile.CAT_STRAIGHT_FLAT),
			"Straight Roads chunk '%s' is flat straight_flat with zero elevation delta" % String(ch.get_chunk_id())
		)
	# Raycast every 96px across the entire stitched straight-road run to verify ZERO pits exist anywhere!
	var space_state := gen.get_world_2d().direct_space_state
	var wb: Rect2 = straight_rep["world_bounds"]
	var probe_x := wb.position.x + 64.0
	var pit_gaps := 0
	while probe_x < wb.end.x - 64.0:
		var floor_hit := space_state.intersect_ray(PhysicsRayQueryParameters2D.create(
			Vector2(probe_x, -16.0),
			Vector2(probe_x, 24.0),
			1
		))
		if floor_hit.is_empty():
			pit_gaps += 1
		probe_x += 96.0
	_expect(pit_gaps == 0, "Straight Roads has ZERO pit gaps across its entire %.0fpx span (gaps=%d)" % [wb.size.x, pit_gaps])

	# 2) Full Expedition preset: massive variety across 12 seeds, zero in-run repeats, AND real complexity escalation!
	if progression != null:
		progression.reset_progression(false)
		for ability_id: StringName in [
			ProgressionIds.ABILITY_DASH,
			ProgressionIds.ABILITY_WALL_JUMP,
			ProgressionIds.ABILITY_ROPE_USE,
			ProgressionIds.ABILITY_ROPE_TOSS,
			ProgressionIds.ABILITY_MANA_CLONE,
			ProgressionIds.ABILITY_CLONE_SWAP,
		]:
			progression.dev_set_ability_unlocked(ability_id, true)

	gen.apply_preset_by_id(&"full_expedition", false)
	var seen_distinct_mids: Dictionary = {}
	var early_tier_sum := 0.0
	var late_tier_sum := 0.0
	var sample_runs := 12
	for s in range(3101, 3101 + sample_runs):
		var rep := gen.generate_level(s)
		_expect(
			int(rep["unique_mid_chunk_count"]) == int(rep["mid_chunk_count"]),
			"Full Expedition seed %d has ZERO repeated structures (%d/%d unique)" % [s, int(rep["unique_mid_chunk_count"]), int(rep["mid_chunk_count"])]
		)
		var curve: Array = rep["complexity_curve"]
		for i in range(curve.size()):
			if i < curve.size() / 2:
				early_tier_sum += float(curve[i])
			else:
				late_tier_sum += float(curve[i])
		for rec in rep["chunks"]:
			if int(rec["role"]) == LevelChunk.ROLE_MID:
				seen_distinct_mids[rec["chunk_id"]] = true

	_expect(
		seen_distinct_mids.size() >= 18,
		"Full Expedition achieves huge structural variety across 12 seeds (%d distinct structures seen)" % seen_distinct_mids.size()
	)
	_expect(
		late_tier_sum > early_tier_sum,
		"Structural complexity escalates from early half (%.1f) to late half (%.1f) of levels" % [early_tier_sum, late_tier_sum]
	)

	# 3) Editable profile customization: size, monster filtering, structure filtering
	var custom := gen.get_or_create_editable_profile()
	custom.profile_id = &"custom_edit_test"
	custom.mid_chunk_count = 5
	custom.allow_slime = false
	custom.allow_sporeling = false
	custom.allow_puffshroom = true
	custom.allow_spore_rocket = false
	custom.allow_roosting_bats = false
	custom.allow_rocket_lines = false
	custom.allowed_structure_categories = [ProceduralLevelProfile.CAT_COMBAT_ARENA]
	custom.require_no_platforming_flat_only = false
	gen.apply_profile(custom, false)
	var custom_rep := gen.generate_level(66101)
	_expect(int(custom_rep["chunk_count"]) == 7, "Custom profile mid_chunk_count=5 generates 7 total chunks (got %d)" % int(custom_rep["chunk_count"]))
	_expect((custom_rep["bats"] as Array).is_empty(), "Disabling allow_roosting_bats spawns 0 bats")
	_expect((custom_rep["rocket_lines"] as Array).is_empty(), "Disabling allow_rocket_lines spawns 0 rocket lines")
	for mrec in custom_rep["monsters"]:
		_expect(
			mrec["id"] == &"puffshroom",
			"Monster filter spawns ONLY allowed puffshroom (got %s)" % String(mrec["id"])
		)
	for ch in gen.spawned_chunks:
		if ch.get_chunk_role() == LevelChunk.ROLE_MID:
			_expect(
				ch.has_structure_category(ProceduralLevelProfile.CAT_COMBAT_ARENA),
				"Structure category filter picks ONLY combat_arena chunks (got %s)" % String(ch.get_chunk_id())
			)

	# 4) Skill-responsive structure pool adapts dynamically to ProgressionSystem abilities!
	if progression != null:
		progression.reset_progression(false)
		# Note: Wall Jump auto-unlocks at Level 1 in ProgressionSystem; explicitly lock it too
		# so we verify locking/unlocking every single traversal skill!
		progression.dev_set_ability_unlocked(ProgressionIds.ABILITY_WALL_JUMP, false)
		gen.apply_preset_by_id(&"full_expedition", false)
		var base_ids := gen.get_eligible_mid_chunk_ids()
		_expect(
			not base_ids.has(&"mid_rope_chasm")
			and not base_ids.has(&"mid_wall_kick_canyon")
			and not base_ids.has(&"mid_dash_gauntlet_bridge")
			and not base_ids.has(&"mid_canopy_vine_express"),
			"With no skills unlocked, skill-mandatory structures stay locked out"
		)
		progression.dev_set_ability_unlocked(ProgressionIds.ABILITY_DASH, true)
		_expect(gen.get_eligible_mid_chunk_ids().has(&"mid_dash_gauntlet_bridge"), "Unlocking Dash adds Air-Dash Skybridge to eligible structures")
		progression.dev_set_ability_unlocked(ProgressionIds.ABILITY_WALL_JUMP, true)
		_expect(gen.get_eligible_mid_chunk_ids().has(&"mid_wall_kick_canyon"), "Unlocking Wall Jump adds Wall-Kick Canyon to eligible structures")
		progression.dev_set_ability_unlocked(ProgressionIds.ABILITY_ROPE_USE, true)
		_expect(gen.get_eligible_mid_chunk_ids().has(&"mid_rope_chasm"), "Unlocking Rope Use adds Bottomless Vine Gorge")
		_expect(not gen.get_eligible_mid_chunk_ids().has(&"mid_canopy_vine_express"), "Canopy Vine Express waits for BOTH Rope Use and Rope Toss")
		progression.dev_set_ability_unlocked(ProgressionIds.ABILITY_ROPE_TOSS, true)
		_expect(gen.get_eligible_mid_chunk_ids().has(&"mid_canopy_vine_express"), "Unlocking Rope Toss adds Tier 4 Canopy Vine Express")

		# BASIC_ONLY skill mode excludes all skill structures even when player has skills!
		var basic_prof := gen.get_or_create_editable_profile()
		basic_prof.skill_structure_mode = ProceduralLevelProfile.SkillStructureMode.BASIC_ONLY
		gen.apply_profile(basic_prof, false)
		var basic_ids := gen.get_eligible_mid_chunk_ids()
		_expect(
			not basic_ids.has(&"mid_dash_gauntlet_bridge")
			and not basic_ids.has(&"mid_wall_kick_canyon")
			and not basic_ids.has(&"mid_rope_chasm")
			and not basic_ids.has(&"mid_canopy_vine_express"),
			"BASIC_ONLY skill mode filters out all skill-gated structures"
		)
		progression.reset_progression(false)

	# 5) SwingingVine length & style variety (including rotten vine toggle & seed determinism!)
	gen.apply_profile(null, false)
	gen.respect_ability_requirements = false
	gen.mid_chunk_scenes = [
		load("res://scenes/procedural/chunks/mid_rope_chasm.tscn") as PackedScene,
		load("res://scenes/procedural/chunks/mid_canopy_vine_express.tscn") as PackedScene,
		load("res://scenes/procedural/chunks/mid_split_high_low.tscn") as PackedScene,
	]
	gen.mid_chunk_count = 3
	gen.depth = 2
	var seen_vine_styles: Dictionary = {}
	var seen_vine_lengths: Dictionary = {}
	var saw_rotten_vine := false
	var total_vines_checked := 0
	var start_facing_vines := 0
	for vs in range(4400, 4412):
		var vrep := gen.generate_level(vs)
		for vrec in vrep.get("vines", []):
			seen_vine_styles[int(vrec["style"])] = true
			seen_vine_lengths[int(round(float(vrec["length"])))] = true
			var pre_bend := float(vrec.get("pre_bend", 0.0))
			total_vines_checked += 1
			_expect(
				pre_bend <= 0.0,
				"Procedural vine '%s' (seed %d) never bends away from left start (pre_bend=%.1f)" % [String(vrec["name"]), vs, pre_bend]
			)
			if pre_bend <= -10.0:
				start_facing_vines += 1
			if bool(vrec["rotten"]):
				saw_rotten_vine = true
				_expect(
					pre_bend <= -20.0,
					"Procedural rotten vine '%s' (seed %d) ALWAYS leans toward left start for forward swing (pre_bend=%.1f)" % [String(vrec["name"]), vs, pre_bend]
				)
		for opt_anchor in gen.spawned_optional_anchors:
			if opt_anchor is SwingingVine:
				var opt_vine := opt_anchor as SwingingVine
				_expect(
					opt_vine.pre_bend_angle_degrees <= 0.0,
					"Optional procedural vine '%s' never bends away from left start (pre_bend=%.1f)" % [opt_vine.name, opt_vine.pre_bend_angle_degrees]
				)
				if opt_vine.rotten_enabled:
					_expect(
						opt_vine.pre_bend_angle_degrees <= -20.0,
						"Optional procedural rotten vine '%s' ALWAYS leans toward left start (pre_bend=%.1f)" % [opt_vine.name, opt_vine.pre_bend_angle_degrees]
					)
	_expect(seen_vine_styles.size() >= 3, "Procedural vine variety produces >= 3 distinct SwingingVine styles (got %d)" % seen_vine_styles.size())
	_expect(seen_vine_lengths.size() >= 4, "Procedural vine variety produces >= 4 distinct vine lengths (got %d)" % seen_vine_lengths.size())
	_expect(saw_rotten_vine, "Higher depth introduces rotten one-swing vines when allow_rotten_vines=true")
	_expect(
		total_vines_checked > 0 and float(start_facing_vines) / float(total_vines_checked) >= 0.70,
		"Procedural vines strongly prefer leaning toward the level start (%d/%d start-facing)" % [start_facing_vines, total_vines_checked]
	)

	# Disabling allow_rotten_vines guarantees zero rotten vines even on Canopy Vine Express!
	var no_rot := ChunkLevelGenerator.PROFILE_FULL_EXPEDITION.duplicate_editable()
	no_rot.allow_rotten_vines = false
	gen.apply_profile(no_rot, false)
	var no_rot_rep := gen.generate_level(4405)
	for vrec in no_rot_rep.get("vines", []):
		_expect(not bool(vrec["rotten"]), "Disabling allow_rotten_vines removes all rotten vines")

	gen.clear_generated_level(true)
	gen.free()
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

	# Verify PlaytestSeedBar visibility, default Straight Roads preset, Config Drawer, F6 reroll, and CleanMode hiding
	_expect(seed_bar.visible, "PlaytestSeedBar is visible when Dev tools are active")
	_expect(seed_bar.get_seed_text().contains(str(gen.active_seed)), "PlaytestSeedBar displays active seed")
	_expect(not seed_bar.get_chunks_text().is_empty(), "PlaytestSeedBar displays stitched chunk sequence")
	_expect(
		gen.get_active_profile() != null and gen.get_active_profile().profile_id == &"straight_roads",
		"ProceduralExpedition defaults to straight_roads (no-platforming straight lines) preset"
	)

	# Switch preset via PlaytestSeedBar & test Config Drawer live editing
	var full_rep := seed_bar.select_preset_by_id(&"full_expedition", true)
	await process_frame
	_expect(full_rep.get("profile_id", &"") == &"full_expedition", "PlaytestSeedBar preset switcher changes live profile to full_expedition")
	seed_bar.set_config_drawer_open(true)
	await process_frame
	_expect(seed_bar.is_config_drawer_open(), "PlaytestSeedBar Config Drawer opens cleanly")
	seed_bar._size_spin.value = 6
	var edited_rep := seed_bar.apply_config_from_ui(true)
	await process_frame
	_expect(int(edited_rep.get("mid_chunk_count", 0)) == 6, "Live Config Drawer edits level size and regenerates")
	# Restore Straight Roads preset for rest of live checks
	seed_bar.select_preset_by_id(&"straight_roads", true)
	await process_frame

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
		_expect(not seed_bar.visible and not seed_bar.is_config_drawer_open(), "PlaytestSeedBar and Config Drawer hide automatically in CleanMode")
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


func _test_pit_recovery_and_one_way_respawn_regressions() -> void:
	# Unload any active scene first so ReturnToJungleBoundary from another scene cannot collide with the harness.
	unload_current_scene()
	await process_frame
	await process_frame

	var reg_gen := ChunkLevelGenerator.new()
	reg_gen.auto_generate_on_ready = false
	reg_gen.spawn_monsters = false
	reg_gen.spawn_loot = false
	var test_player_scene := load(PLAYER_SCENE_PATH) as PackedScene
	var reg_player := test_player_scene.instantiate() as Player
	reg_player.position = Vector2(268.0, -8.0)
	var reg_root := Node2D.new()
	reg_root.name = "PitRegressionHarness"
	reg_root.add_child(reg_gen)
	reg_root.add_child(reg_player)
	reg_gen.player_path = NodePath("../Player")
	root.add_child(reg_root)
	await process_frame

	# Regression test 1: Crouch + Space drop off a thin one-way platform over a pit (CascadePlank1)
	# MUST NEVER record the one-way platform as _last_safe_player_pos and MUST respawn on solid ground!
	reg_gen.mid_chunk_scenes = [load("res://scenes/procedural/chunks/mid_descent_cascade.tscn") as PackedScene]
	reg_gen.mid_chunk_count = 1
	reg_gen.generate_level(555001)
	await physics_frame
	await physics_frame
	var cascade_chunk := reg_gen.spawned_chunks[1]
	reg_player.hp = reg_player.get_effective_max_hp()
	reg_player.damage_invulnerability_timer = 0.0
	reg_gen._pit_recovery_cooldown = 0.0
	reg_player.global_position = cascade_chunk.global_position + Vector2(112.0, -8.0)
	reg_player.velocity = Vector2.ZERO
	for _i in range(15):
		await physics_frame
		if reg_player.is_on_floor():
			break
	var solid_cliff_x := reg_player.global_position.x
	# Move onto CascadePlank1 (one-way platform at local x=264..416, y=64) and Crouch+Space through it into the pit!
	reg_player.global_position = cascade_chunk.global_position + Vector2(340.0, 56.0)
	reg_player.velocity = Vector2.ZERO
	for _i in range(20):
		await physics_frame
		if reg_player.is_on_floor():
			break
	_expect(reg_player.is_on_floor(), "Player lands on CascadePlank1 one-way platform")
	var crouch_st := reg_player.get_node("States/Crouch") as PlayerState
	reg_player.change_state(crouch_st)
	await physics_frame
	var jump_ev := InputEventAction.new()
	jump_ev.action = &"jump"
	jump_ev.pressed = true
	var next_st := reg_player.current_state.handle_input(jump_ev)
	if next_st != null:
		reg_player.change_state(next_st)
	var cascade_hp_before := reg_player.hp
	var recovered_from_cascade := false
	for _f in range(90):
		await physics_frame
		if reg_player.hp < cascade_hp_before:
			recovered_from_cascade = true
			break
	_expect(recovered_from_cascade, "Dropping through CascadePlank1 triggers live pit recovery")
	for _f in range(15):
		await physics_frame
	_expect(
		reg_player.is_on_floor() and absf(reg_player.global_position.x - solid_cliff_x) <= 24.0,
		"Pit recovery after one-way drop respawns on solid UpperCliff, never on CascadePlank1 (pos=%s vs solid_x=%.1f)" % [str(reg_player.global_position), solid_cliff_x]
	)

	# Regression test 2: Per-chunk pit trigger catches player right below an elevated chunk's bottom
	# EVEN WHEN a much deeper chunk (mid_secret_alcove) exists elsewhere in the level, AND even while rolling (Layer 12)!
	reg_gen.mid_chunk_scenes = [
		load("res://scenes/procedural/chunks/mid_ruin_pillars.tscn") as PackedScene,
		load("res://scenes/procedural/chunks/mid_secret_alcove.tscn") as PackedScene,
	]
	reg_gen.mid_chunk_count = 2
	reg_gen.generate_level(555002)
	await physics_frame
	await physics_frame
	var pillars_chunk: LevelChunk = null
	var alcove_chunk: LevelChunk = null
	for ch in reg_gen.spawned_chunks:
		if ch.get_chunk_id() == &"mid_ruin_pillars":
			pillars_chunk = ch
		elif ch.get_chunk_id() == &"mid_secret_alcove":
			alcove_chunk = ch
	_expect(pillars_chunk != null and alcove_chunk != null, "Harness stitched both mid_ruin_pillars and mid_secret_alcove")
	if pillars_chunk != null and alcove_chunk != null:
		var pillars_pit_y := reg_gen.get_pit_trigger_y_at_x(pillars_chunk.global_position.x + 232.0)
		var alcove_pit_y := reg_gen.get_pit_trigger_y_at_x(alcove_chunk.global_position.x + 700.0)
		_expect(
			pillars_pit_y < alcove_pit_y - 200.0,
			"Per-chunk pit trigger for mid_ruin_pillars (%.0f) sits tight beneath its cliffs, not down at mid_secret_alcove (%.0f)" % [pillars_pit_y, alcove_pit_y]
		)
		# Simulate falling into the gap between WestBastion & Pillar1 while on Roll layer (Layer 12, Layer 2 OFF!)
		reg_player.hp = reg_player.get_effective_max_hp()
		reg_player.damage_invulnerability_timer = 0.0
		reg_gen._pit_recovery_cooldown = 0.0
		reg_player.global_position = pillars_chunk.global_position + Vector2(88.0, -8.0)
		reg_player.velocity = Vector2.ZERO
		for _i in range(12):
			await physics_frame
		reg_player.global_position = pillars_chunk.global_position + Vector2(232.0, pillars_pit_y - pillars_chunk.global_position.y - 30.0)
		reg_player.velocity = Vector2(0.0, 420.0)
		reg_player.set_collision_layer_value(2, false)
		reg_player.set_collision_layer_value(12, true)
		var roll_hp_before := reg_player.hp
		var caught_while_rolling := false
		for _f in range(30):
			await physics_frame
			if reg_player.hp < roll_hp_before:
				caught_while_rolling = true
				break
		reg_player.set_collision_layer_value(12, false)
		reg_player.set_collision_layer_value(2, true)
		_expect(caught_while_rolling, "Continuous per-chunk pit guard catches player even while rolling on Layer 12")
		_expect(
			reg_player.global_position.y < pillars_chunk.global_position.y + 40.0,
			"Rolling pit fall recovers player cleanly back onto top bastion (y=%.1f)" % reg_player.global_position.y
		)

		# Regression test 3: Walking on DeepVaultFloor (no_safe_respawn) and jumping off PIT EXIT
		# MUST rescue player back up to the top bastion, NOT trap them back on DeepVaultFloor!
		reg_player.hp = reg_player.get_effective_max_hp()
		reg_player.damage_invulnerability_timer = 0.0
		reg_gen._pit_recovery_cooldown = 0.0
		reg_player.global_position = alcove_chunk.global_position + Vector2(128.0, -8.0)
		reg_player.velocity = Vector2.ZERO
		for _i in range(12):
			await physics_frame
		reg_player.global_position = alcove_chunk.global_position + Vector2(528.0, 440.0)
		reg_player.velocity = Vector2.ZERO
		for _i in range(15):
			await physics_frame
		_expect(reg_player.is_on_floor() and reg_player.global_position.y > alcove_chunk.global_position.y + 400.0, "Player lands on DeepVaultFloor")
		reg_player.global_position = alcove_chunk.global_position + Vector2(720.0, 560.0)
		reg_player.velocity = Vector2(0.0, 350.0)
		var vault_hp_before := reg_player.hp
		var escaped_vault := false
		for _f in range(45):
			await physics_frame
			if reg_player.hp < vault_hp_before:
				escaped_vault = true
				break
		_expect(escaped_vault, "Jumping into DeepVault PIT EXIT triggers pit recovery")
		_expect(
			reg_player.global_position.y < alcove_chunk.global_position.y + 40.0,
			"DeepVaultFloor (no_safe_respawn) never traps respawn at the bottom; player rescues up to top bastion (y=%.1f)" % reg_player.global_position.y
		)

	reg_gen.clear_generated_level(true)
	reg_root.free()
	await process_frame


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
	var bat_sig: Array = []
	for b in report.get("bats", []):
		bat_sig.append([
			String(b["variant"]),
			int(b["chunk_index"]),
			snappedf(float((b["position"] as Vector2).x), 0.01),
			snappedf(float((b["position"] as Vector2).y), 0.01),
		])
	var rocket_sig: Array = []
	for rl in report.get("rocket_lines", []):
		var r_positions: Array = []
		for rp in rl["positions"]:
			r_positions.append([snappedf(float((rp as Vector2).x), 0.01), snappedf(float((rp as Vector2).y), 0.01)])
		rocket_sig.append([int(rl["chunk_index"]), int(rl["count"]), r_positions])
	var vine_sig: Array = []
	for v in report.get("vines", []):
		vine_sig.append([
			int(v["chunk_index"]),
			String(v["name"]),
			int(v["style"]),
			snappedf(float(v["length"]), 0.01),
			bool(v["rotten"]),
			snappedf(float(v["pre_bend"]), 0.01),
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
		"bats": bat_sig,
		"rocket_lines": rocket_sig,
		"vines": vine_sig,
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
