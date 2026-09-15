class_name WeaponMovesetDefinition extends Resource

## Assign to EquipmentProfile.moveset. Empty slots deliberately retain the
## player's base moves (e.g. an unarmed crouching strike with a sword equipped).
@export var moveset_id: StringName = &""
@export var standing_combo: ComboDefinition
@export var crouching_combo: ComboDefinition


func get_combo(slot: StringName) -> ComboDefinition:
	match slot:
		&"standing": return standing_combo
		&"crouch": return crouching_combo
	return null
