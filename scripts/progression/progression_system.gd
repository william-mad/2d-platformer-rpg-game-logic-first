class_name GameProgressionSystem extends Node

signal global_xp_changed(current_xp: int, delta: int, source_id: StringName, context: Dictionary)
signal global_level_changed(current_level: int, previous_level: int)
signal skill_xp_changed(domain_id: StringName, current_xp: int, delta: int, source_id: StringName, context: Dictionary)
signal skill_rank_changed(domain_id: StringName, current_rank: int, previous_rank: int)
signal progression_restored()
signal ability_unlocked(ability_id: StringName, definition: AbilityDefinition)
signal ability_points_changed(current_points: int, delta: int, source_id: StringName)
signal book_discovered(book_id: StringName)
signal mana_awakened()
signal reward_applied(reward_id: StringName, context: Dictionary)
signal active_magic_loadout_changed(slot_index: int, loadout: Dictionary)
signal magic_loadout_updated(slot_index: int, loadout: Dictionary)

const SAVE_VERSION: int = 3
const MAGIC_LOADOUT_COUNT: int = ProgressionIds.MAGIC_LOADOUT_SLOT_COUNT
const MAGIC_ELEMENT_COLORS := {
	&"earth": Color(0.42, 0.78, 0.44, 1.0),
	&"fire": Color(0.96, 0.44, 0.18, 1.0),
	&"arcane": Color(0.32, 0.84, 0.88, 1.0),
	&"hybrid": Color(0.68, 0.48, 0.96, 1.0),
	&"empty": Color(0.48, 0.52, 0.56, 1.0),
}
const BOOK_DISPLAY_NAMES := {
	"tome_earth_projectile": "Stonecast Primer",
	"tome_earth_wall": "Bulwark Codex",
	"tome_earth_burst": "Tectonic Grimoire",
	"tome_fire_1": "Ember Spark Primer",
	"tome_fire_2": "Cinder Pillar Codex",
	"tome_fire_3": "Solar Inferno Grimoire",
}

@export_file("*.tres") var level_curve_path: String = "res://data/progression/level_curve_default.tres"
@export_dir var skill_domains_dir: String = "res://data/progression/skill_domains"
@export_dir var abilities_dir: String = "res://data/progression/abilities"
@export_dir var xp_rewards_dir: String = "res://data/progression/xp_rewards"
@export var load_definitions_on_ready: bool = true

var level_curve: GlobalLevelCurve
var global_xp: int = 0
var global_level: int = 1
var skill_xp: Dictionary = {}

var skill_domain_definitions: Dictionary = {}
var ability_definitions: Dictionary = {}
var xp_reward_definitions: Dictionary = {}
var unlocked_ability_ids: Dictionary = {}
var claimed_reward_ids: Dictionary = {}
var discovered_book_ids: Dictionary = {}
var ability_points: int = 0
var spent_ability_points: int = 0
var awarded_ability_point_milestones: Dictionary = {}
var magic_loadouts: Array[Dictionary] = []
var active_magic_loadout_index: int = 0

var _time_reward_pending_seconds: Dictionary = {}
var _reward_cooldown_until_msec: Dictionary = {}
var _warned_messages: Dictionary = {}
var _refreshing_auto_unlocks: bool = false
var _applying_save_data: bool = false
var _resetting_progression: bool = false


func _ready() -> void:
	_ensure_magic_loadouts_initialized()
	if load_definitions_on_ready:
		load_definitions()
	_reset_level_to_curve_start_if_needed()
	refresh_auto_unlocks()
	# Only the autoload consumes live combat; independent test/editor instances do not.
	if get_node_or_null("/root/ProgressionSystem") == self:
		get_node("/root/DamageEvents").attack_confirmed.connect(_on_attack_confirmed)


func load_definitions() -> void:
	skill_domain_definitions.clear()
	ability_definitions.clear()
	xp_reward_definitions.clear()

	if not level_curve_path.is_empty() and ResourceLoader.exists(level_curve_path):
		var loaded_curve := load(level_curve_path) as GlobalLevelCurve
		if loaded_curve != null:
			level_curve = loaded_curve
		else:
			_warn_once("level_curve.invalid", "Progression level curve is not a GlobalLevelCurve: %s" % level_curve_path)
	else:
		_warn_once("level_curve.missing", "Progression level curve is missing: %s" % level_curve_path)

	_load_definition_dir(skill_domains_dir, &"skill_domain")
	_load_definition_dir(abilities_dir, &"ability")
	_load_definition_dir(xp_rewards_dir, &"xp_reward")
	if not skill_domains_dir.is_empty() and skill_domain_definitions.is_empty():
		_warn_once(
			"dir.skill_domain.empty.%s" % skill_domains_dir,
			"Progression system found no valid skill domain definitions in resource directory: %s"
			% skill_domains_dir
		)
	if not abilities_dir.is_empty() and ability_definitions.is_empty():
		_warn_once(
			"dir.ability.empty.%s" % abilities_dir,
			"Progression system found no valid ability definitions in resource directory: %s"
			% abilities_dir
		)
	if not xp_rewards_dir.is_empty() and xp_reward_definitions.is_empty():
		_warn_once(
			"dir.xp_reward.empty.%s" % xp_rewards_dir,
			"Progression system found no valid XP reward definitions in resource directory: %s"
			% xp_rewards_dir
		)
	recalculate_level()
	refresh_auto_unlocks()


func reset_progression(emit_changes: bool = false) -> void:
	_resetting_progression = true
	var previous_xp := global_xp
	var previous_level := global_level
	var previous_points := ability_points
	global_xp = 0
	global_level = _get_starting_level()
	skill_xp.clear()
	unlocked_ability_ids.clear()
	claimed_reward_ids.clear()
	discovered_book_ids.clear()
	ability_points = 0
	spent_ability_points = 0
	awarded_ability_point_milestones.clear()
	_reset_magic_loadouts()
	_time_reward_pending_seconds.clear()
	_reward_cooldown_until_msec.clear()

	if emit_changes:
		if previous_xp != global_xp:
			global_xp_changed.emit(global_xp, global_xp - previous_xp, &"reset", {})
		if previous_level != global_level:
			global_level_changed.emit(global_level, previous_level)
		if previous_points != ability_points:
			ability_points_changed.emit(ability_points, ability_points - previous_points, &"reset")

	refresh_auto_unlocks()
	_resetting_progression = false
	progression_restored.emit()


func add_global_xp(amount: int, source_id: StringName = &"", context: Dictionary = {}) -> bool:
	var safe_amount := maxi(amount, 0)
	if safe_amount <= 0:
		return false

	global_xp += safe_amount
	global_xp_changed.emit(global_xp, safe_amount, source_id, context.duplicate(true))
	recalculate_level()
	refresh_auto_unlocks()
	return true


func get_global_xp() -> int:
	return global_xp


func get_global_level() -> int:
	return global_level


func get_xp_required_for_level(level: int) -> int:
	if level_curve == null:
		return 0

	return level_curve.get_xp_required_for_level(level)


func recalculate_level() -> void:
	var previous_level := global_level
	if level_curve == null:
		global_level = 1
	else:
		global_level = level_curve.get_level_for_xp(global_xp)

	if previous_level != global_level:
		if global_level > previous_level and not _applying_save_data and not _resetting_progression:
			for level_reached in range(previous_level + 1, global_level + 1):
				award_ability_point_milestone(
					StringName("level:%d" % level_reached),
					1,
					&"level_up"
				)
		global_level_changed.emit(global_level, previous_level)


