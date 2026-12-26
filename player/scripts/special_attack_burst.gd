class_name PlayerSpecialAttackBurst extends Area2D

const PROGRESSION_TAGS: Array[StringName] = [&"magic"]
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const HEAVY_SLAM_FX_ID := &"impacts/ground-slam"
const EARTHQUAKE_FX_ID := &"nature/quake"
const FIRE_METEOR_FX_ID := &"fire/meteor"
const FIRE_RING_FX_ID := &"fire/fire-ring"
const FIRE_EXPLOSION_FX_ID := &"explosions/big-explosion"
const FIRE_LIGHT_BURST_FX_ID := &"explosions/nuke"
const FIRE_DEBRIS_SCRIPT := preload("res://player/scripts/fire_blast_debris.gd")
const Impact := preload("res://player/scripts/earth_spell_impact.gd")
const CameraShake := preload("res://player/scripts/earth_spell_camera_shake.gd")
const GROUND_FRAME_SECONDS := 0.07
const GROUND_RIPPLE_SECONDS := 0.12
const PULSE_VISUAL_SECONDS := GROUND_FRAME_SECONDS * 6.0 + GROUND_RIPPLE_SECONDS
const FIRE_LIGHT_FLASH_SECONDS := 0.52
const FIRE_DEBRIS_DAMAGE_RATIO := 0.22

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
var _spawned_debris_count: int = 0
var _spawned_light_fx: PixelFxPlayer
var _spawned_explosion_fx: PixelFxPlayer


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
	_spawned_debris_count = 0
	_spawned_light_fx = null
	_spawned_explosion_fx = null
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		material = PIXEL_FX_SCRIPT._get_additive_material()
		z_index = 14
	else:
		material = null
		z_index = 10
	var circle := CircleShape2D.new()
	circle.radius = radius
	damage_query.shape = circle
	damage_query.transform = Transform2D(0.0, global_position)
	damage_query.collision_mask = collision_mask_value
	damage_query.collide_with_areas = true
	damage_query.collide_with_bodies = false
	CameraShake.play(_get_camera(), shake_strength, shake_duration)
	_do_pulse()
	queue_redraw()


func get_damage_source() -> Node:
	return source_player if is_instance_valid(source_player) else self


func get_knockout_damage() -> float:
	return knockout_damage


func get_spawned_debris_count() -> int:
	return _spawned_debris_count


func get_debris_damage() -> float:
	return maxf(roundf(damage * FIRE_DEBRIS_DAMAGE_RATIO), 2.0)


func _process(delta: float) -> void:
	if not launched:
		return
	elapsed += delta
	# Use absolute deadlines so a slow mobile frame cannot discard a pulse.
	while pulses_done < pulse_count and elapsed >= float(pulses_done) * pulse_interval:
		_do_pulse()
	while not pulse_visuals.is_empty() and elapsed - pulse_visuals[0] >= PULSE_VISUAL_SECONDS:
		pulse_visuals.pop_front()
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		queue_redraw()
	if elapsed >= lifetime and pulse_visuals.is_empty():
		queue_free()
		return


