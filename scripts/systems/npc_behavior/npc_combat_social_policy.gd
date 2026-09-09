extends RefCounted

const MONSTER_GROUPS: Array[StringName] = [&"monster", &"monsters", &"enemy", &"enemies"]


static func is_monster(actor: Node, groups: Array[StringName] = MONSTER_GROUPS) -> bool:
	if not is_instance_valid(actor):
		return false
	for group_name in groups:
		if actor.is_in_group(group_name):
			return true
	return false


static func allows_witness_consequences(
	victim: Node,
	monster_groups: Array[StringName] = MONSTER_GROUPS
) -> bool:
	# Evaluate the actual victim, never the attacker's current combat target.
	# This preserves consequences for player collateral and intentional attacks
	# on people, including people hurt during a fight with monsters.
	if not is_instance_valid(victim):
		return false
	return not (
		is_monster(victim, monster_groups)
		or victim.is_in_group(&"training_dummy")
	)