func get_damage_multiplier() -> float:
	if level_curve == null:
		return 1.0

	return level_curve.get_damage_multiplier(global_level)


func get_max_hp_bonus() -> int:
	if level_curve == null:
		return 0

	return level_curve.get_max_hp_bonus(global_level)


func get_max_mana_bonus() -> int:
	if level_curve == null:
		return 0

	return level_curve.get_max_mana_bonus(global_level)


func add_skill_xp(domain_id: StringName, amount: int, source_id: StringName = &"", context: Dictionary = {}) -> bool:
	if not _is_known_domain(domain_id):
		_warn_unknown_domain(domain_id)
		return false

	var safe_amount := maxi(amount, 0)
	if safe_amount <= 0:
		return false

	var key := _id_key(domain_id)
	var current := int(skill_xp.get(key, 0))
	var previous_rank := get_skill_rank(domain_id)
	var updated := current + safe_amount
	skill_xp[key] = updated
	skill_xp_changed.emit(domain_id, updated, safe_amount, source_id, context.duplicate(true))
	_emit_skill_rank_change(domain_id, previous_rank)
	refresh_auto_unlocks()
	return true


func get_skill_xp(domain_id: StringName) -> int:
	if not _is_known_domain(domain_id):
		_warn_unknown_domain(domain_id)
		return 0

	return int(skill_xp.get(_id_key(domain_id), 0))


func set_skill_xp(domain_id: StringName, amount: int) -> bool:
	if not _is_known_domain(domain_id):
		_warn_unknown_domain(domain_id)
		return false

	var key := _id_key(domain_id)
	var previous := int(skill_xp.get(key, 0))
	var previous_rank := get_skill_rank(domain_id)
	var updated := maxi(amount, 0)
	if previous == updated:
		return true

	skill_xp[key] = updated
	skill_xp_changed.emit(domain_id, updated, updated - previous, &"set", {})
	_emit_skill_rank_change(domain_id, previous_rank)
	refresh_auto_unlocks()
	return true


func has_skill_xp(domain_id: StringName, amount: int) -> bool:
	return get_skill_xp(domain_id) >= maxi(amount, 0)


func get_combat_discipline(domain_id: StringName) -> CombatDisciplineDefinition:
	return skill_domain_definitions.get(String(domain_id)) as CombatDisciplineDefinition


func get_skill_rank(domain_id: StringName) -> int:
	var discipline := get_combat_discipline(domain_id)
	return discipline.get_rank_for_xp(get_skill_xp(domain_id)) if discipline != null else 1


func get_attack_rate(domain_id: StringName) -> float:
	var discipline := get_combat_discipline(domain_id)
	return discipline.get_attack_rate_for_xp(get_skill_xp(domain_id)) if discipline != null else 1.0


func get_discipline_summary(domain_id: StringName) -> Dictionary:
	var discipline := get_combat_discipline(domain_id)
	if discipline == null:
		return {}
	var xp := get_skill_xp(domain_id)
	var rank := discipline.get_rank_for_xp(xp)
	var maximum := rank >= discipline.rank_xp_thresholds.size()
	return {
		"id": domain_id, "display_name": discipline.display_name, "xp": xp,
		"rank": rank, "max_rank": maximum, "attack_rate": get_attack_rate(domain_id),
		"next_rank_xp": -1 if maximum else discipline.rank_xp_thresholds[rank],
	}


func _emit_skill_rank_change(domain_id: StringName, previous_rank: int) -> void:
	var rank := get_skill_rank(domain_id)
	if rank != previous_rank:
		skill_rank_changed.emit(domain_id, rank, previous_rank)


func _on_attack_confirmed(amount: float, attacker: Node, target: Node, context: Dictionary) -> void:
	if amount <= 0.0 or not is_instance_valid(attacker) or not attacker.is_in_group(&"player"):
		return
	if not is_instance_valid(target) or get_tree().paused:
		return
	var flow := get_node_or_null("/root/GameplayFlow")
	if flow != null and flow.is_world_progression_locked():
		return
	var discipline_id := StringName(context.get("discipline_id", &""))
	var discipline := get_combat_discipline(discipline_id)
	if discipline == null:
		return
	var practice := target.is_in_group(&"training_dummy")
	var xp := discipline.practice_xp_per_hit if practice else discipline.combat_xp_per_hit
	var reward_context := context.duplicate(true)
	reward_context["practice"] = practice
	# This does NOT pay global/combat/magic XP again. Each discipline owns its budget.
	add_skill_xp(discipline_id, xp, &"combat.confirmed_hit", reward_context)


func get_ability_points() -> int:
	return ability_points


func get_spent_ability_points() -> int:
	return spent_ability_points


func add_ability_points(amount: int, source_id: StringName = &"") -> bool:
	var safe_amount := maxi(amount, 0)
	if safe_amount <= 0:
		return false
	ability_points += safe_amount
	ability_points_changed.emit(ability_points, safe_amount, source_id)
	return true


func award_ability_point_milestone(
	milestone_id: StringName,
	amount: int = 1,
	source_id: StringName = &"milestone"
) -> bool:
	var key := _id_key(milestone_id)
	if key.is_empty() or awarded_ability_point_milestones.has(key):
		return false
	var safe_amount := maxi(amount, 0)
	if safe_amount <= 0:
		return false
	awarded_ability_point_milestones[key] = true
	return add_ability_points(safe_amount, source_id)


func has_ability_point_milestone(milestone_id: StringName) -> bool:
	return awarded_ability_point_milestones.has(_id_key(milestone_id))


func discover_book(book_id: StringName) -> bool:
	var key := _id_key(book_id)
	if key.is_empty() or discovered_book_ids.has(key):
		return false
	discovered_book_ids[key] = true
	book_discovered.emit(book_id)
	refresh_auto_unlocks()
	return true


func has_discovered_book(book_id: StringName) -> bool:
	var key := _id_key(book_id)
	return not key.is_empty() and discovered_book_ids.has(key)


func get_discovered_book_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key in _dictionary_keys_as_strings(discovered_book_ids):
		ids.append(StringName(key))
	return ids


func get_book_display_name(book_id: StringName) -> String:
	var key := _id_key(book_id)
	if key.is_empty():
		return ""
	if BOOK_DISPLAY_NAMES.has(key):
		return String(BOOK_DISPLAY_NAMES[key])
	return key.replace("_", " ").capitalize()


func get_total_known_book_count() -> int:
	var known_books: Dictionary = {}
	for raw_def in ability_definitions.values():
		var definition := raw_def as AbilityDefinition
		if definition != null and definition.required_book_id != &"":
			known_books[_id_key(definition.required_book_id)] = true
	return known_books.size()


func is_mana_awakened() -> bool:
	return is_ability_unlocked(ProgressionIds.ABILITY_BASIC_MAGIC)


func get_mana_vessel_tier() -> int:
	if not is_mana_awakened():
		return 0
	if is_ability_unlocked(ProgressionIds.ABILITY_MANA_UNLOCK_3):
		return 3
	if is_ability_unlocked(ProgressionIds.ABILITY_MANA_UNLOCK_2):
		return 2
	return 1


func is_ability_revealed(ability_id: StringName) -> bool:
	var key := _id_key(ability_id)
	if unlocked_ability_ids.has(key):
		return true
	var definition := ability_definitions.get(key, null) as AbilityDefinition
	if definition == null:
		return false
	return definition.required_book_id == &"" or has_discovered_book(definition.required_book_id)


