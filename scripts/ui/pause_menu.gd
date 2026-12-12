class_name PauseMenu extends CanvasLayer

signal resume_requested
signal inventory_requested
signal load_slot_requested(slot: String)
signal return_to_title_requested

const ViewModel = preload("res://scripts/ui/character_social_view_model.gd")
const MapViewModel = preload("res://scripts/ui/village_map_view_model.gd")
const MobileUi = preload("res://scripts/ui/mobile_ui.gd")
const METRIC_BAR_SCENE: PackedScene = preload(
	"res://ui/pause/character_metric_bar.tscn"
)

const PAGE_LANDING := &"landing"
const PAGE_CHARACTERS := &"characters"
const PAGE_MAP := &"map"
const PAGE_SAVE := &"save"
const PAGE_LOAD := &"load"
const PAGE_OPTIONS := &"options"

const FOCUS_COLOR := Color(0.721569, 0.368627, 0.262745, 1.0)
const OPTION_LABEL_COLOR := Color(0.14902, 0.192157, 0.180392, 1.0)
const FOCUS_ACCENT_COLOR := Color(1.0, 0.905882, 0.639216, 1.0)
const POSITIVE_METRIC_COLOR := Color(0.54, 0.87, 0.68, 1.0)
const NEGATIVE_METRIC_COLOR := Color(0.9, 0.36, 0.3, 1.0)
const CONDITION_METRIC_COLOR := Color(0.78, 0.68, 0.42, 1.0)
const NEED_METRIC_COLOR := Color(0.93, 0.66, 0.24, 1.0)
const MOOD_METRIC_COLOR := Color(0.42, 0.67, 0.94, 1.0)

@onready var resume_button: Button = %ResumeButton
@onready var inventory_button: Button = %InventoryButton
@onready var back_button: Button = %BackButton
@onready var characters_button: Button = %CharactersButton
@onready var map_button: Button = %MapButton
@onready var save_button: Button = %SaveButton
@onready var load_button: Button = %LoadButton
@onready var options_button: Button = %OptionsButton
@onready var title_button: Button = %TitleButton
@onready var page_title: Label = %PageTitle

@onready var landing_view: Control = %LandingView
@onready var characters_view: Control = %CharactersView
@onready var map_view: Control = %MapView
@onready var save_view: Control = %SaveView
@onready var load_view: Control = %LoadView
@onready var options_view: Control = %OptionsView

@onready var owner_list: VBoxContainer = %OwnerList
@onready var no_known_characters: Label = %NoKnownCharacters
@onready var owner_name: Label = %OwnerName
@onready var owner_subtitle: Label = %OwnerSubtitle
@onready var owner_runtime: Label = %OwnerRuntime
@onready var owner_description: Label = %OwnerDescription
@onready var portrait: TextureRect = %Portrait
@onready var portrait_placeholder: Label = %PortraitPlaceholder
@onready var previous_subject_button: Button = %PreviousSubjectButton
@onready var next_subject_button: Button = %NextSubjectButton
@onready var subject_page_label: Label = %SubjectPageLabel
@onready var direction_label: Label = %DirectionLabel
@onready var opinion_status: Label = %OpinionStatus
@onready var opinion_metrics: VBoxContainer = %OpinionMetrics
@onready var recent_changes_toggle: Button = %RecentChangesToggle
@onready var recent_changes_panel: VBoxContainer = %RecentChangesPanel
@onready var recent_changes_list: VBoxContainer = %RecentChangesList
@onready var characteristic_metrics: VBoxContainer = %CharacteristicMetrics

@onready var map_clock_label: Label = %MapClockLabel
@onready var map_zoom_out_button: Button = %MapZoomOutButton
@onready var map_zoom_reset_button: Button = %MapZoomResetButton
@onready var map_zoom_in_button: Button = %MapZoomInButton
@onready var map_canvas: VillageMapCanvas = %MapCanvas
@onready var map_detail_title: Label = %MapDetailTitle
@onready var map_detail_status: Label = %MapDetailStatus
@onready var map_detail_subtext: Label = %MapDetailSubtext
@onready var map_open_profile_button: Button = %MapOpenProfileButton

@onready var save_slots: VBoxContainer = %SaveSlots
@onready var save_status: Label = %SaveStatus
@onready var load_slots: VBoxContainer = %LoadSlots
@onready var load_status: Label = %LoadStatus

@onready var volume_label: Label = %VolumeLabel
@onready var master_volume_slider: HSlider = %MasterVolumeSlider
@onready var master_volume_value: Label = %MasterVolumeValue
@onready var fullscreen_toggle: CheckButton = %FullscreenToggle
@onready var sfw_mode_toggle: CheckButton = get_node_or_null("%SfwModeToggle") as CheckButton
@onready var clean_mode_toggle: CheckButton = get_node_or_null("%CleanModeToggle") as CheckButton
@onready var title_confirmation: Control = %TitleConfirmation
@onready var cancel_title_button: Button = %CancelTitleButton
@onready var confirm_title_button: Button = %ConfirmTitleButton

var current_page: StringName = PAGE_LANDING
var social_view_model := ViewModel.new()
var map_view_model := MapViewModel.new()
var selected_owner_id := ""
var subject_ids: Array[String] = []
var subject_index: int = 0
var selected_map_node_id := ""
var selected_map_actor_id := ""
var owner_buttons: Array[Button] = []
var save_slot_buttons: Array[Button] = []
var load_slot_buttons: Array[Button] = []
var _owner_button_group := ButtonGroup.new()
var _save_system: Object
var _game_settings: Object
var _syncing_options := false
var _services_overridden := false
var _profile_text_scroll: ScrollContainer
var _mobile_ui_enabled := false
var _mobile_layout_queued := false
var _compact_layout := false
var _character_detail_open := false
var _mobile_page_scrolls: Dictionary = {}
var _mobile_nav_scroll: ScrollContainer
var _mobile_profile_scroll: ScrollContainer
var _touch_light_toggle: CheckButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_bind_default_services()
	_connect_controls()
	_configure_profile_panel()
	if OS.has_feature("mobile"):
		_apply_mobile_navigation()
	_configure_static_focus_navigation()
	_configure_focus_cues()
	_show_page(PAGE_LANDING, false)


func _configure_profile_panel() -> void:
	if portrait == null:
		return
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var frame := portrait.get_parent() as PanelContainer
	if frame != null:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.862745, 0.796078, 0.619608, 0.78)
		style.border_color = Color(0.501961, 0.4, 0.278431, 0.9)
		style.set_border_width_all(1)
		style.set_corner_radius_all(0)
		style.set_content_margin_all(1.0)
		frame.add_theme_stylebox_override(&"panel", style)

	var profile_column := frame.get_parent() as VBoxContainer if frame != null else null
	if profile_column == null or _profile_text_scroll != null:
		return
	profile_column.add_theme_constant_override(&"separation", 4)
	var profile_margin := profile_column.get_parent() as MarginContainer
	if profile_margin != null:
		profile_margin.add_theme_constant_override(&"margin_top", 6)
		profile_margin.add_theme_constant_override(&"margin_bottom", 6)

	var scroll := ScrollContainer.new()
	scroll.name = "ProfileTextScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO

	var text_column := VBoxContainer.new()
	text_column.name = "ProfileTextColumn"
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override(&"separation", 3)
	scroll.add_child(text_column)
	profile_column.add_child(scroll)

	for label: Label in [owner_subtitle, owner_runtime, owner_description]:
		if label == null:
			continue
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.reparent(text_column, false)

	_profile_text_scroll = scroll


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	var wants_to_cancel := event.is_action_pressed(&"ui_cancel")
	if InputMap.has_action(&"pause"):
		wants_to_cancel = wants_to_cancel or event.is_action_pressed(&"pause")
	if wants_to_cancel:
		go_back()
		get_viewport().set_input_as_handled()
		return
	if title_confirmation.visible:
		return
	if InputMap.has_action(&"map") and event.is_action_pressed(&"map"):
		if current_page == PAGE_MAP:
			resume_requested.emit()
		else:
			show_map_page()
		get_viewport().set_input_as_handled()
		return
	if current_page == PAGE_MAP:
		var is_zoom_in_key := (
			(InputMap.has_action(&"charm") and event.is_action_pressed(&"charm"))
			or (
				key_event != null
				and key_event.pressed
				and (
					key_event.keycode in [KEY_C, KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]
					or key_event.physical_keycode in [KEY_C, KEY_EQUAL, KEY_KP_ADD]
				)
			)
		)
		if is_zoom_in_key:
			zoom_map_in()
			get_viewport().set_input_as_handled()
			return
		var is_zoom_out_key := (
			(InputMap.has_action(&"attach_rope") and event.is_action_pressed(&"attach_rope"))
			or (
				key_event != null
				and key_event.pressed
				and (
					key_event.keycode in [KEY_X, KEY_MINUS, KEY_KP_SUBTRACT]
					or key_event.physical_keycode in [KEY_X, KEY_MINUS, KEY_KP_SUBTRACT]
				)
			)
		)
		if is_zoom_out_key:
			zoom_map_out()
			get_viewport().set_input_as_handled()
			return
		if key_event != null and key_event.pressed and (
			key_event.keycode in [KEY_0, KEY_KP_0]
			or key_event.physical_keycode in [KEY_0, KEY_KP_0]
		):
			reset_map_zoom()
			get_viewport().set_input_as_handled()
			return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is Button and owner_buttons.has(focused):
		if _move_owner_focus(focused as Button, event):
			get_viewport().set_input_as_handled()
		return
	if current_page == PAGE_MAP and map_canvas != null and (focused == null or map_canvas.has_control(focused)):
		if _move_map_focus(focused, event):
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"ui_right") and _is_navigation_control(focused):
		if _focus_page_content():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_left") and _should_return_to_navigation(focused):
		_defer_focus(back_button if _mobile_ui_enabled and _compact_layout else _get_page_navigation_button())
		get_viewport().set_input_as_handled()


