class_name NpcShowerSpot extends NpcNeedSpot

## Interactive shower routine spot that stays completely off when unused and
## runs layered water spray, floor-drain splash, and warm rising steam only
## while an NPC or the Player is actively showering here.

const CHARACTER_GROUPS: Array[StringName] = [&"player", &"npc", &"social_npc"]

static var _water_streak_texture: ImageTexture
static var _water_drop_texture: ImageTexture
static var _steam_puff_texture: ImageTexture

@export_group("Shower Effects")
@export_range(1, 128, 1) var idle_particle_amount: int = 34
@export_range(1, 128, 1) var active_particle_amount: int = 48
@export_range(0.1, 20.0, 0.1) var pulse_speed: float = 4.5
@export_range(16.0, 256.0, 1.0, "suffix:px") var active_detect_radius: float = 96.0
@export var water_z_index: int = -4
@export var steam_z_index: int = -3

@onready var water_particles: CPUParticles2D = get_node_or_null("%WaterParticles") as CPUParticles2D
@onready var splash_particles: CPUParticles2D = get_node_or_null("%SplashParticles") as CPUParticles2D
@onready var steam_particles: CPUParticles2D = get_node_or_null("%SteamParticles") as CPUParticles2D
@onready var top_steam_particles: CPUParticles2D = get_node_or_null("%TopSteamParticles") as CPUParticles2D
@onready var water_visual: CanvasItem = get_node_or_null("%WaterVisual") as CanvasItem

var shower_animation_time: float = 0.0
var _shower_active: bool = false
var _manual_active_override: int = -1 # -1 = auto detect, 0 = force off, 1 = force on


func _ready() -> void:
	super._ready()
	_configure_particle_visuals()
	_shower_active = false
	_set_particles_enabled(false)


func _process(delta: float) -> void:
	super._process(delta)
	_sync_shower_active_state()
	if _shower_active:
		_animate_shower_particles(delta)


func is_shower_running() -> bool:
	return _shower_active


func uses_aligned_routine_presentation() -> bool:
	return true


func set_shower_active_override(mode: int) -> void:
	_manual_active_override = clampi(mode, -1, 1)
	_sync_shower_active_state()


func refresh_shower_state_now() -> void:
	_sync_shower_active_state()


func _sync_shower_active_state() -> void:
	var should_run := false
	if _manual_active_override == 1:
		should_run = true
	elif _manual_active_override == 0:
		should_run = false
	else:
		should_run = _has_active_shower_occupant()

	if should_run != _shower_active:
		_shower_active = should_run
		_set_particles_enabled(_shower_active)


func _has_active_shower_occupant() -> bool:
	if not is_inside_tree():
		return false
	var tree := get_tree()
	if tree == null:
		return false
	var host := get_parent()
	var checked_ids: Dictionary = {}

	for body in get_overlapping_bodies():
		var body_2d := body as Node2D
		if body_2d == null or not is_instance_valid(body_2d):
			continue
		checked_ids[body_2d.get_instance_id()] = true
		if _is_character_showering_here(body_2d):
			return true

	for group_name in CHARACTER_GROUPS:
		for candidate in tree.get_nodes_in_group(group_name):
			var character := candidate as Node2D
			if character == null or not is_instance_valid(character):
				continue
			if host != null and not host.is_ancestor_of(character):
				continue
			var cid := character.get_instance_id()
			if checked_ids.has(cid):
				continue
			checked_ids[cid] = true
			if absf(character.global_position.x - global_position.x) > active_detect_radius:
				continue
			if absf(character.global_position.y - global_position.y) > 120.0:
				continue
			if _is_character_showering_here(character):
				return true

	return false


