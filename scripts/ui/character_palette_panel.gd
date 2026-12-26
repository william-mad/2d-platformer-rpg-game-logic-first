class_name CharacterPalettePanel
extends VBoxContainer

## Polished Character Appearance / Palette, Shadow Harmony & FX Customization
## screen designed for the 754x496 viewport (embedded inside PauseMenu's 530x360
## Views area and triggerable from the Bedroom Wardrobe Mirror).
## Supports Hero, Mom, Dad, and Maid with live animated sprite preview, Light
## environment preview (Sun / Dusk / Moon / Fire), organized Light->Mid->Shadow
## color ramp preview, curated preset swatch cards, per-zone HSV & Dye tuning,
## dedicated Shadow tab (Light Sync / Custom / Off + 8 shadow swatches + H/S/Str),
## live Spell/Aura/Shimmer/Ghost/Flash FX preview, and full keyboard/gamepad/mouse focus.

signal palette_edited(character_id: StringName)

const INK_COLOR := Color(0.14902, 0.192157, 0.180392, 1.0)
const MUTED_INK_COLOR := Color(0.352941, 0.396078, 0.368627, 1.0)
const SAGE_COLOR := Color(0.4, 0.501961, 0.376471, 1.0)
const TERRACOTTA_COLOR := Color(0.721569, 0.368627, 0.262745, 1.0)
const CREAM_TEXT_COLOR := Color(1.0, 0.945098, 0.823529, 1.0)
const PARCHMENT_INSET := Color(0.862745, 0.796078, 0.619608, 0.95)
const PARCHMENT_CARD := Color(0.925, 0.868, 0.715, 0.98)
const BORDER_WOOD := Color(0.501961, 0.4, 0.278431, 0.95)
const STAGE_BG := Color(0.115, 0.148, 0.178, 1.0)
const STAGE_FLOOR := Color(0.20, 0.255, 0.285, 0.92)
const STAGE_BORDER := Color(0.42, 0.34, 0.24, 1.0)

const POSE_IDLE := &"idle"
const POSE_WALK := &"walk"
const POSE_CAST := &"cast"
const ZONE_SHADOW := &"shadow"

const QUICK_DYE_SWATCHES: Array[Dictionary] = [
	{"name": "Ruby", "color": Color("#C93242")},
	{"name": "Ember", "color": Color("#E87424")},
	{"name": "Sunlit Gold", "color": Color("#E8B931")},
	{"name": "Emerald", "color": Color("#2E8F5B")},
	{"name": "Cobalt", "color": Color("#3460C4")},
	{"name": "Amethyst", "color": Color("#8A4EC9")},
	{"name": "Ivory", "color": Color("#E6E2D5")},
	{"name": "Obsidian", "color": Color("#313542")},
]

const PREVIEW_SPECS := {
	&"player": {
		&"idle": {
			"path": "res://images/sprites/characters/player/player_idle.png",
			"hframes": 6, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5], "fps": 6.0,
			"scale": 1.85, "offset_y": -10.0,
		},
		&"walk": {
			"path": "res://images/sprites/characters/player/player_edit1.png",
			"hframes": 6, "vframes": 4, "frames": [0, 1, 2, 3, 4, 5], "fps": 8.0,
			"scale": 1.85, "offset_y": -10.0,
		},
		&"cast": {
			"path": "res://images/sprites/characters/player/player_casts.png",
			"hframes": 6, "vframes": 3, "frames": [0, 1, 2, 3, 4, 5], "fps": 8.0,
			"scale": 1.85, "offset_y": -10.0,
		},
	},
	&"mom": {
		&"idle": {
			"path": "res://images/sprites/characters/mom/mom_actions_1.png",
			"hframes": 8, "vframes": 8, "frames": [0, 1, 2, 3], "fps": 3.2,
			"scale": 1.40, "offset_y": -2.0,
		},
		&"walk": {
			"path": "res://images/sprites/characters/mom/zen_walk1.png",
			"hframes": 6, "vframes": 2, "frames": [6, 7, 8, 9, 10, 11], "fps": 7.0,
			"scale": 1.22, "offset_y": -24.0,
		},
		&"cast": {
			"path": "res://images/sprites/characters/mom/mom_actions_1.png",
			"hframes": 8, "vframes": 8, "frames": [2, 3, 4, 5], "fps": 5.0,
			"scale": 1.40, "offset_y": -2.0,
		},
	},
	&"dad": {
		&"idle": {
			"path": "res://images/sprites/characters/dad/dad_sprites.png",
			"hframes": 6, "vframes": 3, "frames": [0], "fps": 2.0,
			"scale": 1.18, "offset_y": 28.0,
		},
		&"walk": {
			"path": "res://images/sprites/characters/dad/dad_walk_1.png",
			"hframes": 6, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5], "fps": 8.0,
			"scale": 1.18, "offset_y": -22.0,
		},
		&"cast": {
			"path": "res://images/sprites/characters/dad/dad_sprites.png",
			"hframes": 6, "vframes": 3, "frames": [12, 13, 14, 15, 16, 17], "fps": 7.0,
			"scale": 1.18, "offset_y": -22.0,
		},
	},
	&"maid": {
		&"idle": {
			"path": "res://images/sprites/characters/maid/maid_idle_1.png",
			"hframes": 7, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5, 6], "fps": 5.5,
			"scale": 1.22, "offset_y": -24.0,
		},
		&"walk": {
			"path": "res://images/sprites/characters/maid/maid_walk_1.png",
			"hframes": 6, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5], "fps": 8.0,
			"scale": 1.22, "offset_y": -24.0,
		},
		&"cast": {
			"path": "res://images/sprites/characters/maid/maid_sweep_1.png",
			"hframes": 7, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5, 6], "fps": 7.0,
			"scale": 1.22, "offset_y": -24.0,
		},
	},
}

const FX_TEST_SEQUENCE: Array[Dictionary] = [
	{"id": &"earth_cast", "label": "Earth Cast + Tier 1 Aura"},
	{"id": &"fire_cast", "label": "Fire Cast + Tier 2 Aura"},
	{"id": &"awakening", "label": "Awakening Shimmer + Tier 3"},
	{"id": &"ghost", "label": "Arcane Phantom / Clone"},
	{"id": &"damage_flash", "label": "Damage Impact Flash"},
	{"id": &"clear", "label": "FX Cleared"},
]

const PaletteControllerScript := preload("res://scripts/visual/character_palette_controller.gd")

var selected_character_id: StringName = &"player"
var selected_zone_id: StringName = CharacterPaletteProfile.ZONE_HAIR
var selected_pose: StringName = POSE_IDLE
var selected_light_preview_id: StringName = &"day"

var _palette_system: Object = null
var _left_nav_target: Control = null
var _ui_built: bool = false
var _syncing_ui: bool = false

var _character_buttons: Dictionary = {} # StringName -> Button
var _character_button_order: Array[Button] = []
var _status_label: Label
var _reset_character_button: Button

var _preview_stage: PanelContainer
var _preview_stage_style: StyleBoxFlat
var _preview_viewport_box: Control
var _preview_anchor: Node2D
var _preview_sprite: Sprite2D
var _preview_controller: CharacterPaletteController
var _preview_fx_label: Label
var _pose_buttons: Dictionary = {} # StringName -> Button
var _pose_button_order: Array[Button] = []
var _light_buttons: Dictionary = {} # StringName -> Button
var _light_button_order: Array[Button] = []
var _test_fx_button: Button
var _clear_fx_button: Button

var _preset_grid: GridContainer
var _preset_buttons: Array[Button] = []
var _zone_title_label: Label
var _ramp_light_swatch: ColorRect
var _ramp_mid_swatch: ColorRect
var _ramp_shadow_swatch: ColorRect
var _zone_tabs_row: HBoxContainer
var _zone_buttons: Array[Button] = []
var _zone_button_map: Dictionary = {} # StringName -> Button

var _shadow_mode_row: HBoxContainer
var _shadow_mode_buttons: Dictionary = {} # int -> Button
var _shadow_mode_button_order: Array[Button] = []

var _dye_row: HBoxContainer
var _dye_buttons: Array[Button] = []
var _shadow_swatch_row: HBoxContainer
var _shadow_swatch_buttons: Array[Button] = []

