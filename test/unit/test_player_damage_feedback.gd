extends "res://test/native_scene_tree_test.gd"

const PLAYER_SCENE := preload("res://player/player.tscn")

var player: Player


func before_each() -> void:
	var palette_sys := root.get_node_or_null("CharacterPaletteSystem")
	if palette_sys != null and palette_sys.has_method("reset_all"):
		palette_sys.call("reset_all", false)
	player = PLAYER_SCENE.instantiate() as Player
	add_child_autofree(player)


func test_real_damage_flashes_without_overwriting_existing_tint() -> void:
	var dark_tint := Color(0.0, 0.0, 0.0, 1.0)
	player.sprite_2d.self_modulate = dark_tint
	player.movement_sprite.self_modulate = dark_tint

	player.take_damage(1.0)

	assert_true(player.sprite_2d.material is ShaderMaterial, "standing sprite receives the damage flash")
	assert_true(player.movement_sprite.material is ShaderMaterial, "movement sprite receives the damage flash")
	assert_eq(player.sprite_2d.self_modulate, dark_tint, "standing sprite tint remains owned by the scene")
	assert_eq(player.movement_sprite.self_modulate, dark_tint, "movement sprite tint remains owned by the scene")

	player._stop_damage_flash()

	assert_null(player.sprite_2d.material, "standing sprite material is restored")
	assert_null(player.movement_sprite.material, "movement sprite material is restored")
	assert_eq(player.sprite_2d.self_modulate, dark_tint, "standing sprite returns to the dark tint")
	assert_eq(player.movement_sprite.self_modulate, dark_tint, "movement sprite returns to the dark tint")


func test_zero_damage_does_not_start_the_flash() -> void:
	player.take_damage(0.0)

	assert_null(player.sprite_2d.material, "zero damage leaves the standing sprite unchanged")
	assert_null(player.movement_sprite.material, "zero damage leaves the movement sprite unchanged")


func test_practice_impact_preserves_health_mana_and_original_tint() -> void:
	var original_hp := player.hp
	player.mana_amount = player.max_mana
	player.idle_sprite.self_modulate = Color.BLACK
	player.receive_practice_knockdown(player.global_position + Vector2(50, 0))
	assert_eq(player.hp, original_hp, "training does not reduce HP")
	assert_eq(player.mana_amount, player.max_mana, "training does not trigger charged-mana punishment")
	assert_true(player.is_downed, "training uses normal Downed recovery")
	assert_true(player.idle_sprite.material is ShaderMaterial, "nonlethal training deliberately shows hit feedback")
	assert_eq(player.idle_sprite.self_modulate, Color.BLACK, "flash does not overwrite authored tint")
	assert_true(player.velocity.x < 0.0 and player.velocity.y < 0.0, "recoil survives Downed entry")
	player._stop_damage_flash()
	assert_null(player.idle_sprite.material, "flash cleanup restores the material")


func test_disabled_knockout_ignores_practice_impact() -> void:
	player.max_knockout = 0.0
	player.receive_practice_knockdown(player.global_position + Vector2(50, 0))
	assert_false(player.is_downed, "disabled knockout is respected")
	assert_null(player.idle_sprite.material, "ignored impact does not flash")
	assert_eq(player.knockback_timer, 0.0, "ignored impact does not shove the player")
