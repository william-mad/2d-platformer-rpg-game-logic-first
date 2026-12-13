class_name ModalDialogueUI
extends CanvasLayer

signal choice_requested(session_id: StringName, choice_id: StringName)
signal advance_requested(session_id: StringName)
signal cancel_requested(session_id: StringName)

@export_range(1.0, 120.0, 1.0, "suffix: chars/s") var characters_per_second: float = 36.0
@export_range(1.0, 120.0, 1.0, "suffix: chars/s") var thought_characters_per_second: float = 20.0
@export_range(1.0, 10.0, 0.25, "suffix:x") var held_advance_speed_multiplier: float = 8.0
@export var advance_action: StringName = &"attack"
@export_range(0.1, 0.5, 0.01, "suffix:s") var advance_tap_seconds := 0.25
@export_category("Square Speaker Portraits")
@export var portrait_catalog: DialogueBoxPortraitCatalog

@onready var panel: PanelContainer = %Panel
@onready var speaker_label: Label = %SpeakerName
@onready var dialogue_label: Label = %DialogueText
@onready var choice_container: VBoxContainer = %Choices
@onready var portrait_presenter: IntroMemoryPortraitPresenter = %AutonomousPortraitPresentation
@onready var portrait_texture: TextureRect = %MemoryDialoguePortrait
@onready var relationship_change_cue: Control = %RelationshipChangeCue
@onready var speech_row: HBoxContainer = %SpeechRow
# Optional module: removing the scene instance leaves the dialogue usable.
@onready var box_portrait: DialogueBoxPortraitView = get_node_or_null("%SpeakerPortrait")

var active_session_id: StringName = &""
var input_enabled: bool = false
var _revealed_characters: float = 0.0
var _active_presentation_style: int = DialogueNode.PresentationStyle.SPEECH
var _text_character_count: int = 0
var _portrait_revealed_session_id: StringName = &""
var _advance_press_started := -1
var _advance_tap_eligible := false


func _ready() -> void:
	hide_and_clear()


func _process(delta: float) -> void:
	if (
		active_session_id == &""
		or not visible
		or dialogue_label == null
		or _is_text_fully_revealed()
	):
		return
	var speed := (
		thought_characters_per_second
		if _active_presentation_style != DialogueNode.PresentationStyle.SPEECH
		else characters_per_second
	)
	if Input.is_action_pressed(advance_action):
		_advance_tap_eligible = false
		speed *= held_advance_speed_multiplier
	_revealed_characters = minf(
		float(_text_character_count),
		_revealed_characters + speed * delta
	)
	dialogue_label.visible_characters = mini(
		_text_character_count,
		int(floor(_revealed_characters))
	)
	_reveal_choices_if_text_finished()


func display_node(
	session_id: StringName,
	speaker_name: String,
	dialogue_node: DialogueNode,
	portrait_character_id: StringName = &""
) -> bool:
	if session_id == &"" or dialogue_node == null:
		return false

	_clear_choices()
	_advance_tap_eligible = false
	_advance_press_started = -1
	var sfw_enabled := _is_sfw_mode()
	var effective_speaker_text := dialogue_node.get_effective_speaker_text(sfw_enabled)
	active_session_id = session_id
	_apply_presentation_style(dialogue_node, speaker_name)
	dialogue_label.text = effective_speaker_text
	_text_character_count = effective_speaker_text.length()
	_revealed_characters = 0.0
	dialogue_label.visible_characters = 0
	input_enabled = true
	visible = true
	panel.visible = true
	choice_container.visible = false
	_update_box_portrait(dialogue_node, portrait_character_id)

	var visible_choices := _filter_choices_for_content_mode(dialogue_node.choices, sfw_enabled)
	for choice in visible_choices:
		if choice == null:
			continue
		var button := Button.new()
		button.name = "Choice_%s" % String(choice.choice_id)
		button.set_meta(&"choice_id", choice.choice_id)
		button.text = choice.get_effective_text(sfw_enabled)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.disabled = true
		button.pressed.connect(
			_on_choice_button_pressed.bind(session_id, choice.choice_id)
		)
		choice_container.add_child(button)

	_reveal_choices_if_text_finished()
	_sync_layout_to_viewport()
	return true


