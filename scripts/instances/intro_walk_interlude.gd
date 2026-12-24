class_name IntroWalkInterlude
extends Node2D

signal door_sequence_started
signal headlights_started
signal montage_started
signal exit_requested(next_scene_path: String, target_spawn_id: StringName)

const INTERLUDE_LOCK_REASON := &"intro_walk_interlude"
const STREET_AMBIENCE_FADE_SECONDS := 2.0
const GRAYSCALE_SHADER := preload("res://scripts/instances/intro_player_grayscale.gdshader")
const INTRO_WALK_SPRITESHEET: Texture2D = preload(
	"res://images/sprites/characters/player/real_player_intro.png"
)
const INTRO_WALK_NORMAL_MAP: Texture2D = preload("res://images/sprites/characters/player/real_player intro_n.png")
const INTRO_WALK_FRAME_COUNT := 7
const INTRO_WALK_FRAME_DURATION := 1.0 / 6.0
const INTRO_IDLE_SPRITESHEET: Texture2D = preload(
	"res://images/sprites/characters/player/real_player_intro_idle.png"
)
const INTRO_IDLE_NORMAL_MAP: Texture2D = preload("res://images/sprites/characters/player/real_player_intro_idle_n.png")
const INTRO_IDLE_FRAME_COUNT := 3
const INTRO_IDLE_FRAME_DURATION := 1.1
const BIRDS_FADE_IN_BEAT := 55

enum Phase {
	WALKING,
	SCRIPTED_APPROACH,
	HEADLIGHTS,
	IMPACT,
	BLACK_HUM,
	MONTAGE,
	EXIT,
}

@export_file("*.tscn") var next_scene_path: String = "res://scenes/testscenes/realhometest.tscn"
@export var target_spawn_id: StringName = &"intro_bed"

@export_category("Walking")
@export_range(30.0, 180.0, 5.0, "suffix:px/s") var slow_walk_speed: float = 60.0
@export_range(0.0, 4000.0, 1.0, "suffix:px") var camera_min_x: float = 377.0
@export_range(0.0, 4000.0, 1.0, "suffix:px") var camera_max_x: float = 3223.0
@export_range(0.0, 1000.0, 1.0, "suffix:px") var camera_y: float = 248.0

@export_category("Post-call Phone Feed")
@export_range(0.0, 12.0, 0.1, "suffix:s") var phone_feed_delay_seconds := 6.2
@export var post_call_thought_lines: PackedStringArray = PackedStringArray([
	"Why did it need to be today?",
	"Might as well go.",
])
@export var sfw_post_call_thought_lines: PackedStringArray = PackedStringArray([
	"Why did it need to be today?",
	"Might as well go.",
])
@export_range(0.0, 2.0, 0.05, "suffix:s") var post_call_lead_in_seconds: float = 0.35
@export_range(1.0, 120.0, 1.0, "suffix:chars/s") var post_call_chars_per_second: float = 26.0
@export_range(0.0, 5.0, 0.05, "suffix:s") var post_call_line_hold_seconds: float = 1.35
@export_range(0.0, 2.0, 0.05, "suffix:s") var post_call_line_fade_seconds: float = 0.35
@export_range(0.0, 2.0, 0.05, "suffix:s") var post_call_line_gap_seconds: float = 0.25
@export var post_reaction_texts: Dictionary = {
	1: "I wonder why donald broke up with her...",
	5: "It's not like she posts thirst traps all day",
	18: "Damn sis.",
	20: "I bet it feels great in there.",
	21: "The internets failing...",
}
@export var sfw_post_reaction_texts: Dictionary = {
	1: "I wonder why donald broke up with her...",
	4: "It's not like she ruined his life or anything.",
	16: "Life is going to get hard again.",
	19: "The internets failing...",
}
## Zero-based NSFW feed indices omitted when SFW mode is active and sfw_feed_images is left blank.
@export var sfw_omitted_post_indices: PackedInt32Array = PackedInt32Array([
	3, 9,
])
## SFW feed artwork in display order. Leave empty to fall back to omitting sfw_omitted_post_indices.
@export var sfw_feed_images: Array[Texture2D] = []
@export_range(1.0, 120.0, 1.0, "suffix:chars/s") var feed_reaction_chars_per_second: float = 32.0
@export_range(0.0, 6.0, 0.05, "suffix:s") var feed_reaction_hold_seconds: float = 2.4
@export_range(0.0, 2.0, 0.05, "suffix:s") var feed_reaction_fade_seconds: float = 0.45

@export_category("Door Sequence")
@export_range(0.1, 10.0, 0.1, "suffix:s") var city_crossfade_seconds: float = 4.5
@export_range(0.1, 8.0, 0.1, "suffix:s") var door_close_delay_seconds: float = 1.2
@export_range(-80.0, -20.0, 1.0, "suffix:dB") var silent_volume_db: float = -60.0

@export_category("Headlight Event")
@export_range(10.0, 160.0, 5.0, "suffix:px/s") var scripted_walk_speed: float = 55.0
@export_range(0.1, 3.0, 0.05, "suffix:s") var headlight_start_delay_seconds: float = 0.35
@export_range(0.1, 3.0, 0.05, "suffix:s") var headlight_growth_seconds: float = 1.45
@export_range(1.0, 14.0, 0.25) var headlight_final_scale: float = 8.5
@export_range(20.0, 240.0, 1.0, "suffix:px") var headlight_spacing: float = 112.0
@export var headlights_color: Color = Color(1.0, 0.91, 0.62, 0.95)
@export_range(0.0, 2.0, 0.05, "suffix:s") var horn_start_offset_seconds: float = 0.35

@export_category("Impact and Montage")
@export_range(0.1, 2.0, 0.05, "suffix:s") var impact_crossfade_seconds: float = 0.72
@export_range(0.0, 6.0, 0.1, "suffix:s") var black_hum_hold_seconds: float = 2.6
@export_range(0.0, 4.0, 0.05, "suffix:s") var post_horn_dialogue_delay_seconds: float = 1.15
@export_range(-40.0, 0.0, 1.0, "suffix:dB") var hum_volume_db: float = -14.0
@export_range(0.0, 30.0, 0.1, "suffix:s") var hum_loop_start_seconds: float = 2.0
@export_range(0.1, 60.0, 0.1, "suffix:s") var hum_loop_end_seconds: float = 18.0
@export_range(1.0, 16.0, 0.5, "suffix:s") var birds_fade_in_seconds: float = 8.0

