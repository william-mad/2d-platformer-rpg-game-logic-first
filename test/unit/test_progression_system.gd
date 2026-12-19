extends "res://test/native_scene_tree_test.gd"

var ProgressionSystemClass := preload("res://scripts/progression/progression_system.gd")

var progression: GameProgressionSystem


func before_each() -> void:
	progression = ProgressionSystemClass.new()
	add_child_autofree(progression)
	progression.load_definitions()
	progression.reset_progression(false)


func test_combat_mastery_curve_and_rank_signal() -> void:
	var ranks: Array = []
	progression.skill_rank_changed.connect(func(domain: StringName, rank: int, previous: int) -> void:
		ranks.append([domain, rank, previous])
	)
	assert_eq(progression.get_skill_rank(&"unarmed"), 1, "unarmed starts at rank one")
	assert_true(is_equal_approx(progression.get_attack_rate(&"unarmed"), 1.0), "baseline rate")
	progression.add_skill_xp(&"unarmed", 49)
	assert_eq(ranks.size(), 0, "no rank signal below threshold")
	progression.add_skill_xp(&"unarmed", 1)
	assert_eq(ranks, [[&"unarmed", 2, 1]], "one threshold event")
	progression.add_skill_xp(&"unarmed", 450)
	assert_eq(progression.get_skill_rank(&"unarmed"), 5, "500 mastery XP reaches rank five")
	assert_true(is_equal_approx(progression.get_attack_rate(&"unarmed"), 1.15), "rank five reaches capped rate")
	progression.add_skill_xp(&"unarmed", 100000)
	assert_true(is_equal_approx(progression.get_attack_rate(&"unarmed"), 1.15), "XP beyond cap cannot increase speed")
	assert_eq(progression.get_global_xp(), 0, "mastery does not grant extra global XP")
	assert_eq(progression.get_skill_xp(&"magic"), 0, "mastery does not grant magic XP")


func test_combat_mastery_save_compatibility_and_other_disciplines() -> void:
	var sword := CombatDisciplineDefinition.new()
	sword.id = &"sword"
	sword.display_name = "Sword"
	sword.rank_xp_thresholds = [0, 20, 80]
	sword.maximum_attack_rate = 1.1
	progression.skill_domain_definitions["sword"] = sword
	progression.add_skill_xp(&"sword", 80)
	progression.add_skill_xp(&"unarmed", 150)
	assert_eq(progression.get_skill_rank(&"sword"), 3, "new discipline uses the same rank API")
	assert_true(is_equal_approx(progression.get_attack_rate(&"sword"), 1.1), "independent speed tuning")
	var snapshot := progression.get_save_data()
	progression.reset_progression()
	progression.apply_save_data(snapshot)
	assert_eq(progression.get_skill_rank(&"unarmed"), 3, "rank derives from restored XP")
	assert_eq(progression.get_skill_xp(&"sword"), 80, "registered future disciplines round-trip")
	progression.apply_save_data({"global_xp": 100, "skill_xp": {"combat": 400}})
	assert_eq(progression.get_skill_xp(&"unarmed"), 0, "legacy combat XP is not invented unarmed XP")
	assert_eq(progression.get_global_xp(), 100, "legacy global XP is preserved")
	assert_true(is_equal_approx(progression.get_attack_rate(&""), 1.0), "untyped attacks are neutral")
	assert_true(is_equal_approx(progression.get_attack_rate(&"magic"), 1.0), "existing magic timing unchanged")


func test_combat_mastery_definition_validation() -> void:
	var definition := CombatDisciplineDefinition.new()
	definition.id = &"test"
	assert_true(definition.is_valid_definition(), "valid default mastery curve")
	definition.rank_xp_thresholds = [0, 20, 20]
	assert_false(definition.is_valid_definition(), "duplicate thresholds are rejected")
	definition.rank_xp_thresholds = [5, 20]
	assert_false(definition.is_valid_definition(), "rank one must start at zero")
	definition.rank_xp_thresholds = [0, 20]
	definition.maximum_attack_rate = 9.0
	assert_true(is_equal_approx(definition.get_attack_rate_for_xp(20), 1.2), "hand-edited rates still have safety cap")


