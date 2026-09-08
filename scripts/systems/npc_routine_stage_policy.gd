extends RefCounted
## Semantic routine progress, independent of bodies and action/lease IDs.
## Work and food deliberately cannot enter this runner.

const CHECKPOINT_KEY := "routine_checkpoint"
const RECORD_KEY := "routine_checkpoints"
const SCHEMA := 1


static func supports(definition: NpcSpotDefinition) -> bool:
	return definition != null and not definition.routine_stages.is_empty() and definition.get_routine_stage_errors().is_empty()


static func total_minutes(definition: NpcSpotDefinition) -> float:
	var total := 0.0
	for stage in definition.routine_stages:
		total += stage.game_minutes
	return total


static func normalize(definition: NpcSpotDefinition, occurrence: String, raw: Variant = {}) -> Dictionary:
	var elapsed := 0.0
	if raw is Dictionary and raw.get("schema", 0) == SCHEMA and (
		String(raw.get("template_id", "")) == String(definition.routine_template_id)
		and String(raw.get("occurrence_key", "")) == occurrence
	):
		var value = raw.get("elapsed_game_minutes", 0.0)
		if (value is float or value is int) and is_finite(float(value)):
			elapsed = clampf(float(value), 0.0, total_minutes(definition))
	return {"schema": SCHEMA, "template_id": String(definition.routine_template_id),
		"occurrence_key": occurrence, "elapsed_game_minutes": elapsed}


static func for_record(definition: NpcSpotDefinition, occurrence: String, record: Dictionary) -> Dictionary:
	var checkpoints = record.get(RECORD_KEY, {})
	return normalize(definition, occurrence, checkpoints.get(String(definition.spot_id), {}) if checkpoints is Dictionary else {})


static func for_activity(definition: NpcSpotDefinition, activity: Dictionary) -> Dictionary:
	var metadata = activity.get("metadata", {})
	if not (metadata is Dictionary):
		metadata = {}
	var occurrence := String(activity.get("schedule_occurrence_key", metadata.get("schedule_occurrence_key", "")))
	return normalize(definition, occurrence, metadata.get(CHECKPOINT_KEY, {}))


static func completed(definition: NpcSpotDefinition, checkpoint: Dictionary) -> bool:
	return float(checkpoint.get("elapsed_game_minutes", 0.0)) >= total_minutes(definition) - 0.000001


static func stage_at(definition: NpcSpotDefinition, checkpoint: Dictionary) -> NpcActivityStage:
	var remaining := float(checkpoint.get("elapsed_game_minutes", 0.0))
	for stage in definition.routine_stages:
		if remaining < stage.game_minutes - 0.000001:
			return stage
		remaining -= stage.game_minutes
	return null


static func advance(definition: NpcSpotDefinition, checkpoint: Dictionary, minutes: float) -> Dictionary:
	var previous := normalize(definition, String(checkpoint.get("occurrence_key", "")), checkpoint)
	var start := float(previous.elapsed_game_minutes)
	var end := minf(start + (maxf(minutes, 0.0) if is_finite(minutes) else 0.0), total_minutes(definition))
	var deltas: Dictionary = {}
	var stage_start := 0.0
	for stage in definition.routine_stages:
		var overlap := maxf(minf(end, stage_start + stage.game_minutes) - maxf(start, stage_start), 0.0)
		for value_name in stage.value_deltas_per_game_hour:
			deltas[String(value_name)] = float(deltas.get(String(value_name), 0.0)) + float(stage.value_deltas_per_game_hour[value_name]) * overlap / 60.0
		stage_start += stage.game_minutes
	previous["elapsed_game_minutes"] = end
	return {"checkpoint": previous, "value_deltas": deltas, "consumed_game_minutes": end - start}


static func store_in_record(record: Dictionary, definition: NpcSpotDefinition, checkpoint: Dictionary) -> void:
	var checkpoints = record.get(RECORD_KEY, {})
	if not (checkpoints is Dictionary):
		checkpoints = {}
	checkpoints[String(definition.spot_id)] = checkpoint.duplicate(true)
	record[RECORD_KEY] = checkpoints


static func normalize_saved_records(raw: Variant) -> Dictionary:
	var normalized: Dictionary = {}
	if not (raw is Dictionary):
		return normalized
	for key in raw:
		if normalized.size() >= 64:
			break
		var value = raw[key]
		if not (value is Dictionary) or value.get("schema", 0) != SCHEMA:
			continue
		var elapsed = value.get("elapsed_game_minutes", null)
		if not (elapsed is float or elapsed is int) or not is_finite(float(elapsed)):
			continue
		var spot_id := String(key).strip_edges()
		var template_id := String(value.get("template_id", "")).strip_edges()
		var occurrence := String(value.get("occurrence_key", "")).strip_edges()
		if spot_id.is_empty() or template_id.is_empty() or occurrence.is_empty():
			continue
		if spot_id.length() > 256 or template_id.length() > 256 or occurrence.length() > 256:
			continue
		normalized[spot_id] = {"schema": SCHEMA, "template_id": template_id,
			"occurrence_key": occurrence, "elapsed_game_minutes": clampf(float(elapsed), 0.0, 8.0 * 1440.0)}
	return normalized
