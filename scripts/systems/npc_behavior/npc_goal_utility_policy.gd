extends RefCounted
## Ranks eligible idle goals only. Producers retain target selection and authority.
## No nodes, clock reads, RNG, reservations, or mutable world state.

const Personality = preload("res://scripts/systems/npc_behavior/npc_personality_policy.gd")

enum Mode { OFF, SHADOW, ENABLED }
const NEEDS := {"Eat": "hunger", "Rest": "tired", "Recreation": "boredom", "LookForTalkTarget": "talk_need"}


static func settings_from_record(record: Dictionary) -> Dictionary:
	var state = record.get("node_state", {})
	var profile = state.get("world_simulation_profile", {}) if state is Dictionary else {}
	var settings = profile.get("goal_utility", {}) if profile is Dictionary else {}
	var result: Dictionary = settings.duplicate(true) if settings is Dictionary else {}
	result["personality"] = Personality.from_record(record)
	return result


static func mode(settings: Dictionary) -> int:
	var value = settings.get("mode", Mode.OFF)
	if (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0 and float(value) <= 2.0:
		return int(value) if float(value) == float(int(value)) else Mode.OFF
	return Mode.OFF


static func candidate(id: String, action: String, pressure: float, threshold: float, priority: int) -> Dictionary:
	return {"id": id, "action": action, "pressure": pressure, "threshold": threshold, "priority": priority}


static func rank(candidates: Array[Dictionary], settings: Dictionary = {}) -> Array[Dictionary]:
	var ranked: Array[Dictionary] = []
	var weights = settings.get("weights", {})
	for entry in candidates:
		var action := String(entry.get("action", ""))
		if not NEEDS.has(action) or String(entry.get("id", "")).is_empty():
			continue
		var pressure := _number(entry.get("pressure", 0.0), 0.0, 0.0, 100.0)
		var threshold := _number(entry.get("threshold", 0.0), 0.0, 0.0, 100.0)
		if pressure < threshold:
			continue
		var weight := _number(weights.get(action, 1.0) if weights is Dictionary else 1.0, 1.0, 0.5, 1.5)
		var traits = settings.get("personality", {})
		var personality_multiplier := Personality.goal_multiplier(action, traits if traits is Dictionary else {})
		weight = clampf(weight * personality_multiplier, 0.5, 1.5)
		var scored := entry.duplicate(true)
		scored["personality_multiplier"] = personality_multiplier
		# Serious physical needs outrank optional amusement/socializing regardless
		# of personality. Everything else compares normalized need pressure.
		scored["band"] = 1 if action in ["Eat", "Rest"] and pressure >= 90.0 else 0
		scored["score"] = weight * (0.75 * pressure / 100.0 + 0.25 * (pressure - threshold) / maxf(100.0 - threshold, 1.0))
		ranked.append(scored)
	ranked.sort_custom(_comes_before)
	return ranked


static func compare(candidates: Array[Dictionary], legacy_id: String, settings: Dictionary) -> Dictionary:
	var ranked := rank(candidates, settings)
	var selected := String(ranked[0].id) if not ranked.is_empty() else legacy_id
	return {"mode": mode(settings), "legacy_id": legacy_id, "utility_id": selected, "changed": selected != legacy_id, "candidates": ranked}


static func _comes_before(left: Dictionary, right: Dictionary) -> bool:
	if int(left.band) != int(right.band):
		return int(left.band) > int(right.band)
	if float(left.score) != float(right.score):
		return float(left.score) > float(right.score)
	if int(left.get("priority", 0)) != int(right.get("priority", 0)):
		return int(left.get("priority", 0)) > int(right.get("priority", 0))
	return String(left.id) < String(right.id)


static func _number(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), minimum, maximum)
	return fallback