@export_category("Montage Dialogue")
@export var montage_dialogue_definition: DialogueDefinition
@export var montage_speaker_names: Dictionary = {
	&"memory": "Goddess",
	&"player": "Player",
	&"bakery_woman": "Bakery Woman",
	&"unknown": "Unknown",
}

@export_category("Exit")
@export_range(0.1, 4.0, 0.05, "suffix:s") var exit_fade_seconds: float = 2.0

@onready var world: Node2D = %World
@onready var street_ambience: Node2D = %StreetAmbience
@onready var player: Player = %Player
@onready var camera: Camera2D = %InterludeCamera
@onready var door_trigger: Area2D = %DoorTrigger
@onready var exit_trigger: Area2D = %ExitTrigger
@onready var door_close_timer: Timer = %DoorCloseTimer
@onready var headlight_start_timer: Timer = %HeadlightStartTimer
@onready var black_hum_hold_timer: Timer = %BlackHumHoldTimer
@onready var hum_loop_timer: Timer = %HumLoopTimer
@onready var city_muffled: AudioStreamPlayer = %CityMuffled
@onready var city_loud: AudioStreamPlayer = %CityLoud
@onready var door_opening: AudioStreamPlayer = %DoorOpening
@onready var door_closing: AudioStreamPlayer = %DoorClosing
@onready var horn: AudioStreamPlayer = %Horn
@onready var hum: AudioStreamPlayer = %Hum
@onready var birds: AudioStreamPlayer = %Birds
@onready var headlight_stage: Node2D = %HeadlightStage
@onready var left_headlight: Sprite2D = %LeftHeadlight
@onready var right_headlight: Sprite2D = %RightHeadlight
@onready var fade_overlay: ColorRect = %InterludeFadeOverlay
@onready var phone_feed: PhoneSocialFeed = $PhoneFeedLayer/Screen/PhoneSocialFeed
@onready var post_call_caption: IntroTypewriterCaption = %PostCallCaption
@onready var feed_reaction_caption: IntroTypewriterCaption = %FeedReactionCaption

var current_phase: Phase = Phase.WALKING
var last_dialogue_result: Dictionary = {}

var _world_progression_lock_token: int = 0
var _dialogue_session_id: StringName = &""
var _door_sequence_started: bool = false
var _scripted_walk_active: bool = false
var _birds_started: bool = false
var _loud_target_volume_db: float = -3.0
var _birds_target_volume_db: float = -7.0
var _player_visuals: Array[Sprite2D] = []
var _player_visual_base_positions: Array[Vector2] = []
var _city_crossfade_tween: Tween
var _ambience_tween: Tween
var _headlight_tween: Tween
var _presentation_tween: Tween
var _birds_tween: Tween
var _exit_tween: Tween
var _player_hud: CanvasLayer
var _player_hud_content: Control
var _mobile_controls: MobileGameplayControls
var _previous_player_hud_visible: bool = false
var _previous_player_hud_content_visible: bool = false
var _hud_visibility_captured: bool = false
var _original_walk_ratio := 0.9
var _walking_elapsed := 0.0
var _phone_feed_started := false
var _post_call_thoughts_started := false
var _post_call_time_scale := 1.0
var _shown_post_reactions: Dictionary = {}
var _street_lights: Array[PointLight2D] = []
var _street_light_base_energies: Array[float] = []
var _last_street_light_factor: float = -1.0
var _nsfw_feed_images: Array[Texture2D] = []
var _horn_started_for_crash := false
var _player_froze_in_headlights := false
var _headlight_center := Vector2.ZERO
var _impact_fx_layer: CanvasLayer
var _headlight_wash: ColorRect
var _player_launch_sprite: Sprite2D
var _player_launch_ghosts: Array[Sprite2D] = []
var _lens_impact_overlay: _ImpactLensOverlay
var _launch_start_screen_pos := Vector2.ZERO
var _launch_end_screen_pos := Vector2.ZERO
var _launch_base_volume_db := -3.0
var _grayscale_material: ShaderMaterial


func _ready() -> void:
	if phone_feed != null:
		_nsfw_feed_images = phone_feed.images.duplicate()
	_bind_content_mode_signals()
	_apply_content_mode_feed()
	_configure_player_for_interlude()
	_build_impact_fx_layer()
	_loud_target_volume_db = city_loud.volume_db
	_birds_target_volume_db = birds.volume_db
	street_ambience.visible = false
	street_ambience.modulate.a = 1.0
	_cache_street_lights()
	_sync_street_lights()
	city_loud.volume_db = silent_volume_db
	hum.volume_db = hum_volume_db
	birds.volume_db = silent_volume_db
	fade_overlay.modulate.a = 0.0
	headlight_stage.visible = false

	door_trigger.body_entered.connect(_on_door_trigger_body_entered)
	exit_trigger.body_entered.connect(_on_exit_trigger_body_entered)
	door_close_timer.timeout.connect(_on_door_close_timer_timeout)
	door_closing.finished.connect(_on_door_closing_finished)
	headlight_start_timer.timeout.connect(_start_headlights)
	black_hum_hold_timer.timeout.connect(_start_montage)
	hum_loop_timer.timeout.connect(_restart_hum_segment)
	city_muffled.finished.connect(_on_city_muffled_finished)
	city_loud.finished.connect(_on_city_loud_finished)
	hum.finished.connect(_on_hum_finished)
	birds.finished.connect(_on_birds_finished)
	phone_feed.current_post_changed.connect(_on_phone_feed_post_changed)
	if post_call_caption != null:
		post_call_caption.clear()
	if feed_reaction_caption != null:
		feed_reaction_caption.clear()
	_bind_dialogue_signals()

	_acquire_interlude_lock()
	_preload_next_scene()
	city_muffled.play()


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if current_phase == Phase.WALKING:
		_apply_intro_walk_speed()
		if not _phone_feed_started:
			_ensure_post_call_thoughts_started()
			if post_call_caption != null and post_call_caption.is_playing():
				post_call_caption.step(delta * _post_call_time_scale)
		_walking_elapsed += delta
		if not _phone_feed_started and _walking_elapsed >= phone_feed_delay_seconds:
			if post_call_caption != null:
				post_call_caption.clear()
			_phone_feed_started = true
			phone_feed.activate()
	if _scripted_walk_active:
		player.global_position.x += scripted_walk_speed * delta
	camera.global_position = Vector2(
		clampf(player.global_position.x, camera_min_x, camera_max_x),
		camera_y
	).round()
	_snap_player_visuals_to_pixels()
	_sync_street_lights()


