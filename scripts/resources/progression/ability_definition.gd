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
	if spell_tier > 0:
		var tier_label := "1/3" if spell_tier == 1 else ("2/3" if spell_tier == 2 else "Full")
		lines.append("Unlocks Tier %d Spell (%s Charge)" % [spell_tier, tier_label])
	return lines
