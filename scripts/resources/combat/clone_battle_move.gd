class_name CloneBattleMove
extends Resource

## Data-driven battle move definition for the Mana Clone's combat repertoire.
## Reuses Player's existing ComboDefinition / AttackDefinition assets so new
## melee techniques, weapon combos, or special strikes can be authored as .tres
## resources and taught to the clone progressively via PlayerCloneSystem.

@export var move_id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var tags: Array[StringName] = [&"melee"]
@export var combo_definition: ComboDefinition
@export_range(16.0, 260.0, 2.0, "suffix:px") var engage_range: float = 52.0
@export_range(0.0, 420.0, 5.0, "suffix:px/s") var lunge_speed: float = 110.0
@export_range(0.1, 3.0, 0.05) var damage_multiplier: float = 0.75
@export_range(0.1, 5.0, 0.05, "suffix:s") var cooldown_seconds: float = 0.75
@export_range(0.1, 10.0, 0.1) var priority_weight: float = 1.0
@export var requires_equipped_weapon_tag: StringName = &""
@export var requires_ability_id: StringName = &""


func is_valid_move() -> bool:
	return (
		move_id != &""
		and combo_definition != null
		and combo_definition.has_attack(0)
	)


func get_attack_count() -> int:
	if combo_definition == null:
		return 0
	return combo_definition.attacks.size()


func get_attack(index: int) -> AttackDefinition:
	if combo_definition == null:
		return null
	return combo_definition.get_attack(index)