func _exit_tree() -> void:
	_cancel_owned_dialogue()
	hum_loop_timer.stop()
	for tween in [
		_city_crossfade_tween,
		_ambience_tween,
		_headlight_tween,
		_presentation_tween,
		_birds_tween,
		_exit_tween,
	]:
		if tween != null and tween.is_valid():
			tween.kill()
	_restore_player_and_hud_profile()
	_release_interlude_lock()


func _configure_player_for_interlude() -> void:
	player.set_intro_walk_movement_profile(true)
	_configure_intro_player_animations()
	player.set_process_unhandled_input(false)
	player.player_needs_enabled = false
	camera.position_smoothing_enabled = false
	var interaction_router := player.get_node_or_null("InteractionRouter")
	if interaction_router != null:
		interaction_router.process_mode = Node.PROCESS_MODE_DISABLED
	var debug_label := player.get_node_or_null("Label") as CanvasItem
	if debug_label != null:
		debug_label.visible = false
	var walk_state := player.get_node_or_null("States/Walk") as PlayerStateWalk
	if walk_state != null:
		_original_walk_ratio = walk_state.walk_run_speed_ratio
		_apply_intro_walk_speed()
	var grayscale_material := ShaderMaterial.new()
	grayscale_material.shader = GRAYSCALE_SHADER
	_grayscale_material = grayscale_material
	# PC integration: the new idle/attack/air layers participate in the same
	# grayscale, pixel snapping and cinematic hiding as the original PC sprites.
	for child in player.get_children():
		var sprite := child as Sprite2D
		if sprite != null:
			sprite.material = grayscale_material
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_player_visuals.append(sprite)
			_player_visual_base_positions.append(sprite.position)
	_configure_hud_for_walkable_intro()
	_snap_player_visuals_to_pixels()
	_sync_street_lights()


func _configure_intro_player_animations() -> void:
	var movement_sprite := player.get_node_or_null("MovementSprite") as Sprite2D
	var idle_sprite := player.get_node_or_null("IdleSprite") as Sprite2D
	if movement_sprite == null or idle_sprite == null or player.animation_player == null:
		return

	movement_sprite.texture = _create_intro_canvas_texture(INTRO_WALK_SPRITESHEET, INTRO_WALK_NORMAL_MAP)
	movement_sprite.hframes = INTRO_WALK_FRAME_COUNT
	movement_sprite.vframes = 1
	movement_sprite.frame = 0
	movement_sprite.position.y = -100.0
	idle_sprite.texture = _create_intro_canvas_texture(INTRO_IDLE_SPRITESHEET, INTRO_IDLE_NORMAL_MAP)
	idle_sprite.hframes = INTRO_IDLE_FRAME_COUNT
	idle_sprite.vframes = 1
	idle_sprite.frame = 0
	idle_sprite.position.y = -100.0

	var source_library := player.animation_player.get_animation_library(&"")
	if (
		source_library == null
		or not source_library.has_animation(&"walk")
		or not source_library.has_animation(&"idle")
	):
		return
	# The player scene is shared; give this intro instance its own library before
	# changing either cycle so gameplay players keep their original sprites.
	var intro_library := source_library.duplicate(true) as AnimationLibrary
	var walk_animation := intro_library.get_animation(&"walk")
	_configure_intro_animation_frames(
		walk_animation, INTRO_WALK_FRAME_COUNT - 1, INTRO_WALK_FRAME_DURATION, 1
	)
	var idle_animation := intro_library.get_animation(&"idle")
	_configure_intro_animation_frames(
		idle_animation, INTRO_IDLE_FRAME_COUNT, INTRO_IDLE_FRAME_DURATION
	)
	for fallback_anim_name in [&"jump", &"fall", &"slide", &"ledge_grab", &"ledge_hold", &"wall_slide"]:
		if intro_library.has_animation(fallback_anim_name):
			_configure_intro_animation_frames(
				intro_library.get_animation(fallback_anim_name), 1, 0.2, 0
			)
	player.animation_player.remove_animation_library(&"")
	player.animation_player.add_animation_library(&"", intro_library)


func _create_intro_canvas_texture(diffuse: Texture2D, normal: Texture2D) -> CanvasTexture:
	var canvas_texture := CanvasTexture.new()
	canvas_texture.diffuse_texture = diffuse
	canvas_texture.normal_texture = normal
	canvas_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return canvas_texture


func _configure_intro_animation_frames(
	animation: Animation, frame_count: int, frame_duration: float, first_frame: int = 0
) -> void:
	if animation == null or animation.get_track_count() != 1:
		return
	while animation.track_get_key_count(0) > 0:
		animation.track_remove_key(0, animation.track_get_key_count(0) - 1)
	for frame in range(frame_count):
		animation.track_insert_key(0, frame * frame_duration, frame + first_frame)
	animation.length = frame_count * frame_duration


func _configure_hud_for_walkable_intro() -> void:
	_player_hud = get_node_or_null("/root/PlayerHud") as CanvasLayer
	if _player_hud == null:
		return
	_player_hud_content = _player_hud.get_node_or_null("Control") as Control
	_mobile_controls = (
		_player_hud.get_node_or_null("MobileGameplayControls")
		as MobileGameplayControls
	)
	_previous_player_hud_visible = _player_hud.visible
	_previous_player_hud_content_visible = (
		_player_hud_content.visible if _player_hud_content != null else false
	)
	_hud_visibility_captured = true

	if not player.is_mobile_gameplay() or _mobile_controls == null:
		_player_hud.visible = false
		return

	if _player_hud_content != null:
		_player_hud_content.visible = false
	_mobile_controls.set_intro_movement_only(true)
	_player_hud.visible = true


func _hide_intro_mobile_controls() -> void:
	if _mobile_controls != null and is_instance_valid(_mobile_controls):
		_mobile_controls.set_intro_movement_only(false)
	if _player_hud != null and is_instance_valid(_player_hud):
		_player_hud.visible = false


func _restore_player_and_hud_profile() -> void:
	if is_instance_valid(player):
		player.set_intro_walk_movement_profile(false)
		var walk_state := player.get_node_or_null("States/Walk") as PlayerStateWalk
		if walk_state != null:
			walk_state.walk_run_speed_ratio = _original_walk_ratio
	if not _hud_visibility_captured:
		return
	if _mobile_controls != null and is_instance_valid(_mobile_controls):
		_mobile_controls.set_intro_movement_only(false)
	if _player_hud_content != null and is_instance_valid(_player_hud_content):
		_player_hud_content.visible = _previous_player_hud_content_visible
	if _player_hud != null and is_instance_valid(_player_hud):
		_player_hud.visible = _previous_player_hud_visible