func get_ability_node_state(ability_id: StringName) -> StringName:
	if is_ability_unlocked(ability_id):
		return &"unlocked"
	if not is_ability_revealed(ability_id):
		return &"shrouded"
	if can_unlock_ability(ability_id):
		return &"available"
	return &"locked"


func get_ability_definition(ability_id: StringName) -> AbilityDefinition:
	return ability_definitions.get(_id_key(ability_id), null) as AbilityDefinition


func get_ability_tree_definitions() -> Array[AbilityDefinition]:
	var nodes: Array[AbilityDefinition] = []
	for raw_def in ability_definitions.values():
		var definition := raw_def as AbilityDefinition
		if definition != null and definition.is_in_ability_tree():
			nodes.append(definition)
	nodes.sort_custom(func(a: AbilityDefinition, b: AbilityDefinition) -> bool:
		if a.tree_position.x != b.tree_position.x:
			return a.tree_position.x < b.tree_position.x
		if a.tree_position.y != b.tree_position.y:
			return a.tree_position.y < b.tree_position.y
		return String(a.id) < String(b.id)
	)
	return nodes


func get_ability_passive_bonuses() -> Dictionary:
	var totals := {
		"max_mana_bonus": 0.0,
		"mana_charge_rate_mult": 1.0,
		"mana_regen_mult": 1.0,
		"spell_cost_reduction": 0.0,
		"max_hp_bonus": 0.0,
		"defense_bonus": 0.0,
		"move_speed_bonus": 0.0,
		"hidden_move_speed_mult": 1.0,
		"rope_throw_speed_mult": 1.0,
		"rope_tension_bonus": 0.0,
		"trade_buy_discount": 0.0,
		"trade_sell_bonus": 0.0,
		"trade_favor_bonus": 0.0,
	}
	for key in unlocked_ability_ids.keys():
		var definition := ability_definitions.get(String(key), null) as AbilityDefinition
		if definition == null or definition.passive_bonuses.is_empty():
			continue
		totals["max_mana_bonus"] = float(totals["max_mana_bonus"]) + float(definition.passive_bonuses.get("max_mana_bonus", 0.0))
		totals["mana_charge_rate_mult"] = float(totals["mana_charge_rate_mult"]) + float(definition.passive_bonuses.get("mana_charge_rate_mult", 0.0))
		totals["mana_regen_mult"] = float(totals["mana_regen_mult"]) + float(definition.passive_bonuses.get("mana_regen_mult", 0.0))
		totals["spell_cost_reduction"] = float(totals["spell_cost_reduction"]) + float(definition.passive_bonuses.get("spell_cost_reduction", 0.0))
		totals["max_hp_bonus"] = float(totals["max_hp_bonus"]) + float(definition.passive_bonuses.get("max_hp_bonus", 0.0))
		totals["defense_bonus"] = float(totals["defense_bonus"]) + float(definition.passive_bonuses.get("defense_bonus", 0.0))
		totals["move_speed_bonus"] = float(totals["move_speed_bonus"]) + float(definition.passive_bonuses.get("move_speed_bonus", 0.0))
		totals["hidden_move_speed_mult"] = float(totals["hidden_move_speed_mult"]) + float(definition.passive_bonuses.get("hidden_move_speed_mult", 0.0))
		totals["rope_throw_speed_mult"] = float(totals["rope_throw_speed_mult"]) + float(definition.passive_bonuses.get("rope_throw_speed_mult", 0.0))
		totals["rope_tension_bonus"] = float(totals["rope_tension_bonus"]) + float(definition.passive_bonuses.get("rope_tension_bonus", 0.0))
		totals["trade_buy_discount"] = float(totals["trade_buy_discount"]) + float(definition.passive_bonuses.get("trade_buy_discount", 0.0))
		totals["trade_sell_bonus"] = float(totals["trade_sell_bonus"]) + float(definition.passive_bonuses.get("trade_sell_bonus", 0.0))
		totals["trade_favor_bonus"] = float(totals["trade_favor_bonus"]) + float(definition.passive_bonuses.get("trade_favor_bonus", 0.0))
	totals["mana_charge_rate_mult"] = maxf(float(totals["mana_charge_rate_mult"]), 0.1)
	totals["mana_regen_mult"] = maxf(float(totals["mana_regen_mult"]), 0.1)
	totals["spell_cost_reduction"] = clampf(float(totals["spell_cost_reduction"]), 0.0, 0.75)
	totals["hidden_move_speed_mult"] = maxf(float(totals["hidden_move_speed_mult"]), 0.25)
	totals["rope_throw_speed_mult"] = maxf(float(totals["rope_throw_speed_mult"]), 0.5)
	totals["trade_buy_discount"] = clampf(float(totals["trade_buy_discount"]), 0.0, 0.5)
	totals["trade_sell_bonus"] = clampf(float(totals["trade_sell_bonus"]), 0.0, 1.0)
	return totals


func is_spell_tier_unlocked(tier: int) -> bool:
	if tier <= 0 or not is_mana_awakened():
		return false
	for key in unlocked_ability_ids.keys():
		var definition := ability_definitions.get(String(key), null) as AbilityDefinition
		if definition != null and definition.spell_tier == tier:
			return true
	return false


func get_max_unlocked_spell_tier() -> int:
	if not is_mana_awakened():
		return 0
	var highest := 0
	for key in unlocked_ability_ids.keys():
		var definition := ability_definitions.get(String(key), null) as AbilityDefinition
		if definition != null and definition.spell_tier > highest:
			highest = definition.spell_tier
	return highest


func get_spell_ability_for_tier(tier: int) -> AbilityDefinition:
	if tier <= 0:
		return null
	for raw_def in ability_definitions.values():
		var definition := raw_def as AbilityDefinition
		if definition != null and definition.spell_tier == tier:
			return definition
	return null


func get_magic_loadout_count() -> int:
	return MAGIC_LOADOUT_COUNT


func get_active_magic_loadout_index() -> int:
	_ensure_magic_loadouts_initialized()
	return clampi(active_magic_loadout_index, 0, MAGIC_LOADOUT_COUNT - 1)


func get_active_magic_loadout() -> Dictionary:
	return get_magic_loadout(get_active_magic_loadout_index())


func get_magic_loadout(slot_index: int) -> Dictionary:
	_ensure_magic_loadouts_initialized()
	var idx := clampi(slot_index, 0, MAGIC_LOADOUT_COUNT - 1)
	var raw_slot: Dictionary = magic_loadouts[idx]
	var raw_tiers: Dictionary = raw_slot.get("tiers", {})
	var resolved_tiers := {
		1: &"",
		2: &"",
		3: &"",
	}
	var elements_seen: Dictionary = {}
	var primary_ability_id: StringName = &""
	var max_tier: int = 0
	var equipped_count: int = 0

	for tier in [1, 2, 3]:
		var candidate := StringName(String(raw_tiers.get(tier, raw_tiers.get(str(tier), &""))))
		if candidate == &"" or not is_ability_unlocked(candidate):
			continue
		var def := get_ability_definition(candidate)
		if def == null or def.spell_tier != tier:
			continue
		resolved_tiers[tier] = candidate
		equipped_count += 1
		max_tier = maxi(max_tier, tier)
		if primary_ability_id == &"":
			primary_ability_id = candidate
		var elem := get_spell_element_for_definition(def)
		elements_seen[String(elem)] = true

	var element_id: StringName = ProgressionIds.MAGIC_ELEMENT_EMPTY
	if elements_seen.size() == 1:
		element_id = StringName(String(elements_seen.keys()[0]))
	elif elements_seen.size() > 1:
		element_id = ProgressionIds.MAGIC_ELEMENT_HYBRID

	var display_name := _get_magic_element_display_name(element_id)
	var custom_label := String(raw_slot.get("label", "")).strip_edges()
	if not custom_label.is_empty():
		display_name = custom_label

	var hotkey_label := str(idx + 1)
	var loadout_action := StringName("magic_loadout_%d" % (idx + 1))
	if InputMap.has_action(loadout_action):
		var action_events := InputMap.action_get_events(loadout_action)
		if not action_events.is_empty():
			var formatted := GameSettingsSystem.format_event_short_label_static(action_events[0])
			if not formatted.is_empty():
				hotkey_label = formatted

	return {
		"slot_index": idx,
		"hotkey_label": hotkey_label,
		"display_name": display_name,
		"element_id": element_id,
		"accent_color": get_magic_element_color(element_id),
		"tiers": resolved_tiers,
		"primary_ability_id": primary_ability_id,
		"equipped_count": equipped_count,
		"has_any_spell": equipped_count > 0,
		"max_tier": max_tier,
		"is_active": idx == get_active_magic_loadout_index(),
		"customized": bool(raw_slot.get("customized", false)),
	}