func _move_map_focus(focused: Control, event: InputEvent) -> bool:
	if map_canvas == null:
		return false
	var dir := Vector2.ZERO
	if event.is_action_pressed(&"ui_left"):
		dir = Vector2.LEFT
	elif event.is_action_pressed(&"ui_right"):
		dir = Vector2.RIGHT
	elif event.is_action_pressed(&"ui_up"):
		dir = Vector2.UP
	elif event.is_action_pressed(&"ui_down"):
		dir = Vector2.DOWN
	else:
		return false

	if focused == null or not map_canvas.has_control(focused):
		var first := map_canvas.get_first_focusable_button()
		if first != null:
			first.grab_focus()
			return true
		return false

	if (
		dir == Vector2.DOWN
		and focused.has_meta("actor_id")
		and String(focused.get_meta("actor_id", "")) == selected_map_actor_id
		and map_open_profile_button != null
		and map_open_profile_button.visible
		and not map_open_profile_button.disabled
	):
		var next_down := map_canvas.find_next_focus_control(focused, dir)
		if next_down == null or not next_down.has_meta("actor_id"):
			map_open_profile_button.grab_focus()
			return true

	var next_control := map_canvas.find_next_focus_control(focused, dir)
	if next_control != null:
		next_control.grab_focus()
		return true
	if dir == Vector2.LEFT and map_button != null:
		map_button.grab_focus()
		return true
	if dir == Vector2.UP:
		var zoom_target := _get_preferred_map_zoom_button()
		if zoom_target != null:
			zoom_target.grab_focus()
			return true
	if dir == Vector2.DOWN:
		if (
			map_open_profile_button != null
			and map_open_profile_button.visible
			and not map_open_profile_button.disabled
		):
			map_open_profile_button.grab_focus()
			return true
	return true


func _move_owner_focus(button: Button, event: InputEvent) -> bool:
	var index := owner_buttons.find(button)
	if index < 0:
		return false
	if event.is_action_pressed(&"ui_up"):
		_defer_focus(owner_buttons[wrapi(index - 1, 0, owner_buttons.size())])
		return true
	if event.is_action_pressed(&"ui_down"):
		_defer_focus(owner_buttons[wrapi(index + 1, 0, owner_buttons.size())])
		return true
	if event.is_action_pressed(&"ui_left"):
		_defer_focus(back_button if _mobile_ui_enabled and _compact_layout else characters_button)
		return true
	if event.is_action_pressed(&"ui_right"):
		if _mobile_ui_enabled and _compact_layout:
			select_owner(String(button.get_meta("actor_id")))
			return true
		var right_target := _get_character_detail_right_target()
		if right_target != null:
			_defer_focus(right_target)
			return true
	return false


func show_menu(inventory_available: bool = false) -> void:
	_bind_default_services()
	inventory_button.disabled = not inventory_available
	visible = true
	title_confirmation.visible = false
	_show_page(PAGE_LANDING, false)
	_sync_options_controls()
	_queue_mobile_layout()
	_defer_focus(resume_button)


func hide_menu() -> void:
	title_confirmation.visible = false
	visible = false


func is_open() -> bool:
	return visible


func go_back() -> void:
	if title_confirmation.visible:
		_hide_title_confirmation()
	elif _mobile_ui_enabled and _compact_layout and current_page == PAGE_CHARACTERS and _character_detail_open:
		_character_detail_open = false
		_refresh_mobile_page_visibility()
		if not owner_buttons.is_empty():
			_defer_focus(owner_buttons[maxi(0, get_known_owner_ids().find(selected_owner_id))])
	elif current_page != PAGE_LANDING:
		var previous_navigation := _get_page_navigation_button()
		_show_page(PAGE_LANDING, false)
		_defer_focus(previous_navigation)
	else:
		resume_requested.emit()


func _apply_mobile_navigation() -> void:
	if _mobile_ui_enabled:
		return
	_mobile_ui_enabled = true
	MobileUi.apply_theme(%PauseRoot)
	%Views.custom_minimum_size = Vector2.ZERO
	%NavPanel.custom_minimum_size.x = 178.0
	_mobile_nav_scroll = MobileUi.wrap_in_scroll(resume_button.get_parent(), "NavScroll")
	for page in [PAGE_SAVE, PAGE_LOAD, PAGE_OPTIONS]:
		var content: Control = {PAGE_SAVE: save_view, PAGE_LOAD: load_view, PAGE_OPTIONS: options_view}[page]
		var scroll := MobileUi.wrap_in_scroll(content, String(page) + "Scroll")
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_mobile_page_scrolls[page] = scroll
	if _profile_text_scroll != null and is_instance_valid(_profile_text_scroll):
		var profile_column := %ProfileColumn as VBoxContainer
		for label: Label in [owner_subtitle, owner_runtime, owner_description]:
			if label != null and label.get_parent() != profile_column:
				label.reparent(profile_column, false)
				label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_profile_text_scroll.queue_free()
		_profile_text_scroll = null
	_mobile_profile_scroll = MobileUi.wrap_in_scroll(%ProfileColumn, "ProfileScroll")
	%ProfilePanel.custom_minimum_size.x = 174.0
	%OwnerPanel.custom_minimum_size.x = 176.0
	%OwnerScroll.follow_focus = true
	owner_runtime.visible = false
	portrait_placeholder.text = "—"
	portrait_placeholder.theme_type_variation = &"MenuTitle"
	for label in [owner_name, direction_label, %OpinionTitle, %CharacteristicsTitle,
			%SaveCopy, %LoadCopy, %OptionsCopy, %LandingTitle, %LandingHint, %OptionsHint]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%OpinionTitle.text = "RELATIONSHIPS"
	%CharacteristicsTitle.text = "CONDITION & MOOD"
	%CharacteristicsHint.text = "Personal needs and well-being."
	previous_subject_button.custom_minimum_size.x = MobileUi.TOUCH_TARGET
	next_subject_button.custom_minimum_size.x = MobileUi.TOUCH_TARGET
	if map_canvas != null:
		map_canvas.custom_minimum_size = Vector2(200.0, 140.0)
	for zoom_btn: Button in [map_zoom_out_button, map_zoom_reset_button, map_zoom_in_button]:
		if zoom_btn != null:
			zoom_btn.custom_minimum_size.y = 36.0
	master_volume_slider.custom_minimum_size.x = 0.0
	fullscreen_toggle.visible = false
	_ensure_touch_light_toggle()
	%OptionsTitle.visible = false
	%ControlsGrid.call("_apply_touch_hints")
	%Footer.visible = false
	title_button.text = "TITLE SCREEN"
	%LandingHint.text = "Tap an option  •  Resume to continue"
	%OptionsHint.text = "Drag to adjust volume  •  Changes save automatically"
	if not get_viewport().size_changed.is_connected(_queue_mobile_layout):
		get_viewport().size_changed.connect(_queue_mobile_layout)
	_configure_static_focus_navigation()
	_refresh_mobile_layout()


