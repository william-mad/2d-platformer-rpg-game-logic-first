extends Node
## Applies the standalone Welch analyzer to directed Relationships favor.
## This service owns only its rolling statistics state; Relationships remains
## the authoritative store for current favor.

const Analyzer = preload(
	"res://scripts/systems/favor_variability/favor_variability_analyzer.gd"
)
const RollingSample = preload(
	"res://scripts/systems/favor_variability/favor_variability_rolling_sample.gd"
)
const Identity = preload("res://scripts/systems/npc_identity.gd")
const DEFAULT_CONFIGURATION = preload(
	"res://scripts/systems/favor_variability/default_configuration.tres"
)

const SAVE_VERSION: int = 1
const INTERNAL_CONTEXT_KEY: String = "favor_variability_internal"

@export var configuration: FavorVariabilityConfiguration = DEFAULT_CONFIGURATION

var _relationships: Node
## Nested by stable owner ID then stable subject ID. Each value owns a rolling
## window, active table, per-rule crossing state, and the latest test result.
var _pair_states: Dictionary = {}


func _ready() -> void:
	call_deferred("_connect_relationship_events")


func _connect_relationship_events() -> void:
	_relationships = get_node_or_null("/root/Relationships")
	if _relationships == null:
		return
	var favor_callback := Callable(self, "_on_favor_changed")
	if (
		_relationships.has_signal("favor_changed")
		and not _relationships.favor_changed.is_connected(favor_callback)
	):
		_relationships.favor_changed.connect(favor_callback)
	var graph_callback := Callable(self, "_on_relationship_graph_replaced")
	if (
		_relationships.has_signal("relationship_graph_replaced")
		and not _relationships.relationship_graph_replaced.is_connected(graph_callback)
	):
		_relationships.relationship_graph_replaced.connect(graph_callback)


func _on_relationship_graph_replaced() -> void:
	# A replacement is used by save loading and new-game reset. SaveSystem restores
	# this service immediately after Relationships during a normal load.
	_pair_states.clear()


func _on_favor_changed(
	rel_owner: Node,
	subject: Node,
	favor: float,
	delta: float,
	relationship: Dictionary
) -> void:
	if not _configuration_enabled() or relationship.is_empty():
		return
	var context = relationship.get("last_context", {})
	if context is Dictionary and bool(context.get(INTERNAL_CONTEXT_KEY, false)):
		return
	if not is_finite(delta) or is_zero_approx(delta):
		return

	var owner_id := String(relationship.get("owner_id", "")).strip_edges()
	var subject_id := String(relationship.get("other_id", "")).strip_edges()
	if owner_id.is_empty() and _relationships != null and rel_owner != null:
		owner_id = String(_relationships.call("get_relationship_id", rel_owner)).strip_edges()
	if subject_id.is_empty() and _relationships != null and subject != null:
		subject_id = String(_relationships.call("get_relationship_id", subject)).strip_edges()
	if (
		not Identity.is_stable_id(owner_id)
		or not Identity.is_stable_id(subject_id)
		or owner_id == subject_id
	):
		return

	var profile := _resolve_profile(owner_id, subject_id)
	if profile == null or not profile.enabled:
		return
	var state := _get_or_create_pair_state(owner_id, subject_id, profile)
	if state.is_empty():
		return

	var rolling := state.get("rolling") as FavorVariabilityRollingSample
	if rolling == null:
		return
	# Use the actual favor delta emitted by the legacy relationship write as the
	# new observation; the analyzer's own follow-up write is tagged and ignored.
	rolling.push(delta)
	state["roll_count"] = int(state.get("roll_count", 0)) + 1
	var reference := profile.get_reference_table(
		StringName(String(state.get("active_table_id", "")))
	)
	if reference == null or not reference.is_valid_for_window(profile.window_size):
		return
	var result := Analyzer.welch_two_sample_t_test(
		reference.values,
		rolling.snapshot()
	)
	state["last_result"] = result
	var resulting_favor := favor
	if _passes_favor_adjustment_gate(result, rolling.size(), profile):
		var statistical_delta := float(result["t"]) * profile.favor_per_t
		if profile.maximum_absolute_favor_adjustment > 0.0:
			statistical_delta = clampf(
				statistical_delta,
				-profile.maximum_absolute_favor_adjustment,
				profile.maximum_absolute_favor_adjustment
			)
		if is_finite(statistical_delta) and not is_zero_approx(statistical_delta):
			resulting_favor = _set_favor_internal(
				owner_id,
				subject_id,
				favor + statistical_delta,
				"favor_variability_t_adjustment",
				owner,
				subject
			)
	_evaluate_gate_rules(
		owner_id,
		subject_id,
		profile,
		state,
		resulting_favor,
		result
	)