var _hue_title_label: Label
var _sat_title_label: Label
var _val_title_label: Label
var _hue_slider: HSlider
var _hue_value_label: Label
var _sat_slider: HSlider
var _sat_value_label: Label
var _val_slider: HSlider
var _val_value_label: Label
var _reset_zone_button: Button

var _anim_frames: Array = [0]
var _anim_fps: float = 6.0
var _anim_elapsed: float = 0.0
var _anim_frame_idx: int = 0
var _fx_test_index: int = -1
var _preview_flash_timer: float = 0.0
var _texture_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_ui_built()
	if _palette_system == null:
		_palette_system = get_node_or_null("/root/CharacterPaletteSystem")
	refresh_all()
	set_process(true)


func _exit_tree() -> void:
	set_process(false)
	_texture_cache.clear()
	if _preview_controller != null and is_instance_valid(_preview_controller):
		_preview_controller.clear_all_fx()
	if _preview_sprite != null and is_instance_valid(_preview_sprite):
		_preview_sprite.texture = null
	_palette_system = null


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var safe_delta := clampf(delta, 0.0, 0.1)
	if _preview_sprite != null and not _anim_frames.is_empty():
		_anim_elapsed += safe_delta
		var frame_time := 1.0 / maxf(_anim_fps, 0.5)
		if _anim_elapsed >= frame_time:
			_anim_elapsed = fmod(_anim_elapsed, frame_time)
			_anim_frame_idx = (_anim_frame_idx + 1) % _anim_frames.size()
			_preview_sprite.frame = int(_anim_frames[_anim_frame_idx])
	if _preview_flash_timer > 0.0 and _preview_controller != null and is_instance_valid(_preview_controller):
		_preview_flash_timer = maxf(_preview_flash_timer - safe_delta, 0.0)
		var t := _preview_flash_timer / 0.24
		_preview_controller.set_damage_flash(
			t,
			Color(1.0, 0.86, 0.72, 1.0).lerp(Color(1.0, 0.12, 0.06, 1.0), 1.0 - t)
		)
		if is_zero_approx(_preview_flash_timer):
			_preview_controller.clear_damage_flash()


func configure(palette_system: Object = null, left_nav_target: Control = null) -> void:
	_ensure_ui_built()
	if palette_system != null:
		_palette_system = palette_system
	elif _palette_system == null:
		_palette_system = get_node_or_null("/root/CharacterPaletteSystem")
	_left_nav_target = left_nav_target
	refresh_all()


func set_external_left_navigation_target(left_nav_target: Control) -> void:
	_left_nav_target = left_nav_target
	_configure_focus_navigation()


func get_first_focusable_control() -> Control:
	if _character_buttons.has(selected_character_id):
		var btn := _character_buttons[selected_character_id] as Button
		if btn != null and btn.visible and not btn.disabled:
			return btn
	if not _character_button_order.is_empty():
		return _character_button_order[0]
	return null


func has_control(control: Control) -> bool:
	if control == null:
		return false
	return control == self or is_ancestor_of(control)


func select_character(character_id: StringName) -> void:
	_ensure_ui_built()
	var sys := _resolve_palette_system()
	if sys != null and sys.has_method("get_profile") and sys.call("get_profile", character_id) == null:
		return
	selected_character_id = character_id
	if selected_zone_id != ZONE_SHADOW:
		selected_zone_id = CharacterPaletteProfile.ZONE_HAIR
	_clear_preview_fx(false)
	refresh_all()


func select_pose(pose_id: StringName) -> void:
	if pose_id not in [POSE_IDLE, POSE_WALK, POSE_CAST]:
		pose_id = POSE_IDLE
	selected_pose = pose_id
	_sync_pose_buttons()
	_refresh_preview_sprite()


func select_preview_light(light_id: StringName) -> void:
	_ensure_ui_built()
	selected_light_preview_id = light_id
	_sync_preview_light()
	_refresh_ramp_preview()


func select_zone(zone_id: StringName) -> void:
	_ensure_ui_built()
	selected_zone_id = zone_id
	_sync_zone_tabs()
	_sync_tuning_mode_visibility()
	_sync_sliders_from_state()
	_refresh_ramp_preview()
	_configure_focus_navigation()


func set_shadow_mode(mode: int) -> bool:
	var sys := _resolve_palette_system()
	if sys == null or not sys.has_method("set_shadow_mode"):
		return false
	var ok := bool(sys.call("set_shadow_mode", selected_character_id, mode, true))
	if ok:
		refresh_all()
		palette_edited.emit(selected_character_id)
	return ok


func apply_preset(preset_id: StringName) -> bool:
	var sys := _resolve_palette_system()
	if sys == null or not sys.has_method("apply_preset"):
		return false
	var ok := bool(sys.call("apply_preset", selected_character_id, preset_id, true))
	if ok:
		refresh_all()
		palette_edited.emit(selected_character_id)
	return ok


func reset_selected_character() -> void:
	var sys := _resolve_palette_system()
	if sys == null or not sys.has_method("reset_character"):
		return
	sys.call("reset_character", selected_character_id, true)
	_clear_preview_fx(true)
	refresh_all()
	palette_edited.emit(selected_character_id)


func reset_selected_zone() -> void:
	var sys := _resolve_palette_system()
	if sys == null:
		return
	if selected_zone_id == ZONE_SHADOW:
		if sys.has_method("reset_shadow"):
			sys.call("reset_shadow", selected_character_id, true)
	else:
		if not sys.has_method("set_zone_target_color"):
			return
		sys.call("set_zone_target_color", selected_character_id, selected_zone_id, Color(0, 0, 0, 0), 0.0, true)
		sys.call("set_zone_hsv", selected_character_id, selected_zone_id, 0.0, 0.0, 0.0, true)
	refresh_all()
	palette_edited.emit(selected_character_id)


func trigger_test_spell_fx() -> StringName:
	_ensure_ui_built()
	_fx_test_index = (_fx_test_index + 1) % FX_TEST_SEQUENCE.size()
	var step: Dictionary = FX_TEST_SEQUENCE[_fx_test_index]
	var fx_id := StringName(step.get("id", &"clear"))
	var fx_label := String(step.get("label", ""))
	if _preview_controller == null:
		return fx_id

	_preview_controller.clear_all_fx()
	_preview_flash_timer = 0.0
	match fx_id:
		&"earth_cast":
			select_pose(POSE_CAST)
			_preview_controller.set_mana_aura(0.68, Color(0.14, 0.92, 0.72, 1.0))
			_preview_controller.pulse_element_tint(Color(0.24, 0.90, 0.60, 1.0), 0.80, 0.25, 0.65)
		&"fire_cast":
			select_pose(POSE_CAST)
			_preview_controller.set_mana_aura(0.86, Color(1.0, 0.44, 0.14, 1.0))
			_preview_controller.pulse_element_tint(Color(1.0, 0.46, 0.14, 1.0), 0.88, 0.25, 0.65)
			_preview_controller.trigger_shimmer_sweep(0.65, 0.85, 5.0)
		&"awakening":
			select_pose(POSE_IDLE)
			_preview_controller.set_mana_aura(1.0, Color(1.0, 0.22, 0.58, 1.0))
			_preview_controller.trigger_shimmer_sweep(0.95, 1.35, 4.6)
		&"ghost":
			select_pose(POSE_WALK)
			_preview_controller.set_ghost_effect(0.75, Color(0.46, 0.88, 1.0, 1.0))
		&"damage_flash":
			_preview_flash_timer = 0.24
			_preview_controller.set_damage_flash(1.0, Color(1.0, 0.86, 0.72, 1.0))
		_:
			_preview_controller.clear_all_fx()
			select_pose(POSE_IDLE)

	if _preview_fx_label != null:
		_preview_fx_label.text = fx_label
	return fx_id


func clear_preview_fx() -> void:
	_clear_preview_fx(true)


func get_preview_controller() -> CharacterPaletteController:
	_ensure_ui_built()
	return _preview_controller


func get_preview_sprite() -> Sprite2D:
	_ensure_ui_built()
	return _preview_sprite


func get_character_button(character_id: StringName) -> Button:
	return _character_buttons.get(character_id, null) as Button


func get_preset_buttons() -> Array[Button]:
	return _preset_buttons.duplicate()