func _queue_mobile_layout() -> void:
	if not _mobile_ui_enabled or _mobile_layout_queued:
		return
	_mobile_layout_queued = true
	call_deferred("_refresh_mobile_layout")


func _refresh_mobile_layout() -> void:
	_mobile_layout_queued = false
	if not _mobile_ui_enabled:
		return
	var safe := MobileUi.get_safe_rect(get_viewport())
	_compact_layout = safe.size.x < MobileUi.COMPACT_WIDTH
	_refresh_mobile_page_visibility()
	_configure_owner_focus_navigation()
	_configure_vertical_button_navigation(save_slot_buttons, save_button)
	_configure_vertical_button_navigation(load_slot_buttons, load_button)
	%ControlsGrid.columns = 2 if safe.size.x < 760.0 else 4
	%MenuShell.custom_minimum_size = Vector2(minf(safe.size.x, 1120.0), minf(safe.size.y, 680.0))
	$PauseRoot/TitleConfirmation/Center/Panel.custom_minimum_size.x = minf(440.0, safe.size.x)
	# Lower child minimums before the centering containers are resized.
	MobileUi.set_bounds($PauseRoot/Center, safe)
	MobileUi.set_bounds($PauseRoot/TitleConfirmation/Center, safe)


func _refresh_mobile_page_visibility() -> void:
	if not _mobile_ui_enabled:
		return
	for page in _mobile_page_scrolls:
		_mobile_page_scrolls[page].visible = current_page == page
	%NavPanel.visible = not _compact_layout or current_page == PAGE_LANDING
	%ContentPanel.visible = not _compact_layout or current_page != PAGE_LANDING
	page_title.visible = not _compact_layout or current_page != PAGE_LANDING
	%NavPanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _compact_layout else Control.SIZE_FILL
	%OwnerPanel.visible = not _compact_layout or not _character_detail_open
	%CharacterDetail.visible = not _compact_layout or _character_detail_open
	%OwnerPanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _compact_layout else Control.SIZE_FILL
	if current_page == PAGE_CHARACTERS:
		page_title.text = "Character" if _compact_layout and _character_detail_open else "Characters"


func show_characters_page() -> void:
	_character_detail_open = false
	_show_page(PAGE_CHARACTERS)
	_refresh_characters()


func show_map_page() -> void:
	_show_page(PAGE_MAP, false)
	_refresh_map()
	if not _focus_page_content():
		_defer_focus(map_button)


func show_save_page() -> void:
	_show_page(PAGE_SAVE)
	_refresh_save_slots()
	_focus_first_button(save_slot_buttons, save_button)


func show_load_page() -> void:
	_show_page(PAGE_LOAD)
	_refresh_load_slots()
	_focus_first_enabled_button(load_slot_buttons, load_button)


func show_options_page() -> void:
	_show_page(PAGE_OPTIONS)
	_sync_options_controls()
	_defer_focus(master_volume_slider)


func set_services_for_testing(
	relationships: Object,
	locations: Object,
	save_system: Object = null,
	game_settings: Object = null,
	world_simulation: Object = null,
	player_runtime: Object = null,
	world_time: Object = null
) -> void:
	_services_overridden = true
	social_view_model.configure(relationships, locations)
	map_view_model.configure(
		locations,
		world_simulation,
		relationships,
		player_runtime,
		world_time
	)
	_save_system = save_system
	_game_settings = game_settings


func get_known_owner_ids() -> Array[String]:
	return social_view_model.get_known_owner_ids()


func get_subject_ids() -> Array[String]:
	return subject_ids.duplicate()


func get_selected_owner_id() -> String:
	return selected_owner_id


func get_selected_subject_id() -> String:
	if subject_ids.is_empty() or subject_index < 0 or subject_index >= subject_ids.size():
		return ""
	return subject_ids[subject_index]


func get_direction_text() -> String:
	return direction_label.text if direction_label != null else ""


func get_opinion_status_text() -> String:
	return opinion_status.text if opinion_status != null else ""


func get_save_slot_button_count() -> int:
	return save_slot_buttons.size()


func get_load_slot_button_count() -> int:
	return load_slot_buttons.size()


func get_current_page() -> StringName:
	return current_page


func get_selected_map_node_id() -> String:
	return selected_map_node_id


func get_selected_map_actor_id() -> String:
	return selected_map_actor_id


func get_map_character_button(actor_id: String) -> Button:
	return map_canvas.get_character_button(actor_id) if map_canvas != null else null


func get_map_scene_button(node_id: String) -> Button:
	return map_canvas.get_scene_button(node_id) if map_canvas != null else null


func get_map_detail_title_text() -> String:
	return map_detail_title.text if map_detail_title != null else ""


func get_map_detail_status_text() -> String:
	return map_detail_status.text if map_detail_status != null else ""


func get_map_zoom_level() -> float:
	return map_canvas.get_zoom_level() if map_canvas != null else 1.0


func zoom_map_in() -> void:
	if map_canvas == null:
		return
	map_canvas.zoom_in(true)
	_sync_map_zoom_controls()
	_ensure_map_focus_valid()


func zoom_map_out() -> void:
	if map_canvas == null:
		return
	map_canvas.zoom_out(true)
	_sync_map_zoom_controls()
	_ensure_map_focus_valid()


func reset_map_zoom() -> void:
	if map_canvas == null:
		return
	map_canvas.reset_zoom()
	_sync_map_zoom_controls()
	_ensure_map_focus_valid()


func toggle_map_zoom_on_selected() -> void:
	if map_canvas == null:
		return
	map_canvas.toggle_zoom_on_selected()
	_sync_map_zoom_controls()
	_ensure_map_focus_valid()


func _ensure_map_focus_valid() -> void:
	if current_page != PAGE_MAP or map_canvas == null or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var focused := vp.gui_get_focus_owner()
	if focused != null and map_canvas.has_control(focused):
		return
	if focused in [map_zoom_out_button, map_zoom_reset_button, map_zoom_in_button]:
		if not (focused as Button).disabled:
			return
		var next_zoom := _get_preferred_map_zoom_button()
		if next_zoom != null:
			next_zoom.grab_focus()
			return
	if focused == map_open_profile_button and map_open_profile_button.visible and not map_open_profile_button.disabled:
		return
	var target := map_canvas.get_first_focusable_button()
	if target != null:
		if target.is_inside_tree() and target.is_visible_in_tree():
			target.grab_focus()
		else:
			_defer_focus(target)


func select_map_node(node_id: String) -> void:
	var node_info := map_view_model.get_map_node(node_id)
	if node_info.is_empty():
		return
	selected_map_node_id = node_id
	selected_map_actor_id = ""
	if map_canvas != null:
		map_canvas.set_selection(selected_map_node_id, selected_map_actor_id)
	_sync_map_zoom_controls()
	_refresh_map_detail()


func select_map_character(actor_id: String) -> void:
	var entry := map_view_model.get_character(actor_id)
	if entry.is_empty():
		return
	selected_map_actor_id = actor_id
	selected_map_node_id = String(entry.get("node_id", selected_map_node_id))
	if map_canvas != null:
		map_canvas.set_selection(selected_map_node_id, selected_map_actor_id)
	_sync_map_zoom_controls()
	_refresh_map_detail()


func select_owner(owner_id: String, reveal_detail: bool = true) -> void:
	if not social_view_model.get_known_owner_ids().has(owner_id):
		return
	selected_owner_id = owner_id
	subject_ids = social_view_model.get_subject_ids(selected_owner_id)
	subject_index = 0
	if _profile_text_scroll != null:
		_profile_text_scroll.scroll_vertical = 0
	_update_owner_button_states()
	_refresh_character_detail()
	if _mobile_ui_enabled and reveal_detail:
		_character_detail_open = true
		if _mobile_profile_scroll != null:
			_mobile_profile_scroll.scroll_vertical = 0
		%SocialScroll.scroll_vertical = 0
		_refresh_mobile_page_visibility()
		if _compact_layout:
			_defer_focus(back_button)


func browse_subject(step_offset: int) -> void:
	if subject_ids.size() <= 1 or step_offset == 0:
		return
	subject_index = wrapi(subject_index + step_offset, 0, subject_ids.size())
	_refresh_character_detail()
	if _mobile_ui_enabled:
		%SocialScroll.scroll_vertical = 0


