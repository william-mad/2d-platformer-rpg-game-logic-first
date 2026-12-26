class_name PlayerVisualRig
extends Node2D

## Shared visual sprite stack + AnimationPlayer rig mirroring Player's exact
## sprites and AnimationLibrary (res://player/animations/player_animations.tres).
## Syncs sprite textures/offsets from player.tscn's SceneState without ever
## instantiating a second Player node.

const PLAYER_SCENE_PATH: String = "res://player/player.tscn"
const MOVEMENT_ANIMATIONS: Array[StringName] = [
	&"walk",
	&"run",
	&"jump",
	&"fall",
	&"slide",
	&"ledge_grab",
	&"ledge_hold",
	&"wall_slide",
]
const SYNCED_SPRITE_NAMES: Array[StringName] = [
	&"MovementSprite",
	&"IdleSprite",
	&"CombatSprite",
	&"CastSprite",
	&"Special1Sprite",
	&"Special1EffectSprite",
	&"SwordSprite",
	&"StanceSprite",
	&"SitSprite",
	&"PlayerFallSprite",
]
const SYNCED_SPRITE_PROPS: Array[StringName] = [
	&"texture",
	&"position",
	&"offset",
	&"centered",
	&"hframes",
	&"vframes",
	&"scale",
]

const ARCANE_BASE_TINT := Color(0.76, 0.92, 1.0, 0.86)
const ARCANE_HIGHLIGHT_TINT := Color(0.86, 0.97, 1.0, 0.93)
const ARCANE_SPARK_PRIMARY := Color(0.46, 0.92, 1.0, 0.95)
const ARCANE_SPARK_SECONDARY := Color(0.74, 0.64, 1.0, 0.90)
const PaletteControllerScript := preload("res://scripts/visual/character_palette_controller.gd")

@export var arcane_shimmer_enabled: bool = false
@export var sync_from_player_scene_on_ready: bool = true

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var movement_sprite: Sprite2D = $MovementSprite
@onready var idle_sprite: Sprite2D = $IdleSprite
@onready var combat_sprite: Sprite2D = $CombatSprite
@onready var cast_sprite: Sprite2D = $CastSprite
@onready var special1_sprite: Sprite2D = $Special1Sprite
@onready var special1_effect_sprite: Sprite2D = $Special1EffectSprite
@onready var sword_sprite: Sprite2D = $SwordSprite
@onready var stance_sprite: Sprite2D = $StanceSprite
@onready var sit_sprite: Sprite2D = $SitSprite
@onready var player_fall_sprite: Sprite2D = $PlayerFallSprite

var facing_left: bool = false
var _shimmer_time: float = 0.0
var _flourish_mode: StringName = &""
var _flourish_elapsed: float = 0.0
var _flourish_duration: float = 0.0
var _flourish_callback: Callable = Callable()
var _motes: Array[Dictionary] = []
var palette_controller: CharacterPaletteController


func _ready() -> void:
	if sync_from_player_scene_on_ready:
		sync_sprites_from_player_scene()
	_ensure_palette_controller()
	if animation_player != null:
		var cb := Callable(self, "_on_animation_started")
		if not animation_player.animation_started.is_connected(cb):
			animation_player.animation_started.connect(cb)
		var initial_anim := animation_player.current_animation
		if initial_anim == &"":
			initial_anim = &"idle"
			if animation_player.has_animation(initial_anim):
				animation_player.play(initial_anim)
		_sync_visual_for_animation(initial_anim)
	_apply_tint(1.0)


func _process(delta: float) -> void:
	var safe_delta := maxf(delta, 0.0)
	if arcane_shimmer_enabled:
		_shimmer_time += safe_delta
	var alpha_mult := 1.0
	if _flourish_mode != &"":
		_flourish_elapsed += safe_delta
		var ratio := clampf(_flourish_elapsed / maxf(_flourish_duration, 0.01), 0.0, 1.0)
		if _flourish_mode == &"summon":
			alpha_mult = lerpf(0.15, 1.0, ratio)
		elif _flourish_mode == &"disperse":
			alpha_mult = lerpf(1.0, 0.0, ratio)
		_step_motes(safe_delta)
		queue_redraw()
		if ratio >= 1.0:
			var finished_cb := _flourish_callback
			_flourish_mode = &""
			_flourish_callback = Callable()
			_motes.clear()
			queue_redraw()
			if finished_cb.is_valid():
				finished_cb.call()
	_apply_tint(alpha_mult)