func _configuration_enabled() -> bool:
	return configuration != null and configuration.enabled


func _resolve_profile(
	owner_id: String,
	subject_id: String
) -> FavorVariabilityProfile:
	if configuration == null:
		return null
	for override in configuration.pair_overrides:
		if (
			override != null
			and override.owner_actor_id == StringName(owner_id)
			and override.subject_actor_id == StringName(subject_id)
			and override.profile != null
		):
			return override.profile
	for profile in configuration.character_profiles:
		if profile != null and profile.owner_actor_ids.has(owner_id):
			return profile
	return configuration.default_profile


func _get_or_create_pair_state(
	owner_id: String,
	subject_id: String,
	profile: FavorVariabilityProfile
) -> Dictionary:
	if not _pair_states.has(owner_id):
		_pair_states[owner_id] = {}
	var owner_rows: Dictionary = _pair_states[owner_id]
	var state: Dictionary = owner_rows.get(subject_id, {})
	if not state.is_empty() and String(state.get("profile_id", "")) == String(profile.profile_id):
		return state

	# A new directed relationship starts with the exact reference sample, matching
	# the standalone tool. Each later interaction evicts the oldest value.
	var starting_table := profile.get_starting_reference_table()
	if starting_table == null or not starting_table.is_valid_for_window(profile.window_size):
		push_warning(
			"Favor variability profile '%s' has no valid starting reference table."
			% String(profile.profile_id)
		)
		return {}
	state = {
		"profile_id": String(profile.profile_id),
		"active_table_id": String(starting_table.table_id),
		"rolling": RollingSample.new(starting_table.values, profile.window_size),
		"fired_rules": {},
		"last_result": {},
		"roll_count": 0,
	}
	owner_rows[subject_id] = state
	_pair_states[owner_id] = owner_rows
	return state


func _passes_favor_adjustment_gate(
	result: Dictionary,
	current_sample_size: int,
	profile: FavorVariabilityProfile
) -> bool:
	if not bool(result.get("valid", false)):
		return false
	if current_sample_size < profile.minimum_sample_count:
		return false
	var t_value := float(result.get("t", NAN))
	var p_value := float(result.get("p_two_tailed", NAN))
	if not is_finite(t_value) or not is_finite(p_value):
		return false
	if absf(t_value) < profile.minimum_absolute_t:
		return false
	if profile.require_statistical_significance and p_value > profile.maximum_p_value:
		return false
	return true


func _evaluate_gate_rules(
	owner_id: String,
	subject_id: String,
	profile: FavorVariabilityProfile,
	state: Dictionary,
	favor: float,
	result: Dictionary
) -> void:
	var fired_rules: Dictionary = state.get("fired_rules", {})
	var selected_rule: FavorVariabilityGateRule = null
	var rolling := state.get("rolling") as FavorVariabilityRollingSample
	for index in profile.gate_rules.size():
		var rule := profile.gate_rules[index]
		if rule == null or not rule.enabled:
			continue
		var rule_key := String(rule.rule_id)
		if rule_key.is_empty():
			rule_key = "rule_%d" % index
		if bool(fired_rules.get(rule_key, false)):
			if _gate_rule_should_rearm(rule, favor):
				fired_rules[rule_key] = false
			continue
		if not _favor_crosses_gate_rule(rule, favor):
			continue
		if not _passes_rule_evidence_gate(rule, result, rolling, profile):
			continue
		fired_rules[rule_key] = true
		selected_rule = rule
	state["fired_rules"] = fired_rules
	if selected_rule == null:
		return

	var target_table := profile.get_reference_table(selected_rule.target_table_id)
	if target_table == null or not target_table.is_valid_for_window(profile.window_size):
		push_warning(
			"Favor variability gate '%s' refers to an invalid reference table '%s'."
			% [String(selected_rule.rule_id), String(selected_rule.target_table_id)]
		)
		return
	# Like the Statistics Test rules, the last rule to fire selects the reference.
	# Keep the rolling window intact while moving the favor anchor and active table.
	state["active_table_id"] = String(target_table.table_id)
	if selected_rule.set_favor_to_table_anchor:
		_set_favor_internal(
			owner_id,
			subject_id,
			target_table.favor_anchor,
			"favor_variability_reference_gate",
			null,
			null
		)