func get_all_magic_loadouts() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for idx in range(MAGIC_LOADOUT_COUNT):
		list.append(get_magic_loadout(idx))
	return list


func set_active_magic_loadout(slot_index: int) -> bool:
	_ensure_magic_loadouts_initialized()
	if slot_index < 0 or slot_index >= MAGIC_LOADOUT_COUNT:
		return false
	var changed := active_magic_loadout_index != slot_index
	active_magic_loadout_index = slot_index
	var loadout := get_magic_loadout(active_magic_loadout_index)
	if changed:
		active_magic_loadout_changed.emit(active_magic_loadout_index, loadout)
	return changed


func cycle_magic_loadout(step: int = 1) -> int:
	_ensure_magic_loadouts_initialized()
	var current := get_active_magic_loadout_index()
	var dir := 1 if step >= 0 else -1
	var populated_slots: Array[int] = []
	for idx in range(MAGIC_LOADOUT_COUNT):
		if bool(get_magic_loadout(idx).get("has_any_spell", false)):
			populated_slots.append(idx)
	if populated_slots.is_empty():
		return current
	if populated_slots.size() == 1:
		var only_slot := populated_slots[0]
		if only_slot != current:
			set_active_magic_loadout(only_slot)
		return only_slot
	for offset in range(1, MAGIC_LOADOUT_COUNT + 1):
		var candidate := posmod(current + dir * offset, MAGIC_LOADOUT_COUNT)
		if populated_slots.has(candidate):
			set_active_magic_loadout(candidate)
			return candidate
	return current


func equip_spell_in_loadout(slot_index: int, ability_id: StringName, mark_customized: bool = true) -> bool:
	_ensure_magic_loadouts_initialized()
	if slot_index < 0 or slot_index >= MAGIC_LOADOUT_COUNT:
		return false
	if not is_ability_unlocked(ability_id):
		return false
	var definition := get_ability_definition(ability_id)
	if definition == null or definition.spell_tier < 1 or definition.spell_tier > 3:
		return false
	var slot_data: Dictionary = magic_loadouts[slot_index]
	var tiers: Dictionary = slot_data.get("tiers", {1: &"", 2: &"", 3: &""})
	tiers[definition.spell_tier] = ability_id
	slot_data["tiers"] = tiers
	if mark_customized:
		slot_data["customized"] = true
	magic_loadouts[slot_index] = slot_data
	var loadout := get_magic_loadout(slot_index)
	magic_loadout_updated.emit(slot_index, loadout)
	if slot_index == get_active_magic_loadout_index():
		active_magic_loadout_changed.emit(slot_index, loadout)
	return true


func clear_loadout_tier(slot_index: int, tier: int, mark_customized: bool = true) -> bool:
	_ensure_magic_loadouts_initialized()
	if slot_index < 0 or slot_index >= MAGIC_LOADOUT_COUNT or tier < 1 or tier > 3:
		return false
	var slot_data: Dictionary = magic_loadouts[slot_index]
	var tiers: Dictionary = slot_data.get("tiers", {1: &"", 2: &"", 3: &""})
	if StringName(tiers.get(tier, &"")) == &"":
		return false
	tiers[tier] = &""
	slot_data["tiers"] = tiers
	if mark_customized:
		slot_data["customized"] = true
	magic_loadouts[slot_index] = slot_data
	var loadout := get_magic_loadout(slot_index)
	magic_loadout_updated.emit(slot_index, loadout)
	if slot_index == get_active_magic_loadout_index():
		active_magic_loadout_changed.emit(slot_index, loadout)
	return true


func clear_magic_loadout(slot_index: int, mark_customized: bool = true) -> bool:
	_ensure_magic_loadouts_initialized()
	if slot_index < 0 or slot_index >= MAGIC_LOADOUT_COUNT:
		return false
	var slot_data: Dictionary = magic_loadouts[slot_index]
	slot_data["tiers"] = {1: &"", 2: &"", 3: &""}
	if mark_customized:
		slot_data["customized"] = true
	magic_loadouts[slot_index] = slot_data
	var loadout := get_magic_loadout(slot_index)
	magic_loadout_updated.emit(slot_index, loadout)
	if slot_index == get_active_magic_loadout_index():
		active_magic_loadout_changed.emit(slot_index, loadout)
	return true


func apply_school_preset_to_loadout(slot_index: int, branch_id: StringName) -> bool:
	_ensure_magic_loadouts_initialized()
	if slot_index < 0 or slot_index >= MAGIC_LOADOUT_COUNT or branch_id == &"":
		return false
	var matched_tiers := {1: &"", 2: &"", 3: &""}
	var found := false
	for raw_def in ability_definitions.values():
		var def := raw_def as AbilityDefinition
		if def == null or def.branch_id != branch_id or def.spell_tier < 1 or def.spell_tier > 3:
			continue
		if is_ability_unlocked(def.id):
			matched_tiers[def.spell_tier] = def.id
			found = true
	if not found:
		return false
	var slot_data: Dictionary = magic_loadouts[slot_index]
	slot_data["tiers"] = matched_tiers
	slot_data["customized"] = true
	magic_loadouts[slot_index] = slot_data
	var loadout := get_magic_loadout(slot_index)
	magic_loadout_updated.emit(slot_index, loadout)
	if slot_index == get_active_magic_loadout_index():
		active_magic_loadout_changed.emit(slot_index, loadout)
	return true


func get_equipped_spell_for_tier(tier: int, slot_index: int = -1) -> AbilityDefinition:
	if tier < 1 or tier > 3 or not is_mana_awakened():
		return null
	var idx := get_active_magic_loadout_index() if slot_index < 0 else clampi(slot_index, 0, MAGIC_LOADOUT_COUNT - 1)
	var loadout := get_magic_loadout(idx)
	var tiers: Dictionary = loadout.get("tiers", {})
	var ability_id := StringName(tiers.get(tier, &""))
	if ability_id == &"":
		return null
	return get_ability_definition(ability_id)


func is_active_loadout_tier_ready(tier: int) -> bool:
	return get_equipped_spell_for_tier(tier) != null


func get_active_loadout_max_spell_tier() -> int:
	if not is_mana_awakened():
		return 0
	return int(get_active_magic_loadout().get("max_tier", 0))