func sync_sprites_from_player_scene() -> void:
	if not ResourceLoader.exists(PLAYER_SCENE_PATH):
		return
	var packed := ResourceLoader.load(PLAYER_SCENE_PATH, "PackedScene") as PackedScene
	if packed == null:
		return
	var state := packed.get_state()
	if state == null:
		return
	for node_idx in range(state.get_node_count()):
		var node_name := StringName(state.get_node_name(node_idx))
		if not SYNCED_SPRITE_NAMES.has(node_name):
			continue
		var target_sprite := get_node_or_null(NodePath(String(node_name))) as Sprite2D
		if target_sprite == null:
			continue
		for prop_idx in range(state.get_node_property_count(node_idx)):
			var prop_name := StringName(state.get_node_property_name(node_idx, prop_idx))
			if SYNCED_SPRITE_PROPS.has(prop_name):
				target_sprite.set(prop_name, state.get_node_property_value(node_idx, prop_idx))


func set_arcane_shimmer(enabled: bool) -> void:
	arcane_shimmer_enabled = enabled
	_sync_clone_ghost_fx()
	_apply_tint(1.0)


func get_palette_controller() -> CharacterPaletteController:
	_ensure_palette_controller()
	return palette_controller


func _ensure_palette_controller() -> void:
	if palette_controller != null and is_instance_valid(palette_controller):
		return
	palette_controller = get_node_or_null("CharacterPaletteController") as CharacterPaletteController
	if palette_controller == null:
		palette_controller = PaletteControllerScript.new()
		palette_controller.name = "CharacterPaletteController"
		palette_controller.character_id = &"player"
		add_child(palette_controller)
	var target_sprites: Array[CanvasItem] = []
	for sprite: Sprite2D in _all_sprites():
		if sprite != null and sprite != special1_effect_sprite:
			target_sprites.append(sprite)
	palette_controller.set_explicit_sprites(target_sprites)
	_sync_clone_ghost_fx()


func _sync_clone_ghost_fx() -> void:
	if palette_controller == null or not is_instance_valid(palette_controller):
		return
	if arcane_shimmer_enabled:
		palette_controller.set_ghost_effect(0.68, Color(0.46, 0.88, 1.0, 1.0))
	else:
		palette_controller.set_ghost_effect(0.0)


func play_animation(animation_name: StringName, speed_scale: float = 1.0, force_restart: bool = false) -> void:
	if animation_player == null:
		return
	var resolved := animation_name
	if not animation_player.has_animation(resolved):
		resolved = &"idle"
	animation_player.speed_scale = maxf(speed_scale, 0.05)
	if force_restart or animation_player.current_animation != resolved or not animation_player.is_playing():
		if force_restart:
			animation_player.stop()
		animation_player.play(resolved)
		_sync_visual_for_animation(resolved)
		animation_player.advance(0.0)


func get_current_animation() -> StringName:
	return animation_player.current_animation if animation_player != null else &""


func has_animation(animation_name: StringName) -> bool:
	return animation_player != null and animation_player.has_animation(animation_name)


func apply_facing_left(is_left: bool) -> void:
	facing_left = is_left
	for sprite: Sprite2D in _all_sprites():
		if sprite != null:
			sprite.flip_h = is_left


func get_active_visual_sprite() -> Sprite2D:
	for sprite: Sprite2D in [
		player_fall_sprite,
		sit_sprite,
		sword_sprite,
		special1_sprite,
		stance_sprite,
		cast_sprite,
		combat_sprite,
		idle_sprite,
		movement_sprite,
	]:
		if sprite != null and sprite.visible:
			return sprite
	return idle_sprite


func play_summon_flourish(duration: float = 0.36) -> void:
	_flourish_mode = &"summon"
	_flourish_elapsed = 0.0
	_flourish_duration = maxf(duration, 0.05)
	_flourish_callback = Callable()
	_spawn_arcane_motes(14, false)
	_apply_tint(0.2)
	queue_redraw()


func play_disperse_flourish(duration: float = 0.35, on_finished: Callable = Callable()) -> void:
	_flourish_mode = &"disperse"
	_flourish_elapsed = 0.0
	_flourish_duration = maxf(duration, 0.05)
	_flourish_callback = on_finished
	_spawn_arcane_motes(18, true)
	queue_redraw()


func play_swap_flourish(duration: float = 0.30) -> void:
	_flourish_mode = &"swap"
	_flourish_elapsed = 0.0
	_flourish_duration = maxf(duration, 0.05)
	_flourish_callback = Callable()
	_spawn_arcane_motes(16, true)
	if palette_controller != null and is_instance_valid(palette_controller):
		palette_controller.pulse_element_tint(Color(0.46, 0.94, 1.0, 1.0), 0.72, 0.08, 0.28)
		palette_controller.trigger_shimmer_sweep(0.92, maxf(duration, 0.32), 5.4)
	queue_redraw()


