class_name EquipmentProfile
extends Resource

@export var slot_id: StringName = &""
@export var damage_multiplier: float = 1.0
@export var knockout_multiplier: float = 1.0
@export var applicable_attack_tags: Array[StringName] = []
## A weapon's moves and their XP discipline are authored together, rather than
## treating any equipped object as a sword or changing the player's Z input.
@export var moveset: WeaponMovesetDefinition

@export_group("Stat Bonuses")
@export var max_hp_bonus: float = 0.0
@export var max_mana_bonus: float = 0.0
@export var defense: float = 0.0
@export var move_speed_bonus: float = 0.0
@export var mana_charge_bonus: float = 0.0
@export_range(0.0, 0.9, 0.01) var knockout_resistance: float = 0.0


func is_valid_profile() -> bool:
	return not String(slot_id).strip_edges().is_empty() \
		and is_finite(damage_multiplier) \
		and damage_multiplier >= 0.0 \
		and is_finite(knockout_multiplier) \
		and knockout_multiplier >= 0.0 \
		and is_finite(max_hp_bonus) \
		and max_hp_bonus >= 0.0 \
		and is_finite(max_mana_bonus) \
		and max_mana_bonus >= 0.0 \
		and is_finite(defense) \
		and defense >= 0.0 \
		and is_finite(move_speed_bonus) \
		and move_speed_bonus >= 0.0 \
		and is_finite(mana_charge_bonus) \
		and mana_charge_bonus >= 0.0 \
		and is_finite(knockout_resistance) \
		and knockout_resistance >= 0.0 \
		and knockout_resistance <= 0.9


func applies_to_attack(attack_tags: Array[StringName]) -> bool:
	if applicable_attack_tags.is_empty():
		return true
	for tag: StringName in applicable_attack_tags:
		if tag in attack_tags:
			return true
	return false


func has_stat_bonuses() -> bool:
	return max_hp_bonus > 0.0 \
		or max_mana_bonus > 0.0 \
		or defense > 0.0 \
		or move_speed_bonus > 0.0 \
		or mana_charge_bonus > 0.0 \
		or knockout_resistance > 0.0


func get_stat_summary_parts() -> Array[String]:
	var parts: Array[String] = []
	if defense > 0.0:
		parts.append("DEF +%.0f" % defense)
	if max_hp_bonus > 0.0:
		parts.append("Max HP +%.0f" % max_hp_bonus)
	if max_mana_bonus > 0.0:
		parts.append("Max MP +%.0f" % max_mana_bonus)
	if move_speed_bonus > 0.0:
		parts.append("SPD +%.0f" % move_speed_bonus)
	if mana_charge_bonus > 0.0:
		parts.append("MP Charge +%.0f" % mana_charge_bonus)
	if knockout_resistance > 0.0:
		parts.append("KO Res +%.0f%%" % (knockout_resistance * 100.0))
	return parts