func _draw() -> void:
	if not launched or spell_element != ProgressionIds.MAGIC_ELEMENT_FIRE:
		return
	var flash_t := clampf(elapsed / FIRE_LIGHT_FLASH_SECONDS, 0.0, 1.0)
	if flash_t >= 1.0:
		return
	var inv := 1.0 - flash_t
	var ease_out := 1.0 - pow(inv, 3.0)

	# 1. Layered radiant above-ground light blast dome right at the detonation center
	#    (strictly clipped at floor y = 0 so it never bleeds into the ground).
	var outer_rx := lerpf(78.0, radius * 0.68, ease_out)
	var outer_ry := outer_rx * 0.52
	_draw_upper_half_ellipse(Vector2.ZERO, outer_rx, outer_ry, Color(1.0, 0.56, 0.14, 0.20 * inv))
	_draw_upper_half_ellipse(Vector2.ZERO, outer_rx * 0.78, outer_ry * 0.78, Color(1.0, 0.76, 0.30, 0.34 * inv))
	_draw_upper_half_ellipse(Vector2.ZERO, outer_rx * 0.56, outer_ry * 0.58, Color(1.0, 0.90, 0.58, 0.58 * inv))
	_draw_upper_half_ellipse(Vector2.ZERO, outer_rx * 0.36, outer_ry * 0.40, Color(1.0, 0.97, 0.84, 0.84 * inv))
	_draw_upper_half_ellipse(Vector2.ZERO, outer_rx * 0.20, outer_ry * 0.24, Color(1.0, 1.0, 0.98, 0.96 * inv * inv))

	# 2. Bright expanding floor-level light glare & shockwave gleam across the full blast radius.
	var flare_half_w := lerpf(88.0, radius * 1.02, ease_out)
	var flare_half_h := lerpf(18.0, 2.0, flash_t)
	var flare_y := -10.0
	var flare_pts := PackedVector2Array([
		Vector2(-flare_half_w, flare_y),
		Vector2(0.0, flare_y - flare_half_h),
		Vector2(flare_half_w, flare_y),
		Vector2(0.0, minf(flare_y + flare_half_h, 0.0)),
	])
	draw_colored_polygon(flare_pts, Color(1.0, 0.96, 0.80, 0.88 * inv))
	var wave_rx := lerpf(64.0, radius, ease_out)
	draw_line(Vector2(-wave_rx, -2.0), Vector2(wave_rx, -2.0), Color(1.0, 0.94, 0.68, 0.92 * inv), 3.0)
	draw_line(Vector2(-wave_rx * 0.82, -5.0), Vector2(wave_rx * 0.82, -5.0), Color(1.0, 0.74, 0.30, 0.58 * inv), 2.0)