func _apply_intro_walk_speed() -> void:
	# Walk speed is now derived from run speed, so assigning the old getter-only
	# walk_speed no longer slows the intro. Tune only this scene's walk ratio;
	# the ordinary PC run curve, air profile and rope behavior stay untouched.
	var walk_state := player.get_node_or_null("States/Walk") as PlayerStateWalk
	if walk_state != null:
		walk_state.walk_run_speed_ratio = clampf(slow_walk_speed / maxf(player.get_run_speed(), 1.0), 0.1, 0.99)


func _snap_player_visuals_to_pixels() -> void:
	var pixel_compensation := player.global_position.round() - player.global_position
	for index in range(_player_visuals.size()):
		var sprite := _player_visuals[index]
		if sprite != null and is_instance_valid(sprite):
			sprite.position = _player_visual_base_positions[index] + pixel_compensation


func _cache_street_lights() -> void:
	_street_lights.clear()
	_street_light_base_energies.clear()
	if street_ambience == null:
		return
	for node in street_ambience.find_children("*", "PointLight2D", true, false):
		var light := node as PointLight2D
		if light != null:
			_street_lights.append(light)
			_street_light_base_energies.append(light.energy)


func _sync_street_lights() -> void:
	if street_ambience == null:
		return
	var visibility_factor := (
		clampf(street_ambience.modulate.a, 0.0, 1.0) * clampf(world.modulate.a, 0.0, 1.0)
		if street_ambience.visible and world.visible
		else 0.0
	)
	if is_equal_approx(visibility_factor, _last_street_light_factor):
		return
	_last_street_light_factor = visibility_factor
	for index in range(_street_lights.size()):
		var light := _street_lights[index]
		if light != null and is_instance_valid(light):
			light.enabled = visibility_factor > 0.001
			light.energy = _street_light_base_energies[index] * visibility_factor


func _ensure_post_call_thoughts_started() -> void:
	var active_lines := _get_active_post_call_thought_lines()
	if _post_call_thoughts_started or post_call_caption == null or active_lines.is_empty():
		return
	_post_call_thoughts_started = true
	var natural_duration := IntroTypewriterCaption.compute_sequence_duration(
		active_lines,
		post_call_chars_per_second,
		post_call_line_hold_seconds,
		post_call_line_fade_seconds,
		post_call_line_gap_seconds,
		post_call_lead_in_seconds
	)
	var available := maxf(phone_feed_delay_seconds - 0.15, 0.1)
	_post_call_time_scale = maxf(natural_duration / available, 1.0)
	post_call_caption.play_sequence(
		active_lines,
		post_call_chars_per_second,
		post_call_line_hold_seconds,
		post_call_line_fade_seconds,
		post_call_line_gap_seconds,
		post_call_lead_in_seconds
	)


func _on_phone_feed_post_changed(post_index: int) -> void:
	if (
		current_phase != Phase.WALKING
		or not _phone_feed_started
		or feed_reaction_caption == null
		or _shown_post_reactions.has(post_index)
	):
		return
	var active_reactions := _get_active_post_reaction_texts()
	var text := ""
	if active_reactions.has(post_index):
		text = String(active_reactions[post_index])
	elif active_reactions.has(str(post_index)):
		text = String(active_reactions[str(post_index)])
	if text.is_empty():
		return
	_shown_post_reactions[post_index] = true
	feed_reaction_caption.play_line(
		text,
		feed_reaction_chars_per_second,
		feed_reaction_hold_seconds,
		feed_reaction_fade_seconds
	)


func _bind_content_mode_signals() -> void:
	var content_mode := get_node_or_null("/root/ContentMode")
	if content_mode == null or not content_mode.has_signal(&"mode_changed"):
		return
	var callback := Callable(self, "_on_content_mode_changed")
	if not content_mode.is_connected(&"mode_changed", callback):
		content_mode.connect(&"mode_changed", callback)


func _on_content_mode_changed(_sfw_enabled: bool) -> void:
	_apply_content_mode_feed()


func _is_sfw_mode() -> bool:
	var content_mode := get_node_or_null("/root/ContentMode")
	if content_mode != null and content_mode.has_method("is_sfw"):
		return bool(content_mode.call("is_sfw"))
	return false


func _get_active_post_call_thought_lines() -> PackedStringArray:
	if _is_sfw_mode() and not sfw_post_call_thought_lines.is_empty():
		return sfw_post_call_thought_lines
	return post_call_thought_lines


func _get_active_post_reaction_texts() -> Dictionary:
	if _is_sfw_mode():
		return sfw_post_reaction_texts
	return post_reaction_texts


func _build_sfw_feed_images() -> Array[Texture2D]:
	if not sfw_feed_images.is_empty():
		return sfw_feed_images.duplicate()
	var omitted := {}
	for omitted_index in sfw_omitted_post_indices:
		omitted[omitted_index] = true
	var filtered: Array[Texture2D] = []
	for index in range(_nsfw_feed_images.size()):
		if not omitted.has(index):
			filtered.append(_nsfw_feed_images[index])
	return filtered


func _apply_content_mode_feed() -> void:
	if phone_feed == null:
		return
	_shown_post_reactions.clear()
	if _is_sfw_mode():
		phone_feed.images = _build_sfw_feed_images()
	else:
		phone_feed.images = _nsfw_feed_images.duplicate()


func _on_door_trigger_body_entered(body: Node2D) -> void:
	if body != player or _door_sequence_started or player.direction.x <= 0.0:
		return
	_door_sequence_started = true
	door_trigger.set_deferred("monitoring", false)
	door_opening.play()
	_start_city_crossfade()
	door_close_timer.start(door_close_delay_seconds)
	door_sequence_started.emit()


func _start_city_crossfade() -> void:
	city_loud.volume_db = silent_volume_db
	city_loud.play()
	_city_crossfade_tween = create_tween()
	_city_crossfade_tween.set_parallel(true)
	_city_crossfade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_city_crossfade_tween.tween_property(
		city_muffled, "volume_db", silent_volume_db, city_crossfade_seconds
	)
	_city_crossfade_tween.tween_property(
		city_loud, "volume_db", _loud_target_volume_db, city_crossfade_seconds
	)
	_city_crossfade_tween.finished.connect(city_muffled.stop, CONNECT_ONE_SHOT)


func _on_door_close_timer_timeout() -> void:
	if _door_sequence_started and current_phase == Phase.WALKING:
		door_closing.play()