func _favor_crosses_gate_rule(rule: FavorVariabilityGateRule, favor: float) -> bool:
	if rule.direction == FavorVariabilityGateRule.Direction.AT_OR_BELOW:
		return favor <= rule.favor_threshold
	return favor >= rule.favor_threshold


func _gate_rule_should_rearm(rule: FavorVariabilityGateRule, favor: float) -> bool:
	if rule.direction == FavorVariabilityGateRule.Direction.AT_OR_BELOW:
		return favor > rule.favor_threshold + rule.rearm_margin
	return favor < rule.favor_threshold - rule.rearm_margin


func _passes_rule_evidence_gate(
	rule: FavorVariabilityGateRule,
	result: Dictionary,
	rolling: FavorVariabilityRollingSample,
	profile: FavorVariabilityProfile
) -> bool:
	if not rule.require_statistical_gate:
		return true
	if (
		rolling == null
		or rolling.size() < profile.minimum_sample_count
		or not bool(result.get("valid", false))
	):
		return false
	var t_value := float(result.get("t", NAN))
	var p_value := float(result.get("p_two_tailed", NAN))
	return (
		is_finite(t_value)
		and is_finite(p_value)
		and absf(t_value) >= rule.minimum_absolute_t
		and p_value <= rule.maximum_p_value
	)


func _set_favor_internal(
	owner_id: String,
	subject_id: String,
	value: float,
	reason: String,
	rel_owner: Node,
	subject: Node
) -> float:
	if _relationships == null or not is_instance_valid(_relationships):
		_relationships = get_node_or_null("/root/Relationships")
	if _relationships == null or not _relationships.has_method("set_opinion_metric_by_id"):
		return value
	var context := {
		"source": "favor_variability_system",
		INTERNAL_CONTEXT_KEY: true,
	}
	if rel_owner != null and is_instance_valid(rel_owner):
		context["relationship_owner"] = rel_owner
	if subject != null and is_instance_valid(subject):
		context["other"] = subject
	return float(_relationships.call(
		"set_opinion_metric_by_id",
		owner_id,
		subject_id,
		&"favor",
		value,
		reason,
		context
	))


func get_active_reference_table_id(owner_id: String, subject_id: String) -> StringName:
	var state := _get_pair_state(owner_id, subject_id)
	return StringName(String(state.get("active_table_id", "")))


func get_last_analysis(owner_id: String, subject_id: String) -> Dictionary:
	var state := _get_pair_state(owner_id, subject_id)
	var result = state.get("last_result", {})
	return result.duplicate(true) if result is Dictionary else {}


## Behavior gates are data-only outputs for callers that want relationship
## behavior labels; this first integration changes Favor only.
func get_active_behavior_tags(owner_id: String, subject_id: String) -> Array[StringName]:
	var tags: Array[StringName] = []
	if not _configuration_enabled():
		return tags
	var profile := _resolve_profile(owner_id, subject_id)
	if profile == null or not profile.enabled:
		return tags
	var state := _get_pair_state(owner_id, subject_id)
	if state.is_empty():
		return tags
	var result: Dictionary = state.get("last_result", {})
	var favor := 50.0
	if _relationships != null and _relationships.has_method("get_favor_by_id"):
		favor = float(_relationships.call("get_favor_by_id", owner_id, subject_id, 50.0))
	for gate in profile.behavior_gates:
		if gate == null or not gate.enabled or gate.behavior_id == &"":
			continue
		if favor < gate.minimum_favor or favor > gate.maximum_favor:
			continue
		if (
			gate.required_table_id != &""
			and StringName(String(state.get("active_table_id", ""))) != gate.required_table_id
		):
			continue
		if not _behavior_evidence_matches(gate, result):
			continue
		if not tags.has(gate.behavior_id):
			tags.append(gate.behavior_id)
	return tags


