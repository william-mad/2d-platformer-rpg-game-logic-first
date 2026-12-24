class_name AbilityDefinition extends Resource

@export_group("Identity")
@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var category: StringName = &""
@export var tags: Array[StringName] = []
@export var icon: Texture2D

@export_group("Ability Tree")
@export var branch_id: StringName = &""
@export var tree_position: Vector2i = Vector2i.ZERO
@export var required_book_id: StringName = &""
@export var required_book_hint: String = ""
@export_range(0, 99, 1) var ability_point_cost: int = 0
@export var show_in_ability_tree: bool = true

@export_group("Requirements")
@export_range(1, 999, 1) var required_global_level: int = 1
@export_range(0, 999999, 1) var required_global_xp: int = 0
@export var required_skill_xp: Dictionary = {}
@export var prerequisite_ability_ids: Array[StringName] = []

@export_group("Unlock")
@export var auto_unlock: bool = false
@export var action_id: StringName = &""
@export var player_state_name: StringName = &""

@export_group("Gameplay Effects")
## Passive stat bonuses applied while unlocked:
## - "max_mana_bonus": additive max mana reserve (float)
## - "mana_charge_rate_mult": additive charge speed multiplier delta (e.g. 0.25 = +25%)
## - "mana_regen_mult": additive reserve regen multiplier delta (e.g. 0.25 = +25%)
## - "spell_cost_reduction": additive cast cost reduction ratio (e.g. 0.20 = -20%)
@export var passive_bonuses: Dictionary = {}
@export var spell_id: StringName = &""
@export_range(0, 3, 1) var spell_tier: int = 0


func is_valid_definition() -> bool:
	return id != &""


func is_in_ability_tree() -> bool:
	return is_valid_definition() and show_in_ability_tree and branch_id != &""


func requires_book() -> bool:
	return required_book_id != &""


func get_passive_bonus_summary_lines() -> Array[String]:
	var lines: Array[String] = []
	var max_mana := float(passive_bonuses.get("max_mana_bonus", 0.0))
	if not is_zero_approx(max_mana):
		lines.append("%+.0f Max Mana Reserve" % max_mana)
	var charge_mult := float(passive_bonuses.get("mana_charge_rate_mult", 0.0))
	if not is_zero_approx(charge_mult):
		lines.append("%+.0f%% Mana Charge Speed" % (charge_mult * 100.0))
	var regen_mult := float(passive_bonuses.get("mana_regen_mult", 0.0))
	if not is_zero_approx(regen_mult):
		lines.append("%+.0f%% Mana Reserve Regen" % (regen_mult * 100.0))
	var cost_red := float(passive_bonuses.get("spell_cost_reduction", 0.0))
	if not is_zero_approx(cost_red):
		lines.append("-%.0f%% Spell Mana Cost" % (cost_red * 100.0))
	var max_hp := float(passive_bonuses.get("max_hp_bonus", 0.0))
	if not is_zero_approx(max_hp):
		lines.append("%+.0f Max Health" % max_hp)
	var defense := float(passive_bonuses.get("defense_bonus", 0.0))
	if not is_zero_approx(defense):
		lines.append("+%.1f Defense" % defense)
	var move_speed := float(passive_bonuses.get("move_speed_bonus", 0.0))
	if not is_zero_approx(move_speed):
		lines.append("%+.0f Run Speed" % move_speed)
	var hide_mult := float(passive_bonuses.get("hidden_move_speed_mult", 0.0))
	if not is_zero_approx(hide_mult):
		lines.append("%+.0f%% Hidden Sneak Speed" % (hide_mult * 100.0))
	var rope_throw_mult := float(passive_bonuses.get("rope_throw_speed_mult", 0.0))
	if not is_zero_approx(rope_throw_mult):
		lines.append("%+.0f%% Rope Toss Range" % (rope_throw_mult * 100.0))
	var rope_tension := float(passive_bonuses.get("rope_tension_bonus", 0.0))
	if not is_zero_approx(rope_tension):
		lines.append("%+.0f%% Rope Tension Limit" % (rope_tension * 100.0))
	var buy_discount := float(passive_bonuses.get("trade_buy_discount", 0.0))
	if not is_zero_approx(buy_discount):
		lines.append("-%.0f%% Merchant Buy Prices" % (buy_discount * 100.0))
	var sell_bonus := float(passive_bonuses.get("trade_sell_bonus", 0.0))
	if not is_zero_approx(sell_bonus):
		lines.append("+%.0f%% Merchant Sell Value" % (sell_bonus * 100.0))
	var favor_bonus := float(passive_bonuses.get("trade_favor_bonus", 0.0))
	if not is_zero_approx(favor_bonus):
		lines.append("%+.0f Effective Trade Favor" % favor_bonus)
	if spell_tier > 0:
		var tier_label := "1/3" if spell_tier == 1 else ("2/3" if spell_tier == 2 else "Full")
		if spell_id == &"mana_clone" or id == &"mana_clone":
			lines.append("Equippable Tier 1 Arcane Spell (%s Charge or Press V)" % tier_label)
		else:
			var elem := "Fire" if String(spell_id).begins_with("fire") or branch_id == &"fire_magic" else "Earth"
			lines.append("Unlocks Tier %d %s Spell (%s Charge)" % [spell_tier, elem, tier_label])
	return lines