func _on_door_closing_finished() -> void:
	if street_ambience.visible:
		return
	street_ambience.visible = true
	street_ambience.modulate.a = 0.0
	_sync_street_lights()
	_ambience_tween = create_tween()
	_ambience_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_ambience_tween.tween_property(
		street_ambience, "modulate:a", 1.0, STREET_AMBIENCE_FADE_SECONDS
	)


func _on_exit_trigger_body_entered(body: Node2D) -> void:
	if (
		body != player
		or not _door_sequence_started
		or current_phase != Phase.WALKING
		or player.direction.x <= 0.0
	):
		return
	_begin_scripted_approach()


func _begin_scripted_approach() -> void:
	current_phase = Phase.SCRIPTED_APPROACH
	_horn_started_for_crash = false
	_player_froze_in_headlights = false
	if post_call_caption != null:
		post_call_caption.clear()
	# Lock phone interaction without hiding or fading the feed out yet, so the
	# phone vanishing does not telegraph the crash before the lights appear.
	phone_feed.lock_for_impact()
	_hide_intro_mobile_controls()
	exit_trigger.set_deferred("monitoring", false)
	player.set_process(false)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.direction = Vector2.RIGHT
	player.apply_facing_left(false)
	var animation_player := player.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation_player != null and animation_player.has_animation(&"walk"):
		animation_player.play(&"walk")
	_scripted_walk_active = true
	headlight_start_timer.start(headlight_start_delay_seconds)


func _start_headlights() -> void:
	if current_phase != Phase.SCRIPTED_APPROACH:
		return
	current_phase = Phase.HEADLIGHTS
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		viewport_size = Vector2(754.0, 496.0)
	_headlight_center = Vector2(viewport_size.x * 0.5 + 146.0, viewport_size.y * 0.65)
	for light in [left_headlight, right_headlight]:
		light.modulate = headlights_color
		light.scale = Vector2(0.08, 0.08)
	headlight_stage.modulate.a = 0.0
	headlight_stage.visible = true
	if _impact_fx_layer != null:
		_impact_fx_layer.visible = true
	_update_headlight_approach(0.0)
	# Blare the 2-beep car horn as soon as the headlights appear so both beeps
	# cut through the approach & crash well before the blackout dialogue begins.
	_play_crash_horn_once()
	_headlight_tween = create_tween()
	_headlight_tween.set_trans(Tween.TRANS_LINEAR)
	_headlight_tween.tween_method(
		_update_headlight_approach,
		0.0,
		1.0,
		headlight_growth_seconds
	)
	_headlight_tween.finished.connect(_begin_impact_blackout, CONNECT_ONE_SHOT)
	headlights_started.emit()


func _play_crash_horn_once() -> void:
	if _horn_started_for_crash:
		return
	_horn_started_for_crash = true
	var start_offset := horn_start_offset_seconds
	if horn.stream != null:
		start_offset = clampf(start_offset, 0.0, maxf(horn.stream.get_length() - 0.1, 0.0))
	horn.play(start_offset)


func _update_headlight_approach(progress: float) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var accel := pow(p, 2.15)
	headlight_stage.modulate.a = clampf(p / 0.24, 0.0, 1.0)
	var half_spread := lerpf(headlight_spacing * 0.14, headlight_spacing * 0.78, accel)
	var center := _headlight_center + Vector2(-42.0 * accel, 10.0 * accel)
	left_headlight.position = center + Vector2(-half_spread, 0.0)
	right_headlight.position = center + Vector2(half_spread, 0.0)
	var light_scale := lerpf(0.08, headlight_final_scale, accel)
	left_headlight.scale = Vector2.ONE * light_scale
	right_headlight.scale = Vector2.ONE * light_scale

	if phone_feed != null:
		phone_feed.apply_headlight_glare(pow(p, 1.85))
	if _headlight_wash != null:
		var wash := clampf((p - 0.62) / 0.38, 0.0, 1.0)
		_headlight_wash.color = Color(1.0, 0.92, 0.66, wash * wash * 0.48)

	# Player freezes mid-step staring into the blinding beams ("like a deer").
	if p >= 0.42 and not _player_froze_in_headlights:
		_player_froze_in_headlights = true
		_scripted_walk_active = false
		var animation_player := player.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if animation_player != null and animation_player.has_animation(&"idle"):
			animation_player.play(&"idle")

	# Subtle escalating rumble as the oncoming car closes in.
	if p > 0.40:
		var rumble := pow((p - 0.40) / 0.60, 1.6) * 4.5
		camera.offset = Vector2(
			sin(p * 78.0) * rumble,
			cos(p * 63.0) * rumble * 0.65
		)
	else:
		camera.offset = Vector2.ZERO


func _begin_impact_blackout() -> void:
	if current_phase != Phase.HEADLIGHTS:
		return
	current_phase = Phase.IMPACT
	_scripted_walk_active = false
	if feed_reaction_caption != null:
		feed_reaction_caption.clear()
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director != null and audio_director.has_method("push_music_layer"):
		audio_director.call(
			"push_music_layer",
			&"cutscene",
			&"music.cutscene_silence",
			-1,
			impact_crossfade_seconds
		)
	_play_crash_horn_once()
	# Shatter the phone glass and knock it spinning out of frame at the exact hit.
	if phone_feed != null:
		phone_feed.shatter_and_spin_out(impact_crossfade_seconds * 0.70)

	_prepare_player_camera_launch()
	_launch_base_volume_db = city_loud.volume_db
	_update_impact_sequence(0.0)
	_presentation_tween = create_tween()
	_presentation_tween.set_trans(Tween.TRANS_LINEAR)
	_presentation_tween.tween_method(
		_update_impact_sequence,
		0.0,
		1.0,
		impact_crossfade_seconds
	)
	_presentation_tween.finished.connect(_on_impact_blackout_finished, CONNECT_ONE_SHOT)