func get_spell_equipped_slots(ability_id: StringName) -> Array[int]:
	var slots: Array[int] = []
	if ability_id == &"":
		return slots
	for idx in range(MAGIC_LOADOUT_COUNT):
		var tiers: Dictionary = get_magic_loadout(idx).get("tiers", {})
		for tier in [1, 2, 3]:
			if StringName(tiers.get(tier, &"")) == ability_id:
				slots.append(idx)
				break
	return slots


func is_spell_equipped_in_loadout(ability_id: StringName, slot_index: int = -1) -> bool:
	if ability_id == &"":
		return false
	var idx := get_active_magic_loadout_index() if slot_index < 0 else clampi(slot_index, 0, MAGIC_LOADOUT_COUNT - 1)
	var tiers: Dictionary = get_magic_loadout(idx).get("tiers", {})
	for tier in [1, 2, 3]:
		if StringName(tiers.get(tier, &"")) == ability_id:
			return true
	return false


static func get_spell_element_for_definition(definition: AbilityDefinition) -> StringName:
	if definition == null:
		return ProgressionIds.MAGIC_ELEMENT_EMPTY
	if definition.id == ProgressionIds.ABILITY_MANA_CLONE or definition.spell_id == &"mana_clone" or definition.tags.has(&"clone"):
		return ProgressionIds.MAGIC_ELEMENT_ARCANE
	if definition.branch_id == ProgressionIds.BRANCH_FIRE_MAGIC or String(definition.spell_id).begins_with("fire") or definition.tags.has(&"fire"):
		return ProgressionIds.MAGIC_ELEMENT_FIRE
	if definition.branch_id == ProgressionIds.BRANCH_EARTH_MAGIC or String(definition.spell_id).begins_with("earth") or definition.tags.has(&"earth"):
		return ProgressionIds.MAGIC_ELEMENT_EARTH
	var branch_str := String(definition.branch_id).replace("_magic", "")
	return StringName(branch_str) if not branch_str.is_empty() else ProgressionIds.MAGIC_ELEMENT_EARTH


static func get_magic_element_color(element_id: StringName) -> Color:
	return MAGIC_ELEMENT_COLORS.get(element_id, Color(0.54, 0.72, 0.94, 1.0))


static func _get_magic_element_display_name(element_id: StringName) -> String:
	match element_id:
		ProgressionIds.MAGIC_ELEMENT_EARTH:
			return "EARTH"
		ProgressionIds.MAGIC_ELEMENT_FIRE:
			return "FIRE"
		ProgressionIds.MAGIC_ELEMENT_ARCANE:
			return "CLONE"
		ProgressionIds.MAGIC_ELEMENT_HYBRID:
			return "HYBRID"
		ProgressionIds.MAGIC_ELEMENT_EMPTY:
			return "EMPTY"
		_:
			return String(element_id).replace("_", " ").to_upper()


func _ensure_magic_loadouts_initialized() -> void:
	if magic_loadouts.size() == MAGIC_LOADOUT_COUNT:
		return
	_reset_magic_loadouts()


func _reset_magic_loadouts() -> void:
	magic_loadouts.clear()
	for _i in range(MAGIC_LOADOUT_COUNT):
		magic_loadouts.append({
			"tiers": {1: &"", 2: &"", 3: &""},
			"customized": false,
			"label": "",
		})
	active_magic_loadout_index = 0


func _default_loadout_slot_for_spell(definition: AbilityDefinition) -> int:
	if definition == null:
		return -1
	if definition.branch_id == ProgressionIds.BRANCH_EARTH_MAGIC:
		return 0
	if definition.branch_id == ProgressionIds.BRANCH_FIRE_MAGIC:
		return 1
	if definition.id == ProgressionIds.ABILITY_MANA_CLONE:
		return 2
	# Any future magical school auto-claims the first uncustomized empty slot.
	for idx in range(2, MAGIC_LOADOUT_COUNT):
		var slot_data: Dictionary = magic_loadouts[idx]
		if not bool(slot_data.get("customized", false)):
			var tiers: Dictionary = slot_data.get("tiers", {})
			var empty_or_same := true
			for tier in [1, 2, 3]:
				var existing_id := StringName(tiers.get(tier, &""))
				if existing_id != &"":
					var existing_def := get_ability_definition(existing_id)
					if existing_def != null and existing_def.branch_id != definition.branch_id:
						empty_or_same = false
						break
			if empty_or_same:
				return idx
	return -1


func _auto_assign_unlocked_spell(definition: AbilityDefinition, emit_signals: bool = true) -> void:
	if definition == null or definition.spell_tier < 1 or definition.spell_tier > 3:
		return
	_ensure_magic_loadouts_initialized()
	var target_slot := _default_loadout_slot_for_spell(definition)
	if target_slot < 0 or target_slot >= MAGIC_LOADOUT_COUNT:
		return
	var slot_data: Dictionary = magic_loadouts[target_slot]
	if bool(slot_data.get("customized", false)):
		return
	var tiers: Dictionary = slot_data.get("tiers", {1: &"", 2: &"", 3: &""})
	if StringName(tiers.get(definition.spell_tier, &"")) != &"":
		return
	var active_had_any := bool(get_active_magic_loadout().get("has_any_spell", false))
	tiers[definition.spell_tier] = definition.id
	slot_data["tiers"] = tiers
	magic_loadouts[target_slot] = slot_data
	var loadout := get_magic_loadout(target_slot)
	if emit_signals:
		magic_loadout_updated.emit(target_slot, loadout)
	if not active_had_any and active_magic_loadout_index != target_slot:
		active_magic_loadout_index = target_slot
		if emit_signals:
			active_magic_loadout_changed.emit(target_slot, get_magic_loadout(target_slot))
	elif emit_signals and target_slot == active_magic_loadout_index:
		active_magic_loadout_changed.emit(target_slot, loadout)


func _backfill_default_magic_loadouts() -> void:
	_ensure_magic_loadouts_initialized()
	for key in _dictionary_keys_as_strings(unlocked_ability_ids):
		var def := ability_definitions.get(key, null) as AbilityDefinition
		if def != null and def.spell_tier >= 1 and def.spell_tier <= 3:
			_auto_assign_unlocked_spell(def, false)


func _serialize_magic_loadouts() -> Array[Dictionary]:
	_ensure_magic_loadouts_initialized()
	var out: Array[Dictionary] = []
	for idx in range(MAGIC_LOADOUT_COUNT):
		var slot_data: Dictionary = magic_loadouts[idx]
		var tiers: Dictionary = slot_data.get("tiers", {})
		out.append({
			"tiers": {
				"1": String(tiers.get(1, &"")),
				"2": String(tiers.get(2, &"")),
				"3": String(tiers.get(3, &"")),
			},
			"customized": bool(slot_data.get("customized", false)),
			"label": String(slot_data.get("label", "")),
		})
	return out


func _deserialize_magic_loadouts(raw_loadouts: Variant, raw_active_index: int) -> void:
	_reset_magic_loadouts()
	if raw_loadouts is Array and not (raw_loadouts as Array).is_empty():
		var arr := raw_loadouts as Array
		for idx in range(mini(arr.size(), MAGIC_LOADOUT_COUNT)):
			var item = arr[idx]
			if not (item is Dictionary):
				continue
			var item_dict := item as Dictionary
			var raw_tiers = item_dict.get("tiers", {})
			var tiers := {1: &"", 2: &"", 3: &""}
			if raw_tiers is Dictionary:
				for tier in [1, 2, 3]:
					var val := StringName(String(raw_tiers.get(str(tier), raw_tiers.get(tier, &""))))
					if val != &"" and is_ability_unlocked(val):
						tiers[tier] = val
			magic_loadouts[idx] = {
				"tiers": tiers,
				"customized": bool(item_dict.get("customized", false)),
				"label": String(item_dict.get("label", "")),
			}
		active_magic_loadout_index = clampi(raw_active_index, 0, MAGIC_LOADOUT_COUNT - 1)
	else:
		_backfill_default_magic_loadouts()