func _behavior_evidence_matches(
	gate: FavorVariabilityBehaviorGate,
	result: Dictionary
) -> bool:
	if gate.minimum_absolute_t <= 0.0 and gate.t_direction == FavorVariabilityBehaviorGate.TDirection.ANY:
		return true
	if not bool(result.get("valid", false)):
		return false
	var t_value := float(result.get("t", NAN))
	var p_value := float(result.get("p_two_tailed", NAN))
	if not is_finite(t_value) or not is_finite(p_value):
		return false
	if absf(t_value) < gate.minimum_absolute_t or p_value > gate.maximum_p_value:
		return false
	match gate.t_direction:
		FavorVariabilityBehaviorGate.TDirection.POSITIVE:
			return t_value > 0.0
		FavorVariabilityBehaviorGate.TDirection.NEGATIVE:
			return t_value < 0.0
	return true


func _get_pair_state(owner_id: String, subject_id: String) -> Dictionary:
	var rows = _pair_states.get(owner_id.strip_edges(), {})
	if not (rows is Dictionary):
		return {}
	var state = rows.get(subject_id.strip_edges(), {})
	return state if state is Dictionary else {}


func get_save_data() -> Dictionary:
	var saved_states: Dictionary = {}
	for owner_id in _pair_states.keys():
		var saved_rows: Dictionary = {}
		var owner_rows = _pair_states[owner_id]
		if not (owner_rows is Dictionary):
			continue
		for subject_id in owner_rows.keys():
			var state = owner_rows[subject_id]
			if not (state is Dictionary):
				continue
			var rolling := state.get("rolling") as FavorVariabilityRollingSample
			if rolling == null:
				continue
			saved_rows[String(subject_id)] = {
				"profile_id": String(state.get("profile_id", "")),
				"active_table_id": String(state.get("active_table_id", "")),
				"rolling_values": rolling.snapshot(),
				"fired_rules": state.get("fired_rules", {}).duplicate(true),
				"last_result": _finite_result_copy(state.get("last_result", {})),
				"roll_count": int(state.get("roll_count", 0)),
			}
		if not saved_rows.is_empty():
			saved_states[String(owner_id)] = saved_rows
	return {"version": SAVE_VERSION, "states": saved_states}


func apply_save_data(data: Dictionary) -> void:
	_pair_states.clear()
	var saved_states = data.get("states", {})
	if not (saved_states is Dictionary):
		return
	for owner_key in saved_states.keys():
		var owner_id := String(owner_key).strip_edges()
		var saved_rows = saved_states[owner_key]
		if not Identity.is_stable_id(owner_id) or not (saved_rows is Dictionary):
			continue
		var restored_rows: Dictionary = {}
		for subject_key in saved_rows.keys():
			var subject_id := String(subject_key).strip_edges()
			var saved_state = saved_rows[subject_key]
			if (
				not Identity.is_stable_id(subject_id)
				or owner_id == subject_id
				or not (saved_state is Dictionary)
			):
				continue
			var profile := _resolve_profile(owner_id, subject_id)
			if profile == null or not profile.enabled:
				continue
			var table_id := StringName(String(saved_state.get(
				"active_table_id",
				profile.starting_reference_table_id
			)))
			var table := profile.get_reference_table(table_id)
			if table == null or not table.is_valid_for_window(profile.window_size):
				table = profile.get_starting_reference_table()
				if table == null or not table.is_valid_for_window(profile.window_size):
					continue
			var saved_values = saved_state.get("rolling_values", table.values)
			if not (saved_values is Array):
				saved_values = table.values
			var rolling := RollingSample.new(saved_values, profile.window_size)
			var fired_rules = saved_state.get("fired_rules", {})
			var last_result = saved_state.get("last_result", {})
			restored_rows[subject_id] = {
				"profile_id": String(profile.profile_id),
				"active_table_id": String(table.table_id),
				"rolling": rolling,
				"fired_rules": fired_rules.duplicate(true) if fired_rules is Dictionary else {},
				"last_result": last_result.duplicate(true) if last_result is Dictionary else {},
				"roll_count": maxi(int(saved_state.get("roll_count", 0)), 0),
			}
		if not restored_rows.is_empty():
			_pair_states[owner_id] = restored_rows


func _finite_result_copy(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var result: Dictionary = {}
	for key in value.keys():
		var field = value[key]
		match typeof(field):
			TYPE_FLOAT:
				if is_finite(float(field)):
					result[String(key)] = field
			TYPE_INT, TYPE_BOOL, TYPE_STRING:
				result[String(key)] = field
	return result
