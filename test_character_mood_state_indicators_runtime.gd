extends "res://test/native_scene_tree_test.gd"

const MoodIcons = preload(
	"res://scripts/systems/npc_behavior/feedback/npc_mood_state_icons.gd"
)
const Catalog = preload(
	"res://scripts/systems/npc_behavior/feedback/npc_feedback_catalog.gd"
)
const Presenter = preload(
	"res://scripts/systems/npc_behavior/feedback/npc_feedback_presenter.gd"
)
const Indicator = preload(
	"res://scripts/systems/npc_behavior/feedback/npc_mood_state_indicator.gd"
)
const Validator = preload(
	"res://scripts/systems/npc_behavior/npc_social_configuration_validator.gd"
)
const MomScene: PackedScene = preload("res://scenes/creatures/mom_npc.tscn")
const PinkGirlScene: PackedScene = preload("res://scenes/creatures/pinkgirl_npc.tscn")
const PlayerScene: PackedScene = preload("res://player/player.tscn")


func test_icon_registry_and_validator_contract() -> void:
	for icon_key: StringName in [
		&"anger",
		&"fighting",
		&"talking",
		&"talking_approach",
		&"sleep",
		&"sleepy",
		&"rest",
		&"hunger",
		&"eating",
		&"tired",
		&"work",
		&"recreation",
		&"bored",
		&"social",
		&"fear",
		&"emergency",
		&"downed",
		&"upset",
		&"schedule",
		&"problem",
		&"social_problem",
		&"harm_memory",
		&"schedule_late",
		&"schedule_overtime",
		&"target_problem",
		&"movement_problem",
		&"social_wait",
		&"target_wait",
		&"target_retry",
	]:
		assert_false(
			MoodIcons.get_icon_frames(icon_key).is_empty(),
			"frames exist for %s" % String(icon_key)
		)
		assert_not_null(
			MoodIcons.get_icon_texture(icon_key),
			"default texture resolves for %s" % String(icon_key)
		)

	for tone: StringName in [&"neutral", &"alert", &"calm", &"social"]:
		var bubble_tex := MoodIcons.get_bubble_texture(tone)
		var square_tex := MoodIcons.get_square_texture(tone)
		assert_not_null(
			bubble_tex,
			"bubble texture exists for %s" % String(tone)
		)
		assert_not_null(
			square_tex,
			"square backdrop texture exists for %s" % String(tone)
		)
		assert_true(
			bubble_tex != square_tex,
			"square and speech bubble backdrops are distinct for %s" % String(tone)
		)

	var icon_map := MoodIcons.get_default_feedback_icon_map()
	var issues := Validator.validate_default_feedback_catalog(icon_map)
	assert_true(
		issues.is_empty(),
		"default feedback icon map passes catalog validation cleanly"
	)
	assert_true(
		MoodIcons.get_icon_texture(&"talking_approach") != MoodIcons.get_icon_texture(&"talking"),
		"approaching talk dots and active talking dots use distinct colored textures"
	)
	assert_true(
		MoodIcons.get_icon_texture(&"sleepy") != MoodIcons.get_icon_texture(&"sleep"),
		"sleepy bed icon is distinct from active sleeping Zzz icon"
	)
	assert_eq(
		MoodIcons.get_default_frame_style_for_icon(&"rest"),
		MoodIcons.FRAME_STYLE_SQUARE,
		"resting uses tailless square status badge"
	)
	assert_eq(
		MoodIcons.get_default_frame_style_for_icon(&"sleep"),
		MoodIcons.FRAME_STYLE_BUBBLE,
		"active sleeping Zzz keeps speech bubble with tail"
	)
	assert_eq(
		MoodIcons.get_default_frame_style_for_icon(&"recreation"),
		MoodIcons.FRAME_STYLE_SQUARE,
		"recreation uses tailless square status badge"
	)
	assert_eq(
		MoodIcons.get_default_frame_style_for_icon(&"talking"),
		MoodIcons.FRAME_STYLE_BUBBLE,
		"talking keeps speech bubble with tail"
	)
	assert_eq(
		MoodIcons.get_default_frame_style_for_icon(&"sleepy"),
		MoodIcons.FRAME_STYLE_BUBBLE,
		"sleepy need keeps speech/thought bubble with bed icon"
	)