func unlock_magic_for_testing(include_spells: bool = true) -> void:
	# Explicit test helper for isolated combat/HUD fixtures without mutating level or passives.
	var basic_key := _id_key(ProgressionIds.ABILITY_BASIC_MAGIC)
	var basic_def := ability_definitions.get(basic_key, null) as AbilityDefinition
	if not unlocked_ability_ids.has(basic_key):
		unlocked_ability_ids[basic_key] = true
		ability_unlocked.emit(ProgressionIds.ABILITY_BASIC_MAGIC, basic_def)
		mana_awakened.emit()
	if not include_spells:
		return
	for book_id: StringName in [
		ProgressionIds.BOOK_EARTH_PROJECTILE,
		ProgressionIds.BOOK_EARTH_WALL,
		ProgressionIds.BOOK_EARTH_BURST,
	]:
		discovered_book_ids[_id_key(book_id)] = true
	for spell_ability_id: StringName in [
		ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE,
		ProgressionIds.ABILITY_SPELL_EARTH_WALL,
		ProgressionIds.ABILITY_SPELL_EARTH_BURST,
	]:
		var spell_key := _id_key(spell_ability_id)
		if not unlocked_ability_ids.has(spell_key):
			unlocked_ability_ids[spell_key] = true
			var spell_def := ability_definitions.get(spell_key, null) as AbilityDefinition
			_auto_assign_unlocked_spell(spell_def, true)
			ability_unlocked.emit(spell_ability_id, spell_def)


func unlock_field_abilities_for_testing() -> void:
	# Explicit test helper for isolated hide/rope runtime fixtures without mutating level or AP.
	for field_ability_id: StringName in [
		ProgressionIds.ABILITY_HIDE_IN_BUSHES,
		ProgressionIds.ABILITY_ROPE_USE,
		ProgressionIds.ABILITY_ROPE_TOSS,
	]:
		var key := _id_key(field_ability_id)
		if not unlocked_ability_ids.has(key):
			unlocked_ability_ids[key] = true
			ability_unlocked.emit(field_ability_id, ability_definitions.get(key, null))


func dev_set_mana_awakened(awakened: bool) -> bool:
	var basic_key := _id_key(ProgressionIds.ABILITY_BASIC_MAGIC)
	var basic_def := ability_definitions.get(basic_key, null) as AbilityDefinition
	if awakened:
		if unlocked_ability_ids.has(basic_key):
			return false
		unlocked_ability_ids[basic_key] = true
		ability_unlocked.emit(ProgressionIds.ABILITY_BASIC_MAGIC, basic_def)
		mana_awakened.emit()
		return true

	var had_basic := unlocked_ability_ids.has(basic_key)
	unlocked_ability_ids.erase(basic_key)
	if basic_def != null and basic_def.auto_unlock:
		# Lower magic XP below auto-unlock threshold so sealing stays sealed on subsequent refreshes.
		var req_magic := int(basic_def.required_skill_xp.get("magic", 0))
		if req_magic > 0 and get_skill_xp(ProgressionIds.DOMAIN_MAGIC) >= req_magic:
			skill_xp[_id_key(ProgressionIds.DOMAIN_MAGIC)] = 0
	progression_restored.emit()
	return had_basic


func dev_set_ability_unlocked(ability_id: StringName, unlocked: bool) -> bool:
	var key := _id_key(ability_id)
	if not ability_definitions.has(key):
		return false
	if ability_id == ProgressionIds.ABILITY_BASIC_MAGIC:
		return dev_set_mana_awakened(unlocked)

	var definition := ability_definitions.get(key, null) as AbilityDefinition
	if unlocked:
		if definition != null and definition.required_book_id != &"" and not has_discovered_book(definition.required_book_id):
			discover_book(definition.required_book_id)
		if unlocked_ability_ids.has(key):
			return false
		unlocked_ability_ids[key] = true
		_auto_assign_unlocked_spell(definition, true)
		ability_unlocked.emit(ability_id, definition)
		return true

	if not unlocked_ability_ids.has(key):
		return false
	unlocked_ability_ids.erase(key)
	progression_restored.emit()
	return true


func dev_discover_all_books() -> int:
	var known_books: Dictionary = {}
	for raw_book in BOOK_DISPLAY_NAMES.keys():
		known_books[String(raw_book)] = true
	for raw_def in ability_definitions.values():
		var definition := raw_def as AbilityDefinition
		if definition != null and definition.required_book_id != &"":
			known_books[_id_key(definition.required_book_id)] = true

	var newly_discovered := 0
	var book_keys := known_books.keys()
	book_keys.sort()
	for book_key in book_keys:
		if discover_book(StringName(String(book_key))):
			newly_discovered += 1
	return newly_discovered


func dev_unlock_all_abilities() -> int:
	dev_discover_all_books()
	var newly_unlocked := 0
	if dev_set_mana_awakened(true):
		newly_unlocked += 1
	var keys := _dictionary_keys_as_strings(ability_definitions)
	for key in keys:
		if unlocked_ability_ids.has(key):
			continue
		var definition := ability_definitions.get(key, null) as AbilityDefinition
		var ability_id := definition.id if definition != null else StringName(key)
		unlocked_ability_ids[key] = true
		_auto_assign_unlocked_spell(definition, false)
		ability_unlocked.emit(ability_id, definition)
		newly_unlocked += 1
	progression_restored.emit()
	return newly_unlocked


func can_unlock_ability(ability_id: StringName) -> bool:
	return get_locked_reason(ability_id).is_empty()


func unlock_ability(ability_id: StringName) -> bool:
	var key := _id_key(ability_id)
	if unlocked_ability_ids.has(key):
		return true
	if not can_unlock_ability(ability_id):
		return false

	var definition := ability_definitions.get(key, null) as AbilityDefinition
	var cost := maxi(definition.ability_point_cost, 0) if definition != null else 0
	if cost > 0:
		ability_points -= cost
		spent_ability_points += cost
		ability_points_changed.emit(ability_points, -cost, ability_id)

	unlocked_ability_ids[key] = true
	_on_ability_newly_unlocked(ability_id, definition)
	if not _refreshing_auto_unlocks:
		refresh_auto_unlocks()
	return true


func is_ability_unlocked(ability_id: StringName) -> bool:
	return unlocked_ability_ids.has(_id_key(ability_id))


func get_locked_reason(ability_id: StringName) -> String:
	var key := _id_key(ability_id)
	if not ability_definitions.has(key):
		return "Unknown ability: %s" % key
	if unlocked_ability_ids.has(key):
		return ""

	var definition: AbilityDefinition = ability_definitions[key]
	if definition.required_book_id != &"" and not has_discovered_book(definition.required_book_id):
		return "Find the tome to reveal (%s)" % get_book_display_name(definition.required_book_id)
	if global_level < definition.required_global_level:
		return "Requires level %d" % definition.required_global_level
	if global_xp < definition.required_global_xp:
		return "Requires %d global XP" % definition.required_global_xp

	for prerequisite_id in definition.prerequisite_ability_ids:
		if not is_ability_unlocked(prerequisite_id):
			return "Requires ability: %s" % _get_ability_display_name(prerequisite_id)

	for raw_domain_id in definition.required_skill_xp.keys():
		var domain_id := StringName(String(raw_domain_id))
		if not _is_known_domain(domain_id):
			return "Unknown skill domain: %s" % String(domain_id)
		var required_amount := maxi(int(definition.required_skill_xp[raw_domain_id]), 0)
		if get_skill_xp(domain_id) < required_amount:
			return "Requires %s XP %d/%d" % [
				_get_domain_display_name(domain_id),
				get_skill_xp(domain_id),
				required_amount,
			]

	var point_cost := maxi(definition.ability_point_cost, 0)
	if ability_points < point_cost:
		return "Requires %d Ability %s (%d available)" % [
			point_cost,
			"Point" if point_cost == 1 else "Points",
			ability_points,
		]

	return ""