func get_zone_buttons() -> Array[Button]:
	return _zone_buttons.duplicate()


func get_shadow_mode_buttons() -> Dictionary:
	return _shadow_mode_buttons.duplicate()


func get_shadow_swatch_buttons() -> Array[Button]:
	return _shadow_swatch_buttons.duplicate()


func get_light_preview_buttons() -> Dictionary:
	return _light_buttons.duplicate()


func get_ramp_preview_colors() -> Dictionary:
	return {
		"light": _ramp_light_swatch.color if _ramp_light_swatch != null else Color.WHITE,
		"mid": _ramp_mid_swatch.color if _ramp_mid_swatch != null else Color.GRAY,
		"shadow": _ramp_shadow_swatch.color if _ramp_shadow_swatch != null else Color.BLACK,
	}


func get_hue_slider() -> HSlider:
	return _hue_slider


func get_saturation_slider() -> HSlider:
	return _sat_slider


func get_brightness_slider() -> HSlider:
	return _val_slider


func get_reset_character_button() -> Button:
	return _reset_character_button


func get_test_fx_button() -> Button:
	return _test_fx_button


func refresh_all() -> void:
	_ensure_ui_built()
	_syncing_ui = true
	_sync_character_buttons()
	_sync_pose_buttons()
	_sync_preview_light()
	_rebuild_preset_cards()
	_rebuild_zone_tabs()
	_sync_tuning_mode_visibility()
	_sync_sliders_from_state()
	_refresh_ramp_preview()
	_refresh_status_header()
	_refresh_preview_sprite()
	_sync_preview_palette()
	_syncing_ui = false
	_configure_focus_navigation()


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	add_theme_constant_override("separation", 5)

	# 1. Top Bar: Character Selector + Active Style Badge + Reset Character button
	var top_bar := HBoxContainer.new()
	top_bar.name = "CharacterBar"
	top_bar.add_theme_constant_override("separation", 4)
	add_child(top_bar)

	var char_labels := [
		[&"player", "HERO"],
		[&"mom", "MOM"],
		[&"dad", "DAD"],
		[&"maid", "MAID"],
	]
	for pair: Array in char_labels:
		var cid: StringName = pair[0]
		var btn := Button.new()
		btn.name = "CharTab_%s" % String(cid).capitalize()
		btn.custom_minimum_size = Vector2(64, 25)
		btn.toggle_mode = true
		btn.text = String(pair[1])
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(select_character.bind(cid))
		top_bar.add_child(btn)
		_character_buttons[cid] = btn
		_character_button_order.append(btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	_status_label = Label.new()
	_status_label.name = "PaletteStatusLabel"
	_status_label.theme_type_variation = &"MutedLabel"
	_status_label.add_theme_font_size_override("font_size", 10)
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.text = "Sunlit Classic"
	top_bar.add_child(_status_label)

	_reset_character_button = Button.new()
	_reset_character_button.name = "ResetCharacterButton"
	_reset_character_button.custom_minimum_size = Vector2(70, 25)
	_reset_character_button.add_theme_font_size_override("font_size", 10)
	_reset_character_button.text = "RESET ALL"
	_reset_character_button.tooltip_text = "Reset this character back to default colors & shadow"
	_reset_character_button.pressed.connect(reset_selected_character)
	top_bar.add_child(_reset_character_button)

	# 2. Split Body: Left Live Preview | Right Presets + Per-Zone / Shadow Controls
	var body := HBoxContainer.new()
	body.name = "StyleBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	add_child(body)

	# --- LEFT COLUMN: Live Mirror / Sprite Showcase ---
	var left_col := VBoxContainer.new()
	left_col.name = "PreviewColumn"
	left_col.custom_minimum_size = Vector2(182, 0)
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 4)
	body.add_child(left_col)

	_preview_stage = PanelContainer.new()
	_preview_stage.name = "PreviewStage"
	_preview_stage.custom_minimum_size = Vector2(182, 192)
	_preview_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_stage_style = StyleBoxFlat.new()
	_preview_stage_style.bg_color = STAGE_BG
	_preview_stage_style.border_color = STAGE_BORDER
	_preview_stage_style.set_border_width_all(2)
	_preview_stage_style.set_corner_radius_all(5)
	_preview_stage_style.set_content_margin_all(4.0)
	_preview_stage.add_theme_stylebox_override("panel", _preview_stage_style)
	left_col.add_child(_preview_stage)

	_preview_viewport_box = Control.new()
	_preview_viewport_box.name = "PreviewCanvas"
	_preview_viewport_box.clip_contents = true
	_preview_viewport_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_viewport_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_stage.add_child(_preview_viewport_box)

	# Floor plinth visual inside mirror stage
	var floor_strip := ColorRect.new()
	floor_strip.name = "StageFloor"
	floor_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floor_strip.color = STAGE_FLOOR
	floor_strip.anchor_left = 0.0
	floor_strip.anchor_right = 1.0
	floor_strip.anchor_top = 1.0
	floor_strip.anchor_bottom = 1.0
	floor_strip.offset_left = 8.0
	floor_strip.offset_right = -8.0
	floor_strip.offset_top = -26.0
	floor_strip.offset_bottom = -22.0
	_preview_viewport_box.add_child(floor_strip)

	_preview_fx_label = Label.new()
	_preview_fx_label.name = "PreviewFxLabel"
	_preview_fx_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_fx_label.anchor_left = 0.0
	_preview_fx_label.anchor_right = 1.0
	_preview_fx_label.anchor_top = 1.0
	_preview_fx_label.anchor_bottom = 1.0
	_preview_fx_label.offset_top = -20.0
	_preview_fx_label.offset_bottom = -1.0
	_preview_fx_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_fx_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_preview_fx_label.add_theme_font_size_override("font_size", 10)
	_preview_fx_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.88, 0.9))
	_preview_fx_label.text = "Live Shader Preview"
	_preview_viewport_box.add_child(_preview_fx_label)

	_preview_anchor = Node2D.new()
	_preview_anchor.name = "PreviewAnchor"
	_preview_anchor.position = Vector2(87.0, 96.0)
	_preview_viewport_box.add_child(_preview_anchor)

	_preview_sprite = Sprite2D.new()
	_preview_sprite.name = "PreviewSprite"
	_preview_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview_anchor.add_child(_preview_sprite)

	_preview_controller = PaletteControllerScript.new() as CharacterPaletteController
	_preview_controller.name = "PreviewPaletteController"
	_preview_controller.process_mode = Node.PROCESS_MODE_ALWAYS
	_preview_controller.character_id = selected_character_id
	_preview_controller.always_attach_material = true
	_preview_controller.sync_light_with_world_time = false
	_preview_anchor.add_child(_preview_controller)
	_preview_controller.set_explicit_sprites([_preview_sprite])

	# Pose selector row (Idle / Walk / Cast)
	var pose_row := HBoxContainer.new()
	pose_row.name = "PoseRow"
	pose_row.add_theme_constant_override("separation", 4)
	left_col.add_child(pose_row)

	for pose_pair: Array in [[POSE_IDLE, "IDLE"], [POSE_WALK, "WALK"], [POSE_CAST, "CAST"]]:
		var pid: StringName = pose_pair[0]
		var pbtn := Button.new()
		pbtn.name = "Pose_%s" % String(pid).capitalize()
		pbtn.custom_minimum_size = Vector2(0, 22)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.toggle_mode = true
		pbtn.add_theme_font_size_override("font_size", 10)
		pbtn.text = String(pose_pair[1])
		pbtn.pressed.connect(select_pose.bind(pid))
		pose_row.add_child(pbtn)
		_pose_buttons[pid] = pbtn
		_pose_button_order.append(pbtn)

	# Light environment preview row (Sun / Dusk / Moon / Fire) so player can verify consistent shadows
	var light_row := HBoxContainer.new()
	light_row.name = "LightPreviewRow"
	light_row.add_theme_constant_override("separation", 3)
	left_col.add_child(light_row)

	for lp: Dictionary in CharacterPaletteProfile.LIGHT_PREVIEW_PRESETS:
		var lid := StringName(lp["id"])
		var lbtn := Button.new()
		lbtn.name = "Light_%s" % String(lid).capitalize()
		lbtn.custom_minimum_size = Vector2(0, 21)
		lbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbtn.toggle_mode = true
		lbtn.add_theme_font_size_override("font_size", 9)
		lbtn.text = String(lp["label"])
		lbtn.tooltip_text = "Preview under %s lighting" % String(lp["title"])
		lbtn.pressed.connect(select_preview_light.bind(lid))
		light_row.add_child(lbtn)
		_light_buttons[lid] = lbtn
		_light_button_order.append(lbtn)

	# Test Spell FX & Clear FX row
	var fx_row := HBoxContainer.new()
	fx_row.name = "FxRow"
	fx_row.add_theme_constant_override("separation", 4)
	left_col.add_child(fx_row)

	_test_fx_button = Button.new()
	_test_fx_button.name = "TestSpellFxButton"
	_test_fx_button.custom_minimum_size = Vector2(0, 25)
	_test_fx_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_test_fx_button.add_theme_font_size_override("font_size", 10)
	_test_fx_button.text = "✦ TEST SPELL FX"
	_test_fx_button.tooltip_text = "Cycle Earth, Fire, Awakening, Phantom, and Hit Flash FX"
	_test_fx_button.pressed.connect(func() -> void: trigger_test_spell_fx())
	fx_row.add_child(_test_fx_button)

	_clear_fx_button = Button.new()
	_clear_fx_button.name = "ClearFxButton"
	_clear_fx_button.custom_minimum_size = Vector2(40, 25)
	_clear_fx_button.add_theme_font_size_override("font_size", 10)
	_clear_fx_button.text = "CLR"
	_clear_fx_button.tooltip_text = "Clear active preview FX"
	_clear_fx_button.pressed.connect(clear_preview_fx)
	fx_row.add_child(_clear_fx_button)

	# --- RIGHT COLUMN: Curated Presets + Per-Zone & Shadow Controls ---
	var right_col := VBoxContainer.new()
	right_col.name = "EditorColumn"
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 5)
	body.add_child(right_col)

	# Presets Box
	var presets_panel := PanelContainer.new()
	presets_panel.name = "PresetsPanel"
	right_col.add_child(presets_panel)

	var presets_margin := MarginContainer.new()
	presets_margin.add_theme_constant_override("margin_left", 7)
	presets_margin.add_theme_constant_override("margin_top", 4)
	presets_margin.add_theme_constant_override("margin_right", 7)
	presets_margin.add_theme_constant_override("margin_bottom", 5)
	presets_panel.add_child(presets_margin)

	var presets_box := VBoxContainer.new()
	presets_box.add_theme_constant_override("separation", 3)
	presets_margin.add_child(presets_box)

	var presets_header := Label.new()
	presets_header.theme_type_variation = &"SectionTitle"
	presets_header.add_theme_font_size_override("font_size", 11)
	presets_header.text = "CURATED PALETTES"
	presets_box.add_child(presets_header)

	_preset_grid = GridContainer.new()
	_preset_grid.name = "PresetGrid"
	_preset_grid.columns = 2
	_preset_grid.add_theme_constant_override("h_separation", 5)
	_preset_grid.add_theme_constant_override("v_separation", 3)
	presets_box.add_child(_preset_grid)

	# Zone & Shadow Customizer Box
	var custom_panel := PanelContainer.new()
	custom_panel.name = "ZoneCustomizerPanel"
	custom_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(custom_panel)

	var custom_margin := MarginContainer.new()
	custom_margin.add_theme_constant_override("margin_left", 7)
	custom_margin.add_theme_constant_override("margin_top", 4)
	custom_margin.add_theme_constant_override("margin_right", 7)
	custom_margin.add_theme_constant_override("margin_bottom", 5)
	custom_panel.add_child(custom_margin)

	var custom_box := VBoxContainer.new()
	custom_box.add_theme_constant_override("separation", 4)
	custom_margin.add_child(custom_box)

	var zone_header_row := HBoxContainer.new()
	zone_header_row.add_theme_constant_override("separation", 5)
	custom_box.add_child(zone_header_row)

	_zone_title_label = Label.new()
	_zone_title_label.theme_type_variation = &"SectionTitle"
	_zone_title_label.add_theme_font_size_override("font_size", 11)
	_zone_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_zone_title_label.text = "ZONE TUNING"
	zone_header_row.add_child(_zone_title_label)

	# Compact Light -> Mid -> Shadow live ramp preview chips
	var ramp_box := HBoxContainer.new()
	ramp_box.name = "RampPreviewStrip"
	ramp_box.add_theme_constant_override("separation", 2)
	ramp_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ramp_box.tooltip_text = "Organized Light -> Mid -> Shadow color ramp"
	zone_header_row.add_child(ramp_box)

	var ramp_lbl := Label.new()
	ramp_lbl.theme_type_variation = &"MutedLabel"
	ramp_lbl.add_theme_font_size_override("font_size", 9)
	ramp_lbl.text = "L·M·S"
	ramp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ramp_box.add_child(ramp_lbl)

	_ramp_light_swatch = _create_ramp_chip("RampLightChip")
	_ramp_mid_swatch = _create_ramp_chip("RampMidChip")
	_ramp_shadow_swatch = _create_ramp_chip("RampShadowChip")
	ramp_box.add_child(_ramp_light_swatch)
	ramp_box.add_child(_ramp_mid_swatch)
	ramp_box.add_child(_ramp_shadow_swatch)

	_reset_zone_button = Button.new()
	_reset_zone_button.name = "ResetZoneButton"
	_reset_zone_button.custom_minimum_size = Vector2(72, 19)
	_reset_zone_button.add_theme_font_size_override("font_size", 9)
	_reset_zone_button.text = "RESET ZONE"
	_reset_zone_button.pressed.connect(reset_selected_zone)
	zone_header_row.add_child(_reset_zone_button)

	_zone_tabs_row = HBoxContainer.new()
	_zone_tabs_row.name = "ZoneTabsRow"
	_zone_tabs_row.add_theme_constant_override("separation", 3)
	custom_box.add_child(_zone_tabs_row)

	# Shadow Mode Selector Row (visible only when Shadow tab is selected)
	_shadow_mode_row = HBoxContainer.new()
	_shadow_mode_row.name = "ShadowModeRow"
	_shadow_mode_row.add_theme_constant_override("separation", 4)
	_shadow_mode_row.visible = false
	custom_box.add_child(_shadow_mode_row)

	var mode_lbl := Label.new()
	mode_lbl.theme_type_variation = &"MutedLabel"
	mode_lbl.add_theme_font_size_override("font_size", 9)
	mode_lbl.custom_minimum_size = Vector2(36, 0)
	mode_lbl.text = "MODE"
	mode_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shadow_mode_row.add_child(mode_lbl)

	var shadow_modes := [
		[CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC, "LIGHT SYNC", "Consistent shadow matched automatically to the light"],
		[CharacterPaletteProfile.SHADOW_MODE_CUSTOM, "CUSTOM", "Control your own unified shadow color across every zone"],
		[CharacterPaletteProfile.SHADOW_MODE_OFF, "OFF", "Use per-zone unshifted shading"],
	]
	for sm: Array in shadow_modes:
		var sm_id: int = sm[0]
		var sm_btn := Button.new()
		sm_btn.name = "ShadowMode_%d" % sm_id
		sm_btn.custom_minimum_size = Vector2(0, 20)
		sm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sm_btn.toggle_mode = true
		sm_btn.add_theme_font_size_override("font_size", 9)
		sm_btn.text = String(sm[1])
		sm_btn.tooltip_text = String(sm[2])
		sm_btn.pressed.connect(func() -> void: set_shadow_mode(sm_id))
		_shadow_mode_row.add_child(sm_btn)
		_shadow_mode_buttons[sm_id] = sm_btn
		_shadow_mode_button_order.append(sm_btn)

	# Quick Dye Swatches Row (for normal Color Zones)
	_dye_row = HBoxContainer.new()
	_dye_row.name = "QuickDyeRow"
	_dye_row.add_theme_constant_override("separation", 4)
	custom_box.add_child(_dye_row)

	var dye_lbl := Label.new()
	dye_lbl.theme_type_variation = &"MutedLabel"
	dye_lbl.add_theme_font_size_override("font_size", 10)
	dye_lbl.custom_minimum_size = Vector2(36, 0)
	dye_lbl.text = "DYE"
	dye_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dye_row.add_child(dye_lbl)

	for dye: Dictionary in QUICK_DYE_SWATCHES:
		var dcol: Color = dye["color"] as Color
		var dname := String(dye["name"])
		var dbtn := _create_swatch_button("Dye_%s" % dname.replace(" ", "_"), dcol, "Apply %s dye to selected zone" % dname)
		dbtn.pressed.connect(_on_quick_dye_pressed.bind(dcol))
		_dye_row.add_child(dbtn)
		_dye_buttons.append(dbtn)

	# Shadow Swatches Row (for Shadow Tab)
	_shadow_swatch_row = HBoxContainer.new()
	_shadow_swatch_row.name = "ShadowSwatchRow"
	_shadow_swatch_row.add_theme_constant_override("separation", 4)
	_shadow_swatch_row.visible = false
	custom_box.add_child(_shadow_swatch_row)

	var shd_lbl := Label.new()
	shd_lbl.theme_type_variation = &"MutedLabel"
	shd_lbl.add_theme_font_size_override("font_size", 10)
	shd_lbl.custom_minimum_size = Vector2(36, 0)
	shd_lbl.text = "SHD"
	shd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shadow_swatch_row.add_child(shd_lbl)

	for sw: Dictionary in CharacterPaletteProfile.SHADOW_SWATCHES:
		var scol: Color = sw["color"] as Color
		var sname := String(sw["name"])
		var sbtn := _create_swatch_button("Shadow_%s" % sname.replace(" ", "_"), scol, "Use %s as unified shadow color" % sname)
		sbtn.pressed.connect(_on_shadow_swatch_pressed.bind(scol))
		_shadow_swatch_row.add_child(sbtn)
		_shadow_swatch_buttons.append(sbtn)

	# Sliders: HUE / SAT / LIT (or STR when on Shadow tab)
	var hue_pair := _create_slider_row("HUE", -180.0, 180.0, 2.0, "0°")
	custom_box.add_child(hue_pair["row"] as Control)
	_hue_title_label = hue_pair["title"] as Label
	_hue_slider = hue_pair["slider"] as HSlider
	_hue_slider.name = "HueSlider"
	_hue_value_label = hue_pair["value"] as Label
	_hue_slider.value_changed.connect(_on_hsv_slider_changed)

	var sat_pair := _create_slider_row("SAT", -100.0, 100.0, 2.0, "0%")
	custom_box.add_child(sat_pair["row"] as Control)
	_sat_title_label = sat_pair["title"] as Label
	_sat_slider = sat_pair["slider"] as HSlider
	_sat_slider.name = "SaturationSlider"
	_sat_value_label = sat_pair["value"] as Label
	_sat_slider.value_changed.connect(_on_hsv_slider_changed)

	var val_pair := _create_slider_row("LIT", -100.0, 100.0, 2.0, "0%")
	custom_box.add_child(val_pair["row"] as Control)
	_val_title_label = val_pair["title"] as Label
	_val_slider = val_pair["slider"] as HSlider
	_val_slider.name = "BrightnessSlider"
	_val_value_label = val_pair["value"] as Label
	_val_slider.value_changed.connect(_on_hsv_slider_changed)


