class_name CharacterPalettePanel
extends VBoxContainer

## Polished Character Appearance / Palette & FX Customization screen designed for
## the 754x496 viewport (embedded inside PauseMenu's 530x360 Views area and
## triggerable from the Bedroom Wardrobe Mirror).
## Supports Hero, Mom, Dad, and Maid with live animated sprite preview, curated
## preset swatch cards, per-zone Hue/Saturation/Brightness sliders, quick dye
## swatches, live Spell/Aura/Shimmer/Ghost/Flash FX preview, and full keyboard,
## gamepad, and mouse navigation.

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
			"scale": 1.9, "offset_y": -10.0,
		},
		&"walk": {
			"path": "res://images/sprites/characters/player/player_edit1.png",
			"hframes": 6, "vframes": 4, "frames": [0, 1, 2, 3, 4, 5], "fps": 8.0,
			"scale": 1.9, "offset_y": -10.0,
		},
		&"cast": {
			"path": "res://images/sprites/characters/player/player_casts.png",
			"hframes": 6, "vframes": 3, "frames": [0, 1, 2, 3, 4, 5], "fps": 8.0,
			"scale": 1.9, "offset_y": -10.0,
		},
	},
	&"mom": {
		&"idle": {
			"path": "res://images/sprites/characters/mom/mom_actions_1.png",
			"hframes": 8, "vframes": 8, "frames": [0, 1, 2, 3], "fps": 3.2,
			"scale": 1.45, "offset_y": -2.0,
		},
		&"walk": {
			"path": "res://images/sprites/characters/mom/zen_walk1.png",
			"hframes": 6, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5], "fps": 7.0,
			"scale": 1.25, "offset_y": -26.0,
		},
		&"cast": {
			"path": "res://images/sprites/characters/mom/mom_actions_1.png",
			"hframes": 8, "vframes": 8, "frames": [2, 3, 4, 5], "fps": 5.0,
			"scale": 1.45, "offset_y": -2.0,
		},
	},
	&"dad": {
		&"idle": {
			"path": "res://images/sprites/characters/dad/dad_sprites.png",
			"hframes": 6, "vframes": 3, "frames": [0], "fps": 2.0,
			"scale": 1.22, "offset_y": 32.0,
		},
		&"walk": {
			"path": "res://images/sprites/characters/dad/dad_walk_1.png",
			"hframes": 6, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5], "fps": 8.0,
			"scale": 1.22, "offset_y": -24.0,
		},
		&"cast": {
			"path": "res://images/sprites/characters/dad/dad_sprites.png",
			"hframes": 6, "vframes": 3, "frames": [12, 13, 14, 15, 16, 17], "fps": 7.0,
			"scale": 1.22, "offset_y": -24.0,
		},
	},
	&"maid": {
		&"idle": {
			"path": "res://images/sprites/characters/maid/maid_idle_1.png",
			"hframes": 7, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5, 6], "fps": 5.5,
			"scale": 1.25, "offset_y": -26.0,
		},
		&"walk": {
			"path": "res://images/sprites/characters/maid/maid_walk_1.png",
			"hframes": 6, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5], "fps": 8.0,
			"scale": 1.25, "offset_y": -26.0,
		},
		&"cast": {
			"path": "res://images/sprites/characters/maid/maid_sweep_1.png",
			"hframes": 7, "vframes": 1, "frames": [0, 1, 2, 3, 4, 5, 6], "fps": 7.0,
			"scale": 1.25, "offset_y": -26.0,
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

var _palette_system: Object = null
var _left_nav_target: Control = null
var _ui_built: bool = false
var _syncing_ui: bool = false

var _character_buttons: Dictionary = {} # StringName -> Button
var _character_button_order: Array[Button] = []
var _status_label: Label
var _reset_character_button: Button

var _preview_stage: PanelContainer
var _preview_viewport_box: Control
var _preview_anchor: Node2D
var _preview_sprite: Sprite2D
var _preview_controller: CharacterPaletteController
var _preview_fx_label: Label
var _pose_buttons: Dictionary = {} # StringName -> Button
var _pose_button_order: Array[Button] = []
var _test_fx_button: Button
var _clear_fx_button: Button

var _preset_grid: GridContainer
var _preset_buttons: Array[Button] = []
var _zone_tabs_row: HBoxContainer
var _zone_buttons: Array[Button] = []
var _zone_button_map: Dictionary = {} # StringName -> Button

var _hue_slider: HSlider
var _hue_value_label: Label
var _sat_slider: HSlider
var _sat_value_label: Label
var _val_slider: HSlider
var _val_value_label: Label
var _dye_buttons: Array[Button] = []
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
	selected_zone_id = CharacterPaletteProfile.ZONE_HAIR
	_clear_preview_fx(false)
	refresh_all()


func select_pose(pose_id: StringName) -> void:
	if pose_id not in [POSE_IDLE, POSE_WALK, POSE_CAST]:
		pose_id = POSE_IDLE
	selected_pose = pose_id
	_sync_pose_buttons()
	_refresh_preview_sprite()


func select_zone(zone_id: StringName) -> void:
	selected_zone_id = zone_id
	_sync_zone_tabs()
	_sync_sliders_from_state()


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
	if sys == null or not sys.has_method("set_zone_target_color"):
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
	_rebuild_preset_cards()
	_rebuild_zone_tabs()
	_sync_sliders_from_state()
	_refresh_status_header()
	_refresh_preview_sprite()
	_sync_preview_palette()
	_syncing_ui = false
	_configure_focus_navigation()


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	add_theme_constant_override("separation", 6)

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
		btn.custom_minimum_size = Vector2(64, 26)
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
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.text = "Sunlit Classic"
	top_bar.add_child(_status_label)

	_reset_character_button = Button.new()
	_reset_character_button.name = "ResetCharacterButton"
	_reset_character_button.custom_minimum_size = Vector2(72, 26)
	_reset_character_button.add_theme_font_size_override("font_size", 10)
	_reset_character_button.text = "RESET ALL"
	_reset_character_button.tooltip_text = "Reset this character back to default colors"
	_reset_character_button.pressed.connect(reset_selected_character)
	top_bar.add_child(_reset_character_button)

	# 2. Split Body: Left Live Preview | Right Presets + Per-Zone HSV Controls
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
	left_col.add_theme_constant_override("separation", 5)
	body.add_child(left_col)

	_preview_stage = PanelContainer.new()
	_preview_stage.name = "PreviewStage"
	_preview_stage.custom_minimum_size = Vector2(182, 224)
	_preview_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var stage_style := StyleBoxFlat.new()
	stage_style.bg_color = STAGE_BG
	stage_style.border_color = STAGE_BORDER
	stage_style.set_border_width_all(2)
	stage_style.set_corner_radius_all(5)
	stage_style.set_content_margin_all(4.0)
	_preview_stage.add_theme_stylebox_override("panel", stage_style)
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
	floor_strip.offset_top = -30.0
	floor_strip.offset_bottom = -26.0
	_preview_viewport_box.add_child(floor_strip)

	_preview_fx_label = Label.new()
	_preview_fx_label.name = "PreviewFxLabel"
	_preview_fx_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_fx_label.anchor_left = 0.0
	_preview_fx_label.anchor_right = 1.0
	_preview_fx_label.anchor_top = 1.0
	_preview_fx_label.anchor_bottom = 1.0
	_preview_fx_label.offset_top = -22.0
	_preview_fx_label.offset_bottom = -2.0
	_preview_fx_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_fx_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_preview_fx_label.add_theme_font_size_override("font_size", 10)
	_preview_fx_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.88, 0.9))
	_preview_fx_label.text = "Live Shader Preview"
	_preview_viewport_box.add_child(_preview_fx_label)

	_preview_anchor = Node2D.new()
	_preview_anchor.name = "PreviewAnchor"
	_preview_anchor.position = Vector2(87.0, 108.0)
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
		pbtn.custom_minimum_size = Vector2(0, 24)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.toggle_mode = true
		pbtn.add_theme_font_size_override("font_size", 10)
		pbtn.text = String(pose_pair[1])
		pbtn.pressed.connect(select_pose.bind(pid))
		pose_row.add_child(pbtn)
		_pose_buttons[pid] = pbtn
		_pose_button_order.append(pbtn)

	# Test Spell FX & Clear FX row
	var fx_row := HBoxContainer.new()
	fx_row.name = "FxRow"
	fx_row.add_theme_constant_override("separation", 4)
	left_col.add_child(fx_row)

	_test_fx_button = Button.new()
	_test_fx_button.name = "TestSpellFxButton"
	_test_fx_button.custom_minimum_size = Vector2(0, 28)
	_test_fx_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_test_fx_button.add_theme_font_size_override("font_size", 10)
	_test_fx_button.text = "✦ TEST SPELL FX"
	_test_fx_button.tooltip_text = "Cycle Earth, Fire, Awakening, Phantom, and Hit Flash FX"
	_test_fx_button.pressed.connect(func() -> void: trigger_test_spell_fx())
	fx_row.add_child(_test_fx_button)

	_clear_fx_button = Button.new()
	_clear_fx_button.name = "ClearFxButton"
	_clear_fx_button.custom_minimum_size = Vector2(44, 28)
	_clear_fx_button.add_theme_font_size_override("font_size", 10)
	_clear_fx_button.text = "CLR"
	_clear_fx_button.tooltip_text = "Clear active preview FX"
	_clear_fx_button.pressed.connect(clear_preview_fx)
	fx_row.add_child(_clear_fx_button)

	# --- RIGHT COLUMN: Curated Presets + Per-Zone HSV Controls ---
	var right_col := VBoxContainer.new()
	right_col.name = "EditorColumn"
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	body.add_child(right_col)

	# Presets Box
	var presets_panel := PanelContainer.new()
	presets_panel.name = "PresetsPanel"
	right_col.add_child(presets_panel)

	var presets_margin := MarginContainer.new()
	presets_margin.add_theme_constant_override("margin_left", 7)
	presets_margin.add_theme_constant_override("margin_top", 5)
	presets_margin.add_theme_constant_override("margin_right", 7)
	presets_margin.add_theme_constant_override("margin_bottom", 6)
	presets_panel.add_child(presets_margin)

	var presets_box := VBoxContainer.new()
	presets_box.add_theme_constant_override("separation", 4)
	presets_margin.add_child(presets_box)

	var presets_header := Label.new()
	presets_header.theme_type_variation = &"SectionTitle"
	presets_header.add_theme_font_size_override("font_size", 12)
	presets_header.text = "CURATED PALETTES"
	presets_box.add_child(presets_header)

	_preset_grid = GridContainer.new()
	_preset_grid.name = "PresetGrid"
	_preset_grid.columns = 2
	_preset_grid.add_theme_constant_override("h_separation", 5)
	_preset_grid.add_theme_constant_override("v_separation", 4)
	presets_box.add_child(_preset_grid)

	# Zone Customizer Box
	var custom_panel := PanelContainer.new()
	custom_panel.name = "ZoneCustomizerPanel"
	custom_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(custom_panel)

	var custom_margin := MarginContainer.new()
	custom_margin.add_theme_constant_override("margin_left", 7)
	custom_margin.add_theme_constant_override("margin_top", 5)
	custom_margin.add_theme_constant_override("margin_right", 7)
	custom_margin.add_theme_constant_override("margin_bottom", 6)
	custom_panel.add_child(custom_margin)

	var custom_box := VBoxContainer.new()
	custom_box.add_theme_constant_override("separation", 5)
	custom_margin.add_child(custom_box)

	var zone_header_row := HBoxContainer.new()
	zone_header_row.add_theme_constant_override("separation", 6)
	custom_box.add_child(zone_header_row)

	var zone_title := Label.new()
	zone_title.theme_type_variation = &"SectionTitle"
	zone_title.add_theme_font_size_override("font_size", 12)
	zone_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zone_title.text = "ZONE TUNING (HSV & DYE)"
	zone_header_row.add_child(zone_title)

	_reset_zone_button = Button.new()
	_reset_zone_button.name = "ResetZoneButton"
	_reset_zone_button.custom_minimum_size = Vector2(74, 20)
	_reset_zone_button.add_theme_font_size_override("font_size", 9)
	_reset_zone_button.text = "RESET ZONE"
	_reset_zone_button.pressed.connect(reset_selected_zone)
	zone_header_row.add_child(_reset_zone_button)

	_zone_tabs_row = HBoxContainer.new()
	_zone_tabs_row.name = "ZoneTabsRow"
	_zone_tabs_row.add_theme_constant_override("separation", 4)
	custom_box.add_child(_zone_tabs_row)

	# Quick Dye Swatches Row
	var dye_row := HBoxContainer.new()
	dye_row.name = "QuickDyeRow"
	dye_row.add_theme_constant_override("separation", 4)
	custom_box.add_child(dye_row)

	var dye_lbl := Label.new()
	dye_lbl.theme_type_variation = &"MutedLabel"
	dye_lbl.add_theme_font_size_override("font_size", 10)
	dye_lbl.custom_minimum_size = Vector2(36, 0)
	dye_lbl.text = "DYE"
	dye_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dye_row.add_child(dye_lbl)

	for dye: Dictionary in QUICK_DYE_SWATCHES:
		var dbtn := Button.new()
		var dcol: Color = dye["color"] as Color
		var dname := String(dye["name"])
		dbtn.name = "Dye_%s" % dname.replace(" ", "_")
		dbtn.custom_minimum_size = Vector2(24, 18)
		dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dbtn.tooltip_text = "Apply %s dye to selected zone" % dname
		dbtn.text = ""
		var dstyle := StyleBoxFlat.new()
		dstyle.bg_color = dcol
		dstyle.border_color = INK_COLOR
		dstyle.set_border_width_all(1)
		dstyle.set_corner_radius_all(3)
		var dfocus := dstyle.duplicate() as StyleBoxFlat
		dfocus.border_color = CREAM_TEXT_COLOR
		dfocus.set_border_width_all(2)
		dbtn.add_theme_stylebox_override("normal", dstyle)
		dbtn.add_theme_stylebox_override("hover", dfocus)
		dbtn.add_theme_stylebox_override("pressed", dfocus)
		dbtn.add_theme_stylebox_override("focus", dfocus)
		dbtn.pressed.connect(_on_quick_dye_pressed.bind(dcol))
		dye_row.add_child(dbtn)
		_dye_buttons.append(dbtn)

	# Hue / Saturation / Brightness sliders
	var hue_pair := _create_slider_row("HUE", -180.0, 180.0, 2.0, "0°")
	custom_box.add_child(hue_pair["row"] as Control)
	_hue_slider = hue_pair["slider"] as HSlider
	_hue_slider.name = "HueSlider"
	_hue_value_label = hue_pair["value"] as Label
	_hue_slider.value_changed.connect(_on_hsv_slider_changed)

	var sat_pair := _create_slider_row("SAT", -100.0, 100.0, 2.0, "0%")
	custom_box.add_child(sat_pair["row"] as Control)
	_sat_slider = sat_pair["slider"] as HSlider
	_sat_slider.name = "SaturationSlider"
	_sat_value_label = sat_pair["value"] as Label
	_sat_slider.value_changed.connect(_on_hsv_slider_changed)

	var val_pair := _create_slider_row("LIT", -100.0, 100.0, 2.0, "0%")
	custom_box.add_child(val_pair["row"] as Control)
	_val_slider = val_pair["slider"] as HSlider
	_val_slider.name = "BrightnessSlider"
	_val_value_label = val_pair["value"] as Label
	_val_slider.value_changed.connect(_on_hsv_slider_changed)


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
	slider.custom_minimum_size = Vector2(120, 20)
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

	return {"row": row, "slider": slider, "value": val_lbl}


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
		btn.custom_minimum_size = Vector2(0, 26)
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
	var valid_selected := false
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
		var btn := Button.new()
		btn.name = "ZoneTab_%s" % String(zid)
		btn.custom_minimum_size = Vector2(0, 22)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.button_pressed = zid == selected_zone_id
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", 10)
		btn.text = zlabel.to_upper()
		btn.set_meta("zone_id", zid)
		btn.pressed.connect(select_zone.bind(zid))
		_zone_tabs_row.add_child(btn)
		_zone_buttons.append(btn)
		_zone_button_map[zid] = btn