func _is_character_showering_here(character: Node2D) -> bool:
	if character.is_in_group(&"player"):
		var active_spot: Variant = character.get("active_spot")
		if active_spot == self:
			return true
		return StringName(character.get("active_spot_action")) == &"shower"

	var machine_node := character.get_node_or_null("NpcStateMachine")
	if machine_node == null:
		return false
	var npc_state: Variant = machine_node.get("current_state")
	if not (npc_state is Node) or not is_instance_valid(npc_state):
		return false
	var state_name := StringName((npc_state as Node).name)
	if state_name == &"RoutineTask":
		var stage_anim := StringName(npc_state.get("stage_animation_id"))
		if stage_anim == &"shower":
			return true
		var target: Variant = npc_state.get("active_routine_target")
		if target == self or target is NpcShowerSpot:
			var timer_val: float = float(npc_state.get("routine_timer"))
			if timer_val > 0.0 or absf(character.global_position.x - global_position.x) <= 64.0:
				return true
	if state_name == &"ScriptedHold" and machine_node.has_method("get_scripted_hold_animation"):
		return StringName(machine_node.call("get_scripted_hold_animation")) == &"shower"
	return false


func _set_particles_enabled(enabled: bool) -> void:
	if water_particles != null:
		water_particles.emitting = enabled
	if splash_particles != null:
		splash_particles.emitting = enabled
	if steam_particles != null:
		steam_particles.emitting = enabled
	if top_steam_particles != null:
		top_steam_particles.emitting = enabled
	if water_visual != null:
		water_visual.visible = enabled


func _configure_particle_visuals() -> void:
	if water_particles != null:
		water_particles.z_as_relative = false
		water_particles.z_index = water_z_index
		water_particles.texture = _get_water_streak_texture()
		water_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		water_particles.color = Color.WHITE
		water_particles.color_ramp = _build_water_spray_gradient()

	if splash_particles != null:
		splash_particles.z_as_relative = false
		splash_particles.z_index = water_z_index
		splash_particles.texture = _get_water_drop_texture()
		splash_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		splash_particles.color = Color.WHITE
		splash_particles.color_ramp = _build_splash_gradient()

	if steam_particles != null:
		steam_particles.z_as_relative = false
		steam_particles.z_index = steam_z_index
		steam_particles.texture = _get_steam_puff_texture()
		steam_particles.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		steam_particles.color = Color.WHITE
		steam_particles.color_ramp = _build_steam_gradient(0.24)
		steam_particles.scale_amount_curve = _build_steam_scale_curve(0.55, 1.45)

	if top_steam_particles != null:
		top_steam_particles.z_as_relative = false
		top_steam_particles.z_index = steam_z_index
		top_steam_particles.texture = _get_steam_puff_texture()
		top_steam_particles.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		top_steam_particles.color = Color.WHITE
		top_steam_particles.color_ramp = _build_steam_gradient(0.28)
		top_steam_particles.scale_amount_curve = _build_steam_scale_curve(0.75, 1.85)


func _animate_shower_particles(delta: float) -> void:
	shower_animation_time += delta * pulse_speed
	var pulse := 0.5 + sin(shower_animation_time) * 0.5

	if water_particles != null:
		water_particles.modulate.a = lerpf(0.86, 1.0, pulse)
	if splash_particles != null:
		splash_particles.modulate.a = lerpf(0.82, 1.0, pulse)
	if steam_particles != null:
		steam_particles.modulate.a = lerpf(0.82, 1.0, pulse)
	if top_steam_particles != null:
		top_steam_particles.modulate.a = lerpf(0.80, 1.0, pulse)
	if water_visual != null:
		water_visual.modulate.a = lerpf(0.45, 0.9, pulse)