func _bind_default_services() -> void:
	if _services_overridden:
		return
	var relationships := get_node_or_null("/root/Relationships")
	var locations := get_node_or_null("/root/NpcLocations")
	var world_simulation := get_node_or_null("/root/NpcWorldSimulation")
	var player_runtime := get_node_or_null("/root/PlayerRuntime")
	var world_time := get_node_or_null("/root/WorldTime")
	var scene_routes := get_node_or_null("/root/NpcSceneRoutes")
	social_view_model.configure(relationships, locations)
	map_view_model.configure(
		locations,
		world_simulation,
		relationships,
		player_runtime,
		world_time,
		scene_routes
	)
	_save_system = get_node_or_null("/root/SaveSystem")
	_game_settings = get_node_or_null("/root/GameSettings")


func _connect_controls() -> void:
	resume_button.pressed.connect(func() -> void: resume_requested.emit())
	inventory_button.pressed.connect(func() -> void: inventory_requested.emit())
	back_button.pressed.connect(go_back)
	characters_button.pressed.connect(show_characters_page)
	map_button.pressed.connect(show_map_page)
	save_button.pressed.connect(show_save_page)
	load_button.pressed.connect(show_load_page)
	options_button.pressed.connect(show_options_page)
	title_button.pressed.connect(_show_title_confirmation)
	cancel_title_button.pressed.connect(_hide_title_confirmation)
	confirm_title_button.pressed.connect(_confirm_return_to_title)
	previous_subject_button.pressed.connect(browse_subject.bind(-1))
	next_subject_button.pressed.connect(browse_subject.bind(1))
	recent_changes_toggle.toggled.connect(_on_recent_changes_toggled)
	master_volume_slider.value_changed.connect(_on_master_volume_changed)
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	if sfw_mode_toggle != null:
		sfw_mode_toggle.toggled.connect(_on_sfw_mode_toggled)
	if clean_mode_toggle != null:
		clean_mode_toggle.toggled.connect(_on_clean_mode_toggled)
	_bind_content_mode_signals()
	_bind_clean_mode_signals()
	if map_canvas != null:
		map_canvas.set_external_left_navigation_target(map_button)
		map_canvas.scene_node_selected.connect(select_map_node)
		map_canvas.character_selected.connect(select_map_character)
		map_canvas.character_activated.connect(_on_map_character_activated)
		map_canvas.zoom_changed.connect(_on_map_zoom_changed)
	if map_zoom_out_button != null:
		map_zoom_out_button.pressed.connect(zoom_map_out)
	if map_zoom_reset_button != null:
		map_zoom_reset_button.pressed.connect(toggle_map_zoom_on_selected)
	if map_zoom_in_button != null:
		map_zoom_in_button.pressed.connect(zoom_map_in)
	if map_open_profile_button != null:
		map_open_profile_button.pressed.connect(_on_map_open_profile_pressed)


func _show_page(page: StringName, focus_navigation: bool = true) -> void:
	current_page = page
	back_button.visible = page != PAGE_LANDING
	landing_view.visible = page == PAGE_LANDING
	characters_view.visible = page == PAGE_CHARACTERS
	map_view.visible = page == PAGE_MAP
	save_view.visible = page == PAGE_SAVE
	load_view.visible = page == PAGE_LOAD
	options_view.visible = page == PAGE_OPTIONS
	match page:
		PAGE_CHARACTERS:
			page_title.text = "Characters"
		PAGE_MAP:
			page_title.text = "Village Map"
		PAGE_SAVE:
			page_title.text = "Save"
		PAGE_LOAD:
			page_title.text = "Load"
		PAGE_OPTIONS:
			page_title.text = "Options"
		_:
			page_title.text = "Pause Menu"
	_configure_nav_focus_navigation()
	if focus_navigation:
		_focus_page_navigation(page)
	_refresh_mobile_page_visibility()


func _show_title_confirmation() -> void:
	title_confirmation.visible = true
	_defer_focus(cancel_title_button)


func _hide_title_confirmation() -> void:
	title_confirmation.visible = false
	_defer_focus(title_button)


func _confirm_return_to_title() -> void:
	title_confirmation.visible = false
	return_to_title_requested.emit()


func _focus_page_navigation(page: StringName) -> void:
	match page:
		PAGE_CHARACTERS:
			_defer_focus(characters_button)
		PAGE_MAP:
			_defer_focus(map_button)
		PAGE_SAVE:
			_defer_focus(save_button)
		PAGE_LOAD:
			_defer_focus(load_button)
		PAGE_OPTIONS:
			_defer_focus(options_button)
		_:
			_defer_focus(resume_button)


func _refresh_map() -> void:
	social_view_model.refresh()
	map_view_model.refresh(get_tree())
	if map_clock_label != null:
		map_clock_label.text = map_view_model.get_world_clock_summary()

	if selected_map_node_id.is_empty():
		selected_map_node_id = map_view_model.get_player_node_id()
	if not selected_map_actor_id.is_empty() and map_view_model.get_character(selected_map_actor_id).is_empty():
		selected_map_actor_id = ""

	if map_canvas != null:
		map_canvas.render_map(
			map_view_model.get_map_nodes(),
			map_view_model.get_corridors(),
			map_view_model.get_exit_markers(),
			map_view_model.get_all_characters(),
			selected_map_node_id,
			selected_map_actor_id
		)

	_sync_map_zoom_controls()
	_refresh_map_detail()


func _on_map_zoom_changed(_zoom_level: float) -> void:
	_sync_map_zoom_controls()


func _sync_map_zoom_controls() -> void:
	var z := get_map_zoom_level()
	if map_zoom_reset_button != null:
		map_zoom_reset_button.text = "%d%%" % roundi(z * 100.0)
	if map_zoom_out_button != null:
		map_zoom_out_button.disabled = z <= VillageMapCanvas.MIN_ZOOM + 0.01
	if map_zoom_in_button != null:
		map_zoom_in_button.disabled = z >= VillageMapCanvas.MAX_ZOOM - 0.01
	_configure_map_toolbar_and_detail_focus()


func _refresh_map_detail() -> void:
	if map_detail_title == null or map_detail_status == null or map_detail_subtext == null:
		return

	if not selected_map_actor_id.is_empty():
		var char_entry := map_view_model.get_character(selected_map_actor_id)
		if not char_entry.is_empty():
			var name_upper := String(char_entry.get("display_name", selected_map_actor_id)).to_upper()
			var badge := String(char_entry.get("status_badge", ""))
			var node_title := String(char_entry.get("node_title", ""))
			var sub_loc := String(char_entry.get("sub_location_label", ""))
			map_detail_title.text = "%s [%s]  •  %s" % [name_upper, badge, node_title]
			map_detail_status.text = String(char_entry.get("activity_summary", ""))
			var scene_file := String(char_entry.get("scene_path", "")).get_file()
			map_detail_subtext.text = "%s (%s)  •  Click other character buttons or scenes on map" % [
				sub_loc,
				scene_file if not scene_file.is_empty() else "Village 1",
			]
			var can_open_profile := (
				not bool(char_entry.get("is_player", false))
				and social_view_model.get_known_owner_ids().has(selected_map_actor_id)
			)
			if map_open_profile_button != null:
				map_open_profile_button.visible = can_open_profile
				map_open_profile_button.disabled = not can_open_profile
			_configure_map_toolbar_and_detail_focus()
			return

	var target_node_id := selected_map_node_id if not selected_map_node_id.is_empty() else map_view_model.get_player_node_id()
	var node_info := map_view_model.get_map_node(target_node_id)
	if node_info.is_empty():
		map_detail_title.text = "VILLAGE 1 MAP"
		map_detail_status.text = "Select a scene or character button to inspect."
		map_detail_subtext.text = ""
		if map_open_profile_button != null:
			map_open_profile_button.visible = false
		_configure_map_toolbar_and_detail_focus()
		return

	var player_tag := "  •  CURRENT SCENE" if bool(node_info.get("is_player_here", false)) else ""
	map_detail_title.text = "[%s] %s  •  %s%s" % [
		String(node_info.get("node_id", "")),
		String(node_info.get("title", "")),
		String(node_info.get("zone_label", "")),
		player_tag,
	]

	var chars_here := map_view_model.get_characters_in_node(target_node_id)
	if chars_here.is_empty():
		map_detail_status.text = "Characters present: None  |  %s" % String(node_info.get("spot_summary", ""))
	else:
		var labels: Array[String] = []
		for item in chars_here:
			var c_name := String(item.get("display_name", ""))
			var c_state := String(item.get("state_name", ""))
			var c_sim := " [Sim]" if not bool(item.get("is_live", false)) else ""
			labels.append("%s (%s%s)" % [c_name, c_state, c_sim])
		map_detail_status.text = "Here: %s" % ", ".join(labels)

	map_detail_subtext.text = "%s  •  %s" % [
		String(node_info.get("spot_summary", "")),
		String(node_info.get("primary_scene_path", "")).get_file(),
	]
	if map_open_profile_button != null:
		map_open_profile_button.visible = false
	_configure_map_toolbar_and_detail_focus()


