class_name NpcWorkIntention extends RefCounted

## A suspended goal is data, never an executable action or a reservation lease.
const RECORD_KEY := "suspended_work_intention"
const SCHEMA_VERSION := 1
const THREAT_ACTIONS := ["Fight", "Flee", "LookForMonster"]


static func make_id(npc_id: String, occurrence_key: String) -> String:
	return "work:%s:%s" % [npc_id, occurrence_key]


static func capture(
	npc_id: String, activity: Dictionary, checkpoint: String, now: float
) -> Dictionary:
	if (
		String(activity.get("state_name", "")) != "Work"
		or String(activity.get("source", "schedule")) != "schedule"
	):
		return {}
	var occurrence := String(activity.get("schedule_occurrence_key", ""))
	return normalize({
		"schema_version": SCHEMA_VERSION,
		"intent_id": make_id(npc_id, occurrence),
		"npc_id": npc_id,
		"spot_id": String(activity.get("spot_id", "")),
		"target_scene_path": String(activity.get("target_scene_path", "")),
		"occurrence_key": occurrence,
		"window_start_total_hours": activity.get("schedule_window_start_total_hours", -1.0),
		"window_end_total_hours": activity.get("schedule_window_end_total_hours", -1.0),
		"suspended_total_hours": now,
		"checkpoint": checkpoint,
		"lifecycle": "suspended",
	}, npc_id)


static func normalize(value: Variant, npc_id: String) -> Dictionary:
	if not (value is Dictionary) or value.is_empty():
		return {}
	for field in [
		"schema_version", "window_start_total_hours",
		"window_end_total_hours", "suspended_total_hours",
	]:
		if (
			typeof(value.get(field)) not in [TYPE_INT, TYPE_FLOAT]
			or not is_finite(float(value.get(field)))
		):
			return {}
	if float(value["schema_version"]) != float(SCHEMA_VERSION):
		return {}
	if not NpcIdentity.is_stable_id(npc_id) or String(value.get("npc_id", "")) != npc_id:
		return {}
	var spot_id := String(value.get("spot_id", "")).strip_edges()
	var occurrence := String(value.get("occurrence_key", "")).strip_edges()
	var scene_path := String(value.get("target_scene_path", ""))
	var start := float(value.get("window_start_total_hours", -1.0))
	var end := float(value.get("window_end_total_hours", -1.0))
	var suspended := float(value.get("suspended_total_hours", -1.0))
	if (
		not NpcIdentity.is_stable_id(spot_id) or occurrence.is_empty()
		or not scene_path.begins_with("res://") or scene_path.get_extension() != "tscn"
		or not is_finite(start) or not is_finite(end) or not is_finite(suspended)
		or start < 0.0 or end <= start or suspended < start or suspended >= end
	):
		return {}
	# Whitelist fields so old leases, Node references and process timers cannot leak in.
	return {
		"schema_version": SCHEMA_VERSION,
		"intent_id": make_id(npc_id, occurrence),
		"npc_id": npc_id,
		"spot_id": spot_id,
		"target_scene_path": scene_path,
		"occurrence_key": occurrence,
		"window_start_total_hours": start,
		"window_end_total_hours": end,
		"suspended_total_hours": suspended,
		"checkpoint": "travelling" if String(value.get("checkpoint", "")) == "travelling" else "working",
		"lifecycle": "suspended",
	}


static func invalid_reason(goal: Dictionary, definition: NpcSpotDefinition, now: float) -> String:
	if now < float(goal["window_start_total_hours"]) or now >= float(goal["window_end_total_hours"]):
		return "work_window_closed"
	if definition == null or definition.state_name != &"Work":
		return "work_target_missing"
	if definition.scene_path != String(goal["target_scene_path"]):
		return "work_target_changed"
	if not definition.allows_npc_id(StringName(String(goal["npc_id"]))):
		return "work_assignment_changed"
	var decision := NpcScheduleWindowPolicy.evaluate_definition(definition, now)
	if (
		not bool(decision.get("eligible", false))
		or String(decision.get("occurrence_key", "")) != String(goal["occurrence_key"])
	):
		return "work_occurrence_changed"
	return ""