func test_feedback_presenter_resolves_default_icons_and_respects_overrides() -> void:
	var npc := CharacterBody2D.new()
	npc.name = "PresenterIconTestNpc"
	add_child_autofree(npc)
	var presenter := Presenter.new()
	presenter.require_nearby_player = false
	add_child_autofree(presenter)
	presenter.bind_npc(npc)
	presenter._attach_visual_if_needed(npc.get_instance_id())

	presenter.submit_cue(Catalog.create_cue(&"hunger_high"))
	assert_eq(
		presenter._visual.icon.texture,
		MoodIcons.get_icon_texture(&"hunger"),
		"hunger_high automatically displays default hunger pixel icon"
	)
	assert_true(presenter._visual.icon.visible, "icon rect is visible when resolved")
	presenter.dismiss_current()

	presenter.submit_cue(Catalog.create_cue(&"tired_high"))
	assert_eq(
		presenter._visual.icon.texture,
		MoodIcons.get_icon_texture(&"tired"),
		"tired_high resolves default tired icon"
	)
	presenter.dismiss_current()

	var anger_cue := Catalog.create_cue(&"anger_high")
	presenter.submit_cue(anger_cue)
	assert_eq(anger_cue.fallback_text, "Angry", "anger_high has Angry fallback text")
	assert_eq(
		presenter._visual.icon.texture,
		MoodIcons.get_icon_texture(&"anger"),
		"anger_high displays crisp anger icon"
	)
	presenter.dismiss_current()

	presenter.submit_cue(Catalog.create_player_interaction_refusal_cue(&"requester_anger_too_high"))
	assert_null(presenter._visual.icon.texture, "spoken refusals keep no icon")
	assert_false(presenter._visual.icon.visible, "spoken refusals stay text-only")
	presenter.dismiss_current()

	presenter.icon_textures_by_key = {"hunger": null}
	presenter.submit_cue(Catalog.create_cue(&"hunger_high"))
	assert_null(
		presenter._visual.icon.texture,
		"explicit null override suppresses default icon for that key"
	)
	assert_false(presenter._visual.icon.visible, "null override hides icon rect")


func test_npc_mood_indicator_fight_entry_timer_and_reentry() -> void:
	var mom := _spawn_mom()
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	var indicator := machine.get_node("NpcMoodStateIndicator") as Indicator
	indicator.require_nearby_player = false
	indicator.fight_entry_duration_seconds = 2.4
	indicator.fight_fade_out_seconds = 0.4

	assert_true(indicator.get_active_badge_descriptor().is_empty(), "calm idle Mom has no badge")

	_enter_primary_state(machine, &"Fight")
	var fight_desc := indicator.get_active_badge_descriptor()
	assert_eq(fight_desc.get("icon_key"), &"fighting", "entering Fight shows fighting icon")
	assert_eq(fight_desc.get("tone"), &"alert", "Fight uses alert bubble")
	assert_true(
		is_equal_approx(float(fight_desc.get("opacity", 0.0)), 1.0),
		"Fight badge starts at full opacity"
	)

	indicator._process(2.2)
	var fading_desc := indicator.get_active_badge_descriptor()
	assert_eq(fading_desc.get("icon_key"), &"fighting", "Fight badge remains visible near end")
	assert_true(
		float(fading_desc.get("opacity", 1.0)) > 0.0
		and float(fading_desc.get("opacity", 1.0)) < 1.0,
		"Fight badge fades smoothly during fight_fade_out_seconds"
	)

	indicator._process(0.3)
	assert_true(
		indicator.get_active_badge_descriptor().is_empty(),
		"Fight badge hides automatically after ~2.4s while staying in Fight"
	)

	_enter_primary_state(machine, &"Idle")
	_enter_primary_state(machine, &"Fight")
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"fighting",
		"re-entering Fight triggers the fighting badge again"
	)

	_enter_primary_state(machine, &"Idle")
	assert_true(
		indicator.get_active_badge_descriptor().is_empty(),
		"leaving Fight early cancels fighting badge immediately"
	)