func _create_ramp_chip(chip_name: String) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = chip_name
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.custom_minimum_size = Vector2(11, 11)
	rect.color = Color.WHITE
	return rect


func _create_swatch_button(btn_name: String, col: Color, tip: String) -> Button:
	var btn := Button.new()
	btn.name = btn_name
	btn.custom_minimum_size = Vector2(22, 17)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.tooltip_text = tip
	btn.text = ""
	var style := StyleBoxFlat.new()
	style.bg_color = col
	style.border_color = INK_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	var focus_style := style.duplicate() as StyleBoxFlat
	focus_style.border_color = CREAM_TEXT_COLOR
	focus_style.set_border_width_all(2)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", focus_style)
	btn.add_theme_stylebox_override("pressed", focus_style)
	btn.add_theme_stylebox_override("focus", focus_style)
	return btn


func _create_slider_row(
	title: String,
	min_v: float,
	max_v: float,
	step_v: float,
	initial_text: String
) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	var lbl := Label.new()
	lbl.custom_minimum_size = Vector2(36, 0)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.text = title
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(120, 18)
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = 0.0
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(44, 0)
	val_lbl.add_theme_font_size_override("font_size", 10)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.text = initial_text
	row.add_child(val_lbl)

	return {"row": row, "title": lbl, "slider": slider, "value": val_lbl}