static func _get_water_streak_texture() -> ImageTexture:
	if _water_streak_texture != null:
		return _water_streak_texture
	# Crisp 3x10 elongated shower droplet streak with translucent tail and bright tip.
	var img := Image.create(3, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y in 10:
		var t := float(y) / 9.0
		var center_alpha := clampf(pow(t, 0.75), 0.12, 1.0)
		var edge_alpha := center_alpha * (0.42 if y >= 5 else 0.18)
		var core_col := Color(0.86, 0.96, 1.0, center_alpha) if y >= 7 else Color(0.68, 0.90, 1.0, center_alpha * 0.85)
		var side_col := Color(0.55, 0.84, 0.98, edge_alpha)
		img.set_pixel(1, y, core_col)
		if y >= 3:
			img.set_pixel(0, y, side_col)
			img.set_pixel(2, y, side_col)
	_water_streak_texture = ImageTexture.create_from_image(img)
	return _water_streak_texture


static func _get_water_drop_texture() -> ImageTexture:
	if _water_drop_texture != null:
		return _water_drop_texture
	var img := Image.create(3, 3, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var edge := Color(0.64, 0.90, 1.0, 0.55)
	img.set_pixel(1, 0, edge)
	img.set_pixel(0, 1, edge)
	img.set_pixel(2, 1, edge)
	img.set_pixel(1, 2, edge)
	img.set_pixel(1, 1, Color(0.92, 0.98, 1.0, 0.96))
	_water_drop_texture = ImageTexture.create_from_image(img)
	return _water_drop_texture


static func _get_steam_puff_texture() -> ImageTexture:
	if _steam_puff_texture != null:
		return _steam_puff_texture
	# Soft 28x28 organic misty puff (no boxy edges).
	var size := 28
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size - 1, size - 1) * 0.5
	var max_r := float(size) * 0.5
	for y in size:
		for x in size:
			var p := Vector2(float(x), float(y))
			var d_main := p.distance_to(center) / max_r
			var d_lobe := p.distance_to(center + Vector2(-3.2, 1.8)) / (max_r * 0.82)
			var d_lobe2 := p.distance_to(center + Vector2(3.4, -1.2)) / (max_r * 0.78)
			var a := clampf(1.0 - smoothstep(0.18, 1.0, d_main), 0.0, 1.0)
			a = maxf(a, clampf(1.0 - smoothstep(0.15, 1.0, d_lobe), 0.0, 1.0) * 0.72)
			a = maxf(a, clampf(1.0 - smoothstep(0.15, 1.0, d_lobe2), 0.0, 1.0) * 0.68)
			img.set_pixel(x, y, Color(0.95, 0.98, 1.0, a * a))
	_steam_puff_texture = ImageTexture.create_from_image(img)
	return _steam_puff_texture


static func _build_water_spray_gradient() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.14, 0.78, 1.0])
	g.colors = PackedColorArray([
		Color(0.86, 0.96, 1.0, 0.0),
		Color(0.76, 0.93, 1.0, 0.46),
		Color(0.64, 0.88, 1.0, 0.42),
		Color(0.58, 0.86, 1.0, 0.0),
	])
	return g


static func _build_splash_gradient() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	g.colors = PackedColorArray([
		Color(0.92, 0.98, 1.0, 0.0),
		Color(0.86, 0.97, 1.0, 0.82),
		Color(0.68, 0.91, 1.0, 0.56),
		Color(0.60, 0.88, 1.0, 0.0),
	])
	return g


static func _build_steam_gradient(peak_alpha: float) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.62, 1.0])
	g.colors = PackedColorArray([
		Color(0.95, 0.98, 1.0, 0.0),
		Color(0.95, 0.98, 1.0, peak_alpha),
		Color(0.92, 0.96, 1.0, peak_alpha * 0.78),
		Color(0.90, 0.95, 1.0, 0.0),
	])
	return g


static func _build_steam_scale_curve(start_scale: float, end_scale: float) -> Curve:
	var c := Curve.new()
	c.min_value = 0.0
	c.max_value = maxf(end_scale, 2.0)
	c.add_point(Vector2(0.0, start_scale))
	c.add_point(Vector2(0.55, lerpf(start_scale, end_scale, 0.65)))
	c.add_point(Vector2(1.0, end_scale))
	return c


static func release_shared_resources() -> void:
	_water_streak_texture = null
	_water_drop_texture = null
	_steam_puff_texture = null
