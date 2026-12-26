extends SceneTree

## Headless runtime verification for the 4 elemental spell upgrades:
## 1. Earth I (Rock): faceted nature/boulder visual + parabolic arc (rises then falls under gravity).
## 2. Earth II (Rock Wall): progressive ground-erupting nature/earth-spike formations as wall travels.
## 3. Fire I (Fireball): light enemy homing toward off-axis enemy ahead + curved trail spine bending its tail,
##    while ignoring immune allies.
## 4. Fire III (Fire Blast): expanded blast radius, brighter additive center light blast,
##    flattened & top-cropped big-explosion, and outward-arcing meteor debris dealing small secondary damage.

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const FIRE_DEBRIS_SCRIPT := preload("res://player/scripts/fire_blast_debris.gd")

var _failures: Array[String] = []


class DummyEnemy:
	extends CharacterBody2D
	var hits: int = 0
	var total_damage: float = 0.0
	var last_damage: float = 0.0
	var last_tags: Array[StringName] = []

	func set_last_damage_tags(value: Array[StringName]) -> void:
		last_tags = value

	func take_damage(amount: float, _point: Vector2, _source: Node, _knockout: float) -> void:
		hits += 1
		last_damage = amount
		total_damage += amount


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var pauses := root.get_node_or_null("PauseSystem")
	var old_hit_stop := true
	if pauses != null:
		old_hit_stop = bool(pauses.hit_stop_enabled)
		pauses.hit_stop_enabled = false

	await _test_earth_rock_boulder_and_arc()
	await _test_earth_wall_progressive_spikes()
	await _test_fireball_homing_and_bent_tail()
	await _test_fire_blast_light_flattened_and_debris()

	if pauses != null:
		pauses.hit_stop_enabled = old_hit_stop
	await process_frame
	_finish()


func _test_earth_rock_boulder_and_arc() -> void:
	var world := Node2D.new()
	world.name = "EarthRockArcWorld"
	root.add_child(world)
	current_scene = world

	var source := Node2D.new()
	world.add_child(source)

	var rock := PlayerSpecialAttackProjectile.new()
	world.add_child(rock)
	rock.set_element(ProgressionIds.MAGIC_ELEMENT_EARTH, &"earth_projectile")
	rock.launch(Vector2(0.0, -34.0), Vector2.RIGHT, source, 15.0, 560.0, 1.1, 17.0, 129, 0.0)
	_expect(rock.is_using_boulder_fx(), "Earth I uses the nature/boulder PixelFx texture")
	_expect(rock.velocity.y < -100.0, "Earth I launches with an upward arc impulse (vy=%s)" % str(rock.velocity.y))

	var start_y := rock.global_position.y
	var min_y := start_y
	for _i in range(10):
		await physics_frame
		if is_instance_valid(rock):
			min_y = minf(min_y, rock.global_position.y)
	_expect(min_y < start_y - 10.0, "Earth I visibly rises above its cast height during the upward arc")

	for _i in range(28):
		await physics_frame
	_expect(is_instance_valid(rock) and rock.velocity.y > 100.0 and rock.global_position.y > min_y + 20.0, "Earth I arcs downward cleanly under gravity")
	_expect(is_instance_valid(rock) and rock.get_trail_points().size() >= 4, "Earth I records parabolic trail points")

	world.queue_free()
	await process_frame


func _test_earth_wall_progressive_spikes() -> void:
	var world := Node2D.new()
	world.name = "EarthWallSpikesWorld"
	root.add_child(world)
	current_scene = world

	var source := Node2D.new()
	world.add_child(source)

	var wall := PlayerSpecialAttackWall.new()
	world.add_child(wall)
	wall.set_element(ProgressionIds.MAGIC_ELEMENT_EARTH, &"earth_wall")
	wall.launch(Vector2.ZERO, Vector2.RIGHT, source, 25.0, 320.0, 0.9, 0.35, Vector2(17.0, 35.0), Vector2(68.0, 140.0), 460.0, 129, 0.0)
	_expect(wall.get_spawned_earth_spike_count() == 1, "Earth II erupts an initial ground earth-spike on cast")

	for _i in range(32):
		await physics_frame

	var spikes: Array[PixelFxPlayer] = []
	for child in world.get_children():
		if child is PixelFxPlayer and (child as PixelFxPlayer).current_effect_id == &"nature/earth-spike":
			spikes.append(child as PixelFxPlayer)

	_expect(wall.get_spawned_earth_spike_count() >= 3, "Earth II progressively spawns multiple ground spikes as it advances (got %d)" % wall.get_spawned_earth_spike_count())
	_expect(spikes.size() >= 3, "World contains spawned nature/earth-spike PixelFxPlayer nodes (got %d)" % spikes.size())
	if spikes.size() >= 3:
		_expect(spikes[spikes.size() - 1].global_position.x > spikes[0].global_position.x + 60.0, "Progressive earth spikes advance forward along the ground")
		_expect(spikes[spikes.size() - 1].scale.y > spikes[0].scale.y, "Progressive earth spikes grow progressively taller as the wave advances")

	world.queue_free()
	await process_frame