func _on_map_character_activated(actor_id: String) -> void:
	if social_view_model.get_known_owner_ids().has(actor_id):
		selected_owner_id = actor_id
		show_characters_page()
		select_owner(actor_id)


func _on_map_open_profile_pressed() -> void:
	if selected_map_actor_id.is_empty():
		return
	_on_map_character_activated(selected_map_actor_id)


func _refresh_characters() -> void:
	social_view_model.refresh()
	var known_ids := social_view_model.get_known_owner_ids()
	_clear_container(owner_list)
	owner_buttons.clear()
	_owner_button_group = ButtonGroup.new()
	for owner_id in known_ids:
		var profile := social_view_model.get_actor_profile(owner_id)
		var button := Button.new()
		button.name = "Character_%s" % _safe_node_name(owner_id)
		if _mobile_ui_enabled:
			button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.text = String(profile.get("display_name", owner_id))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = _owner_button_group
		button.tooltip_text = "View this character's opinions"
		button.set_meta("actor_id", owner_id)
		button.pressed.connect(select_owner.bind(owner_id))
		if _mobile_ui_enabled:
			MobileUi.style_controls(button)
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		owner_list.add_child(button)
		owner_buttons.append(button)
	_configure_owner_focus_navigation()

	no_known_characters.visible = known_ids.is_empty()
	if known_ids.is_empty():
		selected_owner_id = ""
		subject_ids.clear()
		subject_index = 0
		_show_empty_character_state()
		return
	if not known_ids.has(selected_owner_id):
		selected_owner_id = known_ids[0]
	select_owner(selected_owner_id, false)
	_defer_focus(owner_buttons[known_ids.find(selected_owner_id)])


func _show_empty_character_state() -> void:
	owner_name.text = "NO KNOWN CHARACTERS"
	owner_subtitle.text = ""
	owner_runtime.text = ""
	owner_description.text = "Meet someone before their character page becomes available."
	if _profile_text_scroll != null:
		_profile_text_scroll.scroll_vertical = 0
	portrait.texture = null
	portrait_placeholder.visible = true
	direction_label.text = "OWNER  →  SUBJECT"
	opinion_status.text = "No opinion recorded"
	subject_page_label.text = "0 / 0"
	previous_subject_button.disabled = true
	next_subject_button.disabled = true
	_clear_container(opinion_metrics)
	_clear_container(characteristic_metrics)
	recent_changes_toggle.disabled = true
	recent_changes_panel.visible = false


func _refresh_character_detail() -> void:
	if selected_owner_id.is_empty() or subject_ids.is_empty():
		_show_empty_character_state()
		return
	var owner_profile := social_view_model.get_actor_profile(selected_owner_id)
	owner_name.text = String(owner_profile.get("display_name", selected_owner_id)).to_upper()
	owner_subtitle.text = String(owner_profile.get("subtitle", "Known character"))
	owner_description.text = String(owner_profile.get(
		"description", "No profile notes yet."
	))
	if owner_description.text.is_empty():
		owner_description.text = "No profile notes yet."
	_apply_portrait(owner_profile)
	_apply_runtime_summary(social_view_model.get_owner_runtime_summary(selected_owner_id))

	var subject_id := get_selected_subject_id()
	var opinion := social_view_model.get_opinion(selected_owner_id, subject_id)
	direction_label.text = String(opinion.get("direction", "OWNER  →  SUBJECT"))
	subject_page_label.text = "%d / %d" % [subject_index + 1, subject_ids.size()]
	previous_subject_button.disabled = subject_ids.size() <= 1
	next_subject_button.disabled = subject_ids.size() <= 1
	_refresh_opinion_metrics(opinion, owner_profile)
	recent_changes_toggle.disabled = false
	_refresh_recent_changes()
	_refresh_characteristic_metrics(
		social_view_model.get_owner_characteristics(selected_owner_id)
	)
	_configure_character_detail_focus()


func _on_recent_changes_toggled(_expanded: bool) -> void:
	_refresh_recent_changes()


func _refresh_recent_changes() -> void:
	# PC integration: history expands inside the existing desktop scroll column.
	# Keep its layout, keyboard navigation and theme; no phone menu reflow.
	var expanded := recent_changes_toggle.button_pressed
	recent_changes_toggle.text = "Recent changes (-)" if expanded else "Recent changes (+)"
	recent_changes_panel.visible = expanded and not selected_owner_id.is_empty()
	_clear_container(recent_changes_list)
	if not recent_changes_panel.visible:
		return
	var entries := social_view_model.get_recent_changes(
		selected_owner_id, get_selected_subject_id()
	)
	if entries.is_empty():
		_add_change_label("No recent event changes for this relationship.", true)
	for entry in entries:
		if recent_changes_list.get_child_count() > 0:
			recent_changes_list.add_child(HSeparator.new())
		_add_change_label(String(entry.get("title", "")))
		_add_change_label(String(entry.get("detail", "")), true)


func _add_change_label(text: String, muted: bool = false) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if muted:
		label.theme_type_variation = &"MutedLabel"
	recent_changes_list.add_child(label)


func _apply_portrait(profile: Dictionary) -> void:
	portrait.texture = null
	var portrait_path := String(profile.get("portrait_path", "")).strip_edges()
	if not portrait_path.is_empty() and ResourceLoader.exists(portrait_path, "Texture2D"):
		portrait.texture = load(portrait_path) as Texture2D
	portrait_placeholder.visible = portrait.texture == null
	if _mobile_ui_enabled:
		portrait_placeholder.text = String(profile.get("display_name", "?")).left(1).to_upper()
	var accent = profile.get("accent_color", POSITIVE_METRIC_COLOR)
	portrait_placeholder.add_theme_color_override(
		"font_color", accent if accent is Color else POSITIVE_METRIC_COLOR
	)


func _apply_runtime_summary(summary: Dictionary) -> void:
	if summary.is_empty():
		owner_runtime.text = "Location unknown"
		return
	var parts: Array[String] = ["LIVE" if bool(summary.get("live", false)) else "OFFSCREEN"]
	var state_name := String(summary.get("state_name", "")).strip_edges()
	var scene_name := String(summary.get("scene_name", "")).strip_edges()
	if not state_name.is_empty():
		parts.append(state_name)
	if not scene_name.is_empty():
		parts.append(scene_name)
	owner_runtime.text = " | ".join(PackedStringArray(parts))


func _refresh_opinion_metrics(opinion: Dictionary, owner_profile: Dictionary) -> void:
	_clear_container(opinion_metrics)
	if not bool(opinion.get("recorded", false)):
		opinion_status.text = "No opinion recorded"
		opinion_status.visible = true
		return
	var metrics = opinion.get("metrics", [])
	if not (metrics is Array) or metrics.is_empty():
		opinion_status.text = "Opinion recorded; no metrics available"
		opinion_status.visible = true
		return
	opinion_status.text = "Recorded opinion"
	opinion_status.visible = true
	var accent = owner_profile.get("accent_color", POSITIVE_METRIC_COLOR)
	var positive_color: Color = accent if accent is Color else POSITIVE_METRIC_COLOR
	for metric in metrics:
		if not (metric is Dictionary):
			continue
		var polarity := int(metric.get("polarity", 0))
		_add_metric_bar(
			opinion_metrics,
			metric,
			NEGATIVE_METRIC_COLOR if polarity < 0 else positive_color
		)


func _refresh_characteristic_metrics(metrics: Array[Dictionary]) -> void:
	_clear_container(characteristic_metrics)
	if metrics.is_empty():
		var empty := Label.new()
		empty.text = "No characteristic snapshot available."
		empty.theme_type_variation = &"MutedLabel"
		characteristic_metrics.add_child(empty)
		return
	for metric in metrics:
		var section := String(metric.get("section", ""))
		var color := CONDITION_METRIC_COLOR
		if section == "needs":
			color = NEED_METRIC_COLOR
		elif section == "mood":
			color = MOOD_METRIC_COLOR
		_add_metric_bar(characteristic_metrics, metric, color)


func _add_metric_bar(parent: VBoxContainer, metric: Dictionary, color: Color) -> void:
	var row := METRIC_BAR_SCENE.instantiate() as CharacterMetricBar
	if row == null:
		return
	parent.add_child(row)
	row.configure(metric, color)


