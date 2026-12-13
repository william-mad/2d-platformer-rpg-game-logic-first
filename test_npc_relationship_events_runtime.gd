extends "res://test/native_scene_tree_test.gd"

const NpcScene = preload("res://scenes/creatures/npc/stateful_social_npc.tscn")
const History = preload("res://scripts/systems/npc_relationship_change_history.gd")
const MenuScene = preload("res://ui/pause/pause_menu.tscn")

var _saved_relationships: Dictionary
var _saved_variability_enabled: bool = true


func before_each() -> void:
	_saved_relationships = _relationships().get_save_data()
	_relationships().clear_relationships()
	var favor_variability := root.get_node_or_null("FavorVariabilitySystem")
	if favor_variability != null and favor_variability.get("configuration") != null:
		_saved_variability_enabled = bool(favor_variability.configuration.enabled)
		favor_variability.configuration.enabled = false


func after_each() -> void:
	_relationships().apply_save_data(_saved_relationships)
	var favor_variability := root.get_node_or_null("FavorVariabilitySystem")
	if favor_variability != null and favor_variability.get("configuration") != null:
		favor_variability.configuration.enabled = _saved_variability_enabled


func test_witnessed_monster_and_training_damage_do_not_spend_opinions() -> void:
	var npc := _npc("witness")
	var player := _actor("player")
	var victim := _actor("monster")
	var rel := _relationships()
	rel.set_favor(npc, player, 50.0)
	var before: Dictionary = rel.get_relationship(npc, player)
	var bus := root.get_node("EventBus")
	bus.npc_event_emitted.connect(npc._on_event_bus_event)
	bus.call("_on_damage_dealt", 10.0, player, victim)
	assert_eq(rel.get_relationship(npc, player), before, "monster damage leaves player opinions untouched")
	assert_true(npc.npc_state_machine.is_primary_state(&"ReactToEvent"), "combat still attracts attention")
	bus.npc_event_emitted.disconnect(npc._on_event_bus_event)
	# Also cover authored local and explicit directed reaction dictionaries.
	npc.event_bus_reactions["damage_dealt"] = {
		"scope": "local", "local_stat_delta": {"anger": 8.0},
		"directed_opinion_delta": {"favor": -5.0, "trust": -6.0},
	}
	var broad_anger := float(npc.social_stats.get("anger", 0.0))
	for group in ["monster", "training_dummy"]:
		var target := _actor(group)
		npc._on_event_bus_event(&"damage_dealt", _damage_payload(player, target))
	assert_eq(rel.get_relationship(npc, player), before, "authored reactions respect the same victim rule")
	assert_eq(float(npc.social_stats.get("anger", 0.0)), broad_anger, "helpful combat does not spread broad anger")


func test_harm_to_people_keeps_witness_and_direct_damage_consequences() -> void:
	var npc := _npc("harm_witness")
	var player := _actor("player")
	var attacker := _actor("npc")
	attacker.set_meta(&"npc_location_id", &"harm_attacker")
	var victim := _actor("npc")
	npc._on_event_bus_event(&"damage_dealt", _damage_payload(player, victim))
	assert_eq(_relationships().get_opinion_metric(npc, player, &"trust"), 46.0, "witness still distrusts a person who hurts people")
	npc.take_damage(5.0, Vector2.ZERO, _actor("monster"))
	assert_eq(_relationships().get_favor(npc, player), 50.0, "monster damage never blames player")
	npc.take_damage(15.0, Vector2.ZERO, player)
	assert_eq(_relationships().get_favor(npc, player), 50.0, "PLAYER_NPC_COMBAT_IMMUNE blocks player combat collateral")
	npc.take_damage(15.0, Vector2.ZERO, attacker)
	assert_eq(_relationships().get_favor(npc, attacker), 20.0, "non-immune attacker retains directed collateral penalty")


func test_clamped_damage_still_starts_fight_without_false_change_signals() -> void:
	var npc := _npc("angry")
	var attacker := _actor("npc")
	attacker.set_meta(&"npc_location_id", &"clamped_damage_attacker")
	var rel := _relationships()
	rel.set_favor(npc, attacker, 0.0)
	rel.set_opinion_metric(npc, attacker, &"anger", 100.0)
	var signals: Array[Dictionary] = []
	var callback := func(_owner: Node, _other: Node, changes: Dictionary, _row: Dictionary) -> void:
		signals.append(changes)
	rel.relationship_changed.connect(callback)
	var before_history: Array = rel.get_recent_changes_by_id("angry", "clamped_damage_attacker")
	npc.take_damage(1.0, Vector2.ZERO, attacker)
	assert_true(npc.npc_state_machine.is_primary_state(&"Fight"), "100 anger still triggers Fight at zero favor")
	assert_true(signals.is_empty(), "clamped opinions do not emit fake changes")
	assert_eq(rel.get_recent_changes_by_id("angry", "clamped_damage_attacker"), before_history, "no fake history entry at limits")
	rel.relationship_changed.disconnect(callback)