func _prepare_player_camera_launch() -> void:
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		viewport_size = Vector2(754.0, 496.0)
	var player_canvas_pos := player.get_global_transform_with_canvas().origin
	if not player_canvas_pos.is_finite() or player_canvas_pos == Vector2.ZERO:
		player_canvas_pos = Vector2(viewport_size.x * 0.48, 394.0)
	_launch_start_screen_pos = Vector2(
		clampf(player_canvas_pos.x - 3.0, 60.0, viewport_size.x - 60.0),
		clampf(player_canvas_pos.y - 49.0, 80.0, viewport_size.y - 30.0)
	)
	_launch_end_screen_pos = Vector2(viewport_size.x * 0.50, viewport_size.y * 0.47)

	# Hide ground sprites so the launching silhouette seamlessly replaces them.
	for sprite in _player_visuals:
		if sprite != null and is_instance_valid(sprite):
			sprite.visible = false

	if _impact_fx_layer != null:
		_impact_fx_layer.visible = true
	if _player_launch_sprite != null:
		_player_launch_sprite.visible = true
		_player_launch_sprite.position = _launch_start_screen_pos
		_player_launch_sprite.scale = Vector2.ONE
		_player_launch_sprite.rotation = 0.0
		_player_launch_sprite.modulate = Color.WHITE
	for ghost in _player_launch_ghosts:
		if ghost != null:
			ghost.visible = true
			ghost.position = _launch_start_screen_pos
			ghost.scale = Vector2.ONE
			ghost.rotation = 0.0
			ghost.modulate.a = 0.0
	if _lens_impact_overlay != null:
		_lens_impact_overlay.visible = true


func _evaluate_launch_pose(u: float) -> Dictionary:
	var clamped := clampf(u, 0.0, 1.0)
	var depth := pow(clamped, 2.2)
	var arc_lift := sin(clamped * PI) * 86.0
	var lateral_whip := sin(clamped * PI) * -32.0
	var pos := _launch_start_screen_pos.lerp(_launch_end_screen_pos, pow(clamped, 1.35))
	pos += Vector2(lateral_whip, -arc_lift)
	var scale_val := lerpf(1.0, 6.2, depth)
	var rot_val := lerpf(0.0, -5.35, pow(clamped, 1.15))
	return {
		"position": pos,
		"scale": Vector2.ONE * scale_val,
		"rotation": rot_val,
	}


func _update_impact_sequence(t: float) -> void:
	var progress := clampf(t, 0.0, 1.0)

	# 0.00 -> 0.58: Player hurtles head-over-heels directly into the camera lens.
	var launch_u := clampf(progress / 0.58, 0.0, 1.0)
	var launch_fade := 1.0 - clampf((progress - 0.56) / 0.24, 0.0, 1.0)
	if _player_launch_sprite != null:
		var pose := _evaluate_launch_pose(launch_u)
		_player_launch_sprite.position = pose["position"]
		_player_launch_sprite.scale = pose["scale"]
		_player_launch_sprite.rotation = pose["rotation"]
		# Match the muted night-street palette with a warm headlight backlight flash on hit.
		var hit_rim := (1.0 - clampf(progress / 0.24, 0.0, 1.0)) * 0.36
		_player_launch_sprite.modulate = Color(
			0.78 + hit_rim,
			0.74 + hit_rim * 0.85,
			0.66 + hit_rim * 0.45,
			launch_fade
		)

	var ghost_alphas: Array[float] = [0.42, 0.25, 0.13]
	var ghost_lags: Array[float] = [0.07, 0.14, 0.21]
	for i in range(_player_launch_ghosts.size()):
		var ghost := _player_launch_ghosts[i]
		if ghost == null:
			continue
		var gu: float = launch_u - ghost_lags[i]
		if gu <= 0.0 or launch_fade <= 0.01:
			ghost.modulate.a = 0.0
			continue
		var gpose := _evaluate_launch_pose(gu)
		ghost.position = gpose["position"]
		ghost.scale = gpose["scale"]
		ghost.rotation = gpose["rotation"]
		ghost.modulate = Color(0.74, 0.70, 0.64, ghost_alphas[i] * launch_fade)

	# Impact flashes, speed lines, lens crack on camera slam, and cut to black.
	var initial_flash := (1.0 - clampf(progress / 0.18, 0.0, 1.0)) * 0.88
	var lens_hit := clampf((progress - 0.48) / 0.10, 0.0, 1.0)
	var lens_flash := lens_hit * (1.0 - clampf((progress - 0.58) / 0.18, 0.0, 1.0)) * 0.96
	var speed_lines := sin(clampf(progress / 0.62, 0.0, 1.0) * PI) * 0.85
	var crack_vis := lens_hit * (1.0 - clampf((progress - 0.72) / 0.26, 0.0, 1.0))
	var blackout := clampf((progress - 0.56) / 0.36, 0.0, 1.0)

	if _headlight_wash != null:
		var wash_a := (1.0 - clampf(progress / 0.48, 0.0, 1.0)) * 0.42
		_headlight_wash.color = Color(1.0, 0.92, 0.68, wash_a)
	if _lens_impact_overlay != null:
		_lens_impact_overlay.flash_alpha = maxf(initial_flash, lens_flash)
		_lens_impact_overlay.speed_line_alpha = speed_lines
		_lens_impact_overlay.crack_alpha = crack_vis
		_lens_impact_overlay.blackout_alpha = blackout * blackout
		_lens_impact_overlay.queue_redraw()

	# Two sharp camera jolts: initial car strike (t=0) and lens impact (t=0.52).
	var strike_shake := (1.0 - clampf(progress / 0.34, 0.0, 1.0)) * 15.0
	var lens_shake := 0.0
	if progress >= 0.48:
		lens_shake = (1.0 - clampf((progress - 0.48) / 0.36, 0.0, 1.0)) * 18.0
	var shake := maxf(strike_shake, lens_shake)
	if shake > 0.25:
		camera.offset = Vector2(
			sin(progress * 145.0) * shake,
			cos(progress * 121.0) * shake * 0.8
		)
	else:
		camera.offset = Vector2.ZERO

	# Fade world, headlights, and loud city sound down into total blackout.
	var fade_down := 1.0 - clampf((progress - 0.42) / 0.52, 0.0, 1.0)
	world.modulate.a = fade_down
	headlight_stage.modulate.a = fade_down
	city_loud.volume_db = lerpf(_launch_base_volume_db, silent_volume_db, clampf(progress / 0.85, 0.0, 1.0))


func _on_impact_blackout_finished() -> void:
	if current_phase != Phase.IMPACT:
		return
	current_phase = Phase.BLACK_HUM
	if _presentation_tween != null and _presentation_tween.is_valid():
		_presentation_tween.kill()
	camera.offset = Vector2.ZERO
	city_loud.stop()
	headlight_stage.visible = false
	world.visible = false
	if phone_feed != null:
		phone_feed.finish_impact_immediately()
	if _impact_fx_layer != null:
		_impact_fx_layer.visible = false
	_sync_street_lights()
	_start_hum_segment_loop()
	var hold_seconds := black_hum_hold_seconds
	if horn.playing and horn.stream != null:
		var remaining_horn := maxf(0.0, horn.stream.get_length() - horn.get_playback_position())
		hold_seconds = maxf(hold_seconds, remaining_horn + post_horn_dialogue_delay_seconds)
	black_hum_hold_timer.start(hold_seconds)