func _update_owner_button_states() -> void:
	for button in owner_buttons:
		button.button_pressed = String(button.get_meta("actor_id", "")) == selected_owner_id


func _refresh_save_slots() -> void:
	_clear_container(save_slots)
	save_slot_buttons.clear()
	save_status.text = ""
	if _save_system == null:
		save_status.text = "Save system unavailable."
		return
	var slots := _get_save_slots()
	var summaries := _get_save_summaries()
	for index in slots.size():
		var slot := slots[index]
		var summary: Dictionary = summaries[index] if index < summaries.size() else {}
		var button := Button.new()
		button.name = "Save_%s" % _safe_node_name(slot)
		button.custom_minimum_size = Vector2(0, 48)
		if _mobile_ui_enabled:
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.text = _format_save_summary(summary, "Empty - select to save")
		button.pressed.connect(_on_save_slot_pressed.bind(slot))
		save_slots.add_child(button)
		_register_focus_button(button)
		save_slot_buttons.append(button)
	_configure_vertical_button_navigation(save_slot_buttons, save_button)


func _refresh_load_slots() -> void:
	_clear_container(load_slots)
	load_slot_buttons.clear()
	load_status.text = ""
	if _save_system == null:
		load_status.text = "Save system unavailable."
		return
	var slots := _get_save_slots()
	var summaries := _get_save_summaries()
	for index in slots.size():
		var slot := slots[index]
		var summary: Dictionary = summaries[index] if index < summaries.size() else {}
		var button := Button.new()
		button.name = "Load_%s" % _safe_node_name(slot)
		button.custom_minimum_size = Vector2(0, 48)
		if _mobile_ui_enabled:
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.text = _format_save_summary(summary, "Empty")
		button.disabled = not (
			bool(summary.get("exists", false))
			and bool(summary.get("valid", false))
		)
		button.pressed.connect(_on_load_slot_pressed.bind(slot))
		load_slots.add_child(button)
		_register_focus_button(button)
		load_slot_buttons.append(button)
	_configure_vertical_button_navigation(load_slot_buttons, load_button)


func _on_save_slot_pressed(slot: String) -> void:
	if _save_system == null or not _save_system.has_method("save_game"):
		save_status.text = "Save system unavailable."
		return
	var slot_index := _get_save_slots().find(slot)
	var success := bool(_save_system.call("save_game", slot))
	var status_text := "Game saved." if success else "Save failed."
	_refresh_save_slots()
	_refresh_load_slots()
	save_status.text = status_text
	if current_page == PAGE_SAVE and slot_index >= 0 and slot_index < save_slot_buttons.size():
		_defer_focus(save_slot_buttons[slot_index])


func _on_load_slot_pressed(slot: String) -> void:
	load_slot_requested.emit(slot)


func _get_save_slots() -> Array[String]:
	var result: Array[String] = []
	if _save_system == null or not _save_system.has_method("get_save_slots"):
		return result
	var slots = _save_system.call("get_save_slots")
	if slots is Array or slots is PackedStringArray:
		for slot in slots:
			result.append(String(slot))
	return result


func _get_save_summaries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _save_system == null or not _save_system.has_method("get_save_summaries"):
		return result
	var summaries = _save_system.call("get_save_summaries")
	if summaries is Array:
		for summary in summaries:
			result.append(summary.duplicate(true) if summary is Dictionary else {})
	return result


func _format_save_summary(summary: Dictionary, empty_label: String) -> String:
	if _save_system != null and _save_system.has_method("format_save_summary"):
		return String(_save_system.call("format_save_summary", summary, empty_label))
	return String(summary.get("display_name", "Save File")) + " - " + empty_label


func _sync_options_controls() -> void:
	_syncing_options = true
	if _game_settings != null:
		if _game_settings.has_method("get_master_volume"):
			master_volume_slider.value = float(
				_game_settings.call("get_master_volume")
			) * 100.0
		if _game_settings.has_method("is_fullscreen"):
			fullscreen_toggle.button_pressed = bool(
				_game_settings.call("is_fullscreen")
			)
		if _touch_light_toggle != null and _game_settings.has_method("is_touch_light_enabled"):
			_touch_light_toggle.button_pressed = bool(
				_game_settings.call("is_touch_light_enabled")
			)
	master_volume_value.text = "%d%%" % roundi(master_volume_slider.value)
	_sync_content_mode_controls()
	_sync_clean_mode_controls()
	_syncing_options = false


func _bind_content_mode_signals() -> void:
	var content_mode := get_node_or_null("/root/ContentMode")
	if content_mode == null or not content_mode.has_signal(&"mode_changed"):
		return
	var callback := Callable(self, "_on_content_mode_changed")
	if not content_mode.is_connected(&"mode_changed", callback):
		content_mode.connect(&"mode_changed", callback)


func _on_content_mode_changed(_sfw_enabled: bool) -> void:
	var was_syncing := _syncing_options
	_syncing_options = true
	_sync_content_mode_controls()
	_syncing_options = was_syncing


func _sync_content_mode_controls() -> void:
	if sfw_mode_toggle == null:
		return
	var content_mode := get_node_or_null("/root/ContentMode")
	var toggle_visible := true
	var sfw_enabled := false
	if content_mode != null:
		if content_mode.has_method("is_toggle_visible"):
			toggle_visible = bool(content_mode.call("is_toggle_visible"))
		if content_mode.has_method("is_sfw"):
			sfw_enabled = bool(content_mode.call("is_sfw"))
	elif _game_settings != null and _game_settings.has_method("is_sfw_mode"):
		sfw_enabled = bool(_game_settings.call("is_sfw_mode"))
	sfw_mode_toggle.visible = toggle_visible
	sfw_mode_toggle.disabled = not toggle_visible
	sfw_mode_toggle.focus_mode = Control.FOCUS_ALL if toggle_visible else Control.FOCUS_NONE
	sfw_mode_toggle.button_pressed = sfw_enabled
	_configure_options_focus_navigation()


func _on_sfw_mode_toggled(enabled: bool) -> void:
	if _syncing_options:
		return
	var content_mode := get_node_or_null("/root/ContentMode")
	if content_mode != null and content_mode.has_method("set_sfw_mode"):
		content_mode.call("set_sfw_mode", enabled)
		return
	if _game_settings != null and _game_settings.has_method("set_sfw_mode"):
		_game_settings.call("set_sfw_mode", enabled)


func _bind_clean_mode_signals() -> void:
	var clean_mode := get_node_or_null("/root/CleanMode")
	if clean_mode == null or not clean_mode.has_signal(&"mode_changed"):
		return
	var callback := Callable(self, "_on_clean_mode_changed")
	if not clean_mode.is_connected(&"mode_changed", callback):
		clean_mode.connect(&"mode_changed", callback)


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	var was_syncing := _syncing_options
	_syncing_options = true
	_sync_clean_mode_controls()
	_syncing_options = was_syncing


func _sync_clean_mode_controls() -> void:
	if clean_mode_toggle == null:
		return
	var clean_mode := get_node_or_null("/root/CleanMode")
	var toggle_visible := true
	var clean_enabled := false
	if clean_mode != null:
		if clean_mode.has_method("is_toggle_visible"):
			toggle_visible = bool(clean_mode.call("is_toggle_visible"))
		if clean_mode.has_method("is_clean"):
			clean_enabled = bool(clean_mode.call("is_clean"))
	elif _game_settings != null and _game_settings.has_method("is_clean_mode"):
		clean_enabled = bool(_game_settings.call("is_clean_mode"))
	clean_mode_toggle.visible = toggle_visible
	clean_mode_toggle.disabled = not toggle_visible
	clean_mode_toggle.focus_mode = Control.FOCUS_ALL if toggle_visible else Control.FOCUS_NONE
	clean_mode_toggle.button_pressed = clean_enabled
	_configure_options_focus_navigation()


func _on_clean_mode_toggled(enabled: bool) -> void:
	if _syncing_options:
		return
	var clean_mode := get_node_or_null("/root/CleanMode")
	if clean_mode != null and clean_mode.has_method("set_clean_mode"):
		clean_mode.call("set_clean_mode", enabled)
		return
	if _game_settings != null and _game_settings.has_method("set_clean_mode"):
		_game_settings.call("set_clean_mode", enabled)


func _on_master_volume_changed(value: float) -> void:
	master_volume_value.text = "%d%%" % roundi(value)
	if (
		not _syncing_options
		and _game_settings != null
		and _game_settings.has_method("set_master_volume")
	):
		_game_settings.call("set_master_volume", value / 100.0)


