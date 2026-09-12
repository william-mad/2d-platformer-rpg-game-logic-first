extends RefCounted
## Small choice biases only. Zero is neutral; no traits grant eligibility.

static func normalize(value: Variant) -> Dictionary:
	var traits: Dictionary = value if value is Dictionary else {}
	var result := {}
	for key in ["sociability", "diligence", "risk_tolerance"]:
		var number: Variant = traits.get(key, 0.0)
		result[key] = clampf(float(number), -1.0, 1.0) if (number is int or number is float) and is_finite(float(number)) else 0.0
	return result


static func from_record(record: Dictionary) -> Dictionary:
	var state = record.get("node_state", {})
	var profile = state.get("world_simulation_profile", {}) if state is Dictionary else {}
	return normalize(profile.get("personality", {}) if profile is Dictionary else {})


static func goal_multiplier(action: String, traits: Dictionary) -> float:
	var clean := normalize(traits)
	match action:
		"LookForTalkTarget":
			return 1.0 + 0.2 * float(clean.sociability)
		"Recreation":
			return 1.0 - 0.1 * float(clean.diligence)
	return 1.0


static func fear_penalty_multiplier(traits: Dictionary) -> float:
	return 1.0 - 0.25 * float(normalize(traits).risk_tolerance)
