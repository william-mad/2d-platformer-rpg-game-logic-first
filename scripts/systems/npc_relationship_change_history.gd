extends RefCounted

const Identity = preload("res://scripts/systems/npc_identity.gd")
const Schema = preload("res://scripts/systems/npc_social_state_schema.gd")
const MAX_ENTRIES := 128

var _entries: Array[Dictionary] = []


func clear() -> void:
	_entries.clear()


func record(changes: Dictionary, relationship: Dictionary, game_hours: float) -> void:
	var owner_id := String(relationship.get("owner_id", ""))
	var subject_id := String(relationship.get("other_id", ""))
	if not Identity.is_stable_id(owner_id) or not Identity.is_stable_id(subject_id):
		return
	var metrics: Array[Dictionary] = []
	for metric_text in Schema.get_directed_opinion_metrics():
		var delta := float(changes.get(metric_text, 0.0))
		if not is_finite(delta) or is_zero_approx(delta):
			continue
		var after := float(relationship.get(metric_text, 0.0))
		metrics.append({
			"id": metric_text, "delta": delta, "before": after - delta, "after": after,
		})
	if metrics.is_empty():
		return
	var context: Dictionary = relationship.get("last_context", {})
	_entries.append({
		"owner_id": owner_id,
		"subject_id": subject_id,
		"actor_id": String(context.get("actor_id", subject_id)),
		"actor_name": String(context.get("actor_name", relationship.get("other_name", ""))),
		"reason": String(relationship.get("last_reason", "")),
		"interaction_id": String(context.get("interaction_id", "")),
		"game_hours": game_hours,
		"metrics": metrics,
	})
	if _entries.size() > MAX_ENTRIES:
		_entries.pop_front()


func get_recent(owner_id: String, subject_id: String, limit: int = 12) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if limit <= 0:
		return result
	for index in range(_entries.size() - 1, -1, -1):
		var entry := _entries[index]
		if entry.owner_id != owner_id or entry.subject_id != subject_id:
			continue
		result.append(entry.duplicate(true))
		if result.size() >= limit:
			break
	return result