func _sync_zone_tabs() -> void:
	for zid: StringName in _zone_button_map.keys():
		var btn := _zone_button_map[zid] as Button
		if btn != null:
			btn.button_pressed = zid == selected_zone_id


func _sync_sliders_from_state() -> void:
	var state := _get_active_state()
	var zones: Dictionary = state.get("zones", {})
	var raw_zone = zones.get(String(selected_zone_id), {})
	var norm := CharacterPaletteProfile.normalize_zone_state(raw_zone if raw_zone is Dictionary else {})
	var was_syncing := _syncing_ui
	_syncing_ui = true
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
		_val_value_label.text = "%+d%%" % val if val != 0 else "0%"


func _refresh_status_header() -> void:
	if _status_label == null:
		return
	var profile := _get_active_profile()
	var state := _get_active_state()
	var pid := StringName(String(state.get("preset_id", "default")))
	var preset := profile.get_preset_by_id(pid) if profile != null else {}
	if not preset.is_empty():
		_status_label.text = String(preset.get("name", "Default"))
	else:
		_status_label.text = "Custom"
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
	if sys == null or not sys.has_method("set_zone_hsv"):
		return
	var h := (_hue_slider.value / 360.0) if _hue_slider != null else 0.0
	var s := (_sat_slider.value / 100.0) if _sat_slider != null else 0.0
	var v := (_val_slider.value / 100.0) if _val_slider != null else 0.0
	sys.call("set_zone_hsv", selected_character_id, selected_zone_id, h, s, v, true)
	_syncing_ui = true
	_rebuild_preset_cards()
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
	var first_preset: Control = _preset_buttons[0] if not _preset_buttons.is_empty() else null
	var first_zone: Control = _zone_buttons[0] if not _zone_buttons.is_empty() else _hue_slider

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

	# Left column: Pose buttons -> Test FX / Clear FX
	for i in range(_pose_button_order.size()):
		var pbtn := _pose_button_order[i]
		var left_t: Control = (_left_nav_target if _left_nav_target != null else pbtn) if i == 0 else _pose_button_order[i - 1]
		var right_t: Control = (first_preset if first_preset != null else first_zone) if i == _pose_button_order.size() - 1 else _pose_button_order[i + 1]
		pbtn.focus_neighbor_left = pbtn.get_path_to(left_t)
		if right_t != null:
			pbtn.focus_neighbor_right = pbtn.get_path_to(right_t)
		pbtn.focus_neighbor_top = pbtn.get_path_to(_character_button_order[0])
		if _test_fx_button != null:
			pbtn.focus_neighbor_bottom = pbtn.get_path_to(_test_fx_button)

	if _test_fx_button != null and _clear_fx_button != null:
		_test_fx_button.focus_neighbor_left = _test_fx_button.get_path_to(_left_nav_target if _left_nav_target != null else _test_fx_button)
		_test_fx_button.focus_neighbor_right = _test_fx_button.get_path_to(_clear_fx_button)
		_test_fx_button.focus_neighbor_top = _test_fx_button.get_path_to(first_pose)
		_test_fx_button.focus_neighbor_bottom = _test_fx_button.get_path_to(_test_fx_button)

		_clear_fx_button.focus_neighbor_left = _clear_fx_button.get_path_to(_test_fx_button)
		_clear_fx_button.focus_neighbor_right = _clear_fx_button.get_path_to(_val_slider if _val_slider != null else _clear_fx_button)
		_clear_fx_button.focus_neighbor_top = _clear_fx_button.get_path_to(_pose_button_order[_pose_button_order.size() - 1])
		_clear_fx_button.focus_neighbor_bottom = _clear_fx_button.get_path_to(_clear_fx_button)

	# Preset grid (2 columns)
	for i in range(_preset_buttons.size()):
		var btn := _preset_buttons[i]
		var col := i % 2
		var row := i / 2
		var left_t: Control = (_pose_button_order[_pose_button_order.size() - 1] if not _pose_button_order.is_empty() else _character_button_order[0]) if col == 0 else _preset_buttons[i - 1]
		var right_t: Control = _preset_buttons[i + 1] if (col == 0 and i + 1 < _preset_buttons.size()) else btn
		var top_t: Control = _character_button_order[mini(2, _character_button_order.size() - 1)] if row == 0 else _preset_buttons[i - 2]
		var bottom_t: Control = _preset_buttons[i + 2] if (i + 2 < _preset_buttons.size()) else (first_zone if first_zone != null else btn)
		btn.focus_neighbor_left = btn.get_path_to(left_t)
		btn.focus_neighbor_right = btn.get_path_to(right_t)
		btn.focus_neighbor_top = btn.get_path_to(top_t)
		btn.focus_neighbor_bottom = btn.get_path_to(bottom_t)

	# Zone tabs row
	var last_preset: Control = _preset_buttons[_preset_buttons.size() - 1] if not _preset_buttons.is_empty() else _character_button_order[0]
	var first_dye: Control = _dye_buttons[0] if not _dye_buttons.is_empty() else _hue_slider
	for i in range(_zone_buttons.size()):
		var zbtn := _zone_buttons[i]
		var left_t: Control = (_clear_fx_button if _clear_fx_button != null else zbtn) if i == 0 else _zone_buttons[i - 1]
		var right_t: Control = (_reset_zone_button if _reset_zone_button != null else zbtn) if i == _zone_buttons.size() - 1 else _zone_buttons[i + 1]
		zbtn.focus_neighbor_left = zbtn.get_path_to(left_t)
		zbtn.focus_neighbor_right = zbtn.get_path_to(right_t)
		zbtn.focus_neighbor_top = zbtn.get_path_to(last_preset)
		if first_dye != null:
			zbtn.focus_neighbor_bottom = zbtn.get_path_to(first_dye)

	if _reset_zone_button != null:
		_reset_zone_button.focus_neighbor_left = _reset_zone_button.get_path_to(_zone_buttons[_zone_buttons.size() - 1] if not _zone_buttons.is_empty() else last_preset)
		_reset_zone_button.focus_neighbor_right = _reset_zone_button.get_path_to(_reset_zone_button)
		_reset_zone_button.focus_neighbor_top = _reset_zone_button.get_path_to(last_preset)
		if first_dye != null:
			_reset_zone_button.focus_neighbor_bottom = _reset_zone_button.get_path_to(first_dye)

	# Quick dye row
	for i in range(_dye_buttons.size()):
		var dbtn := _dye_buttons[i]
		var left_t: Control = (_clear_fx_button if _clear_fx_button != null else dbtn) if i == 0 else _dye_buttons[i - 1]
		var right_t: Control = dbtn if i == _dye_buttons.size() - 1 else _dye_buttons[i + 1]
		dbtn.focus_neighbor_left = dbtn.get_path_to(left_t)
		dbtn.focus_neighbor_right = dbtn.get_path_to(right_t)
		dbtn.focus_neighbor_top = dbtn.get_path_to(first_zone if first_zone != null else last_preset)
		if _hue_slider != null:
			dbtn.focus_neighbor_bottom = dbtn.get_path_to(_hue_slider)

	# Sliders: keep Left/Right owned by the slider itself, Up/Down step cleanly!
	if _hue_slider != null and _sat_slider != null and _val_slider != null:
		_hue_slider.focus_neighbor_top = _hue_slider.get_path_to(first_dye if first_dye != null else first_zone)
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