func _build_impact_fx_layer() -> void:
	_impact_fx_layer = CanvasLayer.new()
	_impact_fx_layer.name = "ImpactFxLayer"
	_impact_fx_layer.layer = 25
	_impact_fx_layer.visible = false
	add_child(_impact_fx_layer)

	_headlight_wash = ColorRect.new()
	_headlight_wash.name = "HeadlightWash"
	_headlight_wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_headlight_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_headlight_wash.color = Color(1.0, 0.92, 0.66, 0.0)
	_impact_fx_layer.add_child(_headlight_wash)

	var launch_region := Rect2(318.0, 98.0, 60.0, 102.0)
	_player_launch_ghosts.clear()
	for i in range(3):
		var ghost := _create_launch_sprite("LaunchGhost%d" % i, launch_region)
		ghost.visible = false
		_impact_fx_layer.add_child(ghost)
		_player_launch_ghosts.append(ghost)

	_player_launch_sprite = _create_launch_sprite("PlayerLaunchSprite", launch_region)
	_player_launch_sprite.visible = false
	_impact_fx_layer.add_child(_player_launch_sprite)

	_lens_impact_overlay = _ImpactLensOverlay.new()
	_lens_impact_overlay.name = "LensImpactOverlay"
	_lens_impact_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens_impact_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens_impact_overlay.visible = false
	_impact_fx_layer.add_child(_lens_impact_overlay)