func play_hit_flash(duration: float = 0.22) -> void:
	_flourish_mode = &"hit"
	_flourish_elapsed = 0.0
	_flourish_duration = maxf(duration, 0.06)
	_flourish_callback = Callable()
	_spawn_arcane_motes(10, true)
	if palette_controller != null and is_instance_valid(palette_controller):
		palette_controller.pulse_element_tint(Color(1.0, 0.74, 0.88, 1.0), 0.85, 0.04, 0.18)
	queue_redraw()


func is_flourish_active() -> bool:
	return _flourish_mode != &""


func _on_animation_started(animation_name: StringName) -> void:
	_sync_visual_for_animation(animation_name)


func _sync_visual_for_animation(animation_name: StringName) -> void:
	var uses_movement := MOVEMENT_ANIMATIONS.has(animation_name)
	var uses_idle := animation_name == &"idle"
	var uses_combat := animation_name in [&"attack_1", &"attack_2", &"attack_3", &"crouch_attack"]
	var uses_sword := animation_name in [&"sword_slash", &"sword_overhead", &"sword_thrust"]
	var uses_cast := animation_name in [&"cast_rock", &"cast_wall", &"cast_quake"]
	var uses_special1 := animation_name == &"player_special1"
	var uses_stance := animation_name in [&"crouch", &"crouch_hold"]
	var uses_sit := animation_name == &"sit"
	var uses_player_fall := animation_name == &"player_fall"

	if player_fall_sprite != null:
		player_fall_sprite.visible = uses_player_fall
	if sit_sprite != null:
		sit_sprite.visible = uses_sit
	if stance_sprite != null:
		stance_sprite.visible = uses_stance
	if special1_sprite != null:
		special1_sprite.visible = uses_special1
	if special1_effect_sprite != null:
		special1_effect_sprite.visible = uses_special1
	if cast_sprite != null:
		cast_sprite.visible = uses_cast
	if movement_sprite != null:
		movement_sprite.visible = uses_movement
	if idle_sprite != null:
		idle_sprite.visible = uses_idle
	if combat_sprite != null:
		combat_sprite.visible = uses_combat
	if sword_sprite != null:
		sword_sprite.visible = uses_sword


func _all_sprites() -> Array[Sprite2D]:
	return [
		movement_sprite,
		idle_sprite,
		combat_sprite,
		cast_sprite,
		special1_sprite,
		special1_effect_sprite,
		sword_sprite,
		stance_sprite,
		sit_sprite,
		player_fall_sprite,
	]


func _apply_tint(alpha_mult: float) -> void:
	var tint := Color.WHITE
	if arcane_shimmer_enabled:
		var pulse := 0.5 + 0.5 * sin(_shimmer_time * 3.4)
		tint = ARCANE_BASE_TINT.lerp(ARCANE_HIGHLIGHT_TINT, pulse)
	tint.a *= clampf(alpha_mult, 0.0, 1.0)
	for sprite: Sprite2D in _all_sprites():
		if sprite != null:
			sprite.modulate = tint


func _spawn_arcane_motes(count: int, outward: bool) -> void:
	_motes.clear()
	for i in range(count):
		var angle := (TAU * float(i) / float(maxi(count, 1))) + 0.25 * float(i % 3)
		var radius := 8.0 + float((i * 7) % 16)
		var origin := Vector2(cos(angle) * radius, -30.0 + sin(angle) * 20.0)
		var vel := Vector2(cos(angle) * (36.0 if outward else 14.0), -26.0 - float((i * 11) % 26))
		_motes.append({
			"pos": origin,
			"vel": vel,
			"size": 2.0 + float(i % 2),
			"color": ARCANE_SPARK_PRIMARY if (i % 2 == 0) else ARCANE_SPARK_SECONDARY,
		})


func _step_motes(delta: float) -> void:
	for mote: Dictionary in _motes:
		mote["pos"] = (mote["pos"] as Vector2) + (mote["vel"] as Vector2) * delta


func _draw() -> void:
	if _motes.is_empty():
		return
	var fade := 1.0 - clampf(_flourish_elapsed / maxf(_flourish_duration, 0.01), 0.0, 1.0)
	for mote: Dictionary in _motes:
		var pos: Vector2 = mote["pos"]
		var sz: float = float(mote["size"])
		var col: Color = mote["color"]
		col.a *= fade
		draw_colored_polygon(
			PackedVector2Array([
				pos + Vector2(0.0, -sz),
				pos + Vector2(sz, 0.0),
				pos + Vector2(0.0, sz),
				pos + Vector2(-sz, 0.0),
			]),
			col
		)