func _update_box_portrait(dialogue_node: DialogueNode, character_id: StringName) -> void:
	if not is_instance_valid(box_portrait):
		return
	box_portrait.clear()
	if (
		portrait_catalog == null
		or dialogue_node.portrait_side == DialogueNode.BoxPortraitSide.HIDDEN
		or dialogue_node.presentation_style != DialogueNode.PresentationStyle.SPEECH
	):
		return
	if dialogue_node.portrait_character_id != &"":
		character_id = dialogue_node.portrait_character_id
	elif character_id == &"":
		character_id = dialogue_node.speaker_id
	var portrait := portrait_catalog.get_portrait(character_id)
	if portrait == null:
		return
	var side: int = portrait.side
	if dialogue_node.portrait_side == DialogueNode.BoxPortraitSide.LEFT:
		side = DialogueBoxPortrait.PortraitSide.LEFT
	elif dialogue_node.portrait_side == DialogueNode.BoxPortraitSide.RIGHT:
		side = DialogueBoxPortrait.PortraitSide.RIGHT
	speech_row.move_child(
		box_portrait, 0 if side == DialogueBoxPortrait.PortraitSide.LEFT else speech_row.get_child_count() - 1
	)
	box_portrait.show_portrait(portrait, dialogue_node.portrait_expression)


func disable_input() -> void:
	input_enabled = false
	_advance_tap_eligible = false
	_advance_press_started = -1
	for child in choice_container.get_children():
		var button := child as Button
		if button != null:
			button.disabled = true


func enable_input(session_id: StringName) -> bool:
	if session_id == &"" or session_id != active_session_id:
		return false
	input_enabled = true
	_reveal_choices_if_text_finished()
	return true


func set_session_visible(session_id: StringName, should_show: bool) -> bool:
	if session_id == &"" or session_id != active_session_id:
		return false
	visible = should_show
	if panel != null:
		panel.visible = should_show
	return true


func configure_portrait_presentation(
	dialogue_id: StringName,
	presentation: Dictionary
) -> void:
	if portrait_presenter == null or portrait_texture == null:
		return
	_portrait_revealed_session_id = &""
	var texture := presentation.get("portrait", null) as Texture2D
	if dialogue_id == &"" or texture == null:
		portrait_presenter.dialogue_id = &""
		portrait_presenter.configure_portrait_animation(null)
		portrait_presenter.visible = false
		portrait_texture.texture = null
		return

	portrait_presenter.dialogue_id = dialogue_id
	portrait_presenter.portrait_speaker_id = StringName(
		presentation.get("speaker_id", &"npc")
	)
	portrait_presenter.player_speaker_id = StringName(
		presentation.get("player_speaker_id", &"player")
	)
	portrait_presenter.configure_portrait_animation(
		presentation.get("portrait_animation", null) as DialoguePortraitAnimationProfile
	)
	portrait_texture.texture = texture


func reveal_portrait_presentation(session_id: StringName) -> bool:
	if portrait_presenter == null or portrait_texture == null:
		return false
	if portrait_texture.texture == null:
		return false
	if _portrait_revealed_session_id == session_id:
		return true
	var revealed := portrait_presenter.reveal_session(session_id)
	if revealed:
		_portrait_revealed_session_id = session_id
	return revealed


func hide_and_clear() -> void:
	disable_input()
	if is_instance_valid(box_portrait):
		box_portrait.clear()
	active_session_id = &""
	visible = (
		relationship_change_cue != null
		and bool(relationship_change_cue.call("is_showing"))
	)
	if panel != null:
		panel.visible = false
	_clear_presentation_style()
	if speaker_label != null:
		speaker_label.text = ""
	if dialogue_label != null:
		dialogue_label.text = ""
		dialogue_label.visible_characters = -1
	if choice_container != null:
		choice_container.visible = false
	_revealed_characters = 0.0
	_text_character_count = 0
	_clear_choices()
	_sync_layout_to_viewport()


func _input(event: InputEvent) -> void:
	if not visible or active_session_id == &"" or not event.is_action(advance_action):
		return
	# Z is also ui_accept. Consume it BEFORE focused choice Buttons see it, so
	# keyboard repeats cannot choose answers while the player is holding to read.
	get_viewport().set_input_as_handled()
	if not input_enabled:
		return
	if event is InputEventKey and event.echo:
		return
	if event.is_action_pressed(advance_action):
		_advance_press_started = Time.get_ticks_msec()
		_advance_tap_eligible = _is_text_fully_revealed()
	elif event.is_action_released(advance_action):
		var is_tap := _advance_press_started >= 0 and Time.get_ticks_msec() - _advance_press_started <= advance_tap_seconds * 1000.0
		var should_advance := is_tap and _advance_tap_eligible
		_advance_press_started = -1
		_advance_tap_eligible = false
		if should_advance:
			_request_advance()