func _resolve_palette_system() -> Object:
	if _palette_system != null and is_instance_valid(_palette_system):
		return _palette_system
	_palette_system = get_node_or_null("/root/CharacterPaletteSystem")
	return _palette_system


func _get_active_profile() -> CharacterPaletteProfile:
	var sys := _resolve_palette_system()
	if sys != null and sys.has_method("get_profile"):
		return sys.call("get_profile", selected_character_id) as CharacterPaletteProfile
	var builtins := CharacterPaletteProfile.build_builtin_profiles()
	return builtins.get(selected_character_id, null) as CharacterPaletteProfile


func _get_active_state() -> Dictionary:
	var sys := _resolve_palette_system()
	if sys != null and sys.has_method("get_character_state"):
		var raw: Variant = sys.call("get_character_state", selected_character_id)
		if raw is Dictionary:
			return raw as Dictionary
	var profile := _get_active_profile()
	return profile.build_default_state() if profile != null else {}


func _get_active_preview_light_color() -> Color:
	for lp: Dictionary in CharacterPaletteProfile.LIGHT_PREVIEW_PRESETS:
		if StringName(lp["id"]) == selected_light_preview_id:
			return lp["color"] as Color
	return CharacterPaletteProfile.DEFAULT_LIGHT_KEY_COLOR


func _sync_character_buttons() -> void:
	for cid: StringName in _character_buttons.keys():
		var btn := _character_buttons[cid] as Button
		if btn != null:
			btn.button_pressed = cid == selected_character_id


func _sync_pose_buttons() -> void:
	for pid: StringName in _pose_buttons.keys():
		var btn := _pose_buttons[pid] as Button
		if btn != null:
			btn.button_pressed = pid == selected_pose


func _sync_preview_light() -> void:
	var light_col := _get_active_preview_light_color()
	for lid: StringName in _light_buttons.keys():
		var btn := _light_buttons[lid] as Button
		if btn != null:
			btn.button_pressed = lid == selected_light_preview_id
	if _preview_controller != null:
		_preview_controller.set_light_key_color(light_col)
	if _preview_stage_style != null:
		# Subtly tint the showcase stage backdrop so the lighting preview reads clearly.
		var bg := STAGE_BG.lerp(light_col * 0.22, 0.26)
		bg.a = 1.0
		_preview_stage_style.bg_color = bg


func _rebuild_preset_cards() -> void:
	if _preset_grid == null:
		return
	for child in _preset_grid.get_children():
		_preset_grid.remove_child(child)
		child.queue_free()
	_preset_buttons.clear()

	var profile := _get_active_profile()
	if profile == null:
		return
	var state := _get_active_state()
	var active_preset_id := StringName(String(state.get("preset_id", "default")))

	for preset: Dictionary in profile.presets:
		var pid := StringName(preset.get("id", &"default"))
		var pname := String(preset.get("name", String(pid).capitalize()))
		var swatches: Array = preset.get("swatches", [])

		var btn := Button.new()
		btn.name = "Preset_%s" % String(pid)
		btn.custom_minimum_size = Vector2(0, 24)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.button_pressed = pid == active_preset_id
		btn.clip_text = true
		btn.text = ""
		btn.tooltip_text = "Apply %s palette" % pname
		btn.set_meta("preset_id", pid)
		btn.pressed.connect(apply_preset.bind(pid))

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 6.0
		row.offset_right = -6.0
		row.offset_top = 3.0
		row.offset_bottom = -3.0
		row.add_theme_constant_override("separation", 4)
		btn.add_child(row)

		var swatch_box := HBoxContainer.new()
		swatch_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch_box.add_theme_constant_override("separation", 2)
		swatch_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(swatch_box)

		for s_idx in range(mini(swatches.size(), 4)):
			var sw := ColorRect.new()
			sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sw.custom_minimum_size = Vector2(8, 12)
			sw.color = swatches[s_idx] as Color if swatches[s_idx] is Color else Color.WHITE
			swatch_box.add_child(sw)

		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.add_theme_font_size_override("font_size", 10)
		name_lbl.add_theme_color_override("font_color", CREAM_TEXT_COLOR if pid == active_preset_id else INK_COLOR)
		name_lbl.text = pname
		row.add_child(name_lbl)

		_preset_grid.add_child(btn)
		_preset_buttons.append(btn)


