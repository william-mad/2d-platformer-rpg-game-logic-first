class_name CombatLayers
extends RefCounted

const ATTACK_SPELL_DETECTION_LAYER_INDEX := 11
const ATTACK_SPELL_DETECTION_LAYER := 1 << (ATTACK_SPELL_DETECTION_LAYER_INDEX - 1)
# Temporary combat rule: NPCs and the player ignore each other's attacks/spells
# while both can still fight monsters and training targets normally.
const PLAYER_NPC_COMBAT_IMMUNE: bool = true

const _MONSTER_GROUPS: Array[StringName] = [
	&"monster",
	&"monsters",
	&"enemy",
	&"enemies",
]


static func mark_attack_spell(collision_object: CollisionObject2D) -> void:
	if collision_object == null:
		return

	collision_object.collision_layer = collision_object.collision_layer | ATTACK_SPELL_DETECTION_LAYER


static func resolve_combat_actor(node: Node) -> Node:
	if node == null or not is_instance_valid(node):
		return null

	var current: Node = node
	if current is Damage_Area:
		current = current.get_parent()
	elif current.has_method("get_damage_source"):
		var source := current.call("get_damage_source") as Node
		if source != null and is_instance_valid(source) and source != current:
			current = source

	var walker: Node = current
	while walker != null and is_instance_valid(walker):
		if _is_monster_node(walker) or walker.is_in_group(&"player") or walker.is_in_group(&"npc") or walker.is_in_group(&"player_clone"):
			return walker
		walker = walker.get_parent()

	return current


static func is_player_actor(node: Node) -> bool:
	var actor := resolve_combat_actor(node)
	if actor == null or _is_monster_node(actor):
		return false
	return actor.is_in_group(&"player")


static func is_clone_actor(node: Node) -> bool:
	var actor := resolve_combat_actor(node)
	if actor == null or _is_monster_node(actor):
		return false
	return actor.is_in_group(&"player_clone")


static func is_npc_actor(node: Node) -> bool:
	var actor := resolve_combat_actor(node)
	if actor == null or _is_monster_node(actor):
		return false
	return actor.is_in_group(&"npc")


static func is_combat_immune_pair(attacker: Node, victim: Node) -> bool:
	var attacker_actor := resolve_combat_actor(attacker)
	var victim_actor := resolve_combat_actor(victim)
	if attacker_actor == null or victim_actor == null or attacker_actor == victim_actor:
		return false

	var attacker_is_monster := _is_monster_node(attacker_actor)
	var victim_is_monster := _is_monster_node(victim_actor)
	if attacker_is_monster or victim_is_monster:
		return false

	var attacker_is_player := attacker_actor.is_in_group(&"player")
	var attacker_is_clone := attacker_actor.is_in_group(&"player_clone")
	var attacker_is_npc := attacker_actor.is_in_group(&"npc")
	var victim_is_player := victim_actor.is_in_group(&"player")
	var victim_is_clone := victim_actor.is_in_group(&"player_clone")
	var victim_is_npc := victim_actor.is_in_group(&"npc")

	# The player and their own Mana Clone never damage each other.
	if (attacker_is_player and victim_is_clone) or (attacker_is_clone and victim_is_player):
		return true

	if not PLAYER_NPC_COMBAT_IMMUNE:
		return false

	var attacker_is_friendly_player_side := attacker_is_player or attacker_is_clone
	var victim_is_friendly_player_side := victim_is_player or victim_is_clone
	return (attacker_is_friendly_player_side and victim_is_npc) or (attacker_is_npc and victim_is_friendly_player_side)


static func _is_monster_node(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	for group_name in _MONSTER_GROUPS:
		if node.is_in_group(group_name):
			return true
	return false
