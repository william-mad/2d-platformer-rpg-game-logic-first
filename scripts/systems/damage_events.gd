extends Node

signal damage_dealt(amount: float, attacker: Node, target: Node)
## Only accepted damage during an explicitly attributed delivery qualifies for XP.
signal attack_confirmed(amount: float, attacker: Node, target: Node, context: Dictionary)

var _attack_deliveries: Array[Dictionary] = []


func begin_attack_delivery(attacker: Node, target: Node, context: Dictionary) -> void:
	# Synchronous, scoped attribution: no stale "last punch" can label later spell,
	# environmental or reflected damage. A stack also isolates nested damage calls.
	_attack_deliveries.append({"attacker": attacker, "target": target,
		"context": context.duplicate(true), "confirmed": false})


func end_attack_delivery() -> void:
	if not _attack_deliveries.is_empty():
		_attack_deliveries.pop_back()


func confirm_attack(amount: float, attacker: Node, target: Node) -> void:
	if amount <= 0.0 or not is_finite(amount) or _attack_deliveries.is_empty():
		return
	var delivery: Dictionary = _attack_deliveries.back()
	if delivery.confirmed or delivery.attacker != attacker or delivery.target != target:
		return
	# Commit before signals: even a target emitting twice cannot double-pay a hit.
	delivery.confirmed = true
	attack_confirmed.emit(amount, attacker, target, delivery.context.duplicate(true))


func get_current_attack_context() -> Dictionary:
	# Read-only view of the innermost active delivery (empty when damage is not
	# part of an attributed attack, e.g. monster contact or spell impacts).
	if _attack_deliveries.is_empty():
		return {}
	return _attack_deliveries.back().context


func emit_damage_dealt(amount: float, attacker: Node, target: Node) -> void:
	if amount <= 0.0:
		return

	confirm_attack(amount, attacker, target)
	damage_dealt.emit(amount, attacker, target)
