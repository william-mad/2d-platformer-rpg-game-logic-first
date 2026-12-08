class_name DadNpc
extends SocialNpc

## Dad, the melee master: physical attacks cannot touch him. Whenever damage
## from a physical discipline (unarmed/sword) would land, he blinks backward
## instead — near-instant, with afterimages — and takes no damage. Magic and
## untagged damage (monster contact, blasts) still hurt him normally.
##
## Every blink angers him toward the attacker and pulls him into his Fight
## state, so sparring with the sword always escalates into his melee pressure.
## The blink has a reserved "blink" animation slot; afterimages are placeholder
## effects that pixel art can replace.

const _PHYSICAL_DISCIPLINES: Array[StringName] = [&"unarmed", &"sword"]
const _BLINK_COOLDOWN_SECONDS: float = 0.2

@export_group("Deflect Blink")
@export var blink_enabled: bool = true
@export_range(20.0, 400.0, 5.0, "suffix:px") var blink_distance: float = 150.0
@export_range(1, 8, 1) var blink_ghost_count: int = 4
@export var blink_ghost_color: Color = Color(0.72, 0.8, 1.0, 0.45)
## Blinking raises Dad's anger toward the attacker to at least this value, so
## sparring escalates into his fight state.
@export_range(0.0, 100.0, 1.0) var blink_anger_minimum: float = 80.0

var _blink_cooldown_timer: float = 0.0
var last_blink_ghost_count: int = 0
var _fight_request_pending: bool = false
var _fight_request_countdown: float = 0.0
var _last_deflect_attacker: Node2D


func _physics_process(delta: float) -> void:
	_blink_cooldown_timer = maxf(_blink_cooldown_timer - delta, 0.0)
	_tick_fight_request(delta)
	super._physics_process(delta)


func _tick_fight_request(delta: float) -> void:
	if not _fight_request_pending:
		return
	# The deflect's anger change spawns a deferred ReactToEvent reaction; the
	# Fight request rides the same public route the reprimand coordinator uses
	# (can_start_fight_with -> can_transition_to_state -> request_state) once
	# the initial reaction has had its moment.
	_fight_request_countdown -= delta
	if _fight_request_countdown > 0.0:
		return
	if npc_state_machine != null and npc_state_machine.is_primary_state(&"Fight"):
		_fight_request_pending = false
		return
	var attacker := _last_deflect_attacker
	if attacker == null or not is_instance_valid(attacker) or npc_state_machine == null:
		_fight_request_pending = false
		return
	if npc_state_machine.can_start_fight_with(attacker):
		npc_state_machine.request_state(&"Fight", attacker, "dad_deflect", 90)
	if _fight_request_countdown < -6.0:
		# ~7s of retries and the escalation still has not stuck: stand down.
		_fight_request_pending = false


func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	knockout_damage: float = 0.0
) -> void:
	if CombatLayers.is_combat_immune_pair(damage_source, self):
		return
	if blink_enabled and amount > 0.0 and _incoming_attack_is_physical():
		if _blink_cooldown_timer <= 0.0:
			_blink_cooldown_timer = _BLINK_COOLDOWN_SECONDS
			_blink_back_away_from(damage_source_position, damage_source)
		# Immune either way: physical damage never lands.
		return
	super.take_damage(amount, damage_source_position, damage_source, knockout_damage)


func _incoming_attack_is_physical() -> bool:
	var damage_events := get_node_or_null("/root/DamageEvents")
	if damage_events == null or not damage_events.has_method("get_current_attack_context"):
		return false
	var context: Dictionary = damage_events.call("get_current_attack_context")
	if context.is_empty():
		return false
	var discipline := StringName(String(context.get("discipline_id", "")))
	return discipline in _PHYSICAL_DISCIPLINES


func _blink_back_away_from(source_position: Vector2, attacker: Node) -> void:
	var threat_position := source_position
	if source_position == Vector2.ZERO and attacker is Node2D:
		threat_position = (attacker as Node2D).global_position
	var blink_dir := signf(global_position.x - threat_position.x)
	if is_zero_approx(blink_dir):
		blink_dir = 1.0

	var sprite := get_node_or_null("BodyVisual/DadSprite") as Sprite2D
	var ghost_parent: Node = get_tree().current_scene
	if ghost_parent == null or ghost_parent == self or is_ancestor_of(ghost_parent):
		ghost_parent = get_tree().root
	if ghost_parent == null:
		return

	# Shorten the blink if a wall is in the way instead of clipping through it.
	var movement := Vector2(blink_dir * blink_distance, 0.0)
	while absf(movement.x) > 8.0 and test_move(global_transform, movement):
		movement.x *= 0.5

	# Place fixed world-space samples from Dad's starting point toward his actual
	# destination. Parenting them to BodyVisual would make the trail move with him.
	var ghost_count := maxi(blink_ghost_count, 1)
	last_blink_ghost_count = ghost_count
	for index in ghost_count:
		var progress := float(index) / float(ghost_count)
		NpcCombatVisuals.spawn_sprite_ghost(
			sprite,
			Vector2(movement.x * progress, 0.0),
			Color(
				blink_ghost_color.r,
				blink_ghost_color.g,
				blink_ghost_color.b,
				blink_ghost_color.a * (0.25 + progress * 0.75)
			),
			0.28,
			ghost_parent
		)

	global_position += movement

	_request_fight_against(attacker)


func _request_fight_against(attacker: Node) -> void:
	# Getting deflected enrages Dad: he answers with his melee pressure.
	if attacker == null or not is_instance_valid(attacker):
		return
	if not (attacker.is_in_group("player") or attacker.is_in_group("npc")):
		return
	var relationships := get_node_or_null("/root/Relationships")
	if relationships != null and relationships.has_method("set_opinion_metric"):
		var current_anger := float(relationships.call("get_opinion_metric", self, attacker, &"anger", 0.0))
		relationships.call(
			"set_opinion_metric",
			self,
			attacker,
			&"anger",
			maxf(current_anger, blink_anger_minimum),
			"dad_deflect"
		)
	# The Fight escalation lands through _tick_fight_request once the initial
	# reaction has had its moment.
	if npc_state_machine != null and not npc_state_machine.is_primary_state(&"Fight"):
		_last_deflect_attacker = attacker
		_fight_request_pending = true
		_fight_request_countdown = 1.2