func _test_fireball_homing_and_bent_tail() -> void:
	var world := Node2D.new()
	world.name = "FireballHomingWorld"
	root.add_child(world)
	current_scene = world

	var source := Node2D.new()
	world.add_child(source)

	# Place an off-axis enemy above the horizontal fire line (a straight shot would miss it!).
	var enemy := _spawn_enemy(world, Vector2(210.0, -110.0))
	await physics_frame

	var fb := PlayerSpecialAttackProjectile.new()
	world.add_child(fb)
	fb.set_element(ProgressionIds.MAGIC_ELEMENT_FIRE, &"fire_bolt")
	fb.launch(Vector2(0.0, -34.0), Vector2.RIGHT, source, 16.5, 644.0, 1.1, 17.0, 129, 0.0)

	var max_upward_dir_y := 0.0
	var max_trail_count := 0
	var hit_enemy := false
	for _i in range(36):
		await physics_frame
		if is_instance_valid(fb):
			max_upward_dir_y = minf(max_upward_dir_y, fb.direction.y)
			max_trail_count = maxi(max_trail_count, fb.get_trail_points().size())
		if enemy.hits > 0:
			hit_enemy = true
			break

	_expect(max_upward_dir_y < -0.15, "Fireball lightly curves upward toward off-axis enemy ahead (min dir.y=%.3f)" % max_upward_dir_y)
	_expect(max_trail_count >= 5, "Fireball records multi-point curved trail spine for bending tail (pts=%d)" % max_trail_count)
	_expect(hit_enemy, "Light homing enables Fireball to connect with an off-axis target ahead")

	# Verify a fireball does NOT steer toward enemies behind it.
	var behind_enemy := _spawn_enemy(world, Vector2(-150.0, -110.0))
	enemy.queue_free()
	await process_frame
	var fb2 := PlayerSpecialAttackProjectile.new()
	world.add_child(fb2)
	fb2.set_element(ProgressionIds.MAGIC_ELEMENT_FIRE, &"fire_bolt")
	fb2.launch(Vector2(0.0, -34.0), Vector2.RIGHT, source, 16.5, 644.0, 0.6, 17.0, 129, 0.0)
	for _i in range(12):
		await physics_frame
	_expect(is_instance_valid(fb2) and absf(fb2.direction.y) < 0.01 and fb2.get_homing_target() == null, "Fireball does not U-turn toward targets behind it")
	behind_enemy.queue_free()

	world.queue_free()
	await process_frame