func test_global_xp_increases_and_recalculates_level() -> void:
	var level_events := []
	progression.global_level_changed.connect(func(level: int, previous_level: int) -> void:
		level_events.append([level, previous_level])
	)

	assert_true(progression.add_global_xp(60, &"test.global"), "global XP can be awarded")
	assert_eq(progression.get_global_xp(), 60, "global XP stores the awarded amount")
	assert_eq(progression.get_global_level(), 2, "60 XP reaches level 2 on the default curve")
	assert_true(level_events.size() >= 1, "level change signal fires during recalculation")


func test_damage_increases_by_fifty_percent_per_level() -> void:
	assert_true(is_equal_approx(progression.get_damage_multiplier(), 1.0), "level 1 uses base damage")
	progression.add_global_xp(60, &"test.damage")
	assert_eq(progression.get_global_level(), 2, "damage check reaches level 2")
	assert_true(is_equal_approx(progression.get_damage_multiplier(), 1.5), "level 2 adds fifty percent damage")
	assert_true(is_equal_approx(progression.level_curve.get_damage_multiplier(10), 5.5), "level 10 damage is additive")


func test_dash_auto_unlocks_at_level_four() -> void:
	assert_false(progression.is_ability_unlocked(ProgressionIds.ABILITY_DASH), "dash starts locked")
	progression.add_global_xp(349, &"test.dash")
	assert_eq(progression.get_global_level(), 3, "dash remains locked below level 4")
	assert_false(progression.is_ability_unlocked(ProgressionIds.ABILITY_DASH), "level 3 cannot dash")
	progression.add_global_xp(1, &"test.dash")
	assert_eq(progression.get_global_level(), 4, "dash unlock check reaches level 4")
	assert_true(progression.is_ability_unlocked(ProgressionIds.ABILITY_DASH), "dash auto-unlocks at level 4")


func test_skill_xp_is_independent_from_global_level() -> void:
	progression.add_skill_xp(ProgressionIds.DOMAIN_MAGIC, 40, &"test.skill")

	assert_eq(progression.get_skill_xp(ProgressionIds.DOMAIN_MAGIC), 40, "magic skill XP increases")
	assert_eq(progression.get_global_level(), 1, "skill XP does not change global level")


func test_abilities_remain_locked_until_requirements_are_met() -> void:
	assert_false(progression.is_ability_unlocked(ProgressionIds.ABILITY_WORK_EFFICIENCY), "work efficiency starts locked")
	assert_false(progression.can_unlock_ability(ProgressionIds.ABILITY_WORK_EFFICIENCY), "missing work XP blocks unlock")
	assert_false(progression.get_locked_reason(ProgressionIds.ABILITY_WORK_EFFICIENCY).is_empty(), "locked reason explains the missing requirement")


func test_ability_auto_unlocks_when_skill_requirement_is_met() -> void:
	progression.add_skill_xp(ProgressionIds.DOMAIN_WORK, 200, &"test.work")

	assert_true(progression.is_ability_unlocked(ProgressionIds.ABILITY_WORK_EFFICIENCY), "work efficiency auto-unlocks at 200 work XP")


func test_manual_ability_unlock_respects_prerequisites() -> void:
	assert_false(progression.is_ability_unlocked(ProgressionIds.ABILITY_BASIC_MAGIC), "basic magic starts sealed until Magic Class")
	assert_false(progression.unlock_ability(ProgressionIds.ABILITY_MANA_FOCUS), "mana focus needs awakening, mana XP, and AP")

	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0, {"tags": ["class"]})
	assert_true(progression.is_ability_unlocked(ProgressionIds.ABILITY_BASIC_MAGIC), "Magic Class XP unlocks Mana Awakening")
	assert_eq(progression.get_ability_points(), 1, "Mana Awakening awards 1 Ability Point")
	assert_false(progression.unlock_ability(ProgressionIds.ABILITY_MANA_FOCUS), "mana focus still needs mana XP")

	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 75, &"test.mana")
	assert_true(progression.unlock_ability(ProgressionIds.ABILITY_MANA_FOCUS), "manual unlock succeeds once all requirements are met")
	assert_true(progression.is_ability_unlocked(ProgressionIds.ABILITY_MANA_FOCUS), "manual unlock is stored")
	assert_eq(progression.get_ability_points(), 0, "manual unlock spends its Ability Point cost")


