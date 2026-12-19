extends SceneTree

const PLAYER := preload("res://player/player.tscn")
const HEALTH_BAR := preload("res://scenes/ui/player_health_bar.tscn")
const MANA_BAR := preload("res://scenes/ui/player_mana_bar.tscn")
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hud := root.get_node("PlayerHud")
	var hp: PlayerStatBar = hud.hpbar
	var mana: PlayerStatBar = hud.mana_bar
	await process_frame
	await process_frame
	_expect(not hud.has_node("Control/HudFrame"), "old combined texture frame is removed")
	_expect(hp.get_parent() == mana.get_parent() and hp != mana, "health and mana are separate editable components")
	_expect(mana.position.y - hp.get_rect().end.y == 4.0, "separate bars remain closely spaced")
	_expect(hp.get_global_rect().end.x < 312 and mana.get_global_rect().end.y < 106, "PC vitals leave needs/level and knockout space intact")
	_expect(hp.mouse_filter == Control.MOUSE_FILTER_IGNORE and mana.mouse_filter == Control.MOUSE_FILTER_IGNORE, "vitals cannot intercept gameplay clicks")
	hud.setup_hp(80.0, 60.0)
	_expect(is_equal_approx(hp.get_fill_ratio(), 0.75) and hp.value_label.text == "60 / 80", "health fill and label use actual maximum")
	hp.max_value = 120.0
	_expect(is_equal_approx(hp.get_fill_ratio(), 0.5) and is_equal_approx(hp._trail_ratio, 0.5), "maximum-only edits rebase loss trail instead of leaving phantom health")
	hp.max_value = 80.0
	hud.set_hp(-50.0)
	_expect(hp.value == 0.0 and hp.get_fill_ratio() == 0.0, "negative health clamps empty")
	hud.set_hp(999.0)
	_expect(hp.value == 80.0 and hp.get_fill_ratio() == 1.0, "overheal clamps full")
	hud.setup_hp(0.0, 0.0)
	_expect(hp.get_fill_ratio() == 0.0 and hp.value_label.text == "0 / 0", "zero maximum is safe")
	_expect(hud.is_mana_locked() and mana.value_label.text == "SEALED", "mana bar starts sealed before Magic Class unlock")
	root.get_node("ProgressionSystem").unlock_magic_for_testing(true)
	hud.setup_mana(600.0, 0.0, 450.0)
	_expect(mana.value_label.text == "0 / 600" and mana.reserve_label.text == "RES 450", "charge and reserve have independent values")
	_expect(mana.get_fill_ratio() == 0.0 and is_equal_approx(mana.get_reserve_ratio(), 0.75), "empty charge does not hide stored mana")
	for entry: Array in [[0.0, 0], [200.0, 1], [400.0, 2], [600.0, 3]]:
		hud.set_mana(entry[0])
		_expect(hud.current_mana_attack_tier == entry[1], "mana thirds preserve existing attack tiers")
		_expect(mana.fill_color == hud._get_mana_attack_color(entry[1]), "each charge tier retains its color cue")
	hud.set_mana_2(120.0)
	_expect(is_equal_approx(mana.get_reserve_ratio(), 0.2), "reserve changes update its separate rail")
	_expect(mana.marker_ratios.size() == 2, "charge displays the two third thresholds")

	# Standalone scenes preview without a player, and styling is instance-local.
	var preview: PlayerStatBar = HEALTH_BAR.instantiate()
	root.add_child(preview)
	preview.position = Vector2(20, 200)
	preview.custom_minimum_size.x = 220.0
	preview.size.x = 420.0
	preview.max_value = 12.5
	preview.value = 6.25
	preview.number_decimals = 2
	preview.fill_color = Color.PINK
	preview.track_height = 14.0
	preview.title = "PREVIEW"
	await process_frame
	_expect(is_equal_approx(preview.get_fill_ratio(), 0.5), "standalone value edits immediately update the ratio")
	_expect(preview.value_label.text == "6.25 / 12.50" and preview.title_label.text == "PREVIEW", "decimal and title edits immediately update text")
	_expect(is_equal_approx(preview.get_track_rect().size.x, 408.0) and preview.get_track_rect().size.y == 14.0, "track follows width and height without fixed textures")
	_expect(hp.fill_color != Color.PINK, "styling one instance does not mutate the live HUD")
	preview.min_value = 5.0
	preview.max_value = 15.0
	preview.value = 10.0
	_expect(is_equal_approx(preview.get_fill_ratio(), 0.5), "nonzero range minima are represented accurately")
	preview.show_values = false
	_expect(not preview.value_label.visible, "number labels can be hidden independently of the fill")
	preview.free()

	# Exercise the unchanged real gameplay -> HUD binding, not only setters.
	var player: Player = PLAYER.instantiate()
	root.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.take_damage(3.0)
	_expect(hp.value == player.hp and hp.max_value == player.max_hp, "real damage updates the new health meter")
	player.clear_mana_charge()
	player.charge_mana(100.0)
	_expect(mana.value == player.mana_amount, "real attack charge updates the main mana track")
	player.spend_mana_2(250.0)
	_expect(mana.reserve.value == player.mana_2_amount and mana.value == player.mana_amount, "real spending updates reserve and clamps charge together")
	player.update_mana_2_charge(1.0)
	_expect(mana.reserve.value == player.mana_2_amount, "real recharge updates stored mana")
	player.free()
	await process_frame
	if failures.is_empty():
		print("PLAYER_VITALS_HUD_RUNTIME_OK")
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