func _rebuild_zone_tabs() -> void:
	if _zone_tabs_row == null:
		return
	for child in _zone_tabs_row.get_children():
		_zone_tabs_row.remove_child(child)
		child.queue_free()
	_zone_buttons.clear()
	_zone_button_map.clear()

	var profile := _get_active_profile()
	if profile == null:
		return
	var valid_selected := selected_zone_id == ZONE_SHADOW
	for z_idx in range(profile.get_zone_count()):
		var zone_def := profile.get_zone_by_index(z_idx)
		var zid := StringName(zone_def.get("id", &""))
		if zid == selected_zone_id:
			valid_selected = true
	if not valid_selected and profile.get_zone_count() > 0:
		selected_zone_id = StringName(profile.get_zone_by_index(0).get("id", &"hair"))

	for z_idx in range(profile.get_zone_count()):
		var zone_def := profile.get_zone_by_index(z_idx)
		var zid := StringName(zone_def.get("id", &""))
		var zlabel := String(zone_def.get("label", String(zid).capitalize()))
		# Keep multi-word labels crisp when 5 tabs share the row.
		var short_label := zlabel.split(" ")[0].to_upper()
		var btn := Button.new()
		btn.name = "ZoneTab_%s" % String(zid)
		btn.custom_minimum_size = Vector2(0, 21)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.button_pressed = zid == selected_zone_id
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", 9)
		btn.text = short_label
		btn.tooltip_text = "Customize %s colors" % zlabel
		btn.set_meta("zone_id", zid)
		btn.pressed.connect(select_zone.bind(zid))
		_zone_tabs_row.add_child(btn)
		_zone_buttons.append(btn)
		_zone_button_map[zid] = btn

	# 5th tab: Unified Shadow Harmony & Player Shadow Control
	var shd_btn := Button.new()
	shd_btn.name = "ZoneTab_shadow"
	shd_btn.custom_minimum_size = Vector2(0, 21)
	shd_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shd_btn.toggle_mode = true
	shd_btn.button_pressed = selected_zone_id == ZONE_SHADOW
	shd_btn.clip_text = true
	shd_btn.add_theme_font_size_override("font_size", 9)
	shd_btn.text = "SHADOW"
	shd_btn.tooltip_text = "Organize shadow color: Light-Synced or Custom Shadow"
	shd_btn.set_meta("zone_id", ZONE_SHADOW)
	shd_btn.pressed.connect(select_zone.bind(ZONE_SHADOW))
	_zone_tabs_row.add_child(shd_btn)
	_zone_buttons.append(shd_btn)
	_zone_button_map[ZONE_SHADOW] = shd_btn


func _sync_zone_tabs() -> void:
	for zid: StringName in _zone_button_map.keys():
		var btn := _zone_button_map[zid] as Button
		if btn != null:
			btn.button_pressed = zid == selected_zone_id


func _sync_tuning_mode_visibility() -> void:
	var is_shadow := selected_zone_id == ZONE_SHADOW
	if _shadow_mode_row != null:
		_shadow_mode_row.visible = is_shadow
	if _shadow_swatch_row != null:
		_shadow_swatch_row.visible = is_shadow
	if _dye_row != null:
		_dye_row.visible = not is_shadow
	if _zone_title_label != null:
		_zone_title_label.text = "SHADOW HARMONY" if is_shadow else "ZONE TUNING"
	if _reset_zone_button != null:
		_reset_zone_button.text = "RESET SHD" if is_shadow else "RESET ZONE"
	if _val_title_label != null:
		_val_title_label.text = "STR" if is_shadow else "LIT"
	if _val_slider != null:
		var was_syncing := _syncing_ui
		_syncing_ui = true
		if is_shadow:
			_val_slider.min_value = 0.0
			_val_slider.max_value = 100.0
			_val_slider.step = 2.0
		else:
			_val_slider.min_value = -100.0
			_val_slider.max_value = 100.0
			_val_slider.step = 2.0
		_syncing_ui = was_syncing
	if is_shadow:
		var state := _get_active_state()
		var raw_shadow = state.get("shadow", {})
		var norm_shadow := CharacterPaletteProfile.normalize_shadow_state(
			raw_shadow if raw_shadow is Dictionary else {}
		)
		var mode := int(norm_shadow.get("mode", CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC))
		for sm_id: int in _shadow_mode_buttons.keys():
			var btn := _shadow_mode_buttons[sm_id] as Button
			if btn != null:
				btn.button_pressed = sm_id == mode


func _sync_sliders_from_state() -> void:
	var state := _get_active_state()
	var was_syncing := _syncing_ui
	_syncing_ui = true
	if selected_zone_id == ZONE_SHADOW:
		var raw_shadow = state.get("shadow", {})
		var norm_shadow := CharacterPaletteProfile.normalize_shadow_state(
			raw_shadow if raw_shadow is Dictionary else {}
		)
		if _hue_slider != null:
			_hue_slider.value = roundf(float(norm_shadow.get("hue", 0.0)) * 360.0)
		if _sat_slider != null:
			_sat_slider.value = roundf(float(norm_shadow.get("saturation", 0.0)) * 100.0)
		if _val_slider != null:
			_val_slider.value = roundf(float(norm_shadow.get("strength", CharacterPaletteProfile.DEFAULT_SHADOW_STRENGTH)) * 100.0)
	else:
		var zones: Dictionary = state.get("zones", {})
		var raw_zone = zones.get(String(selected_zone_id), {})
		var norm := CharacterPaletteProfile.normalize_zone_state(raw_zone if raw_zone is Dictionary else {})
		if _hue_slider != null:
			_hue_slider.value = roundf(float(norm.get("hue", 0.0)) * 360.0)
		if _sat_slider != null:
			_sat_slider.value = roundf(float(norm.get("saturation", 0.0)) * 100.0)
		if _val_slider != null:
			_val_slider.value = roundf(float(norm.get("brightness", 0.0)) * 100.0)
	_update_slider_value_labels()
	_syncing_ui = was_syncing


func _update_slider_value_labels() -> void:
	if _hue_value_label != null and _hue_slider != null:
		var deg := roundi(_hue_slider.value)
		_hue_value_label.text = "%+d°" % deg if deg != 0 else "0°"
	if _sat_value_label != null and _sat_slider != null:
		var sat := roundi(_sat_slider.value)
		_sat_value_label.text = "%+d%%" % sat if sat != 0 else "0%"
	if _val_value_label != null and _val_slider != null:
		var val := roundi(_val_slider.value)
		if selected_zone_id == ZONE_SHADOW:
			_val_value_label.text = "%d%%" % val
		else:
			_val_value_label.text = "%+d%%" % val if val != 0 else "0%"


func _refresh_ramp_preview() -> void:
	if _ramp_light_swatch == null or _ramp_mid_swatch == null or _ramp_shadow_swatch == null:
		return
	var profile := _get_active_profile()
	var state := _get_active_state()
	var light_col := _get_active_preview_light_color()
	var raw_shadow = state.get("shadow", {})
	var norm_shadow := CharacterPaletteProfile.normalize_shadow_state(
		raw_shadow if raw_shadow is Dictionary else {}
	)
	if selected_zone_id == ZONE_SHADOW:
		var eff_shadow := CharacterPaletteProfile.resolve_effective_shadow_color(norm_shadow, light_col)
		_ramp_light_swatch.color = light_col
		_ramp_mid_swatch.color = light_col.lerp(eff_shadow, 0.5)
		_ramp_shadow_swatch.color = eff_shadow
		return
	var zone_def := profile.get_zone_by_id(selected_zone_id) if profile != null else {}
	var zones: Dictionary = state.get("zones", {})
	var raw_zone = zones.get(String(selected_zone_id), {})
	var sys := _resolve_palette_system()
	var customized := (
		sys != null
		and sys.has_method("is_character_customized")
		and bool(sys.call("is_character_customized", selected_character_id))
	)
	var effective_shadow := norm_shadow if customized else CharacterPaletteProfile.make_shadow_state(CharacterPaletteProfile.SHADOW_MODE_OFF)
	var ramp := CharacterPaletteProfile.compute_zone_ramp_preview(
		zone_def,
		raw_zone if raw_zone is Dictionary else {},
		effective_shadow,
		light_col
	)
	_ramp_light_swatch.color = ramp.get("light", Color.WHITE) as Color
	_ramp_mid_swatch.color = ramp.get("mid", Color.GRAY) as Color
	_ramp_shadow_swatch.color = ramp.get("shadow", Color.BLACK) as Color


