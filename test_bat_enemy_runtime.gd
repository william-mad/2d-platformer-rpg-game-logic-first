extends SceneTree

## Headless runtime verification for Flying Bat Enemies, Ambient Birds,
## BatSpawner, and Unified SaveSpot registration.

const BAT_SCENE: PackedScene = preload("res://scenes/monsters/bat.tscn")
const BAT_SPAWNER_SCENE: PackedScene = preload("res://scenes/things/bat_spawner.tscn")
const BIRD_SCENE: PackedScene = preload("res://scenes/creatures/ambient_bird.tscn")
const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const SUMMON_STATION_SCRIPT := preload("res://scripts/monsters/monster_summon_station.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var world := Node2D.new()
	world.name = "BatRuntimeTestWorld"
	root.add_child(world)
	current_scene = world
	_add_floor(world)

	await _test_identity_and_variants(world)
	await _test_roost_to_chase_and_zero_gravity(world)
	await _test_patrol_and_flocking(world)
	await _test_terraria_dive_and_rebound(world)
	await _test_hidden_loses_aggro(world)
	await _test_damage_flash_knockback_death_loot_and_xp(world)
	await _test_zero_wall_slide_latching(world)
	await _test_rope_attachable(world)
	await _test_nocturnal_bat_and_hourly_spawner(world)
	await _test_ambient_bird_flock(world)
	await _test_spawner_and_catalog(world)
	await _test_monster_visual_upgrades(world)

	world.queue_free()
	await process_frame
	_finish()


func _test_identity_and_variants(world: Node2D) -> void:
	var bat := _spawn_bat(world, Vector2(0, -160))
	await process_frame
	_expect(bat != null and bat is Monster, "bat instantiates as Monster")
	for grp: String in ["attack_target", "enemy", "enemies", "monster", "monsters", "rope_attachable", "bat"]:
		_expect(bat.is_in_group(grp), "bat joins group '%s'" % grp)
	_expect(bat.collision_layer == 4, "bat uses collision_layer 4 (enemies)")
	_expect(bat.motion_mode == CharacterBody2D.MOTION_MODE_FLOATING, "bat uses MOTION_MODE_FLOATING")
	_expect(is_equal_approx(bat.rope_weight, 0.8), "bat rope_weight is 0.8")
	_expect(String(bat.progression_kill_reward_id) == "enemy_kill.bat", "bat uses enemy_kill.bat reward")

	var dmg_area := bat.get_node_or_null("Damage_Area") as Area2D
	_expect(dmg_area != null and dmg_area is Damage_Area, "bat has Damage_Area hurtbox")
	_expect(dmg_area != null and dmg_area.collision_layer == 128 and dmg_area.collision_mask == 0, "bat Damage_Area uses layer 128 / mask 0")

	var touch_area := bat.get_node_or_null("TouchDamageArea") as Area2D
	_expect(touch_area != null and touch_area.collision_mask == 134 and not touch_area.monitorable, "bat TouchDamageArea uses mask 134 and non-monitorable")
	_expect(bat.get_node_or_null("HPBar") is CreatureHpBar, "bat has CreatureHpBar")
	_expect(bat.get_node_or_null("NpcInventory") is NpcInventoryComponent, "bat has NpcInventory")
	_expect(bat.get_node_or_null("MonsterLoot") is MonsterLootComponent, "bat has MonsterLoot")

	# SpriteFrames & Variant switching (Row 0 = SHADOW, Row 1 = DUSK)
	var sprite := bat.bat_sprite as AnimatedSprite2D
	_expect(sprite != null and sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "bat sprite uses TEXTURE_FILTER_NEAREST")
	bat.variant = Bat.Variant.SHADOW
	var shadow_frames := sprite.sprite_frames
	_expect(shadow_frames.get_frame_count(&"fly") == 5, "shadow bat fly animation has 5 frames")
	_expect(shadow_frames.get_frame_count(&"roost") == 1, "shadow bat roost animation has 1 frame")
	_expect(_frame_row_y(shadow_frames, &"fly", 0) == 0.0, "shadow bat fly reads Row 0")
	_expect(_frame_row_y(shadow_frames, &"roost", 0) == 0.0, "shadow bat roost reads Row 0")
	_expect(_frame_col_x(shadow_frames, &"roost", 0) == 160.0, "shadow bat roost reads Frame 5 (x=160)")

	bat.variant = Bat.Variant.DUSK
	var dusk_frames := sprite.sprite_frames
	_expect(dusk_frames != shadow_frames, "switching variant to DUSK swaps SpriteFrames")
	_expect(_frame_row_y(dusk_frames, &"fly", 0) == 32.0, "dusk bat fly reads Row 1")
	_expect(_frame_row_y(dusk_frames, &"roost", 0) == 32.0, "dusk bat roost reads Row 1")
	_expect(_frame_col_x(dusk_frames, &"roost", 0) == 160.0, "dusk bat roost reads Frame 5 (x=160)")

	bat.queue_free()
	await process_frame


func _test_roost_to_chase_and_zero_gravity(world: Node2D) -> void:
	var bat := _spawn_bat(world, Vector2(300, -240), true)
	await _step_frames(6)
	_expect(bat.state == Bat.State.ROOST, "roosted bat starts in ROOST state")
	_expect(bat.bat_sprite.animation == &"roost", "roosted bat plays roost frame")
	_expect(bat.bat_sprite.flip_v, "roosted bat hangs upside-down (flip_v = true)")
	_expect(is_equal_approx(bat.global_position.y, -240.0), "roosted bat experiences zero gravity drift")

	var target := _spawn_stub_target(world, Vector2(300, -100))
	var woke := await _await_until(func() -> bool: return bat.state == Bat.State.CHASE, 40)
	_expect(woke, "roosted bat wakes into CHASE when player enters detection radius")
	_expect(not bat.bat_sprite.flip_v, "awakened bat flips upright (flip_v = false)")
	_expect(bat.bat_sprite.animation == &"fly", "awakened bat plays fly animation")
	_expect(bat.velocity.y > 0.0, "awakened bat drops off ceiling initially")

	_cleanup_nodes([bat, target])
	await process_frame


func _test_patrol_and_flocking(world: Node2D) -> void:
	var bat_a := _spawn_bat(world, Vector2(600, -180), false)
	var bat_b := _spawn_bat(world, Vector2(616, -180), false)
	await _step_frames(2)
	var start_gap := bat_a.global_position.distance_to(bat_b.global_position)
	for _i in range(45):
		await physics_frame
	var end_gap := bat_a.global_position.distance_to(bat_b.global_position)
	_expect(bat_a.state == Bat.State.PATROL, "unroosted bat stays in PATROL with no target")
	_expect(end_gap > start_gap + 10.0, "flocking separation spreads overlapping bats apart naturally")
	_expect(absf(bat_a.global_position.y - (-180.0)) < 75.0, "patrolling bat stays aloft near anchor (zero gravity)")

	_cleanup_nodes([bat_a, bat_b])
	await process_frame


func _test_terraria_dive_and_rebound(world: Node2D) -> void:
	var bat := _spawn_bat(world, Vector2(900, -135), false)
	bat.focus_refresh_seconds = 0.05
	var target := _spawn_stub_target(world, Vector2(990, -50))

	var swooped := await _await_until(func() -> bool: return bat.state == Bat.State.SWOOP, 90)
	_expect(swooped, "chasing bat transitions smoothly into fluid SWOOP lunge without freezing")

	var hit_target := await _await_until(func() -> bool: return not target.hits.is_empty(), 90)
	_expect(hit_target, "diving bat deals contact damage via TouchDamageArea")
	if not target.hits.is_empty():
		var hit_info: Array = target.hits[0]
		_expect(is_equal_approx(float(hit_info[0]), bat.touch_damage), "swoop deals configured touch_damage")
		_expect(float(hit_info[2]) > 0.0, "swoop applies non-zero knockout/knockback value")

	_expect(bat.rebound_timer > 0.0 and bat.state == Bat.State.CHASE, "bat rebounds upward into CHASE after biting")
	await _step_frames(20)
	_expect(bat.global_position.y < target.global_position.y - 20.0, "bat banks back up above target during rebound")

	_cleanup_nodes([bat, target])
	await process_frame


func _test_hidden_loses_aggro(world: Node2D) -> void:
	var bat := _spawn_bat(world, Vector2(1300, -200), true)
	bat.focus_refresh_seconds = 0.05
	var target := _spawn_stub_target(world, Vector2(1340, -90))

	var chasing := await _await_until(func() -> bool: return bat.state == Bat.State.CHASE or bat.state == Bat.State.SWOOP, 60)
	_expect(chasing, "bat acquires visible player before stealth test")

	# Enter Hidden (simulating bush, box, or Smoke Bomb)
	target.is_stealthed = true
	var lost := await _await_until(func() -> bool: return bat.state == Bat.State.PATROL and bat.focus_target == null, 20)
	_expect(lost, "bat immediately loses aggro and returns to PATROL when player enters Hidden")

	var reroosted := await _await_until(func() -> bool: return bat.state == Bat.State.ROOST, 220)
	_expect(reroosted, "roosted bat returns to ROOST after losing aggro to Hidden player")

	_cleanup_nodes([bat, target])
	await process_frame


func _test_damage_flash_knockback_death_loot_and_xp(world: Node2D) -> void:
	# Verify ItemCatalog, LootTableDefinition, and XPRewardDefinition resources.
	var catalog := ItemCatalog.new()
	_expect(catalog.load_definitions(), "ItemCatalog loads cleanly with bat_wing")
	_expect(catalog.has_item(&"bat_wing"), "ItemCatalog registers bat_wing")

	var table: LootTableDefinition = load("res://data/loot_tables/bat_loot_table.tres")
	_expect(table != null, "bat_loot_table.tres loads")
	if table != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261225
		var rolled := table.roll_loot(rng)
		_expect(rolled.has("bat_wing"), "bat loot table rolls bat_wing")
		if rolled.has("bat_wing"):
			var qty := int(rolled["bat_wing"])
			_expect(qty >= 1 and qty <= 2, "bat_wing drop quantity is 1..2")

	var reward: XPRewardDefinition = load("res://data/progression/xp_rewards/bat_kill.tres")
	_expect(reward != null and String(reward.id) == "enemy_kill.bat", "bat_kill.tres loads with enemy_kill.bat")

	# Test non-lethal hit via Damage_Area hurtbox -> HURT stun + knockback + flash shader.
	var bat := _spawn_bat(world, Vector2(1800, -160), false)
	var killer := _spawn_stub_target(world, Vector2(1740, -160))
	await _step_frames(4)
	var expected_wings := bat.get_inventory().get_quantity(&"bat_wing")
	_expect(expected_wings >= 1, "bat pre-rolls bat_wing into its inventory")

	var dmg_area := bat.get_node("Damage_Area") as Damage_Area
	var fake_attack := StubAttack.new()
	fake_attack.damage = 1.0
	fake_attack.knockout_damage = 8.0
	fake_attack.global_position = killer.global_position
	fake_attack.source_owner = killer
	dmg_area.take_damage(fake_attack)
	fake_attack.free()

	_expect(is_equal_approx(bat.get_current_health(), bat.max_hp - 1.0), "Damage_Area applies non-lethal hit to bat")
	_expect(bat.state == Bat.State.HURT, "damaged bat enters HURT state")
	_expect(bat.velocity.x > 0.0, "damaged bat knocks back away from attacker")
	_expect(bat.bat_sprite.material is ShaderMaterial, "damaged bat applies CharacterDamageFlash ShaderMaterial")

	# Test lethal hit -> died signal, loot container drop, combat XP awarded.
	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	var xp_before := progression.get_global_xp() if progression != null else 0
	var combat_before := progression.get_skill_xp(ProgressionIds.DOMAIN_COMBAT) if progression != null else 0
	var known_containers := _collect_loot_containers(world)
	var death_flag := {"died": false}
	bat.died.connect(func(_m: Node) -> void: death_flag["died"] = true)

	bat.take_damage(999.0, killer.global_position, killer, 10.0)
	_expect(bool(death_flag["died"]) and bat.dead and bat.state == Bat.State.DEAD, "lethal damage emits died and enters DEAD")

	await _step_frames(6)
	var fresh_containers := _find_new_loot_containers(world, known_containers)
	_expect(not fresh_containers.is_empty(), "defeated bat drops a WorldLootContainer")
	if not fresh_containers.is_empty():
		var dropped_wings := (fresh_containers[0] as WorldLootContainer).get_inventory().get_quantity(&"bat_wing")
		_expect(dropped_wings == expected_wings, "dropped container holds exact rolled bat_wing count")

	if progression != null:
		_expect(progression.get_global_xp() > xp_before, "defeating bat awards global XP")
		_expect(progression.get_skill_xp(ProgressionIds.DOMAIN_COMBAT) > combat_before, "defeating bat awards combat XP")

	_cleanup_nodes([killer, bat] + fresh_containers)
	await process_frame


func _test_zero_wall_slide_latching(world: Node2D) -> void:
	var bat := _spawn_bat(world, Vector2(2300, -180), false)
	bat.touch_damage_enabled = false
	bat.set_physics_process(false)
	var player := PLAYER_SCENE.instantiate() as Player
	world.add_child(player)
	player.global_position = Vector2(2268, -280)
	player.velocity = Vector2.ZERO
	await _step_frames(2)
	var wall_slide := player.get_node_or_null("States/WallSlide") as PlayerStateWallSlide
	var fall_state := player.get_node_or_null("States/Fall") as PlayerStateFall
	if fall_state != null:
		player.change_state(fall_state)

	Input.action_press("right")
	var latched := false
	for _i in range(60):
		await physics_frame
		await process_frame
		if wall_slide != null and player.current_state == wall_slide:
			latched = true
			break
		if player.is_on_floor():
			break
	Input.action_release("right")
	_expect(not latched, "falling against a flying bat never triggers PlayerStateWallSlide")
	if wall_slide != null:
		_expect(not wall_slide._is_slideable_wall_collider(bat), "WallSlide rejects Bat collider directly")

	_cleanup_nodes([player, bat])
	await process_frame


func _test_rope_attachable(world: Node2D) -> void:
	var bat := _spawn_bat(world, Vector2(2600, -150), false)
	await _step_frames(2)
	var rope := Rope.new()
	world.add_child(rope)
	var anchor := Node2D.new()
	world.add_child(anchor)
	anchor.global_position = Vector2(2520, -20)
	rope.configure(anchor, anchor, null)
	_expect((rope.attachable_collision_mask & bat.collision_layer) != 0, "Rope attachable_collision_mask detects Bat layer 4")
	_expect(rope.is_valid_throw_target(Rope.END_S, bat), "Rope accepts airborne Bat as an S-throw target")
	rope.track_attachable(bat)
	_expect(rope.find_closest_attachable() == bat, "Rope locates nearby airborne Bat as closest attachable")
	_expect(bat.get_rope_attach_point() != null, "Bat exposes RopeAttachPoint")
	_expect(rope.attach(anchor, bat), "Rope attaches cleanly to an airborne Bat")
	_expect(rope.is_attached_to(bat), "Rope confirms attachment to Bat")
	rope.detach()

	_cleanup_nodes([rope, anchor, bat])
	await process_frame


func _test_nocturnal_bat_and_hourly_spawner(world: Node2D) -> void:
	var world_time := root.get_node_or_null("WorldTime")
	_expect(world_time != null, "WorldTime autoload exists for nocturnal bat check")
	if world_time == null:
		return
	var orig_auto := bool(world_time.get("auto_advance"))
	world_time.set("auto_advance", false)
	world_time.call("set_time", 0, 12.0)

	var bat := BAT_SCENE.instantiate() as Bat
	bat.start_roosted = true
	bat.nocturnal_only = true
	bat.chirp_sound_enabled = false
	world.add_child(bat)
	bat.global_position = Vector2(2750, -220)
	bat.set_home_anchor(Vector2(2750, -220))
	await _step_frames(3)
	_expect(bat.is_daytime_dormant(), "nocturnal bat is dormant during daytime (12:00)")
	_expect(not bat.visible and bat.collision_layer == 0, "nocturnal bat is invisible and non-colliding during daytime")

	world_time.call("set_time", 0, 22.0)
	await _step_frames(3)
	_expect(not bat.is_daytime_dormant(), "nocturnal bat wakes at night (22:00)")
	_expect(bat.visible and bat.collision_layer == 4 and bat.state == Bat.State.ROOST, "nocturnal bat roosts visibly under platform at night")
	bat.queue_free()

	var spawner := BatHourlySpawner.new()
	spawner.spawn_chance_per_hour = 1.0
	spawner.max_live_bats = 1
	world.add_child(spawner)
	spawner.global_position = Vector2(2760, -210)
	await process_frame
	_expect(spawner.try_spawn_for_hour(12) == null, "BatHourlySpawner never spawns during daytime")
	var spawned := spawner.try_spawn_for_hour(22)
	_expect(spawned != null and spawned.nocturnal_only and spawned.start_roosted, "BatHourlySpawner spawns nocturnal roosting bat at night")
	if spawned != null:
		spawned.queue_free()
	spawner.queue_free()

	world_time.call("set_time", 0, 12.0)
	world_time.set("auto_advance", orig_auto)
	await process_frame


func _test_monster_visual_upgrades(world: Node2D) -> void:
	# 1. Puffshroom starts buried, unearths on aggro/fuse, pulses red bomb core, and spawns distinct toxic cloud.
	var puff_scene: PackedScene = load("res://scenes/monsters/puffshroom.tscn")
	var puff := puff_scene.instantiate() as Puffshroom
	world.add_child(puff)
	puff.global_position = Vector2(3500, 0)
	await _step_frames(2)
	var bomb_core := puff.get_node_or_null("BodyVisual/FuseBombCore") as Node2D
	var bomb_light := puff.get_node_or_null("BodyVisual/FuseBombCore/BombCoreLight") as PointLight2D
	_expect(puff.is_buried and puff.puffshroom_sprite.animation == &"buried", "Puffshroom starts buried playing dedicated buried sprite animation")
	_expect(is_zero_approx(puff.body_visual.position.y), "buried Puffshroom stays flush with ground line (no bottom pixels poking below)")
	_expect(bomb_core != null and not bomb_core.visible, "Puffshroom bomb core starts hidden before FUSE")
	puff._set_state(Puffshroom.State.FUSE, true)
	await _step_frames(4)
	_expect(not puff.is_buried, "Puffshroom pops out of ground on aggro/fuse")
	_expect(bomb_core != null and bomb_core.visible, "Puffshroom red bomb core illuminates during FUSE")
	_expect(bomb_light != null and bomb_light.enabled and bomb_light.energy > 0.1, "Puffshroom red bomb core PointLight2D pulses during FUSE")
	puff.die()
	_expect(bomb_core != null and not bomb_core.visible, "Puffshroom red bomb core turns off cleanly on death")
	puff.queue_free()

	var cloud_scene: PackedScene = load("res://scenes/monsters/poison_cloud.tscn")
	var cloud := cloud_scene.instantiate() as PoisonCloud
	cloud.burst_sound_enabled = false
	world.add_child(cloud)
	cloud.global_position = Vector2(3540, 0)
	await process_frame
	_expect(cloud.get_node_or_null("ToxicPuffCenter") != null, "PoisonCloud uses soft toxic gas puff instead of fiery explosion")
	_expect(cloud.get_node_or_null("ToxicBombPopFx") == null, "PoisonCloud no longer reuses fiery small-explosion")
	_expect(cloud.get_node_or_null("ToxicSporeMotes") is CPUParticles2D, "PoisonCloud emits rising toxic spore motes")
	cloud.queue_free()

	# 2. SporeRocket mushroom silhouette + blinking launch heads-up + ImpactBurst layered FX.
	var rocket_scene: PackedScene = load("res://scenes/monsters/spore_rocket.tscn")
	var rocket := rocket_scene.instantiate() as SporeRocket
	rocket.windup_chirp_enabled = false
	world.add_child(rocket)
	rocket.global_position = Vector2(3580, 0)
	await process_frame
	var warning := rocket.get_node_or_null("LaunchWarning") as Node2D
	_expect(rocket.get_node_or_null("BodyVisual/Placeholder/CapDome") != null, "SporeRocket renders an organic mushroom CapDome")
	_expect(warning != null and not warning.visible, "SporeRocket launch warning badge starts hidden while dormant")
	rocket.phase = SporeRocket.Phase.WINDUP
	rocket.windup_timer = 0.4
	await _step_frames(2)
	_expect(warning != null and warning.visible, "SporeRocket displays blinking LaunchWarning heads-up during windup")
	rocket.queue_free()

	var burst_scene: PackedScene = load("res://scenes/monsters/impact_burst.tscn")
	var burst := burst_scene.instantiate() as ImpactBurst
	burst.boom_sound_enabled = false
	world.add_child(burst)
	burst.global_position = Vector2(3600, -40)
	await process_frame
	_expect(burst.get_node_or_null("BigExplosionFx") != null, "ImpactBurst spawns layered BigExplosionFx PixelFX")
	_expect(burst.get_node_or_null("BlastLight") is PointLight2D, "ImpactBurst spawns radial BlastLight")
	burst.queue_free()

	# 3. Sporeling elastic shader, GroundShadow, and upgraded SporeProjectile (glow + trail).
	var sporeling_scene: PackedScene = load("res://scenes/monsters/sporeling.tscn")
	var sporeling := sporeling_scene.instantiate() as Sporeling
	sporeling.randomize_size = false
	sporeling.size_scale = 1.0
	world.add_child(sporeling)
	sporeling.global_position = Vector2(3700, 0)
	await _step_frames(3)
	_expect(sporeling.get_node_or_null("GroundShadow") == null, "Sporeling has no bottom GroundShadow")
	_expect(sporeling.mushroom_sprite.material is ShaderMaterial, "Sporeling binds elastic mushroom ShaderMaterial")
	sporeling.queue_free()

	var proj_scene: PackedScene = load("res://scenes/monsters/spore_projectile.tscn")
	var proj := proj_scene.instantiate() as SporeProjectile
	world.add_child(proj)
	proj.global_position = Vector2(3740, -30)
	await process_frame
	_expect(proj.get_node_or_null("Visual/AuraGlow") is Sprite2D, "SporeProjectile creates additive AuraGlow")
	_expect(proj.get_node_or_null("SporeTrail") is CPUParticles2D, "SporeProjectile emits glowing SporeTrail")
	proj.queue_free()

	# 4. Bird behind-grass z_index restoration.
	var bird := BIRD_SCENE.instantiate() as AmbientBird
	bird.daytime_only = false
	bird.z_index = -6
	world.add_child(bird)
	bird.global_position = Vector2(3800, 0)
	await process_frame
	_expect(bird.z_index == -6, "perched AmbientBird preserves authored behind-grass z_index")
	bird.spook_from(Vector2(3760, 0), false)
	_expect(bird.z_index >= bird.flying_z_index, "flying AmbientBird elevates z_index cleanly above grass")
	bird.queue_free()
	await process_frame


func _test_ambient_bird_flock(world: Node2D) -> void:
	var blue := BIRD_SCENE.instantiate() as AmbientBird
	blue.daytime_only = false
	blue.variant = AmbientBird.Variant.BLUEBIRD
	world.add_child(blue)
	blue.global_position = Vector2(2900, 0)

	var sparrow := BIRD_SCENE.instantiate() as AmbientBird
	sparrow.daytime_only = false
	sparrow.variant = AmbientBird.Variant.SPARROW
	world.add_child(sparrow)
	sparrow.global_position = Vector2(2945, 0)

	await process_frame
	await process_frame
	for bad_group: String in ["enemy", "enemies", "monster", "monsters", "attack_target"]:
		_expect(not blue.is_in_group(bad_group), "ambient bird is NOT in hostile group '%s'" % bad_group)
	_expect(blue.get_node_or_null("SpookArea").collision_layer == 0, "ambient bird has non-blocking collision_layer 0")
	_expect(_frame_row_y(blue.bird_sprite.sprite_frames, &"perch", 0) == 0.0, "bluebird uses Row 0")
	_expect(_frame_row_y(sparrow.bird_sprite.sprite_frames, &"perch", 0) == 32.0, "sparrow uses Row 1")
	_expect(blue.state == AmbientBird.State.PERCH and blue.bird_sprite.animation == &"perch", "bird starts perched")

	var start_y := blue.global_position.y
	blue.spook_from(Vector2(2840, 0), true)
	_expect(blue.state == AmbientBird.State.FLY_AWAY and blue.bird_sprite.animation == &"fly", "spooked bird enters FLY_AWAY")
	await _step_frames(22)
	_expect(blue.global_position.y < start_y - 12.0, "spooked bird flutters upward into the sky")
	_expect(sparrow.state == AmbientBird.State.FLY_AWAY, "spooking one bird flushes its nearby flockmate")

	_cleanup_nodes([blue, sparrow])
	await process_frame


func _test_spawner_and_catalog(world: Node2D) -> void:
	var spawner := BAT_SPAWNER_SCENE.instantiate() as ManualBatSpawner
	spawner.bat_variant = Bat.Variant.DUSK
	spawner.start_roosted = true
	spawner.spawn_offset = Vector2(120, -160)
	world.add_child(spawner)
	spawner.global_position = Vector2(3200, 0)
	await process_frame

	var spawned_bat := spawner._spawn_bat()
	await _step_frames(2)
	_expect(spawned_bat != null and spawned_bat is Bat, "BatSpawner spawns a Bat instance")
	if spawned_bat != null:
		_expect(spawned_bat.variant == Bat.Variant.DUSK, "BatSpawner applies exported variant")
		_expect(spawned_bat.start_roosted and spawned_bat.state == Bat.State.ROOST, "BatSpawner applies start_roosted")
		_expect(spawned_bat.home_anchor.distance_to(Vector2(3320, -160)) < 1.0, "BatSpawner sets bat home_anchor at spawn point")
		spawned_bat.queue_free()

	var found_in_catalog := false
	for entry: Dictionary in SUMMON_STATION_SCRIPT.MONSTER_CATALOG:
		if entry.get("id") == &"bat" and String(entry.get("scene_path", "")) == "res://scenes/monsters/bat.tscn":
			found_in_catalog = true
			break
	_expect(found_in_catalog, "MonsterSummonStation.MONSTER_CATALOG registers Bat")

	spawner.queue_free()
	await process_frame


# Helpers ---------------------------------------------------------------------

func _spawn_bat(world: Node2D, pos: Vector2, roosted: bool = false) -> Bat:
	var bat := BAT_SCENE.instantiate() as Bat
	bat.start_roosted = roosted
	bat.chirp_sound_enabled = false
	world.add_child(bat)
	bat.global_position = pos
	bat.set_home_anchor(pos)
	return bat


func _spawn_stub_target(world: Node2D, pos: Vector2) -> StubBatTarget:
	var target := StubBatTarget.new()
	world.add_child(target)
	target.global_position = pos
	return target


func _add_floor(world: Node2D) -> void:
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(10000, 100)
	shape.shape = rect
	floor_body.add_child(shape)
	world.add_child(floor_body)
	floor_body.global_position = Vector2(1500, 50)


func _frame_row_y(frames: SpriteFrames, anim: StringName, idx: int) -> float:
	var atlas := frames.get_frame_texture(anim, idx) as AtlasTexture
	return atlas.region.position.y if atlas != null else -1.0


func _frame_col_x(frames: SpriteFrames, anim: StringName, idx: int) -> float:
	var atlas := frames.get_frame_texture(anim, idx) as AtlasTexture
	return atlas.region.position.x if atlas != null else -1.0


func _collect_loot_containers(world: Node2D) -> Array:
	var containers: Array = []
	for child in world.get_children():
		if child is WorldLootContainer:
			containers.append(child)
	return containers


func _find_new_loot_containers(world: Node2D, known: Array) -> Array:
	var fresh: Array = []
	for child in world.get_children():
		if child is WorldLootContainer and not known.has(child) and not child.is_queued_for_deletion():
			fresh.append(child)
	return fresh


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _await_until(predicate: Callable, max_frames: int) -> bool:
	for _i in range(max_frames):
		if predicate.call():
			return true
		await physics_frame
	return predicate.call()


func _cleanup_nodes(nodes: Array) -> void:
	for node in nodes:
		if node != null and is_instance_valid(node):
			node.queue_free()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print("BAT_ENEMY_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error("BAT TEST FAILURE: " + failure)
		print("BAT_ENEMY_RUNTIME_FAILED (%d)" % failures.size())
		quit(1)


class StubBatTarget extends CharacterBody2D:
	var hits: Array = []
	var is_stealthed: bool = false

	func _init() -> void:
		add_to_group("player")
		collision_layer = 2
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 12.0
		shape.shape = circle
		add_child(shape)

	func take_damage(amount: float, _source_position: Vector2, source: Node, knockout: float) -> void:
		hits.append([amount, source, knockout])

	func get_current_health() -> float:
		return 20.0

	func is_hidden_from_monsters() -> bool:
		return is_stealthed

	func can_be_targeted_by_monster() -> bool:
		return not is_stealthed


class StubAttack extends Node2D:
	var damage: float = 1.0
	var knockout_damage: float = 0.0
	var source_owner: Node = null

	func get_damage_source() -> Node:
		return source_owner