func _create_launch_sprite(node_name: String, region: Rect2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.texture = INTRO_WALK_SPRITESHEET
	sprite.region_enabled = true
	sprite.region_rect = region
	sprite.centered = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var launch_mat := ShaderMaterial.new()
	launch_mat.shader = GRAYSCALE_SHADER
	launch_mat.set_shader_parameter(&"grayscale_amount", 0.72)
	sprite.material = launch_mat
	return sprite


func _start_montage() -> void:
	if current_phase != Phase.BLACK_HUM:
		return
	current_phase = Phase.MONTAGE
	montage_started.emit()
	_start_montage_dialogue()


func _start_montage_dialogue() -> void:
	_start_sequence_dialogue(montage_dialogue_definition)


func _start_sequence_dialogue(definition: DialogueDefinition) -> void:
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if (
		dialogue_controller == null
		or not dialogue_controller.has_method("begin_modal_dialogue")
		or definition == null
	):
		push_warning("Intro sequence could not start the shared modal dialogue.")
		return
	var result = dialogue_controller.call(
		"begin_modal_dialogue",
		self,
		definition,
		montage_speaker_names
	)
	if not (result is Dictionary) or not bool(result.get("accepted", false)):
		var reason := String(result.get("reason", "rejected")) if result is Dictionary else "invalid_result"
		push_warning("Intro sequence dialogue was rejected: %s." % reason)
		return
	_dialogue_session_id = StringName(result.get("session_id", &""))


func _on_dialogue_node_started(
	session_id: StringName,
	dialogue_id: StringName,
	node_id: StringName,
	_speaker_id: StringName
) -> void:
	if (
		current_phase != Phase.MONTAGE
		or dialogue_id != &"intro_memory_montage"
		or (_dialogue_session_id != &"" and session_id != _dialogue_session_id)
	):
		return
	var beat_number := int(String(node_id).trim_prefix("memory_"))
	if beat_number >= BIRDS_FADE_IN_BEAT:
		_start_birds_fade_in()


func _start_birds_fade_in() -> void:
	if _birds_started:
		return
	_birds_started = true
	birds.volume_db = silent_volume_db
	birds.play()
	_birds_tween = create_tween()
	_birds_tween.set_parallel(true)
	_birds_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_birds_tween.tween_property(
		birds, "volume_db", _birds_target_volume_db, birds_fade_in_seconds
	)
	_birds_tween.tween_property(
		hum, "volume_db", silent_volume_db, birds_fade_in_seconds
	)


func _on_dialogue_session_finished(result: Dictionary) -> void:
	if StringName(result.get("session_id", &"")) != _dialogue_session_id:
		return
	_dialogue_session_id = &""
	last_dialogue_result = result.duplicate(true)
	if bool(result.get("completed", false)):
		match current_phase:
			Phase.MONTAGE:
				_begin_exit()


func _begin_exit() -> void:
	if current_phase == Phase.EXIT:
		return
	current_phase = Phase.EXIT
	fade_overlay.modulate.a = 0.0
	_exit_tween = create_tween()
	_exit_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_exit_tween.tween_property(fade_overlay, "modulate:a", 1.0, exit_fade_seconds)
	_exit_tween.finished.connect(_handoff_to_next_scene, CONNECT_ONE_SHOT)


func _handoff_to_next_scene() -> void:
	var normalized_path := next_scene_path.strip_edges()
	if normalized_path.is_empty():
		push_warning("Intro walking interlude next scene path is empty.")
		return
	exit_requested.emit(normalized_path, target_spawn_id)
	_release_interlude_lock()
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader == null:
		push_warning("Intro walking interlude could not find the shared SceneLoader.")
		return
	if scene_loader.has_method("request_player_scene_transition"):
		var result: Dictionary = scene_loader.call(
			"request_player_scene_transition",
			player,
			normalized_path,
			target_spawn_id,
			&"intro_montage_complete"
		)
		if bool(result.get("accepted", false)):
			return
	if not bool(scene_loader.call("change_scene", normalized_path)):
		push_warning("Intro walking interlude SceneLoader handoff was rejected.")


func _bind_dialogue_signals() -> void:
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if dialogue_controller == null:
		return
	dialogue_controller.dialogue_node_started.connect(_on_dialogue_node_started)
	dialogue_controller.dialogue_session_finished.connect(_on_dialogue_session_finished)


func _cancel_owned_dialogue() -> void:
	if _dialogue_session_id == &"":
		return
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if (
		dialogue_controller != null
		and dialogue_controller.has_method("is_dialogue_active")
		and bool(dialogue_controller.call("is_dialogue_active"))
		and StringName(dialogue_controller.get("current_session_id")) == _dialogue_session_id
	):
		dialogue_controller.call("cancel_dialogue", "intro_interlude_removed")
	_dialogue_session_id = &""


func _on_city_muffled_finished() -> void:
	if not _door_sequence_started and is_inside_tree():
		city_muffled.play()


func _on_city_loud_finished() -> void:
	if current_phase <= Phase.HEADLIGHTS and _door_sequence_started and is_inside_tree():
		city_loud.play()


func _on_hum_finished() -> void:
	if current_phase >= Phase.BLACK_HUM and current_phase < Phase.EXIT and is_inside_tree():
		_restart_hum_segment()


func _start_hum_segment_loop() -> void:
	var loop_start := maxf(hum_loop_start_seconds, 0.0)
	var loop_end := maxf(hum_loop_end_seconds, loop_start + 0.1)
	hum.volume_db = hum_volume_db
	hum.play(loop_start)
	hum_loop_timer.start(loop_end - loop_start)


func _restart_hum_segment() -> void:
	if (
		current_phase < Phase.BLACK_HUM
		or current_phase >= Phase.EXIT
		or not is_inside_tree()
	):
		hum_loop_timer.stop()
		return
	var loop_start := maxf(hum_loop_start_seconds, 0.0)
	var loop_end := maxf(hum_loop_end_seconds, loop_start + 0.1)
	if hum.playing:
		hum.seek(loop_start)
	else:
		hum.play(loop_start)
	hum_loop_timer.start(loop_end - loop_start)


func _on_birds_finished() -> void:
	if _birds_started and current_phase < Phase.EXIT and is_inside_tree():
		birds.play()


func _acquire_interlude_lock() -> void:
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow == null or not gameplay_flow.has_method("acquire_world_progression_lock"):
		return
	_world_progression_lock_token = int(gameplay_flow.call(
		"acquire_world_progression_lock", self, INTERLUDE_LOCK_REASON
	))


func _release_interlude_lock() -> void:
	if _world_progression_lock_token == 0:
		return
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow != null and gameplay_flow.has_method("release_world_progression_lock"):
		gameplay_flow.call(
			"release_world_progression_lock",
			_world_progression_lock_token,
			self
		)
	_world_progression_lock_token = 0


func _preload_next_scene() -> void:
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader != null and scene_loader.has_method("preload_scene"):
		scene_loader.call("preload_scene", next_scene_path)


class _ImpactLensOverlay extends Control:
	var flash_alpha := 0.0
	var speed_line_alpha := 0.0
	var crack_alpha := 0.0
	var blackout_alpha := 0.0

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var center := size * 0.5

		if speed_line_alpha > 0.01:
			# Monochrome/amber radial speed burst streaks emphasizing launch into camera.
			var line_count := 24
			for i in range(line_count):
				var angle := (float(i) / float(line_count)) * TAU + 0.11
				var dir := Vector2(cos(angle), sin(angle))
				var inner := center + dir * lerpf(135.0, 210.0, float(i % 3) * 0.5)
				var outer := center + dir * (size.length() * 0.62)
				var col := Color(1.0, 0.95, 0.82, 0.36 * speed_line_alpha) if i % 2 == 0 else Color(0.05, 0.06, 0.09, 0.44 * speed_line_alpha)
				draw_line(inner, outer, col, 2.5 if i % 3 == 0 else 1.5, false)

		if crack_alpha > 0.01:
			# Asymmetric organic shattered camera-lens fractures with branching splinters.
			var impact_pt := Vector2(size.x * 0.51, size.y * 0.45)
			var dark := Color(0.02, 0.03, 0.05, 0.88 * crack_alpha)
			var light := Color(0.98, 0.96, 0.88, 0.86 * crack_alpha)
			var rays: Array = [
				[impact_pt, impact_pt + Vector2(68, -22), impact_pt + Vector2(182, -56), impact_pt + Vector2(410, -108)],
				[impact_pt, impact_pt + Vector2(74, 38), impact_pt + Vector2(178, 86), impact_pt + Vector2(400, 172)],
				[impact_pt, impact_pt + Vector2(18, 84), impact_pt + Vector2(54, 192), impact_pt + Vector2(88, 310)],
				[impact_pt, impact_pt + Vector2(-56, 66), impact_pt + Vector2(-148, 162), impact_pt + Vector2(-280, 290)],
				[impact_pt, impact_pt + Vector2(-88, 14), impact_pt + Vector2(-216, 42), impact_pt + Vector2(-420, 74)],
				[impact_pt, impact_pt + Vector2(-72, -52), impact_pt + Vector2(-184, -128), impact_pt + Vector2(-370, -240)],
				[impact_pt, impact_pt + Vector2(-14, -82), impact_pt + Vector2(-42, -184), impact_pt + Vector2(-64, -290)],
			]
			var splinters: Array = [
				[impact_pt + Vector2(68, -22), impact_pt + Vector2(118, 10), impact_pt + Vector2(190, 22)],
				[impact_pt + Vector2(-56, 66), impact_pt + Vector2(-18, 96)],
				[impact_pt + Vector2(-72, -52), impact_pt + Vector2(-132, -34), impact_pt + Vector2(-220, -48)],
				[impact_pt + Vector2(74, 38), impact_pt + Vector2(120, 110)],
				[impact_pt + Vector2(-14, -82), impact_pt + Vector2(36, -124), impact_pt + Vector2(92, -210)],
				[impact_pt + Vector2(18, 84), impact_pt + Vector2(-22, 146), impact_pt + Vector2(-52, 238)],
			]
			draw_circle(impact_pt, 5.5, Color(1.0, 0.98, 0.90, 0.92 * crack_alpha))
			draw_circle(impact_pt, 2.5, dark)
			for ray in rays:
				for i in range(ray.size() - 1):
					var s0: Vector2 = ray[i]
					var s1: Vector2 = ray[i + 1]
					var w: float = 2.6 if i == 0 else (1.8 if i == 1 else 1.1)
					draw_line(s0 + Vector2(1.5, 1.5), s1 + Vector2(1.5, 1.5), dark, w + 1.2, false)
					draw_line(s0, s1, light, w, false)
			for splinter in splinters:
				for i in range(splinter.size() - 1):
					var b0: Vector2 = splinter[i]
					var b1: Vector2 = splinter[i + 1]
					draw_line(b0 + Vector2(1.0, 1.0), b1 + Vector2(1.0, 1.0), dark, 2.0, false)
					draw_line(b0, b1, Color(0.94, 0.94, 0.88, 0.74 * crack_alpha), 1.1, false)

		if flash_alpha > 0.01:
			draw_rect(rect, Color(1.0, 0.96, 0.86, flash_alpha), true)

		if blackout_alpha > 0.01:
			draw_rect(rect, Color(0.0, 0.0, 0.0, blackout_alpha), true)