func refresh_auto_unlocks() -> void:
	if _refreshing_auto_unlocks:
		return

	_refreshing_auto_unlocks = true
	var changed := true
	while changed:
		changed = false
		for key in ability_definitions.keys():
			if unlocked_ability_ids.has(key):
				continue
			var definition: AbilityDefinition = ability_definitions[key]
			if definition.auto_unlock and definition.ability_point_cost <= 0 and get_locked_reason(definition.id).is_empty():
				unlocked_ability_ids[key] = true
				_on_ability_newly_unlocked(definition.id, definition)
				changed = true
	_refreshing_auto_unlocks = false


func _on_ability_newly_unlocked(ability_id: StringName, definition: AbilityDefinition) -> void:
	var awakened_now := ability_id == ProgressionIds.ABILITY_BASIC_MAGIC
	if awakened_now and not _applying_save_data and not _resetting_progression:
		award_ability_point_milestone(&"ability:basic_magic", 1, &"magic_class_awakening")
	if not _applying_save_data and not _resetting_progression:
		_auto_assign_unlocked_spell(definition, true)
	ability_unlocked.emit(ability_id, definition)
	if awakened_now and not _applying_save_data and not _resetting_progression:
		mana_awakened.emit()


func award_reward(reward_id: StringName, context: Dictionary = {}) -> bool:
	var definition := _get_reward_definition(reward_id)
	if definition == null:
		return false

	return _apply_reward(definition, 1, context)


func award_xp_reward(reward_id: StringName, context: Dictionary = {}) -> bool:
	return award_reward(reward_id, context)


func add_time_xp(reward_id: StringName, delta_seconds: float, context: Dictionary = {}) -> bool:
	var definition := _get_reward_definition(reward_id)
	if definition == null:
		return false
	if not definition.is_time_based():
		return award_reward(reward_id, context)

	var elapsed := maxf(delta_seconds, 0.0)
	if elapsed <= 0.0:
		return false

	var unit_seconds := definition.get_time_unit_seconds()
	if unit_seconds <= 0.0:
		return false

	var key := _id_key(reward_id)
	var pending := float(_time_reward_pending_seconds.get(key, 0.0)) + elapsed
	var units := int(floor(pending / unit_seconds))
	_time_reward_pending_seconds[key] = pending - float(units) * unit_seconds
	if units <= 0:
		return false

	return _apply_reward(definition, units, context)


func get_save_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"global_xp": global_xp,
		"global_level": global_level,
		"summary": get_save_summary_data(),
		"skill_xp": skill_xp.duplicate(true),
		"unlocked_ability_ids": _dictionary_keys_as_strings(unlocked_ability_ids),
		"claimed_reward_ids": _dictionary_keys_as_strings(claimed_reward_ids),
		"discovered_book_ids": _dictionary_keys_as_strings(discovered_book_ids),
		"ability_points": ability_points,
		"spent_ability_points": spent_ability_points,
		"awarded_ability_point_milestones": _dictionary_keys_as_strings(awarded_ability_point_milestones),
		"time_reward_pending_seconds": _time_reward_pending_seconds.duplicate(true),
		"active_magic_loadout_index": get_active_magic_loadout_index(),
		"magic_loadouts": _serialize_magic_loadouts(),
	}


func get_save_summary_data() -> Dictionary:
	var current_level_xp := get_xp_required_for_level(global_level)
	var next_level_xp := get_xp_required_for_level(global_level + 1)
	var xp_into_level := maxi(global_xp - current_level_xp, 0)
	var xp_for_next_level := maxi(next_level_xp - current_level_xp, 0)
	var level_progress_ratio := 1.0
	if xp_for_next_level > 0:
		level_progress_ratio = clampf(float(xp_into_level) / float(xp_for_next_level), 0.0, 1.0)

	return {
		"global_level": global_level,
		"global_xp": global_xp,
		"current_level_xp": current_level_xp,
		"next_level_xp": next_level_xp,
		"xp_into_level": xp_into_level,
		"xp_for_next_level": xp_for_next_level,
		"level_progress_ratio": level_progress_ratio,
	}


func apply_save_data(data: Dictionary) -> void:
	if data.is_empty():
		reset_progression(false)
		return

	_applying_save_data = true
	global_xp = maxi(int(data.get("global_xp", 0)), 0)
	global_level = maxi(int(data.get("global_level", _get_starting_level())), _get_starting_level())
	skill_xp.clear()
	unlocked_ability_ids.clear()
	claimed_reward_ids.clear()
	discovered_book_ids.clear()
	ability_points = maxi(int(data.get("ability_points", 0)), 0)
	spent_ability_points = maxi(int(data.get("spent_ability_points", 0)), 0)
	awarded_ability_point_milestones.clear()
	_time_reward_pending_seconds.clear()
	_reward_cooldown_until_msec.clear()

	var saved_skill_xp = data.get("skill_xp", {})
	if saved_skill_xp is Dictionary:
		for raw_domain_id in saved_skill_xp.keys():
			var domain_id := StringName(String(raw_domain_id))
			if not _is_known_domain(domain_id):
				_warn_unknown_domain(domain_id)
				continue
			skill_xp[_id_key(domain_id)] = maxi(int(saved_skill_xp[raw_domain_id]), 0)

	for ability_id in _variant_to_string_name_array(data.get("unlocked_ability_ids", [])):
		unlocked_ability_ids[_id_key(ability_id)] = true

	for reward_id in _variant_to_string_name_array(data.get("claimed_reward_ids", [])):
		claimed_reward_ids[_id_key(reward_id)] = true

	for book_id in _variant_to_string_name_array(data.get("discovered_book_ids", [])):
		discovered_book_ids[_id_key(book_id)] = true

	for milestone_id in _variant_to_string_name_array(data.get("awarded_ability_point_milestones", [])):
		awarded_ability_point_milestones[_id_key(milestone_id)] = true

	var saved_pending = data.get("time_reward_pending_seconds", {})
	if saved_pending is Dictionary:
		for raw_reward_id in saved_pending.keys():
			_time_reward_pending_seconds[String(raw_reward_id)] = maxf(float(saved_pending[raw_reward_id]), 0.0)

	recalculate_level()
	refresh_auto_unlocks()
	_deserialize_magic_loadouts(
		data.get("magic_loadouts", null),
		int(data.get("active_magic_loadout_index", 0))
	)
	_applying_save_data = false
	# Ranks are derived from saved XP, never separately saved or backfilled from
	# legacy dummy totals (those include spell hits). Loading pays no rewards.
	progression_restored.emit()