func _draw_upper_half_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var segs := 20
	var pts := PackedVector2Array()
	pts.resize(segs + 1)
	for i in range(segs + 1):
		var a := PI + PI * float(i) / float(segs) # PI..2*PI => strictly y <= center.y (above floor)
		pts[i] = center + Vector2(cos(a) * rx, sin(a) * ry)
	draw_colored_polygon(pts, col)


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
		# Expanded, flattened ground-hugging Fire Blast with a bright radiant center flash
		# and arcing burning meteor debris erupting outward across the expanded blast zone.
		var radius_scale := clampf(radius / 360.0, 0.85, 1.65)
		if pulse_index == 1:
			PIXEL_FX_SCRIPT.spawn(fx_parent, FIRE_RING_FX_ID, global_position + Vector2(0.0, 2.0), {
				"scale": Vector2(2.15 * radius_scale, 0.32),
				"max_frame": 36,
				"fade_out_frames": 10,
				"speed_scale": 1.45,
				"loop": false,
				"auto_free": true,
				"unshaded": true,
				"z_index": 12,
			})
			_spawned_explosion_fx = PIXEL_FX_SCRIPT.spawn(fx_parent, FIRE_EXPLOSION_FX_ID, global_position + Vector2(0.0, 4.0), {
				"scale": Vector2(1.55 * radius_scale, 0.48),
				"crop_top_px": 92,
				"max_frame": 15,
				"fade_out_frames": 6,
				"speed_scale": 1.45,
				"loop": false,
				"auto_free": true,
				"unshaded": true,
				"z_index": 13,
			})
			# Additive golden-white shockwave core blast right in the middle for heavy light punch.
			PIXEL_FX_SCRIPT.spawn(fx_parent, FIRE_EXPLOSION_FX_ID, global_position + Vector2(0.0, 3.0), {
				"scale": Vector2(1.15 * radius_scale, 0.40),
				"crop_top_px": 110,
				"max_frame": 11,
				"fade_out_frames": 5,
				"speed_scale": 1.65,
				"loop": false,
				"auto_free": true,
				"additive": true,
				"modulate": Color(1.0, 0.95, 0.72, 0.95),
				"z_index": 14,
			})
			# Additive blinding pixel-art light blast dome right at the center (frames 0..6 only,
			# floor-clipped via crop_bottom_px so it erupts cleanly upward with no compressed star).
			if PIXEL_FX_SCRIPT.has_effect(FIRE_LIGHT_BURST_FX_ID):
				_spawned_light_fx = PIXEL_FX_SCRIPT.spawn(fx_parent, FIRE_LIGHT_BURST_FX_ID, global_position + Vector2(0.0, 2.0), {
					"scale": Vector2(1.38 * radius_scale, 0.72),
					"crop_bottom_px": 36,
					"max_frame": 6,
					"fade_out_frames": 3,
					"speed_scale": 1.35,
					"loop": false,
					"auto_free": true,
					"additive": true,
					"modulate": Color(1.0, 0.95, 0.78, 1.0),
					"z_index": 15,
				})
			_spawn_fire_debris_volley(fx_parent, 1)
		else:
			# Secondary center light flash + far-reaching outward meteor debris volley.
			if PIXEL_FX_SCRIPT.has_effect(FIRE_LIGHT_BURST_FX_ID):
				PIXEL_FX_SCRIPT.spawn(fx_parent, FIRE_LIGHT_BURST_FX_ID, global_position + Vector2(0.0, 2.0), {
					"scale": Vector2(1.05 * radius_scale, 0.58),
					"crop_bottom_px": 36,
					"max_frame": 4,
					"fade_out_frames": 2,
					"speed_scale": 1.75,
					"loop": false,
					"auto_free": true,
					"additive": true,
					"modulate": Color(1.0, 0.88, 0.62, 0.88),
					"z_index": 15,
				})
			_spawn_fire_debris_volley(fx_parent, 2)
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
					"scale": Vector2(0.55, 0.34),
					"max_frame": 22,
					"fade_out_frames": 7,
					"speed_scale": 1.65,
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


func _spawn_fire_debris_volley(fx_parent: Node, pulse_index: int) -> void:
	if fx_parent == null:
		return
	var debris_dmg := get_debris_damage()
	var debris_ko := knockout_damage * 0.2
	var debris_mask := collision_mask_value | 1 # Hit damageable targets (128) + solid ground (1).
	var reach_scale := clampf(radius / 470.0, 0.72, 1.35)
	var specs: Array[Dictionary] = []
	if pulse_index == 1:
		specs = [
			{"offset": Vector2(-12.0, -16.0), "vel": Vector2(-175.0 * reach_scale, -375.0), "g": 1150.0},
			{"offset": Vector2(18.0, -20.0), "vel": Vector2(225.0 * reach_scale, -425.0), "g": 1130.0},
			{"offset": Vector2(-24.0, -22.0), "vel": Vector2(-345.0 * reach_scale, -505.0), "g": 1090.0},
			{"offset": Vector2(20.0, -18.0), "vel": Vector2(390.0 * reach_scale, -460.0), "g": 1100.0},
		]
	else:
		specs = [
			{"offset": Vector2(-16.0, -24.0), "vel": Vector2(-470.0 * reach_scale, -545.0), "g": 1060.0},
			{"offset": Vector2(22.0, -22.0), "vel": Vector2(440.0 * reach_scale, -515.0), "g": 1070.0},
		]
	for spec in specs:
		var debris: Area2D = FIRE_DEBRIS_SCRIPT.new()
		fx_parent.add_child(debris)
		debris.call(
			"launch",
			global_position + (spec["offset"] as Vector2),
			spec["vel"] as Vector2,
			source_player,
			debris_dmg,
			float(spec["g"]),
			1.65,
			debris_mask,
			debris_ko
		)
		_spawned_debris_count += 1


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