func test_fear_decay_matches_coarse_and_fine_updates() -> void:
	var rel := _relationships()
	for cooldown in [1.0 / 6.0, 0.0]:
		for id in ["coarse", "fine"]:
			rel.set_opinion_metric_by_id(id, "__player__", &"fear", 100.0)
		rel.decay_fear_for_id("coarse", 1.0, 90.0, cooldown, 5.0, 69.9)
		for index in 60:
			rel.decay_fear_for_id("fine", 1.0 / 60.0, 90.0, cooldown, 5.0, 69.9)
		var coarse: float = rel.get_opinion_metric_by_id("coarse", "__player__", &"fear")
		var fine: float = rel.get_opinion_metric_by_id("fine", "__player__", &"fear")
		assert_true(is_equal_approx(coarse, fine), "panic boundary consumes all elapsed time")
		rel.decay_fear_for_id("coarse", 20.0, 90.0, cooldown, 5.0, 69.9)
		assert_true(is_equal_approx(rel.get_opinion_metric_by_id("coarse", "__player__", &"fear"), 69.9), "long recovery respects the existing floor")


func test_history_records_actual_clamped_changes_and_resets_on_load() -> void:
	var rel := _relationships()
	rel.set_opinion_metric_by_id("mom", "__player__", &"favor", 98.0)
	rel.apply_opinion_deltas_by_id("mom", "__player__", {"favor": 10.0, "trust": -4.0}, "player_talk_dialogue")
	var entries: Array = rel.get_recent_changes_by_id("mom", "__player__")
	assert_eq(entries.size(), 2, "one batch creates one history entry")
	assert_eq(entries[0].metrics[0].delta, 2.0, "history shows actual gain after clamping")
	assert_eq(entries[0].metrics[0].before, 98.0, "history preserves prior value")
	assert_eq(entries[0].metrics[0].after, 100.0, "history preserves resulting value")
	entries[0].metrics[0].after = -999.0
	assert_eq(rel.get_recent_changes_by_id("mom", "__player__")[0].metrics[0].after, 100.0, "returned history cannot mutate stored entries")
	assert_true(rel.get_recent_changes_by_id("mom", "dad").is_empty(), "other subjects never leak into history")
	var save: Dictionary = rel.get_save_data()
	rel.apply_save_data(save)
	assert_true(rel.get_recent_changes_by_id("mom", "__player__").is_empty(), "loading a save starts a fresh event log")
	assert_eq(rel.get_favor_by_id("mom", "__player__"), 100.0, "relationship values survive load unchanged")


func test_history_is_bounded_and_preserves_gossip_speaker() -> void:
	var history := History.new()
	for index in History.MAX_ENTRIES + 10:
		history.record({"favor": -5.0}, {
			"owner_id": "mom", "other_id": "dad", "favor": 20.0,
			"last_reason": "talk_gossip", "last_context": {"actor_id": "maid"},
		}, float(index))
	var entries := history.get_recent("mom", "dad", History.MAX_ENTRIES + 50)
	assert_eq(entries.size(), History.MAX_ENTRIES, "history stays bounded")
	assert_eq(entries[0].actor_id, "maid", "gossip identifies speaker separately from opinion subject")
	assert_true(entries[0].game_hours > entries[-1].game_hours, "newest entries appear first")


func test_character_history_is_optional_and_read_only() -> void:
	var rel := _relationships()
	rel.set_opinion_metric_by_id("mom", "__player__", &"favor", 45.0, "damaged_by_player")
	var before: Dictionary = rel.get_save_data()
	var menu := MenuScene.instantiate() as PauseMenu
	add_child_autofree(menu)
	menu.set_services_for_testing(rel, null)
	menu.show_characters_page()
	menu.select_owner("mom")
	assert_false(menu.recent_changes_panel.visible, "history starts collapsed")
	menu.recent_changes_toggle.button_pressed = true
	assert_true(menu.recent_changes_panel.visible, "history can be opened in the character page")
	assert_eq(menu.recent_changes_list.get_child_count(), 2, "history displays reason and actual change")
	assert_true((menu.recent_changes_list.get_child(0) as Label).text.contains("Player"), "history identifies actor")
	assert_true((menu.recent_changes_list.get_child(1) as Label).text.contains("-5.0"), "history explains the loss")
	assert_eq(rel.get_save_data(), before, "opening and reading history never alters relationships")


func _relationships() -> Node:
	return root.get_node("Relationships")


func _npc(id: String) -> SocialNpc:
	var npc := NpcScene.instantiate() as SocialNpc
	npc.location_id = StringName(id)
	npc.relationship_id = StringName(id)
	npc.use_npc_location_tracking = false
	npc.listen_to_event_bus = false
	add_child_autofree(npc)
	npc.npc_state_machine.value_reactions_enabled = false
	return npc


func _actor(group: String) -> CharacterBody2D:
	var actor := CharacterBody2D.new()
	actor.add_to_group(group)
	if group == "player":
		actor.set_collision_layer_value(2, true)
	add_child_autofree(actor)
	return actor


func _damage_payload(attacker: Node, victim: Node) -> Dictionary:
	return {
		"actor": attacker, "attacker": attacker, "target": victim,
		"scope": &"local", "has_position": true, "position": Vector2.ZERO,
		"radius": 320.0, "amount": 10.0,
	}