func test_npc_mood_indicator_anger_spikes_and_sustained_mood() -> void:
	var mom := _spawn_mom()
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	var indicator := machine.get_node("NpcMoodStateIndicator") as Indicator
	indicator.require_nearby_player = false
	indicator.anger_burst_duration_seconds = 2.0

	machine.apply_value_delta({"anger": 35.0}, null, false)
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"anger",
		"broad anger spike triggers timed anger icon"
	)
	assert_eq(
		indicator.get_active_badge_descriptor().get("reason"),
		&"anger_spike",
		"broad anger spike uses spike reason"
	)
	indicator._process(2.1)
	assert_true(
		indicator.get_active_badge_descriptor().is_empty(),
		"sub-threshold anger (35) clears after timed burst expires"
	)

	machine.replace_values({"anger": 65.0}, null, {}, false)
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"anger",
		"sustained high anger (>=55) keeps ambient anger mood visible"
	)
	assert_eq(
		indicator.get_active_badge_descriptor().get("reason"),
		&"mood_anger",
		"replace_values reflects sustained ambient anger mood"
	)
	machine.set_value(&"anger", 0.0, null, false)
	assert_true(
		indicator.get_active_badge_descriptor().is_empty(),
		"clearing broad anger hides mood badge"
	)

	var relationships := root.get_node_or_null("/root/Relationships")
	if relationships != null and relationships.has_method("change_anger"):
		var mock_player := Node2D.new()
		mock_player.add_to_group("player")
		mock_player.set_meta("relationship_id", "mood_test_player")
		add_child_autofree(mock_player)
		relationships.call("change_anger", mom, mock_player, 40.0, "test_anger_spike")
		assert_eq(
			indicator.get_active_badge_descriptor().get("icon_key"),
			&"anger",
			"directed relationship anger spike also surfaces anger icon"
		)
		relationships.call("set_anger", mom, mock_player, 0.0, "test_reset")


func test_npc_mood_indicator_expressive_states_and_ambient_needs() -> void:
	var mom := _spawn_mom()
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	var indicator := machine.get_node("NpcMoodStateIndicator") as Indicator
	indicator.require_nearby_player = false

	var state_expectations := {
		&"Sleep": &"sleep",
		&"Rest": &"rest",
		&"Eat": &"eating",
		&"Work": &"work",
		&"RoutineTask": &"work",
		&"Recreation": &"recreation",
		&"Flee": &"fear",
		&"Downed": &"downed",
		&"Collapse": &"downed",
		&"ReactToEvent": &"emergency",
		&"LookForTalkTarget": &"talking_approach",
		&"InvitePlayer": &"talking_approach",
		&"Talk": &"talking",
	}
	for state_name: StringName in state_expectations.keys():
		_enter_primary_state(machine, state_name)
		var expected_icon: StringName = state_expectations[state_name]
		assert_eq(
			indicator.get_active_badge_descriptor().get("icon_key"),
			expected_icon,
			"state %s shows %s icon" % [String(state_name), String(expected_icon)]
		)

	machine.state_after_move = &"Talk"
	_enter_primary_state(machine, &"MoveToTarget")
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"talking_approach",
		"MoveToTarget toward Talk shows amber talking_approach icon"
	)
	machine.state_after_move = &"Idle"

	_enter_primary_state(machine, &"Idle")
	var talk_state := machine.get_state(&"Talk")
	talk_state.set("approaching_partner", true)
	machine.interaction_overlay = talk_state
	machine.state_changed.emit(&"Talk", &"Idle")
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"talking_approach",
		"Talk overlay while still approaching partner shows amber talking_approach icon"
	)
	talk_state.set("approaching_partner", false)
	indicator._process(0.05)
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"talking",
		"Talk overlay switches to green talking dots once partner is reached"
	)
	machine.interaction_overlay = null
	machine.state_changed.emit(&"Idle", &"Talk")

	_enter_primary_state(machine, &"DisabledDead")
	assert_true(indicator.get_active_badge_descriptor().is_empty(), "DisabledDead hides badge")

	_enter_primary_state(machine, &"Idle")
	machine.scripted_control_claim_token = 99
	indicator.refresh_now()
	assert_true(indicator.get_active_badge_descriptor().is_empty(), "scripted control hides badge")
	machine.scripted_control_claim_token = 0

	machine.set_value(&"hunger", 80.0, null, false)
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"hunger",
		"high hunger in Idle shows hungry drumstick icon"
	)
	machine.set_value(&"hunger", 10.0, null, false)
	machine.set_value(&"sleep_need", 85.0, null, false)
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"sleepy",
		"high sleep_need shows drowsy bed icon instead of sleeping Zzz"
	)
	assert_eq(
		indicator.get_active_badge_descriptor().get("frame_style"),
		MoodIcons.FRAME_STYLE_BUBBLE,
		"sleepy need uses speech/thought bubble"
	)
	_enter_primary_state(machine, &"Sleep")
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"sleep",
		"active Sleep state shows sleeping Zzz icon"
	)
	assert_eq(
		indicator.get_active_badge_descriptor().get("frame_style"),
		MoodIcons.FRAME_STYLE_BUBBLE,
		"active Sleep state keeps speech bubble with tail for Zzz"
	)
	_enter_primary_state(machine, &"Rest")
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"rest",
		"Rest state shows rest tea icon"
	)
	assert_eq(
		indicator.get_active_badge_descriptor().get("frame_style"),
		MoodIcons.FRAME_STYLE_SQUARE,
		"Rest state uses square status badge without tail"
	)
	var rest_visual := indicator.get_visual_node()
	assert_not_null(rest_visual, "NPC mood visual exists during Rest")
	if rest_visual != null:
		assert_eq(
			rest_visual.bubble_sprite.texture,
			MoodIcons.get_square_texture(&"calm"),
			"Rest badge renders calm square backdrop without speech tail"
		)
	_enter_primary_state(machine, &"Idle")
	machine.set_value(&"sleep_need", 5.0, null, false)
	machine.set_value(&"tired", 60.0, null, false)
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"tired",
		"high tired value shows tired icon"
	)
	machine.set_value(&"tired", 0.0, null, false)
	machine.set_value(&"boredom", 80.0, null, false)
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"bored",
		"high boredom value shows bored icon"
	)
	machine.set_value(&"boredom", 0.0, null, false)
	assert_true(indicator.get_active_badge_descriptor().is_empty(), "clearing needs hides badge")