func _request_advance() -> void:
	if not input_enabled or not _is_text_fully_revealed():
		return
	var session_id := active_session_id
	var focused_button := get_viewport().gui_get_focus_owner() as Button
	if focused_button != null and focused_button.get_parent() == choice_container:
		_on_choice_button_pressed(session_id, StringName(focused_button.get_meta(&"choice_id", &"")))
		return
	var first_button := _get_first_choice_button()
	if first_button != null:
		_on_choice_button_pressed(session_id, StringName(first_button.get_meta(&"choice_id", &"")))
		return
	disable_input()
	advance_requested.emit(session_id)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not input_enabled or active_session_id == &"":
		return
	# Escape belongs to PauseSystem in this project. A separate ui_cancel binding may
	# still cancel dialogue without competing with the pause action.
	if event.is_action_pressed(&"pause"):
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	if not event.is_action_pressed(&"ui_cancel"):
		return
	var session_id := active_session_id
	disable_input()
	get_viewport().set_input_as_handled()
	cancel_requested.emit(session_id)


func _on_choice_button_pressed(session_id: StringName, choice_id: StringName) -> void:
	if (
		not input_enabled
		or not _is_text_fully_revealed()
		or session_id == &""
		or session_id != active_session_id
	):
		return
	disable_input()
	choice_requested.emit(session_id, choice_id)


func _focus_first_choice(session_id: StringName, button_ref: WeakRef) -> void:
	if not input_enabled or session_id != active_session_id or button_ref == null:
		return
	var button := button_ref.get_ref() as Button
	if button == null or not is_instance_valid(button) or not button.is_inside_tree():
		return
	button.grab_focus()


func _clear_choices() -> void:
	if choice_container == null:
		return
	choice_container.visible = false
	for child in choice_container.get_children():
		choice_container.remove_child(child)
		child.queue_free()


func _is_text_fully_revealed() -> bool:
	return dialogue_label == null or dialogue_label.visible_characters >= _text_character_count


func _get_first_choice_button() -> Button:
	if choice_container == null:
		return null
	for child in choice_container.get_children():
		var button := child as Button
		if button != null:
			return button
	return null


func _reveal_choices_if_text_finished() -> void:
	if choice_container == null or not _is_text_fully_revealed():
		return
	var enabled_buttons: Array[Button] = []
	for child in choice_container.get_children():
		var button := child as Button
		if button == null:
			continue
		button.disabled = not input_enabled
		if not button.disabled:
			enabled_buttons.append(button)
	for index in enabled_buttons.size():
		var button := enabled_buttons[index]
		var previous := enabled_buttons[wrapi(index - 1, 0, enabled_buttons.size())]
		var next := enabled_buttons[wrapi(index + 1, 0, enabled_buttons.size())]
		button.focus_neighbor_top = button.get_path_to(previous)
		button.focus_neighbor_bottom = button.get_path_to(next)
		button.focus_neighbor_left = button.get_path_to(button)
		button.focus_neighbor_right = button.get_path_to(button)
	var first_button: Button = enabled_buttons[0] if not enabled_buttons.is_empty() else _get_first_choice_button()
	if first_button != null and speech_row != null and speech_row.size.x > 0.0:
		choice_container.size.x = speech_row.size.x
		for child in choice_container.get_children():
			var button := child as Button
			if button != null:
				button.size.x = speech_row.size.x
		choice_container.get_combined_minimum_size()
	choice_container.visible = first_button != null
	_sync_layout_to_viewport()
	if first_button != null and input_enabled:
		call_deferred(
			"_focus_first_choice", active_session_id, weakref(first_button)
		)


func _is_sfw_mode() -> bool:
	var content_mode := get_node_or_null("/root/ContentMode")
	if content_mode != null and content_mode.has_method("is_sfw"):
		return bool(content_mode.call("is_sfw"))
	return false


func _filter_choices_for_content_mode(
	choices: Array[DialogueChoice], sfw_enabled: bool
) -> Array[DialogueChoice]:
	if not sfw_enabled:
		return choices
	var filtered: Array[DialogueChoice] = []
	for choice in choices:
		if choice != null and not choice.nsfw_only:
			filtered.append(choice)
	return filtered if not filtered.is_empty() else choices

var _thought_panel_style: StyleBoxFlat
var _red_thought_panel_style: StyleBoxFlat
var _thought_italic_font: FontVariation
var _red_thought_italic_font: FontVariation


func _get_dialogue_layout() -> MarginContainer:
	return get_node_or_null("DialogueLayout") as MarginContainer


func _get_bottom_alignment() -> VBoxContainer:
	return get_node_or_null("DialogueLayout/BottomAlignment") as VBoxContainer


func _sync_layout_to_viewport() -> void:
	if not is_node_ready():
		return
	var layout := _get_dialogue_layout()
	if layout == null:
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var viewport_size := viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.size = viewport_size
	if panel != null:
		panel.reset_size()