func _test_fire_blast_light_flattened_and_debris() -> void:
	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	var world := Node2D.new()
	world.name = "FireBlastUpgradeWorld"
	root.add_child(world)
	current_scene = world

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(0.0, 0.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	if progression != null:
		progression.reset_progression(false)
		progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0)
		progression.add_skill_xp(ProgressionIds.DOMAIN_MAGIC, 140)
		progression.add_ability_points(10, &"test.fire_blast")
		for book_id in [ProgressionIds.BOOK_FIRE_1, ProgressionIds.BOOK_FIRE_2, ProgressionIds.BOOK_FIRE_3]:
			progression.discover_book(book_id)
		progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_1)
		progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_2)
		progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_3)
		progression.set_active_magic_loadout(1)

	# Place an enemy at x=420 (OUTSIDE old 360px radius, INSIDE expanded 470px Fire Blast radius!).
	var expanded_enemy := _spawn_enemy(world, Vector2(420.0, -24.0))
	await physics_frame

	var sp3 := player.get_node("States/SpecialAttack3") as PlayerSpecialAttack
	sp3.enter()
	sp3.spawn_tier_3_burst()

	var burst: PlayerSpecialAttackBurst = null
	var explosion_fx: PixelFxPlayer = null
	var fire_ring_fx: PixelFxPlayer = null
	var light_fx: PixelFxPlayer = null
	var debris_list: Array = []
	for child in world.get_children():
		if child is PlayerSpecialAttackBurst:
			burst = child as PlayerSpecialAttackBurst
		elif child is PixelFxPlayer:
			var pfx := child as PixelFxPlayer
			if pfx.current_effect_id == &"explosions/big-explosion":
				explosion_fx = pfx
			elif pfx.current_effect_id == &"fire/fire-ring":
				fire_ring_fx = pfx
			elif pfx.current_effect_id == &"explosions/nuke":
				light_fx = pfx
		elif child.get_script() == FIRE_DEBRIS_SCRIPT:
			debris_list.append(child)

	_expect(burst != null and burst.radius >= 450.0, "Fire III uses expanded blast radius (got %.1f)" % (burst.radius if burst != null else 0.0))
	_expect(expanded_enemy.hits >= 1, "Expanded Fire III blast radius hits enemy at 420px")
	_expect(explosion_fx != null and explosion_fx.scale.x > explosion_fx.scale.y * 2.0, "Fire III big-explosion is flattened wide and low (scale=%s)" % str(explosion_fx.scale if explosion_fx != null else Vector2.ZERO))
	_expect(explosion_fx != null and explosion_fx.global_position.y >= player.global_position.y, "Flattened Fire III big-explosion stays grounded at floor baseline")
	_expect(fire_ring_fx != null and fire_ring_fx.scale.x > fire_ring_fx.scale.y * 4.0, "Fire III fire-ring is flattened to a side-view floor band (scale=%s)" % str(fire_ring_fx.scale if fire_ring_fx != null else Vector2.ZERO))
	_expect(light_fx != null, "Fire III spawns a bright additive center light blast dome (explosions/nuke)")
	_expect(debris_list.size() >= 4, "Fire III Pulse 1 launches arcing meteor debris out of the blast (got %d)" % debris_list.size())

	# Verify debris launches UP and OUTWARD from the blast center and deals strictly smaller debris damage!
	if not debris_list.is_empty() and burst != null:
		var has_left := false
		var has_right := false
		var all_rising := true
		for d in debris_list:
			if d.velocity.x < -100.0:
				has_left = true
			if d.velocity.x > 100.0:
				has_right = true
			if d.velocity.y >= -100.0:
				all_rising = false
		_expect(has_left and has_right and all_rising, "Debris meteors launch upward and outward left & right from the blast center")
		_expect(debris_list[0].damage < burst.damage * 0.45 and debris_list[0].damage >= 2.0, "Debris deals small secondary damage (debris=%.1f vs blast=%.1f)" % [debris_list[0].damage, burst.damage])

	# Verify a falling debris meteor actually hits an isolated enemy and deals small debris damage!
	var debris_target := _spawn_enemy(world, Vector2(1800.0, -30.0))
	var test_debris: Area2D = FIRE_DEBRIS_SCRIPT.new()
	world.add_child(test_debris)
	test_debris.call("launch", Vector2(1760.0, -80.0), Vector2(220.0, 220.0), player, 4.0, 1120.0, 1.5, 129, 0.0)
	for _i in range(25):
		await physics_frame
		if debris_target.hits > 0:
			break
	_expect(debris_target.hits == 1 and is_equal_approx(debris_target.last_damage, 4.0), "Falling FireBlastDebris connects and deals small debris damage (hits=%d, dmg=%.1f)" % [debris_target.hits, debris_target.last_damage])
	_expect(&"debris" in debris_target.last_tags, "FireBlastDebris tags its damage as debris")

	# Advance past Pulse 2 to verify the second debris volley also launches.
	await create_timer(0.22).timeout
	_expect(burst != null and burst.get_spawned_debris_count() >= 6, "Fire III launches both volleys of outward meteor debris (total=%d)" % (burst.get_spawned_debris_count() if burst != null else 0))

	if progression != null:
		progression.reset_progression(false)
	world.queue_free()
	await process_frame


func _spawn_enemy(world: Node2D, pos: Vector2) -> DummyEnemy:
	var enemy := DummyEnemy.new()
	enemy.position = pos
	enemy.collision_layer = 0
	enemy.collision_mask = 0
	enemy.add_to_group(&"monsters")
	var hurtbox := Damage_Area.new()
	hurtbox.hit_sound_enabled = false
	hurtbox.collision_layer = 128
	hurtbox.collision_mask = 0
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(36.0, 56.0)
	cs.shape = rect
	hurtbox.add_child(cs)
	enemy.add_child(hurtbox)
	world.add_child(enemy)
	return enemy


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("ELEMENTAL_SPELL_UPGRADES_RUNTIME_OK")
		quit(0)
		return
	for f in _failures:
		push_error("FAIL: %s" % f)
	quit(1)