func test_npc_mood_indicator_yields_to_presenter_and_anchors_per_npc() -> void:
	var mom := _spawn_mom()
	var pinkgirl := _spawn_pinkgirl()

	var mom_anchor := MoodIcons.resolve_character_head_anchor(mom, true)
	assert_eq(mom_anchor.x, 0.0, "Mom anchor centers directly over her head")
	assert_true(
		is_equal_approx(mom_anchor.y, -132.0),
		"Mom anchor sits directly over her -114 head top"
	)
	var pink_anchor := MoodIcons.resolve_character_head_anchor(pinkgirl, true)
	assert_eq(pink_anchor.x, 0.0, "PinkGirl anchor centers directly over her head")
	assert_true(
		is_equal_approx(pink_anchor.y, -82.0),
		"PinkGirl anchor fits her -64 head top"
	)
	var pink_col := pinkgirl.get_node("CollisionShape2D") as CollisionShape2D
	assert_true(
		is_equal_approx(pink_col.position.y, -32.0)
		and is_equal_approx((pink_col.shape as CapsuleShape2D).height, 64.0),
		"PinkGirl collision spans her 64px standing sprite height (-64..0)"
	)
	var pink_name := pinkgirl.get_node("NameLabel") as Control
	var pink_hp := pinkgirl.get_node("HPBar") as Control
	var pink_state := pinkgirl.get_node("StateLabel") as Control
	assert_true(
		pink_hp.offset_top >= -90.0
		and pink_state.offset_top >= -110.0
		and pink_name.offset_top >= -130.0,
		"PinkGirl overhead UI sits cleanly near her actual head instead of far above"
	)

	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	var presenter := machine.get_node("NpcFeedbackPresenter") as Presenter
	var indicator := machine.get_node("NpcMoodStateIndicator") as Indicator
	presenter.require_nearby_player = false
	presenter._attach_visual_if_needed(mom.get_instance_id())
	indicator.require_nearby_player = false

	_enter_primary_state(machine, &"Sleep")
	assert_eq(indicator.get_active_badge_descriptor().get("icon_key"), &"sleep")

	presenter.submit_cue(Catalog.create_cue(&"tired_high"))
	assert_true(presenter.is_visual_currently_visible(), "text cue is visible")
	assert_true(
		indicator.get_active_badge_descriptor().is_empty(),
		"ambient/state badge yields while text feedback pill is visible"
	)

	_enter_primary_state(machine, &"Fight")
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"fighting",
		"Fight entry badge bypasses yield to appear immediately upon combat"
	)

	_enter_primary_state(machine, &"Sleep")
	presenter.dismiss_current()
	assert_eq(
		indicator.get_active_badge_descriptor().get("icon_key"),
		&"sleep",
		"state badge returns once text cue dismisses"
	)


