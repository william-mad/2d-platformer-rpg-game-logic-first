class_name PlayerSpecialAttackBurst extends Area2D

const PROGRESSION_TAGS: Array[StringName] = [&"magic"]
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const HEAVY_SLAM_FX_ID := &"impacts/ground-slam"
const EARTHQUAKE_FX_ID := &"nature/quake"
const FIRE_METEOR_FX_ID := &"fire/meteor"
const FIRE_RING_FX_ID := &"fire/fire-ring"
const FIRE_EXPLOSION_FX_ID := &"explosions/big-explosion"
const Impact := preload("res://player/scripts/earth_spell_impact.gd")
const CameraShake := preload("res://player/scripts/earth_spell_camera_shake.gd")
const GROUND_FRAME_SECONDS := 0.07
const GROUND_RIPPLE_SECONDS := 0.12
const PULSE_VISUAL_SECONDS := GROUND_FRAME_SECONDS * 6.0 + GROUND_RIPPLE_SECONDS

@export var damage: float = 15.0
@export var knockout_damage: float = 0.0
@export var radius: float = 360.0
@export var pulse_count: int = 2
@export var pulse_interval: float = 0.16
@export var lifetime: float = 0.55
@export var collision_mask_value: int = 128
@export var shake_strength: float = 8.0
@export var shake_duration: float = 0.28

var source_player: Node
var elapsed: float = 0.0
var pulses_done: int = 0
var pulse_visuals: Array[float] = []
var launched: bool = false
var hit_stop_requested: bool = false
var visual_step: int = -1
var damage_query := PhysicsShapeQueryParameters2D.new()
var spell_element: StringName = ProgressionIds.MAGIC_ELEMENT_EARTH
var spell_id: StringName = &"earth_burst"


func set_element(element: StringName, id_value: StringName = &"") -> void:
	spell_element = element if element != &"" else ProgressionIds.MAGIC_ELEMENT_EARTH
	if id_value != &"":
		spell_id = id_value
	set_meta("progression_tags", [&"magic", spell_element])
	set_meta("spell_element", spell_element)
	set_meta("spell_id", spell_id)


func _ready() -> void:
	set_meta("progression_tags", PROGRESSION_TAGS)
	CombatLayers.mark_attack_spell(self)
	collision_mask = collision_mask_value
	# Damage is queried once per pulse; the effect does not need overlap monitoring.
	monitoring = false
	monitorable = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 10


func launch(
	center_position: Vector2,
	attack_source: Node,
	attack_damage: float = 15.0,
	attack_radius: float = 360.0,
	attack_pulse_count: int = 2,
	attack_pulse_interval: float = 0.16,
	attack_lifetime: float = 0.55,
	attack_collision_mask: int = 128,
	attack_shake_strength: float = 8.0,
	attack_shake_duration: float = 0.28,
	attack_knockout_damage: float = 0.0
) -> void:
	source_player = attack_source
	damage = attack_damage
	knockout_damage = maxf(attack_knockout_damage, 0.0)
	radius = maxf(attack_radius, 1.0)
	pulse_count = maxi(attack_pulse_count, 1)
	pulse_interval = maxf(attack_pulse_interval, 0.0)
	lifetime = maxf(attack_lifetime, pulse_interval * float(pulse_count))
	collision_mask_value = attack_collision_mask
	collision_mask = collision_mask_value
	shake_strength = maxf(attack_shake_strength, 0.0)
	shake_duration = maxf(attack_shake_duration, 0.0)
	global_position = center_position
	elapsed = 0.0
	pulses_done = 0
	pulse_visuals.clear()
	launched = true
	hit_stop_requested = false
	visual_step = -1
	var circle := CircleShape2D.new()
	circle.radius = radius
	damage_query.shape = circle
	damage_query.transform = Transform2D(0.0, global_position)
	damage_query.collision_mask = collision_mask_value
	damage_query.collide_with_areas = true
	damage_query.collide_with_bodies = false
	CameraShake.play(_get_camera(), shake_strength, shake_duration)
	_do_pulse()


func get_damage_source() -> Node:
	return source_player if is_instance_valid(source_player) else self


func get_knockout_damage() -> float:
	return knockout_damage


func _process(delta: float) -> void:
	if not launched:
		return
	elapsed += delta
	# Use absolute deadlines so a slow mobile frame cannot discard a pulse.
	while pulses_done < pulse_count and elapsed >= float(pulses_done) * pulse_interval:
		_do_pulse()
	while not pulse_visuals.is_empty() and elapsed - pulse_visuals[0] >= PULSE_VISUAL_SECONDS:
		pulse_visuals.pop_front()
	if elapsed >= lifetime and pulse_visuals.is_empty():
		queue_free()
		return


func _do_pulse() -> void:
	if pulses_done >= pulse_count:
		return
	pulses_done += 1
	pulse_visuals.append(elapsed)
	_spawn_pulse_fx(pulses_done)
	_damage_radius_once()


