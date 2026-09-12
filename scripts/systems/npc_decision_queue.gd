class_name NpcDecisionQueue extends RefCounted

## Coalesced dirty actors, in stable order. Requests arriving during a cycle run
## in the next cycle, so a busy actor cannot starve the rest of the population.
var generation: int = 0
var _pending: Dictionary = {}
var _queued: Dictionary = {}
var _cycle: Array = []
var _cursor: int = 0


func request(npc_id: String) -> void:
	if npc_id.is_empty() or _queued.has(npc_id):
		return
	_pending[npc_id] = true
	_queued[npc_id] = true


func take_next() -> String:
	if _cursor >= _cycle.size():
		if _pending.is_empty():
			return ""
		_cycle = _pending.keys()
		_cycle.sort()
		_pending.clear()
		_cursor = 0
		generation += 1
	var npc_id := String(_cycle[_cursor])
	_cursor += 1
	_queued.erase(npc_id)
	return npc_id


func clear() -> void:
	_pending.clear()
	_queued.clear()
	_cycle.clear()
	_cursor = 0
	generation += 1


func size() -> int:
	return _queued.size()


func current_cycle_remaining() -> int:
	return maxi(_cycle.size() - _cursor, 0)