func test_player_mood_indicator_states_and_needs() -> void:
	var player := PlayerScene.instantiate()
	add_child_autofree(player)
	var indicator := player.get_node_or_null("PlayerMoodStateIndicator")
	assert_not_null(indicator, "Player has PlayerMoodStateIndicator attached")
	if indicator == null:
		return
	indicator.call("refresh_now")

	var visual := indicator.call("get_visual_node") as Node2D
	assert_not_null(visual, "Player indicator attaches CharacterMoodBadgeVisual")
	if visual != null:
		assert_eq(visual.position.x, 0.0, "Player badge centers directly over player's head")
		assert_true(
			is_equal_approx(visual.position.y, -80.0),
			"Player badge rests directly above player's head height"
		)

	assert_true(
		(indicator.call("get_active_badge_descriptor") as Dictionary).is_empty(),
		"healthy rested player starts without a badge"
	)

	player.hunger = 82.0
	player.hunger_changed.emit(82.0, 62.0)
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("icon_key"),
		&"hunger",
		"hungry player shows hunger icon"
	)

	player.hunger = 15.0
	player.sleep_need = 85.0
	indicator.call("refresh_now")
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("icon_key"),
		&"sleepy",
		"sleepy player shows bed icon instead of sleeping Zzz"
	)
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("frame_style"),
		MoodIcons.FRAME_STYLE_BUBBLE,
		"sleepy player badge uses speech/thought bubble"
	)

	player.active_spot_action = &"sleep"
	indicator.call("refresh_now")
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("icon_key"),
		&"sleep",
		"sleeping player shows sleeping Zzz icon"
	)
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("frame_style"),
		MoodIcons.FRAME_STYLE_BUBBLE,
		"sleeping player keeps speech bubble with tail for Zzz"
	)

	player.active_spot_action = &"rest"
	indicator.call("refresh_now")
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("icon_key"),
		&"rest",
		"resting player shows rest icon"
	)
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("frame_style"),
		MoodIcons.FRAME_STYLE_SQUARE,
		"resting player uses tailless square status badge"
	)

	player.active_spot_action = &"eat"
	indicator.call("refresh_now")
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("icon_key"),
		&"eating",
		"eating player shows eating icon"
	)

	player.is_downed = true
	indicator.call("refresh_now")
	assert_eq(
		(indicator.call("get_active_badge_descriptor") as Dictionary).get("icon_key"),
		&"downed",
		"downed player shows downed dizzy stars"
	)

	player.dead = true
	indicator.call("refresh_now")
	assert_true(
		(indicator.call("get_active_badge_descriptor") as Dictionary).is_empty(),
		"dead player hides mood badge"
	)


func _spawn_mom() -> Node2D:
	var mom := MomScene.instantiate() as Node2D
	add_child_autofree(mom)
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	machine.active = false
	machine.replace_values(
		{"anger": 0.0, "hunger": 20.0, "sleep_need": 10.0, "tired": 0.0, "boredom": 0.0, "bored": 0.0},
		null,
		{},
		false
	)
	var indicator := machine.get_node_or_null("NpcMoodStateIndicator") as Indicator
	if indicator != null:
		indicator.refresh_now()
	return mom


func _spawn_pinkgirl() -> Node2D:
	var pink := PinkGirlScene.instantiate() as Node2D
	add_child_autofree(pink)
	var machine := pink.get_node("NpcStateMachine") as NpcStateMachine
	machine.active = false
	machine.replace_values(
		{"anger": 0.0, "hunger": 20.0, "sleep_need": 10.0, "tired": 0.0, "boredom": 0.0, "bored": 0.0},
		null,
		{},
		false
	)
	var indicator := machine.get_node_or_null("NpcMoodStateIndicator") as Indicator
	if indicator != null:
		indicator.refresh_now()
	return pink


func _enter_primary_state(machine: NpcStateMachine, state_name: StringName) -> void:
	var previous_name: StringName = (
		StringName(machine.current_state.name)
		if machine.current_state != null
		else &""
	)
	var target_state := machine.get_state(state_name)
	if target_state != null:
		machine.state_history = [target_state]
	machine.state_changed.emit(state_name, previous_name)