func _refresh_status_header() -> void:
	if _status_label == null:
		return
	var profile := _get_active_profile()
	var state := _get_active_state()
	var pid := StringName(String(state.get("preset_id", "default")))
	var preset := profile.get_preset_by_id(pid) if profile != null else {}
	var base_name := String(preset.get("name", "Default")) if not preset.is_empty() else "Custom"
	var raw_shadow = state.get("shadow", {})
	var norm_shadow := CharacterPaletteProfile.normalize_shadow_state(
		raw_shadow if raw_shadow is Dictionary else {}
	)
	var s_mode := int(norm_shadow.get("mode", CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC))
	var shadow_tag := ""
	if s_mode == CharacterPaletteProfile.SHADOW_MODE_CUSTOM:
		shadow_tag = " · Custom Shd"
	elif s_mode == CharacterPaletteProfile.SHADOW_MODE_OFF:
		shadow_tag = " · Raw Shd"
	_status_label.text = "%s%s" % [base_name, shadow_tag]
	if _reset_character_button != null:
		var sys := _resolve_palette_system()
		var customized := (
			sys != null
			and sys.has_method("is_character_customized")
			and bool(sys.call("is_character_customized", selected_character_id))
		)
		_reset_character_button.disabled = not customized


func _refresh_preview_sprite() -> void:
	if _preview_sprite == null:
		return
	var char_specs: Dictionary = PREVIEW_SPECS.get(selected_character_id, PREVIEW_SPECS[&"player"])
	var pose_spec: Dictionary = char_specs.get(selected_pose, char_specs[POSE_IDLE])
	var tex_path := String(pose_spec.get("path", ""))
	var tex := _load_preview_texture(tex_path)
	if tex != null:
		_preview_sprite.texture = tex
	_preview_sprite.hframes = maxi(int(pose_spec.get("hframes", 1)), 1)
	_preview_sprite.vframes = maxi(int(pose_spec.get("vframes", 1)), 1)
	var sc := float(pose_spec.get("scale", 1.8))
	_preview_sprite.scale = Vector2(sc, sc)
	_preview_sprite.position = Vector2(0.0, float(pose_spec.get("offset_y", 0.0)))
	_anim_frames = pose_spec.get("frames", [0])
	_anim_fps = float(pose_spec.get("fps", 6.0))
	_anim_elapsed = 0.0
	_anim_frame_idx = 0
	if not _anim_frames.is_empty():
		_preview_sprite.frame = int(_anim_frames[0])


func _sync_preview_palette() -> void:
	if _preview_controller == null:
		return
	_preview_controller.character_id = selected_character_id
	_preview_controller.set_light_key_color(_get_active_preview_light_color())
	var profile := _get_active_profile()
	var state := _get_active_state()
	_preview_controller.apply_profile_and_state(profile, state)


func _load_preview_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var loaded := ResourceLoader.load(path, "Texture2D") as Texture2D
	if loaded != null:
		_texture_cache[path] = loaded
	return loaded


func _on_hsv_slider_changed(_value: float) -> void:
	_update_slider_value_labels()
	if _syncing_ui:
		return
	var sys := _resolve_palette_system()
	if sys == null:
		return
	if selected_zone_id == ZONE_SHADOW:
		if not sys.has_method("set_shadow_tuning"):
			return
		var h := (_hue_slider.value / 360.0) if _hue_slider != null else 0.0
		var s := (_sat_slider.value / 100.0) if _sat_slider != null else 0.0
		var str_v := (_val_slider.value / 100.0) if _val_slider != null else CharacterPaletteProfile.DEFAULT_SHADOW_STRENGTH
		sys.call("set_shadow_tuning", selected_character_id, h, s, str_v, true)
	else:
		if not sys.has_method("set_zone_hsv"):
			return
		var h := (_hue_slider.value / 360.0) if _hue_slider != null else 0.0
		var s := (_sat_slider.value / 100.0) if _sat_slider != null else 0.0
		var v := (_val_slider.value / 100.0) if _val_slider != null else 0.0
		sys.call("set_zone_hsv", selected_character_id, selected_zone_id, h, s, v, true)
	_syncing_ui = true
	_rebuild_preset_cards()
	_refresh_ramp_preview()
	_refresh_status_header()
	_sync_preview_palette()
	_syncing_ui = false
	_configure_focus_navigation()
	palette_edited.emit(selected_character_id)


func _on_quick_dye_pressed(color: Color) -> void:
	var sys := _resolve_palette_system()
	if sys == null or not sys.has_method("set_zone_target_color"):
		return
	sys.call("set_zone_target_color", selected_character_id, selected_zone_id, color, 1.0, true)
	refresh_all()
	palette_edited.emit(selected_character_id)


func _on_shadow_swatch_pressed(color: Color) -> void:
	var sys := _resolve_palette_system()
	if sys == null or not sys.has_method("set_shadow_color"):
		return
	sys.call("set_shadow_color", selected_character_id, color, true, true)
	refresh_all()
	palette_edited.emit(selected_character_id)


func _clear_preview_fx(update_label: bool = true) -> void:
	_fx_test_index = -1
	_preview_flash_timer = 0.0
	if _preview_controller != null and is_instance_valid(_preview_controller):
		_preview_controller.clear_all_fx()
	if update_label and _preview_fx_label != null:
		_preview_fx_label.text = "Live Shader Preview"