func get_debug_snapshot() -> Dictionary:
	return {
		"global_xp": global_xp,
		"global_level": global_level,
		"damage_multiplier": get_damage_multiplier(),
		"max_hp_bonus": get_max_hp_bonus(),
		"max_mana_bonus": get_max_mana_bonus(),
		"ability_points": ability_points,
		"spent_ability_points": spent_ability_points,
		"mana_awakened": is_mana_awakened(),
		"max_unlocked_spell_tier": get_max_unlocked_spell_tier(),
		"active_magic_loadout_index": get_active_magic_loadout_index(),
		"active_magic_loadout": get_active_magic_loadout(),
		"ability_passive_bonuses": get_ability_passive_bonuses(),
		"skill_xp": skill_xp.duplicate(true),
		"unlocked_ability_ids": _dictionary_keys_as_strings(unlocked_ability_ids),
		"discovered_book_ids": _dictionary_keys_as_strings(discovered_book_ids),
		"known_skill_domains": _dictionary_keys_as_strings(skill_domain_definitions),
		"known_abilities": _dictionary_keys_as_strings(ability_definitions),
		"known_rewards": _dictionary_keys_as_strings(xp_reward_definitions),
	}


func debug_print_snapshot() -> void:
	print(JSON.stringify(get_debug_snapshot(), "\t"))


func _apply_reward(definition: XPRewardDefinition, units: int, context: Dictionary) -> bool:
	var key := _id_key(definition.id)
	if definition.once_per_save and claimed_reward_ids.has(key):
		return false
	if _reward_is_on_cooldown(definition):
		return false

	var safe_units := maxi(units, 1)
	var xp_scale := maxf(float(context.get("xp_scale", 1.0)), 0.0)
	var awarded := false
	var context_copy := context.duplicate(true)
	context_copy["reward_id"] = key
	context_copy["units"] = safe_units
	context_copy["xp_scale"] = xp_scale

	var global_amount := int(round(float(definition.global_xp_amount) * float(safe_units) * xp_scale))
	if global_amount > 0:
		awarded = add_global_xp(global_amount, definition.id, context_copy) or awarded

	var skill_amounts := _get_reward_skill_xp_amounts(definition, context_copy)
	for raw_domain_id in skill_amounts.keys():
		var domain_id := StringName(String(raw_domain_id))
		var amount := maxi(int(round(float(skill_amounts[raw_domain_id]) * float(safe_units) * xp_scale)), 0)
		if amount > 0:
			awarded = add_skill_xp(domain_id, amount, definition.id, context_copy) or awarded

	if not awarded:
		return false

	if definition.once_per_save:
		claimed_reward_ids[key] = true
	if definition.cooldown_seconds > 0.0:
		_reward_cooldown_until_msec[key] = Time.get_ticks_msec() + int(definition.cooldown_seconds * 1000.0)

	reward_applied.emit(definition.id, context_copy)
	return true


func _get_reward_skill_xp_amounts(definition: XPRewardDefinition, context: Dictionary) -> Dictionary:
	var amounts := definition.skill_xp_amounts.duplicate(true)
	var context_tags := _collect_context_tags(context)
	for tag in context_tags:
		var tag_key := _id_key(tag)
		if not definition.tagged_skill_xp_amounts.has(tag_key):
			continue
		var tagged_amounts = definition.tagged_skill_xp_amounts[tag_key]
		if not (tagged_amounts is Dictionary):
			continue
		for raw_domain_id in tagged_amounts.keys():
			var domain_key := String(raw_domain_id)
			amounts[domain_key] = int(amounts.get(domain_key, 0)) + int(tagged_amounts[raw_domain_id])

	return amounts


func _collect_context_tags(context: Dictionary) -> Array[StringName]:
	var tags: Array[StringName] = []
	for key in ["tags", "attack_tags", "context_tags"]:
		var value = context.get(key, [])
		if value is Array:
			for raw_tag in value:
				var tag := StringName(String(raw_tag))
				if tag != &"" and not tags.has(tag):
					tags.append(tag)

	return tags


func _reward_is_on_cooldown(definition: XPRewardDefinition) -> bool:
	var key := _id_key(definition.id)
	if not _reward_cooldown_until_msec.has(key):
		return false

	return Time.get_ticks_msec() < int(_reward_cooldown_until_msec[key])


func _get_reward_definition(reward_id: StringName) -> XPRewardDefinition:
	var key := _id_key(reward_id)
	if xp_reward_definitions.has(key):
		return xp_reward_definitions[key]

	_warn_once("reward.%s" % key, "Unknown XP reward id: %s" % key)
	return null


func _load_definition_dir(dir_path: String, kind: StringName) -> void:
	if dir_path.is_empty():
		return

	for entry_name: String in ResourceLoader.list_directory(dir_path):
		var is_directory := entry_name.ends_with("/")
		var file_name := entry_name.trim_suffix("/") if is_directory else entry_name
		var path := dir_path.path_join(file_name)
		if is_directory:
			if not file_name.begins_with("."):
				_load_definition_dir(path, kind)
		elif file_name.get_extension().to_lower() in ["tres", "res"]:
			_load_definition_resource(path, kind)


func _load_definition_resource(path: String, kind: StringName) -> void:
	var resource := load(path)
	if resource == null:
		return

	match kind:
		&"skill_domain":
			var domain := resource as SkillDomainDefinition
			if domain != null and domain.is_valid_definition():
				skill_domain_definitions[_id_key(domain.id)] = domain
			else:
				_warn_once("domain.invalid.%s" % path, "Invalid skill domain definition: %s" % path)
		&"ability":
			var ability := resource as AbilityDefinition
			if ability != null and ability.is_valid_definition():
				ability_definitions[_id_key(ability.id)] = ability
			else:
				_warn_once("ability.invalid.%s" % path, "Invalid ability definition: %s" % path)
		&"xp_reward":
			var reward := resource as XPRewardDefinition
			if reward != null and reward.is_valid_definition():
				xp_reward_definitions[_id_key(reward.id)] = reward
			else:
				_warn_once("reward.invalid.%s" % path, "Invalid XP reward definition: %s" % path)


func _is_known_domain(domain_id: StringName) -> bool:
	return skill_domain_definitions.has(_id_key(domain_id))


func _warn_unknown_domain(domain_id: StringName) -> void:
	var key := _id_key(domain_id)
	_warn_once("domain.unknown.%s" % key, "Unknown skill XP domain: %s" % key)


func _get_domain_display_name(domain_id: StringName) -> String:
	var key := _id_key(domain_id)
	if skill_domain_definitions.has(key):
		var definition: SkillDomainDefinition = skill_domain_definitions[key]
		if not definition.display_name.is_empty():
			return definition.display_name

	return key


func _get_ability_display_name(ability_id: StringName) -> String:
	var key := _id_key(ability_id)
	if ability_definitions.has(key):
		var definition: AbilityDefinition = ability_definitions[key]
		if not definition.display_name.is_empty():
			return definition.display_name

	return key


func _reset_level_to_curve_start_if_needed() -> void:
	if global_level <= 0:
		global_level = _get_starting_level()


func _get_starting_level() -> int:
	if level_curve == null:
		return 1

	return maxi(level_curve.starting_level, 1)


func _dictionary_keys_as_strings(dictionary: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for key in dictionary.keys():
		keys.append(String(key))
	keys.sort()
	return keys


func _variant_to_string_name_array(value) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not (value is Array):
		return ids

	for item in value:
		var id := StringName(String(item))
		if id != &"" and not ids.has(id):
			ids.append(id)

	return ids


func _id_key(id: StringName) -> String:
	return String(id)


func _warn_once(key: String, message: String) -> void:
	if _warned_messages.has(key):
		return

	_warned_messages[key] = true
	push_warning(message)