func _apply_presentation_style(
	dialogue_node: DialogueNode,
	speaker_name: String
) -> void:
	_clear_presentation_style()
	if dialogue_node == null:
		speaker_label.text = speaker_name
		return
	var style: int = dialogue_node.presentation_style
	_active_presentation_style = style
	if style == DialogueNode.PresentationStyle.SPEECH:
		speaker_label.text = speaker_name
		return

	var is_red := style == DialogueNode.PresentationStyle.RED_THOUGHT
	var layout := _get_dialogue_layout()
	if layout != null:
		layout.add_theme_constant_override("margin_top", 84)
	var alignment_box := _get_bottom_alignment()
	if alignment_box != null:
		alignment_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	if panel != null:
		var viewport_width := get_viewport().get_visible_rect().size.x
		var banner_width := clampf(viewport_width - 48.0, 240.0, 520.0)
		panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		panel.custom_minimum_size.x = banner_width
		panel.add_theme_stylebox_override(
			"panel",
			_get_red_thought_panel_style() if is_red else _get_thought_panel_style()
		)
	if speaker_label != null:
		speaker_label.text = ""
		speaker_label.visible = false
	if dialogue_label != null:
		dialogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if is_red:
			dialogue_label.add_theme_color_override("font_color", Color(1.0, 0.30, 0.35, 1.0))
			dialogue_label.add_theme_color_override("font_outline_color", Color(0.24, 0.02, 0.05, 0.95))
			dialogue_label.add_theme_color_override("font_shadow_color", Color(0.55, 0.04, 0.10, 0.65))
			dialogue_label.add_theme_constant_override("outline_size", 2)
		else:
			dialogue_label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.77, 1.0))
		var italic_font := _get_thought_italic_font(is_red)
		if italic_font != null:
			dialogue_label.add_theme_font_override("font", italic_font)


func _clear_presentation_style() -> void:
	_active_presentation_style = DialogueNode.PresentationStyle.SPEECH
	var layout := _get_dialogue_layout()
	if layout != null:
		layout.remove_theme_constant_override("margin_top")
	var alignment_box := _get_bottom_alignment()
	if alignment_box != null:
		alignment_box.alignment = BoxContainer.ALIGNMENT_END
	if panel != null:
		panel.size_flags_horizontal = Control.SIZE_FILL
		panel.custom_minimum_size.x = 0.0
		panel.remove_theme_stylebox_override("panel")
	if speaker_label != null:
		speaker_label.visible = true
		speaker_label.remove_theme_color_override("font_color")
		speaker_label.remove_theme_color_override("font_shadow_color")
	if dialogue_label != null:
		dialogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		dialogue_label.remove_theme_color_override("font_color")
		dialogue_label.remove_theme_color_override("font_outline_color")
		dialogue_label.remove_theme_color_override("font_shadow_color")
		dialogue_label.remove_theme_constant_override("outline_size")
		dialogue_label.remove_theme_font_override("font")


func _get_thought_panel_style() -> StyleBoxFlat:
	if _thought_panel_style == null:
		_thought_panel_style = StyleBoxFlat.new()
		_thought_panel_style.bg_color = Color(0.12, 0.10, 0.075, 0.88)
		_thought_panel_style.border_color = Color(0.65, 0.51, 0.30, 0.65)
		_thought_panel_style.set_border_width_all(1)
		_thought_panel_style.set_corner_radius_all(8)
		_thought_panel_style.shadow_color = Color(0.04, 0.03, 0.02, 0.45)
		_thought_panel_style.shadow_size = 6
	return _thought_panel_style


func _get_red_thought_panel_style() -> StyleBoxFlat:
	if _red_thought_panel_style == null:
		_red_thought_panel_style = StyleBoxFlat.new()
		_red_thought_panel_style.bg_color = Color(0.13, 0.03, 0.05, 0.94)
		_red_thought_panel_style.border_color = Color(0.82, 0.16, 0.22, 0.95)
		_red_thought_panel_style.set_border_width_all(2)
		_red_thought_panel_style.set_corner_radius_all(8)
		_red_thought_panel_style.shadow_color = Color(0.55, 0.04, 0.10, 0.68)
		_red_thought_panel_style.shadow_size = 10
	return _red_thought_panel_style


func _get_thought_italic_font(is_red: bool) -> FontVariation:
	var cached := _red_thought_italic_font if is_red else _thought_italic_font
	if cached != null:
		return cached
	if dialogue_label == null:
		return null
	var base_font := dialogue_label.get_theme_font("font")
	if base_font == null:
		return null
	var variation := FontVariation.new()
	variation.base_font = base_font
	variation.variation_transform = Transform2D(
		Vector2(1.0, 0.0),
		Vector2(-0.20 if is_red else -0.15, 1.0),
		Vector2.ZERO
	)
	if is_red:
		_red_thought_italic_font = variation
	else:
		_thought_italic_font = variation
	return variation