func _configure_focus_navigation() -> void:
	if not _ui_built or _character_button_order.is_empty():
		return

	var first_pose: Control = _pose_button_order[0] if not _pose_button_order.is_empty() else _test_fx_button
	var first_light: Control = _light_button_order[0] if not _light_button_order.is_empty() else _test_fx_button
	var first_preset: Control = _preset_buttons[0] if not _preset_buttons.is_empty() else null
	var first_zone: Control = _hue_slider
	if not _zone_buttons.is_empty():
		first_zone = _zone_buttons[0]
	var is_shadow := selected_zone_id == ZONE_SHADOW

	# Top row: character tabs + reset all
	var top_controls: Array[Control] = []
	for btn: Button in _character_button_order:
		top_controls.append(btn)
	if _reset_character_button != null and not _reset_character_button.disabled:
		top_controls.append(_reset_character_button)

	for i in range(top_controls.size()):
		var ctrl := top_controls[i]
		var left_t: Control = (_left_nav_target if _left_nav_target != null else ctrl) if i == 0 else top_controls[i - 1]
		var right_t: Control = ctrl if i == top_controls.size() - 1 else top_controls[i + 1]
		var down_t: Control = first_pose if i < 2 else (first_preset if first_preset != null else first_zone)
		ctrl.focus_neighbor_left = ctrl.get_path_to(left_t)
		ctrl.focus_neighbor_right = ctrl.get_path_to(right_t)
		ctrl.focus_neighbor_top = ctrl.get_path_to(ctrl)
		if down_t != null:
			ctrl.focus_neighbor_bottom = ctrl.get_path_to(down_t)

	# Left column: Pose buttons -> Light preview buttons -> Test FX / Clear FX
	for i in range(_pose_button_order.size()):
		var pbtn := _pose_button_order[i]
		var left_t: Control = (_left_nav_target if _left_nav_target != null else pbtn) if i == 0 else _pose_button_order[i - 1]
		var right_t: Control = (first_preset if first_preset != null else first_zone) if i == _pose_button_order.size() - 1 else _pose_button_order[i + 1]
		pbtn.focus_neighbor_left = pbtn.get_path_to(left_t)
		if right_t != null:
			pbtn.focus_neighbor_right = pbtn.get_path_to(right_t)
		pbtn.focus_neighbor_top = pbtn.get_path_to(_character_button_order[0])
		if first_light != null:
			pbtn.focus_neighbor_bottom = pbtn.get_path_to(first_light)

	for i in range(_light_button_order.size()):
		var lbtn := _light_button_order[i]
		var left_t: Control = (_left_nav_target if _left_nav_target != null else lbtn) if i == 0 else _light_button_order[i - 1]
		var right_t: Control = (first_zone if first_zone != null else lbtn) if i == _light_button_order.size() - 1 else _light_button_order[i + 1]
		lbtn.focus_neighbor_left = lbtn.get_path_to(left_t)
		lbtn.focus_neighbor_right = lbtn.get_path_to(right_t)
		lbtn.focus_neighbor_top = lbtn.get_path_to(first_pose)
		if _test_fx_button != null:
			lbtn.focus_neighbor_bottom = lbtn.get_path_to(_test_fx_button)

	if _test_fx_button != null and _clear_fx_button != null:
		_test_fx_button.focus_neighbor_left = _test_fx_button.get_path_to(_left_nav_target if _left_nav_target != null else _test_fx_button)
		_test_fx_button.focus_neighbor_right = _test_fx_button.get_path_to(_clear_fx_button)
		_test_fx_button.focus_neighbor_top = _test_fx_button.get_path_to(first_light)
		_test_fx_button.focus_neighbor_bottom = _test_fx_button.get_path_to(_test_fx_button)

		_clear_fx_button.focus_neighbor_left = _clear_fx_button.get_path_to(_test_fx_button)
		var clear_fx_right: Control = _clear_fx_button
		if _val_slider != null:
			clear_fx_right = _val_slider
		_clear_fx_button.focus_neighbor_right = _clear_fx_button.get_path_to(clear_fx_right)
		_clear_fx_button.focus_neighbor_top = _clear_fx_button.get_path_to(_light_button_order[_light_button_order.size() - 1] if not _light_button_order.is_empty() else first_pose)
		_clear_fx_button.focus_neighbor_bottom = _clear_fx_button.get_path_to(_clear_fx_button)

	# Preset grid (2 columns)
	for i in range(_preset_buttons.size()):
		var btn := _preset_buttons[i]
		var col := i % 2
		@warning_ignore("integer_division")
		var row := i / 2
		var left_t: Control = (_pose_button_order[_pose_button_order.size() - 1] if not _pose_button_order.is_empty() else _character_button_order[0]) if col == 0 else _preset_buttons[i - 1]
		var right_t: Control = _preset_buttons[i + 1] if (col == 0 and i + 1 < _preset_buttons.size()) else btn
		var top_t: Control = _character_button_order[mini(2, _character_button_order.size() - 1)] if row == 0 else _preset_buttons[i - 2]
		var bottom_t: Control = _preset_buttons[i + 2] if (i + 2 < _preset_buttons.size()) else (first_zone if first_zone != null else btn)
		btn.focus_neighbor_left = btn.get_path_to(left_t)
		btn.focus_neighbor_right = btn.get_path_to(right_t)
		btn.focus_neighbor_top = btn.get_path_to(top_t)
		btn.focus_neighbor_bottom = btn.get_path_to(bottom_t)

	# Zone tabs row (including Shadow tab)
	var last_preset: Control = _preset_buttons[_preset_buttons.size() - 1] if not _preset_buttons.is_empty() else _character_button_order[0]
	var active_swatches: Array[Button] = _shadow_swatch_buttons if is_shadow else _dye_buttons
	var first_swatch: Control = _hue_slider
	if not active_swatches.is_empty():
		first_swatch = active_swatches[0]
	var below_zones: Control = (_shadow_mode_button_order[0] if is_shadow and not _shadow_mode_button_order.is_empty() else first_swatch)
	for i in range(_zone_buttons.size()):
		var zbtn := _zone_buttons[i]
		var left_t: Control = (_light_button_order[_light_button_order.size() - 1] if not _light_button_order.is_empty() else zbtn) if i == 0 else _zone_buttons[i - 1]
		var right_t: Control = (_reset_zone_button if _reset_zone_button != null else zbtn) if i == _zone_buttons.size() - 1 else _zone_buttons[i + 1]
		zbtn.focus_neighbor_left = zbtn.get_path_to(left_t)
		zbtn.focus_neighbor_right = zbtn.get_path_to(right_t)
		zbtn.focus_neighbor_top = zbtn.get_path_to(last_preset)
		if below_zones != null:
			zbtn.focus_neighbor_bottom = zbtn.get_path_to(below_zones)

	if _reset_zone_button != null:
		_reset_zone_button.focus_neighbor_left = _reset_zone_button.get_path_to(_zone_buttons[_zone_buttons.size() - 1] if not _zone_buttons.is_empty() else last_preset)
		_reset_zone_button.focus_neighbor_right = _reset_zone_button.get_path_to(_reset_zone_button)
		_reset_zone_button.focus_neighbor_top = _reset_zone_button.get_path_to(last_preset)
		if below_zones != null:
			_reset_zone_button.focus_neighbor_bottom = _reset_zone_button.get_path_to(below_zones)

	# Shadow Mode row (when visible)
	if is_shadow:
		for i in range(_shadow_mode_button_order.size()):
			var mbtn := _shadow_mode_button_order[i]
			var left_t: Control = (_clear_fx_button if _clear_fx_button != null else mbtn) if i == 0 else _shadow_mode_button_order[i - 1]
			var right_t: Control = mbtn if i == _shadow_mode_button_order.size() - 1 else _shadow_mode_button_order[i + 1]
			mbtn.focus_neighbor_left = mbtn.get_path_to(left_t)
			mbtn.focus_neighbor_right = mbtn.get_path_to(right_t)
			mbtn.focus_neighbor_top = mbtn.get_path_to(_zone_button_map.get(ZONE_SHADOW, first_zone) as Control)
			if first_swatch != null:
				mbtn.focus_neighbor_bottom = mbtn.get_path_to(first_swatch)

	# Active Swatches row (Dye swatches or Shadow swatches)
	var above_swatches: Control = (_shadow_mode_button_order[0] if is_shadow and not _shadow_mode_button_order.is_empty() else (first_zone if first_zone != null else last_preset))
	for i in range(active_swatches.size()):
		var sbtn := active_swatches[i]
		var left_t: Control = (_clear_fx_button if _clear_fx_button != null else sbtn) if i == 0 else active_swatches[i - 1]
		var right_t: Control = sbtn if i == active_swatches.size() - 1 else active_swatches[i + 1]
		sbtn.focus_neighbor_left = sbtn.get_path_to(left_t)
		sbtn.focus_neighbor_right = sbtn.get_path_to(right_t)
		sbtn.focus_neighbor_top = sbtn.get_path_to(above_swatches)
		if _hue_slider != null:
			sbtn.focus_neighbor_bottom = sbtn.get_path_to(_hue_slider)

	# Sliders: keep Left/Right owned by the slider itself, Up/Down step cleanly!
	if _hue_slider != null and _sat_slider != null and _val_slider != null:
		_hue_slider.focus_neighbor_top = _hue_slider.get_path_to(first_swatch if first_swatch != null else first_zone)
		_hue_slider.focus_neighbor_bottom = _hue_slider.get_path_to(_sat_slider)
		_hue_slider.focus_neighbor_left = _hue_slider.get_path_to(_hue_slider)
		_hue_slider.focus_neighbor_right = _hue_slider.get_path_to(_hue_slider)

		_sat_slider.focus_neighbor_top = _sat_slider.get_path_to(_hue_slider)
		_sat_slider.focus_neighbor_bottom = _sat_slider.get_path_to(_val_slider)
		_sat_slider.focus_neighbor_left = _sat_slider.get_path_to(_sat_slider)
		_sat_slider.focus_neighbor_right = _sat_slider.get_path_to(_sat_slider)

		_val_slider.focus_neighbor_top = _val_slider.get_path_to(_sat_slider)
		_val_slider.focus_neighbor_bottom = _val_slider.get_path_to(_character_button_order[0])
		_val_slider.focus_neighbor_left = _val_slider.get_path_to(_val_slider)
		_val_slider.focus_neighbor_right = _val_slider.get_path_to(_val_slider)