func _on_fullscreen_toggled(enabled: bool) -> void:
	if (
		not _syncing_options
		and _game_settings != null
		and _game_settings.has_method("set_fullscreen")
	):
		_game_settings.call("set_fullscreen", enabled)


func _ensure_touch_light_toggle() -> void:
	if _touch_light_toggle != null or fullscreen_toggle == null:
		return
	var parent := fullscreen_toggle.get_parent()
	if parent == null:
		return
	_touch_light_toggle = CheckButton.new()
	_touch_light_toggle.name = "TouchLightToggle"
	_touch_light_toggle.text = "Glowing Touch"
	_touch_light_toggle.custom_minimum_size.y = MobileUi.TOUCH_TARGET
	_touch_light_toggle.mouse_filter = Control.MOUSE_FILTER_PASS
	_touch_light_toggle.toggled.connect(_on_touch_light_toggled)
	parent.add_child(_touch_light_toggle)
	parent.move_child(_touch_light_toggle, fullscreen_toggle.get_index() + 1)
	if _game_settings != null and _game_settings.has_method("is_touch_light_enabled"):
		_touch_light_toggle.set_pressed_no_signal(bool(_game_settings.call("is_touch_light_enabled")))
	else:
		_touch_light_toggle.set_pressed_no_signal(true)


func _on_touch_light_toggled(enabled: bool) -> void:
	if (
		not _syncing_options
		and _game_settings != null
		and _game_settings.has_method("set_touch_light")
	):
		_game_settings.call("set_touch_light", enabled)


func _focus_first_button(buttons: Array[Button], fallback: Button) -> void:
	if not buttons.is_empty():
		_defer_focus(buttons[0])
	elif fallback != null:
		_defer_focus(fallback)


func _focus_first_enabled_button(buttons: Array[Button], fallback: Button) -> void:
	for button in buttons:
		if not button.disabled:
			_defer_focus(button)
			return
	if fallback != null:
		_defer_focus(fallback)


func _configure_static_focus_navigation() -> void:
	previous_subject_button.focus_neighbor_right = previous_subject_button.get_path_to(
		next_subject_button
	)
	next_subject_button.focus_neighbor_left = next_subject_button.get_path_to(
		previous_subject_button
	)
	next_subject_button.focus_neighbor_right = next_subject_button.get_path_to(next_subject_button)
	previous_subject_button.focus_neighbor_top = previous_subject_button.get_path_to(previous_subject_button)
	next_subject_button.focus_neighbor_top = next_subject_button.get_path_to(next_subject_button)
	previous_subject_button.focus_neighbor_bottom = previous_subject_button.get_path_to(recent_changes_toggle)
	next_subject_button.focus_neighbor_bottom = next_subject_button.get_path_to(recent_changes_toggle)
	recent_changes_toggle.focus_neighbor_top = recent_changes_toggle.get_path_to(previous_subject_button)
	recent_changes_toggle.focus_neighbor_bottom = recent_changes_toggle.get_path_to(recent_changes_toggle)
	_configure_options_focus_navigation()
	_configure_nav_focus_navigation()


func _configure_options_focus_navigation() -> void:
	if master_volume_slider == null or fullscreen_toggle == null or options_button == null:
		return
	var return_target: Control = back_button if _mobile_ui_enabled and _compact_layout else options_button
	var controls: Array[Control] = [master_volume_slider]
	if fullscreen_toggle.visible:
		controls.append(fullscreen_toggle)
	if sfw_mode_toggle != null and sfw_mode_toggle.visible and not sfw_mode_toggle.disabled:
		controls.append(sfw_mode_toggle)
	if clean_mode_toggle != null and clean_mode_toggle.visible and not clean_mode_toggle.disabled:
		controls.append(clean_mode_toggle)
	for index in controls.size():
		var control := controls[index]
		var prev_target: Control = return_target if index == 0 else controls[index - 1]
		var next_target: Control = return_target if index == controls.size() - 1 else controls[index + 1]
		control.focus_neighbor_top = control.get_path_to(prev_target)
		control.focus_neighbor_bottom = control.get_path_to(next_target)
		if control == master_volume_slider:
			control.focus_neighbor_left = control.get_path_to(control)
			control.focus_neighbor_right = control.get_path_to(control)
		else:
			control.focus_neighbor_left = control.get_path_to(return_target)
			control.focus_neighbor_right = control.get_path_to(control)


func _configure_focus_cues() -> void:
	for button in [
		resume_button,
		inventory_button,
		back_button,
		characters_button,
		map_button,
		save_button,
		load_button,
		options_button,
		title_button,
		fullscreen_toggle,
		sfw_mode_toggle,
		clean_mode_toggle,
		recent_changes_toggle,
		map_open_profile_button,
		cancel_title_button,
		confirm_title_button,
	]:
		_register_focus_button(button)
	_setup_volume_focus_accent()
	master_volume_slider.focus_entered.connect(_on_volume_focus_entered)
	master_volume_slider.focus_exited.connect(_on_volume_focus_exited)


func _register_focus_button(button: Button) -> void:
	if button == null or button.has_meta("focus_cue_registered"):
		return
	button.set_meta("focus_cue_registered", true)
	var accent := ColorRect.new()
	accent.name = "FocusAccent"
	accent.visible = false
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	accent.color = FOCUS_COLOR if button is CheckButton else FOCUS_ACCENT_COLOR
	accent.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	accent.offset_left = 5.0
	accent.offset_right = 9.0
	accent.offset_top = 6.0
	accent.offset_bottom = -6.0
	button.add_child(accent)
	button.set_meta("focus_accent_bar", accent)
	button.focus_entered.connect(_on_focus_button_entered.bind(button))
	button.focus_exited.connect(_on_focus_button_exited.bind(button))


func _on_focus_button_entered(button: Button) -> void:
	var accent := button.get_meta("focus_accent_bar", null) as ColorRect
	if accent != null:
		accent.visible = true


func _on_focus_button_exited(button: Button) -> void:
	var accent := button.get_meta("focus_accent_bar", null) as ColorRect
	if accent != null:
		accent.visible = false


func _setup_volume_focus_accent() -> void:
	if volume_label == null or volume_label.has_meta("focus_accent_bar"):
		return
	var accent := ColorRect.new()
	accent.name = "VolumeFocusAccent"
	accent.visible = false
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	accent.color = FOCUS_COLOR
	accent.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	accent.offset_top = -2.0
	accent.offset_bottom = 0.0
	volume_label.add_child(accent)
	volume_label.set_meta("focus_accent_bar", accent)


func _on_volume_focus_entered() -> void:
	volume_label.text = "MASTER VOLUME"
	volume_label.add_theme_color_override("font_color", FOCUS_COLOR)
	var accent := volume_label.get_meta("focus_accent_bar", null) as ColorRect
	if accent != null:
		accent.visible = true


func _on_volume_focus_exited() -> void:
	volume_label.text = "MASTER VOLUME"
	volume_label.add_theme_color_override("font_color", OPTION_LABEL_COLOR)
	var accent := volume_label.get_meta("focus_accent_bar", null) as ColorRect
	if accent != null:
		accent.visible = false


func _configure_owner_focus_navigation() -> void:
	if owner_buttons.is_empty():
		_configure_nav_focus_navigation()
		return
	var right_target := _get_character_detail_right_target()
	for index in owner_buttons.size():
		var button := owner_buttons[index]
		var previous := owner_buttons[wrapi(index - 1, 0, owner_buttons.size())]
		var next := owner_buttons[wrapi(index + 1, 0, owner_buttons.size())]
		button.focus_neighbor_top = button.get_path_to(previous)
		button.focus_neighbor_bottom = button.get_path_to(next)
		button.focus_neighbor_left = button.get_path_to(characters_button)
		button.focus_neighbor_right = button.get_path_to(right_target if right_target != null else button)
	_configure_character_detail_focus()
	_configure_nav_focus_navigation()