func test_save_snapshot_and_restore_preserves_progression() -> void:
	progression.add_global_xp(160, &"test.save")
	progression.add_skill_xp(ProgressionIds.DOMAIN_MAGIC, 100, &"test.save")
	progression.add_skill_xp(ProgressionIds.DOMAIN_CLASS, 2, &"test.save")
	progression.discover_book(ProgressionIds.BOOK_EARTH_PROJECTILE)
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 25.0, {"tags": ["class"]})
	var snapshot := progression.get_save_data()
	var summary: Dictionary = snapshot["summary"]

	assert_eq(int(summary["global_xp"]), 160, "save summary stores global XP")
	assert_eq(int(summary["global_level"]), 3, "save summary stores level")
	assert_eq(int(summary["xp_into_level"]), 10, "save summary stores XP into the current level")
	assert_eq(int(summary["xp_for_next_level"]), 200, "save summary stores XP needed for the next level")

	var restored: GameProgressionSystem = ProgressionSystemClass.new()
	add_child_autofree(restored)
	restored.load_definitions()
	restored.apply_save_data(snapshot)

	assert_eq(restored.get_global_xp(), 160, "global XP restores")
	assert_eq(restored.get_global_level(), 3, "level restores by recalculating from XP")
	assert_eq(restored.get_skill_xp(ProgressionIds.DOMAIN_MAGIC), 100, "skill XP restores")
	assert_true(restored.is_ability_unlocked(ProgressionIds.ABILITY_BASIC_MAGIC), "unlocked abilities restore")
	assert_true(restored.has_discovered_book(ProgressionIds.BOOK_EARTH_PROJECTILE), "discovered books restore")
	assert_eq(restored.get_ability_points(), progression.get_ability_points(), "ability points restore")
	assert_eq(float(restored.get_save_data()["time_reward_pending_seconds"][String(ProgressionIds.REWARD_MAGIC_CLASS_TIME)]), 25.0, "time reward remainder restores")


func test_slime_kill_reward_grants_expected_xp() -> void:
	assert_true(progression.award_reward(ProgressionIds.REWARD_SLIME_KILL, {"attack_tags": ["magic"]}), "slime reward applies")

	assert_eq(progression.get_global_xp(), 3, "slime kill gives global XP")
	assert_eq(progression.get_skill_xp(ProgressionIds.DOMAIN_COMBAT), 5, "slime kill gives combat XP")
	assert_eq(progression.get_skill_xp(ProgressionIds.DOMAIN_MAGIC), 3, "magic-tagged slime kill gives magic XP")


func test_class_time_xp_batches_by_minute() -> void:
	assert_false(progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 30.0, {"tags": ["class"]}), "partial minute only accumulates")
	assert_eq(progression.get_skill_xp(ProgressionIds.DOMAIN_CLASS), 0, "no class XP before a full minute")

	assert_true(progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 30.0, {"tags": ["class"]}), "full minute awards")
	assert_eq(progression.get_skill_xp(ProgressionIds.DOMAIN_CLASS), 2, "class XP is awarded once per minute")
	assert_eq(progression.get_skill_xp(ProgressionIds.DOMAIN_MAGIC), 3, "magic class XP is awarded once per minute")
	assert_eq(progression.get_skill_xp(ProgressionIds.DOMAIN_MANA), 1, "mana class XP is awarded once per minute")