func _spawn_pulse_fx(pulse_index: int) -> void:
	var fx_parent := get_parent()
	if fx_parent == null:
		return
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		# All three fire effects have ground-anchored pivots ([112,92], [180,262], [150,208]),
		# so spawn them right on the floor baseline without negative-Y air lifting.
		if pulse_index == 1:
			PIXEL_FX_SCRIPT.spawn(fx_parent, FIRE_RING_FX_ID, global_position + Vector2(0.0, 2.0), {
				"scale": 1.15,
				"speed_scale": 1.4,
				"loop": false,
				"auto_free": true,
				"unshaded": true,
				"z_index": 12,
			})
			PIXEL_FX_SCRIPT.spawn(fx_parent, FIRE_EXPLOSION_FX_ID, global_position + Vector2(0.0, 8.0), {
				"scale": 0.72,
				"speed_scale": 1.5,
				"loop": false,
				"auto_free": true,
				"unshaded": true,
				"z_index": 13,
			})
		else:
			var side_offset := clampf(radius * 0.56, 96.0, 220.0)
			for x_off in [-side_offset, side_offset]:
				PIXEL_FX_SCRIPT.spawn(fx_parent, FIRE_METEOR_FX_ID, global_position + Vector2(x_off, 4.0), {
					"scale": 0.85,
					"speed_scale": 1.45,
					"loop": false,
					"auto_free": true,
					"unshaded": true,
					"z_index": 12,
				})
		return
	if pulse_index == 1:
		PIXEL_FX_SCRIPT.spawn(fx_parent, HEAVY_SLAM_FX_ID, global_position, {
			"scale": 1.1,
			"speed_scale": 1.6,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"z_index": 12,
		})
		PIXEL_FX_SCRIPT.spawn(fx_parent, EARTHQUAKE_FX_ID, global_position, {
			"scale": 1.0,
			"speed_scale": 1.45,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"z_index": 11,
		})
	else:
		var side_offset := clampf(radius * 0.56, 96.0, 220.0)
		PIXEL_FX_SCRIPT.spawn(fx_parent, EARTHQUAKE_FX_ID, global_position + Vector2(-side_offset, 0.0), {
			"scale": 0.92,
			"speed_scale": 1.4,
			"flip_h": true,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"z_index": 11,
		})
		PIXEL_FX_SCRIPT.spawn(fx_parent, EARTHQUAKE_FX_ID, global_position + Vector2(side_offset, 0.0), {
			"scale": 0.92,
			"speed_scale": 1.4,
			"flip_h": false,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"z_index": 11,
		})


func _damage_radius_once() -> void:
	if not is_inside_tree():
		return
	var damaged_victims: Array[Node] = []
	var results := get_world_2d().direct_space_state.intersect_shape(damage_query, 96)
	for result in results:
		var collider := result.get("collider") as Node
		if not is_instance_valid(collider) or _is_source_or_child(collider):
			continue
		if collider.has_method("try_ignite_with_fire") or collider.has_method("try_cut_with_attack"):
			if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and collider.has_method("try_ignite_with_fire"):
				collider.call("try_ignite_with_fire", global_position, radius * 0.85, get_damage_source())
			continue
		var victim := _get_hit_victim(collider)
		if victim == null or damaged_victims.has(victim):
			continue
		if CombatLayers.is_combat_immune_pair(get_damage_source(), victim):
			continue
		damaged_victims.append(victim)
		var point := Impact.contact_point(collider, global_position)
		if collider is Damage_Area:
			collider.take_damage(self)
		elif collider.has_method("take_damage"):
			if collider.has_method("set_last_damage_tags"):
				var damage_tags: Array[StringName] = [&"magic", spell_element]
				collider.call("set_last_damage_tags", damage_tags)
			collider.call("take_damage", damage, global_position, get_damage_source(), knockout_damage)
		if damaged_victims.size() <= 8:
			if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and PIXEL_FX_SCRIPT.has_effect(&"explosions/small-explosion"):
				PIXEL_FX_SCRIPT.spawn(get_parent(), &"explosions/small-explosion", point, {
					"scale": 0.45,
					"speed_scale": 1.6,
					"loop": false,
					"auto_free": true,
					"unshaded": true,
					"z_index": 12,
				})
			else:
				Impact.spawn(get_parent(), point, Vector2.UP)
		if damage > 0.0 and not hit_stop_requested:
			hit_stop_requested = true
			Impact.request_stop(self, source_player, 0.045)


func _get_hit_victim(hit_node: Node) -> Node:
	if hit_node is Damage_Area:
		var victim_owner := hit_node.get_parent()
		if victim_owner != null and victim_owner.has_method("take_damage"):
			return victim_owner

	if hit_node.has_method("take_damage"):
		return hit_node

	return null


func _is_source_or_child(node: Node) -> bool:
	var current := node
	while current != null:
		if current == source_player:
			return true

		current = current.get_parent()

	return false


func _get_camera() -> Camera2D:
	var viewport := get_viewport()
	if viewport != null:
		var current_camera := viewport.get_camera_2d()
		if current_camera != null:
			return current_camera

	if source_player != null and is_instance_valid(source_player):
		for child in source_player.get_children():
			var camera := child as Camera2D
			if camera != null:
				return camera

	return null
