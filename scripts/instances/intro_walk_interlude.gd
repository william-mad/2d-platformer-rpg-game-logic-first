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
@export_range(0.1, 3.0, 0.05, "suffix:s") var headlight_start_delay_seconds: float = 0.9
@export_range(0.1, 3.0, 0.05, "suffix:s") var headlight_growth_seconds: float = 1.25
@export_range(1.0, 14.0, 0.25) var headlight_final_scale: float = 8.0
@export_range(20.0, 240.0, 1.0, "suffix:px") var headlight_spacing: float = 112.0
@export var headlights_color: Color = Color(1.0, 0.91, 0.62, 0.95)

@export_category("Impact and Montage")
@export_range(0.1, 2.0, 0.05, "suffix:s") var impact_crossfade_seconds: float = 0.45
@export_range(0.0, 4.0, 0.1, "suffix:s") var black_hum_hold_seconds: float = 1.25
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


func _ready() -> void:
	if phone_feed != null:
		_nsfw_feed_images = phone_feed.images.duplicate()
	_bind_content_mode_signals()
	_apply_content_mode_feed()
	_configure_player_for_interlude()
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
	if post_call_caption != null:
		post_call_caption.clear()
	if feed_reaction_caption != null:
		feed_reaction_caption.clear()
	phone_feed.deactivate()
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
	var center := Vector2(viewport_size.x * 0.5 + 135.0, viewport_size.y * 0.66)
	left_headlight.position = center + Vector2(-headlight_spacing * 0.5, 0.0)
	right_headlight.position = center + Vector2(headlight_spacing * 0.5, 0.0)
	for light in [left_headlight, right_headlight]:
		light.modulate = headlights_color
		light.scale = Vector2(0.08, 0.08)
	headlight_stage.modulate.a = 0.0
	headlight_stage.visible = true
	_headlight_tween = create_tween()
	_headlight_tween.set_parallel(true)
	_headlight_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_headlight_tween.tween_property(
		headlight_stage, "modulate:a", 1.0, headlight_growth_seconds * 0.35
	)
	for light in [left_headlight, right_headlight]:
		_headlight_tween.tween_property(
			light,
			"scale",
			Vector2.ONE * headlight_final_scale,
			headlight_growth_seconds
		)
	_headlight_tween.finished.connect(_begin_impact_blackout, CONNECT_ONE_SHOT)
	headlights_started.emit()


func _begin_impact_blackout() -> void:
	if current_phase != Phase.HEADLIGHTS:
		return
	current_phase = Phase.IMPACT
	_scripted_walk_active = false
	horn.play()
	_presentation_tween = create_tween()
	_presentation_tween.set_parallel(true)
	_presentation_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_presentation_tween.tween_property(
		world, "modulate:a", 0.0, impact_crossfade_seconds
	)
	_presentation_tween.tween_property(
		headlight_stage, "modulate:a", 0.0, impact_crossfade_seconds
	)
	_presentation_tween.tween_property(
		city_loud, "volume_db", silent_volume_db, impact_crossfade_seconds
	)
	_presentation_tween.finished.connect(_on_impact_blackout_finished, CONNECT_ONE_SHOT)


func _on_impact_blackout_finished() -> void:
	if current_phase != Phase.IMPACT:
		return
	current_phase = Phase.BLACK_HUM
	city_loud.stop()
	headlight_stage.visible = false
	world.visible = false
	_sync_street_lights()
	_start_hum_segment_loop()
	black_hum_hold_timer.start(black_hum_hold_seconds)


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