func _configure_character_detail_focus() -> void:
	var owner_target: Control = _get_selected_owner_button()
	if owner_target == null:
		owner_target = characters_button
	var right_target := _get_character_detail_right_target()
	for button in owner_buttons:
		button.focus_neighbor_right = button.get_path_to(right_target if right_target != null else button)
	var subject_nav_enabled := not previous_subject_button.disabled and not next_subject_button.disabled
	if subject_nav_enabled:
		previous_subject_button.focus_neighbor_left = previous_subject_button.get_path_to(owner_target)
		previous_subject_button.focus_neighbor_right = previous_subject_button.get_path_to(next_subject_button)
		previous_subject_button.focus_neighbor_top = previous_subject_button.get_path_to(previous_subject_button)
		previous_subject_button.focus_neighbor_bottom = previous_subject_button.get_path_to(
			recent_changes_toggle if not recent_changes_toggle.disabled else previous_subject_button
		)
		next_subject_button.focus_neighbor_left = next_subject_button.get_path_to(previous_subject_button)
		next_subject_button.focus_neighbor_right = next_subject_button.get_path_to(next_subject_button)
		next_subject_button.focus_neighbor_top = next_subject_button.get_path_to(next_subject_button)
		next_subject_button.focus_neighbor_bottom = next_subject_button.get_path_to(
			recent_changes_toggle if not recent_changes_toggle.disabled else next_subject_button
		)
	if not recent_changes_toggle.disabled:
		recent_changes_toggle.focus_neighbor_left = recent_changes_toggle.get_path_to(owner_target)
		recent_changes_toggle.focus_neighbor_right = recent_changes_toggle.get_path_to(
			next_subject_button if subject_nav_enabled else recent_changes_toggle
		)
		recent_changes_toggle.focus_neighbor_top = recent_changes_toggle.get_path_to(
			previous_subject_button if subject_nav_enabled else owner_target
		)
		recent_changes_toggle.focus_neighbor_bottom = recent_changes_toggle.get_path_to(recent_changes_toggle)


func _get_selected_owner_button() -> Button:
	for button in owner_buttons:
		if String(button.get_meta("actor_id", "")) == selected_owner_id:
			return button
	return owner_buttons[0] if not owner_buttons.is_empty() else null


func _get_character_detail_right_target() -> Control:
	if previous_subject_button != null and not previous_subject_button.disabled:
		return previous_subject_button
	if recent_changes_toggle != null and not recent_changes_toggle.disabled:
		return recent_changes_toggle
	return null


func _get_enabled_map_zoom_buttons() -> Array[Button]:
	var result: Array[Button] = []
	for button: Button in [map_zoom_out_button, map_zoom_reset_button, map_zoom_in_button]:
		if button != null and button.visible and not button.disabled:
			result.append(button)
	return result


func _get_preferred_map_zoom_button() -> Button:
	if map_zoom_reset_button != null and map_zoom_reset_button.visible and not map_zoom_reset_button.disabled:
		return map_zoom_reset_button
	var enabled := _get_enabled_map_zoom_buttons()
	return enabled[0] if not enabled.is_empty() else null


func _configure_map_toolbar_and_detail_focus() -> void:
	var enabled_zoom := _get_enabled_map_zoom_buttons()
	var map_first: Control = map_canvas.get_first_focusable_button() if map_canvas != null else null
	var profile_ready := (
		map_open_profile_button != null
		and map_open_profile_button.visible
		and not map_open_profile_button.disabled
	)
	var zoom_down: Control = map_first if map_first != null else (
		map_open_profile_button if profile_ready else map_button
	)
	for index in enabled_zoom.size():
		var btn := enabled_zoom[index]
		var left_target: Control = map_button if index == 0 else enabled_zoom[index - 1]
		var right_target: Control = btn if index == enabled_zoom.size() - 1 else enabled_zoom[index + 1]
		btn.focus_neighbor_left = btn.get_path_to(left_target)
		btn.focus_neighbor_right = btn.get_path_to(right_target)
		btn.focus_neighbor_top = btn.get_path_to(btn)
		btn.focus_neighbor_bottom = btn.get_path_to(zoom_down if zoom_down != null else btn)
	if map_open_profile_button != null:
		var profile_up: Control = map_first if map_first != null else _get_preferred_map_zoom_button()
		map_open_profile_button.focus_neighbor_top = map_open_profile_button.get_path_to(
			profile_up if profile_up != null else map_button
		)
		map_open_profile_button.focus_neighbor_left = map_open_profile_button.get_path_to(map_button)
		map_open_profile_button.focus_neighbor_right = map_open_profile_button.get_path_to(map_open_profile_button)
		map_open_profile_button.focus_neighbor_bottom = map_open_profile_button.get_path_to(map_open_profile_button)
	if map_canvas != null:
		map_canvas.set_external_vertical_navigation_targets(
			_get_preferred_map_zoom_button(),
			map_open_profile_button if profile_ready else null
		)
	_configure_nav_focus_navigation()


func _configure_nav_focus_navigation() -> void:
	var content_target := _get_page_content_focus_target()
	for nav_btn: Button in [
		resume_button,
		inventory_button,
		characters_button,
		map_button,
		save_button,
		load_button,
		options_button,
		title_button,
	]:
		if nav_btn == null:
			continue
		nav_btn.focus_neighbor_left = nav_btn.get_path_to(nav_btn)
		nav_btn.focus_neighbor_right = nav_btn.get_path_to(content_target if content_target != null else nav_btn)


func _get_page_content_focus_target() -> Control:
	match current_page:
		PAGE_CHARACTERS:
			return _get_selected_owner_button()
		PAGE_MAP:
			if map_canvas != null:
				var map_target := map_canvas.get_first_focusable_button()
				if map_target != null:
					return map_target
			return _get_preferred_map_zoom_button()
		PAGE_SAVE:
			for button in save_slot_buttons:
				if button.visible and not button.disabled:
					return button
		PAGE_LOAD:
			for button in load_slot_buttons:
				if button.visible and not button.disabled:
					return button
		PAGE_OPTIONS:
			return master_volume_slider
	return null


func _configure_vertical_button_navigation(buttons: Array[Button], nav_button: Button) -> void:
	var enabled_buttons: Array[Button] = []
	for button in buttons:
		if button != null and button.visible and not button.disabled:
			enabled_buttons.append(button)
	for index in enabled_buttons.size():
		var button := enabled_buttons[index]
		var previous: Control = nav_button if index == 0 else enabled_buttons[index - 1]
		var next: Control = nav_button if index == enabled_buttons.size() - 1 else enabled_buttons[index + 1]
		button.focus_neighbor_top = button.get_path_to(previous)
		button.focus_neighbor_bottom = button.get_path_to(next)
		button.focus_neighbor_left = button.get_path_to(nav_button)
		button.focus_neighbor_right = button.get_path_to(button)
	_configure_nav_focus_navigation()


func _focus_page_content() -> bool:
	match current_page:
		PAGE_CHARACTERS:
			if not owner_buttons.is_empty():
				_defer_focus(owner_buttons[0])
				return true
		PAGE_MAP:
			if map_canvas != null:
				var target := map_canvas.get_first_focusable_button()
				if target != null:
					_defer_focus(target)
					return true
		PAGE_SAVE:
			if not save_slot_buttons.is_empty():
				_defer_focus(save_slot_buttons[0])
				return true
		PAGE_LOAD:
			for button in load_slot_buttons:
				if not button.disabled:
					_defer_focus(button)
					return true
		PAGE_OPTIONS:
			_defer_focus(master_volume_slider)
			return true
	return false


func _get_page_navigation_button() -> Button:
	match current_page:
		PAGE_CHARACTERS:
			return characters_button
		PAGE_MAP:
			return map_button
		PAGE_SAVE:
			return save_button
		PAGE_LOAD:
			return load_button
		PAGE_OPTIONS:
			return options_button
		_:
			return resume_button


func _is_navigation_control(control: Control) -> bool:
	return control in [
		resume_button,
		inventory_button,
		characters_button,
		map_button,
		save_button,
		load_button,
		options_button,
		title_button,
	]


func _should_return_to_navigation(control: Control) -> bool:
	if control == fullscreen_toggle or control == sfw_mode_toggle or control == clean_mode_toggle:
		return true
	if not (control is Button):
		return false
	return (
		owner_buttons.has(control)
		or save_slot_buttons.has(control)
		or load_slot_buttons.has(control)
	)


func _defer_focus(control: Control) -> void:
	if control == null:
		return
	call_deferred("_grab_focus_if_valid", weakref(control))


func _grab_focus_if_valid(control_ref: WeakRef) -> void:
	if control_ref == null:
		return
	var control := control_ref.get_ref() as Control
	if (
		control != null
		and is_instance_valid(control)
		and control.is_inside_tree()
		and control.is_visible_in_tree()
		and control.focus_mode != Control.FOCUS_NONE
	):
		control.grab_focus()


func _clear_container(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _safe_node_name(value: String) -> String:
	return value.validate_node_name().replace(" ", "_")
