extends SceneTree

## Headless runtime verification for Magical Skillset Loadout switching:
## - 4 loadout slots ([1]-[4]) auto-populating Earth (Slot 1) and Fire (Slot 2) on unlock
## - Custom Hybrid loadout editing in Slot 3 & empty Slot 4 behavior
## - Hotkeys 1-4 (magic_loadout_1..4) and Q/LB (cycle_magic_loadout) with awakening & NPC talk guards
## - In-world diegetic MagicLoadoutSwitchCue on Player + bottom-right MagicLoadoutHudWidget + Mana Bar tint
## - Elemental spell dispatch (Earth Projectile/Wall/Burst vs Fireball/Flame Pillar/Meteor Storm)
## - Abilities Tab loadout bar, one-click equip/unequip, tree slot badges, and 754x496 fit
## - SaveSystem round-trip persistence + legacy v2 backfill compatibility

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://ui/pause/pause_menu.tscn")
const TEST_SAVE_SLOT := "magic_loadout_switching_runtime_test"

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	await process_frame

	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	var hud := root.get_node_or_null("PlayerHud")
	var saves := root.get_node_or_null("SaveSystem") as GameSaveSystem

	_expect(progression != null, "ProgressionSystem autoload exists")
	_expect(hud != null, "PlayerHud autoload exists")
	_expect(saves != null, "SaveSystem autoload exists")
	if progression == null or hud == null or saves == null:
		_finish()
		return

	saves.delete_save(TEST_SAVE_SLOT)

	await _test_auto_equip_hotkeys_hud_and_switch_cue(progression, hud)
	await _test_elemental_casting_and_hybrid_loadout(progression, hud)
	await _test_mana_clone_loadout_equip_and_cast(progression)
	await _test_abilities_tab_loadout_editor_and_badges(progression)
	await _test_abilities_menu_full_arrow_reachability(progression)
	await _test_save_load_round_trip_and_legacy_backfill(progression, saves)

	saves.delete_save(TEST_SAVE_SLOT)
	progression.reset_progression(false)
	await process_frame
	_finish()


func _test_auto_equip_hotkeys_hud_and_switch_cue(
	progression: GameProgressionSystem,
	hud: Node
) -> void:
	progression.reset_progression(false)
	var world := Node2D.new()
	world.name = "MagicLoadoutTestWorld"
	root.add_child(world)
	current_scene = world

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(180.0, 300.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	# 1. Pre-awakening: HUD loadout dock hidden & hotkeys blocked.
	var hud_before: Dictionary = hud.call("get_magic_loadout_hud_state")
	_expect(not bool(hud_before.get("visible", true)), "MagicLoadoutHudWidget is hidden before Mana Awakening")
	var ev_2 := InputEventAction.new()
	ev_2.action = &"magic_loadout_2"
	ev_2.pressed = true
	_expect(not player._handle_magic_loadout_input(ev_2), "loadout hotkey 2 is blocked before Mana Awakening")

	# 2. Verify InputMap actions exist for 1-4 and Q cycle.
	for action_name in [&"magic_loadout_1", &"magic_loadout_2", &"magic_loadout_3", &"magic_loadout_4", &"cycle_magic_loadout"]:
		_expect(InputMap.has_action(action_name), "InputMap registers action '%s'" % String(action_name))

	# 3. Awaken mana & unlock Earth I-II + Fire I-II; verify auto-equip into Slots 1 and 2.
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0)
	progression.add_skill_xp(ProgressionIds.DOMAIN_MAGIC, 140)
	progression.add_ability_points(10, &"test.loadouts")
	for book_id in [
		ProgressionIds.BOOK_EARTH_PROJECTILE,
		ProgressionIds.BOOK_EARTH_WALL,
		ProgressionIds.BOOK_EARTH_BURST,
		ProgressionIds.BOOK_FIRE_1,
		ProgressionIds.BOOK_FIRE_2,
		ProgressionIds.BOOK_FIRE_3,
	]:
		progression.discover_book(book_id)

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE), "unlock Earth I")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_EARTH_WALL), "unlock Earth II")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_1), "unlock Fire I")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_2), "unlock Fire II")
	await process_frame

	var slot1 := progression.get_magic_loadout(0)
	var slot2 := progression.get_magic_loadout(1)
	var slot3 := progression.get_magic_loadout(2)
	_expect(StringName(slot1.get("element_id", &"")) == ProgressionIds.MAGIC_ELEMENT_EARTH, "Slot 1 auto-equips Earth spells")
	_expect(int(slot1.get("max_tier", 0)) == 2, "Slot 1 max tier reflects unlocked Earth II")
	_expect(StringName(slot2.get("element_id", &"")) == ProgressionIds.MAGIC_ELEMENT_FIRE, "Slot 2 auto-equips Fire spells")
	_expect(int(slot2.get("max_tier", 0)) == 2, "Slot 2 max tier reflects unlocked Fire II")
	_expect(not bool(slot3.get("has_any_spell", true)), "Slot 3 starts empty for custom mixes")

	var hud_awake: Dictionary = hud.call("get_magic_loadout_hud_state")
	_expect(bool(hud_awake.get("visible", false)), "MagicLoadoutHudWidget shows once Mana is awakened")
	_expect(int(hud_awake.get("active_slot_index", -1)) == 0, "HUD starts on Slot 1 (Earth)")
	_expect(String(hud_awake.get("active_display_name", "")) == "EARTH", "HUD displays active EARTH skillset")

	# 4. Press hotkey 2 -> switches to Fire, spawns diegetic MagicLoadoutSwitchCue, flashes HUD, tints Mana Bar.
	_expect(player._handle_magic_loadout_input(ev_2), "pressing hotkey 2 switches to Loadout 2 (Fire)")
	await process_frame
	_expect(progression.get_active_magic_loadout_index() == 1, "active loadout is now Slot 2")
	var cue := player.get_node_or_null("MagicLoadoutSwitchCue") as MagicLoadoutSwitchCue
	_expect(cue != null and cue.display_name == "FIRE" and cue.hotkey_label == "2", "diegetic in-world switch cue spawns on Player with [2] FIRE")
	var hud_fire: Dictionary = hud.call("get_magic_loadout_hud_state")
	_expect(int(hud_fire.get("active_slot_index", -1)) == 1 and String(hud_fire.get("active_display_name", "")) == "FIRE", "HUD updates immediately to [2] FIRE")
	_expect(bool(hud_fire.get("flash_active", false)), "HUD triggers switch flash animation")

	# Mana bar charge color reflects Fire element and syncs live charge tier onto HUD widget.
	hud.call("set_mana", player.max_mana / 3.0)
	var hud_fire_charged: Dictionary = hud.call("get_magic_loadout_hud_state")
	_expect(int(hud_fire_charged.get("charge_tier", 0)) == 1, "HUD syncs live Tier 1 charge glow")
	_expect(hud.mana_bar.fill_color == hud.MANA_FIRE_SPECIAL_1_COLOR, "Mana Bar uses Fire elemental charge tint when Fire loadout is active")

	# 5. Press Q (cycle_magic_loadout) -> wraps cleanly from Slot 2 -> Slot 1, skipping empty Slots 3 & 4!
	var ev_q := InputEventAction.new()
	ev_q.action = &"cycle_magic_loadout"
	ev_q.pressed = true
	_expect(player._handle_magic_loadout_input(ev_q), "pressing Q cycles to next populated loadout")
	await process_frame
	_expect(progression.get_active_magic_loadout_index() == 0, "Q skips empty slots 3 & 4 and wraps cleanly back to Slot 1 (Earth)")
	hud.call("set_mana", player.max_mana / 3.0)
	_expect(hud.mana_bar.fill_color == hud.MANA_ATTACK_SPECIAL_1_COLOR, "Mana Bar restores Earth charge palette when switched back to Slot 1")

	# 6. Auto-hide: after releasing mana charge and idling past delay + fade, HUD spell dock disappears cleanly!
	var widget := hud.call("get_magic_loadout_widget") as MagicLoadoutHudWidget
	_expect(widget != null and widget.auto_hide_enabled, "MagicLoadoutHudWidget auto-hide is enabled by default")
	if widget != null:
		hud.call("set_mana", player.max_mana / 3.0)
		_expect(widget.visible and is_equal_approx(widget.modulate.a, 1.0), "charging mana wakes and holds HUD spell dock visible")
		widget._process(widget.auto_hide_delay_seconds + widget.fade_out_seconds + 1.0)
		_expect(widget.visible, "HUD spell dock stays visible while player is actively charging mana")
		hud.call("set_mana", 0.0)
		widget._process(widget.auto_hide_delay_seconds + 0.05)
		widget._process(widget.fade_out_seconds + 0.1)
		_expect(not widget.visible and is_equal_approx(widget.modulate.a, 0.0), "HUD spell dock fades out and hides automatically after idle period")
		# Switching loadouts immediately brings it back!
		player._handle_magic_loadout_input(ev_2)
		_expect(widget.visible and is_equal_approx(widget.modulate.a, 1.0), "pressing loadout hotkey immediately reveals HUD spell dock again")
		player._handle_magic_loadout_input(ev_q)

	# 7. Conflict safety: when NPC talk menu is open, keys 1-4 MUST yield to NPC talk choices!
	var talk_interactor := player.get_node_or_null("NpcTalkInteractor")
	if talk_interactor != null:
		talk_interactor.set("active_menu", &"talk")
		_expect(not player._handle_magic_loadout_input(ev_2), "keys 1-4 yield to NPC Talk menu when interaction UI is open")
		_expect(progression.get_active_magic_loadout_index() == 0, "loadout stays unchanged while NPC Talk menu is open")
		talk_interactor.set("active_menu", &"")

	world.queue_free()
	await process_frame


func _test_elemental_casting_and_hybrid_loadout(
	progression: GameProgressionSystem,
	_hud: Node
) -> void:
	var world := Node2D.new()
	world.name = "ElementalCastingWorld"
	root.add_child(world)
	current_scene = world

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(200.0, 300.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	# Unlock Fire III too so Slot 2 has Tier 3 while Slot 1 only has Earth I-II!
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_3), "unlock Fire III")

	# Slot 1 (Earth I-II): max charge caps at 2/3, Tier 1 casts earth_projectile.
	progression.set_active_magic_loadout(0)
	_expect(is_equal_approx(player.get_max_chargeable_mana(), player.max_mana * 2.0 / 3.0), "Earth Slot 1 caps charge at Tier 2 (200)")
	var sp1 := player.get_node("States/SpecialAttack1") as PlayerSpecialAttack
	var sp2 := player.get_node("States/SpecialAttack2") as PlayerSpecialAttack
	var sp3 := player.get_node("States/SpecialAttack3") as PlayerSpecialAttack
	_expect(sp1.get_spell_ability_id() == ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE, "Slot 1 Tier 1 resolves Earth Projectile")
	_expect(sp1.get_active_spell_element() == ProgressionIds.MAGIC_ELEMENT_EARTH, "Slot 1 Tier 1 element is earth")
	_expect(not sp3.is_spell_unlocked(), "Slot 1 Tier 3 stays unavailable when Earth III is not yet unlocked")

	sp1.enter()
	sp1.spawn_tier_1_projectile()
	var earth_proj := _find_child_of_type(world, PlayerSpecialAttackProjectile) as PlayerSpecialAttackProjectile
	_expect(earth_proj != null and earth_proj.spell_element == ProgressionIds.MAGIC_ELEMENT_EARTH, "Earth Slot 1 spawns an Earth projectile")
	if earth_proj != null:
		earth_proj.queue_free()

	# Switch to Slot 2 (Fire I-III): max charge expands to full 3/3, Tier 1 spawns Fireball, Tier 2 Flame Pillar, Tier 3 Meteor Storm!
	progression.set_active_magic_loadout(1)
	_expect(is_equal_approx(player.get_max_chargeable_mana(), player.max_mana), "Fire Slot 2 allows full Tier 3 charge (300)")
	_expect(sp1.get_spell_ability_id() == ProgressionIds.ABILITY_SPELL_FIRE_1, "Slot 2 Tier 1 resolves Fire I: Fireball")
	_expect(sp2.get_spell_ability_id() == ProgressionIds.ABILITY_SPELL_FIRE_2, "Slot 2 Tier 2 resolves Fire II: Flame Pillar")
	_expect(sp3.get_spell_ability_id() == ProgressionIds.ABILITY_SPELL_FIRE_3, "Slot 2 Tier 3 resolves Fire III: Meteor Storm")
	_expect(sp3.is_spell_unlocked(), "Slot 2 Tier 3 is ready to cast")

	sp1.enter()
	sp1.spawn_tier_1_projectile()
	var fire_proj := _find_child_of_type(world, PlayerSpecialAttackProjectile) as PlayerSpecialAttackProjectile
	_expect(fire_proj != null and fire_proj.spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and fire_proj.spell_id == &"fire_bolt", "Fire Slot 2 spawns a Fireball projectile with fire element")
	if fire_proj != null:
		fire_proj.queue_free()

	sp2.enter()
	sp2.spawn_tier_2_wall()
	var fire_wall := _find_child_of_type(world, PlayerSpecialAttackWall) as PlayerSpecialAttackWall
	_expect(fire_wall != null and fire_wall.spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and fire_wall.spell_id == &"flame_pillar", "Fire Slot 2 spawns a Flame Pillar wall with fire element")
	if fire_wall != null:
		var pillar_start_pos := fire_wall.global_position
		_expect(fire_wall.is_static_pillar() and is_zero_approx(fire_wall.speed), "Fire II Flame Pillar is static (no horizontal projectile movement)")
		_expect(absf(pillar_start_pos.x - player.global_position.x) >= 60.0, "Fire II Flame Pillar is invoked at a distance ahead of the player")
		var h_before := fire_wall.current_size.y
		fire_wall._physics_process(0.12)
		_expect(is_equal_approx(fire_wall.global_position.x, pillar_start_pos.x), "Fire II Flame Pillar stays statically planted after stepping physics")
		_expect(fire_wall.current_size.y > h_before, "Fire II Flame Pillar grows bottom-up from the ground")
		fire_wall.queue_free()

	sp3.enter()
	sp3.spawn_tier_3_burst()
	var fire_burst := _find_child_of_type(world, PlayerSpecialAttackBurst) as PlayerSpecialAttackBurst
	_expect(fire_burst != null and fire_burst.spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and fire_burst.spell_id == &"meteor_storm", "Fire Slot 2 spawns a Meteor Storm burst with fire element")
	if fire_burst != null:
		var found_grounded_explosion := false
		for child in world.get_children():
			if child is PixelFxPlayer and (child as PixelFxPlayer).current_effect_id == &"explosions/big-explosion":
				found_grounded_explosion = (child as PixelFxPlayer).global_position.y >= player.global_position.y
				break
		_expect(found_grounded_explosion, "Fire III big-explosion is grounded at floor baseline rather than floating high")
		fire_burst.queue_free()

	# Build a Custom Hybrid Loadout in Slot 3: Fire I + Earth II!
	_expect(progression.equip_spell_in_loadout(2, ProgressionIds.ABILITY_SPELL_FIRE_1), "equip Fire I into Slot 3")
	_expect(progression.equip_spell_in_loadout(2, ProgressionIds.ABILITY_SPELL_EARTH_WALL), "equip Earth II into Slot 3")
	progression.set_active_magic_loadout(2)
	var slot3 := progression.get_active_magic_loadout()
	_expect(StringName(slot3.get("element_id", &"")) == ProgressionIds.MAGIC_ELEMENT_HYBRID, "mixed Fire + Earth loadout classifies as HYBRID")
	_expect(String(slot3.get("display_name", "")) == "HYBRID", "mixed loadout displays HYBRID")
	_expect(sp1.get_active_spell_element() == ProgressionIds.MAGIC_ELEMENT_FIRE, "Hybrid Slot 3 Tier 1 casts Fire")
	_expect(sp2.get_active_spell_element() == ProgressionIds.MAGIC_ELEMENT_EARTH, "Hybrid Slot 3 Tier 2 casts Earth")

	# Empty Slot 4 caps charge at awakened feel (0.28) and casts no spell.
	progression.set_active_magic_loadout(3)
	_expect(is_equal_approx(player.get_max_chargeable_mana(), player.max_mana * 0.28), "empty Slot 4 caps charge below Tier 1")
	_expect(not sp1.is_spell_unlocked(), "empty Slot 4 cannot cast Tier 1")

	world.queue_free()
	await process_frame


func _test_mana_clone_loadout_equip_and_cast(progression: GameProgressionSystem) -> void:
	var clone_sys := root.get_node_or_null("PlayerCloneSystem") as PlayerCloneManager
	if clone_sys == null:
		_expect(false, "PlayerCloneSystem exists for Mana Clone loadout test")
		return
	clone_sys.reset_state(false)

	var world := Node2D.new()
	world.name = "ManaCloneLoadoutWorld"
	world.scene_file_path = "res://scenes/testscenes/realhometest.tscn"
	root.add_child(world)
	current_scene = world

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(200.0, 300.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 50)
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_CLONE), "Mana Clone unlocks cleanly")
	# Equip Mana Clone into Slot 4 (Tier I) and verify casting via Tier 1 Z-charge summons & dismisses clone.
	_expect(progression.equip_spell_in_loadout(3, ProgressionIds.ABILITY_MANA_CLONE), "Mana Clone equips into Loadout Slot 4 (Tier I)")
	progression.set_active_magic_loadout(3)
	var slot4 := progression.get_active_magic_loadout()
	_expect(StringName(slot4.get("element_id", &"")) == ProgressionIds.MAGIC_ELEMENT_ARCANE and String(slot4.get("display_name", "")) == "CLONE", "pure Mana Clone loadout classifies as CLONE")

	var idle := player.get_node("States/Idle") as PlayerState
	var sp1 := player.get_node("States/SpecialAttack1") as PlayerSpecialAttack
	player.mana_2_amount = player.get_effective_max_mana()
	player.mana_amount = player.max_mana / 3.0
	var next_state := idle.get_special_attack_release_state()
	_expect(next_state == sp1, "releasing Tier 1 charge with Mana Clone equipped enters SpecialAttack1")
	sp1.enter()
	sp1.spawn_tier_1_projectile()
	await process_frame
	_expect(clone_sys.is_active() and clone_sys.get_live_clone() != null, "casting equipped Mana Clone via Z summons live PlayerClone")

	# Casting again dismisses it cleanly.
	sp1.enter()
	sp1.spawn_tier_1_projectile()
	await process_frame
	_expect(not clone_sys.is_active(), "re-casting equipped Mana Clone dismisses it cleanly")

	progression.clear_magic_loadout(3, true)
	clone_sys.reset_state(false)
	world.queue_free()
	await process_frame


func _test_abilities_tab_loadout_editor_and_badges(progression: GameProgressionSystem) -> void:
	var menu := PAUSE_MENU_SCENE.instantiate() as PauseMenu
	root.add_child(menu)
	menu.show_menu()
	menu.show_abilities_page()
	menu.select_ability_realm(&"magic")
	await process_frame

	var shell := menu.get_node("PauseRoot/Center/MenuShell") as Control
	_expect(shell.size.x <= 754.0 and shell.size.y <= 496.0, "Pause Menu with AbilityLoadoutBar stays within 754x496 viewport (got %s)" % str(shell.size))

	var loadout_snap := menu.get_ability_loadout_snapshot()
	_expect(bool(loadout_snap.get("bar_visible", false)), "AbilityLoadoutBar is visible once mana is awakened")
	_expect((loadout_snap.get("slot_button_texts", []) as Array).size() == 4, "AbilityLoadoutBar exposes all 4 loadout slot buttons")

	# Press key 4 inside Abilities tab -> switches active/edited loadout to Slot 4.
	var key4 := InputEventAction.new()
	key4.action = &"magic_loadout_4"
	key4.pressed = true
	menu._unhandled_input(key4)
	_expect(progression.get_active_magic_loadout_index() == 3, "pressing 4 inside Abilities tab switches edited loadout to Slot 4")

	# Select unlocked Earth I and click AbilityEquipButton -> equips into Slot 4!
	menu.select_ability_node(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
	var insp_before := menu.get_ability_inspector_snapshot()
	_expect(bool(insp_before.get("equip_visible", false)) and not bool(insp_before.get("equip_disabled", true)), "AbilityEquipButton appears for unlocked spell node")
	_expect("EQUIP TO [4]" in String(insp_before.get("equip_text", "")), "equip button targets active Slot 4")
	menu.ability_equip_button.pressed.emit()
	_expect(progression.is_spell_equipped_in_loadout(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE, 3), "clicking Equip slots Earth I into Loadout 4")

	var insp_after := menu.get_ability_inspector_snapshot()
	_expect("UNEQUIP FROM [4]" in String(insp_after.get("equip_text", "")), "button toggles to UNEQUIP FROM [4] once slotted")

	# Verify tree canvas renders top-left slot badge on equipped spell node.
	var earth1_btn := menu.get_ability_node_button(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
	var badge_lbl := earth1_btn.get_node_or_null("LoadoutBadgeLabel") as Label if earth1_btn != null else null
	_expect(badge_lbl != null and "4" in badge_lbl.text, "AbilityTreeCanvas renders equipped loadout slot micro-badge on spell node")

	# Clear Slot 4 via CLR button.
	menu.loadout_clear_button.pressed.emit()
	_expect(not bool(progression.get_magic_loadout(3).get("has_any_spell", true)), "CLR button clears active loadout slot")

	menu.queue_free()
	await process_frame


func _test_abilities_menu_full_arrow_reachability(progression: GameProgressionSystem) -> void:
	# Verify 100% of visible interactive controls on the Abilities page are reachable
	# using ONLY the 4 arrow keys (via Godot focus_neighbor_* graph), starting from AbilitiesButton!
	progression.set_active_magic_loadout(0)
	var menu := PAUSE_MENU_SCENE.instantiate() as PauseMenu
	root.add_child(menu)
	menu.show_menu()
	menu.show_abilities_page()
	await process_frame

	for realm: StringName in [&"all", &"magic", &"field", &"social"]:
		menu.select_ability_realm(realm)
		await process_frame
		# Select an unlocked spell when available so AbilityEquipButton is also tested in-graph.
		if realm in [&"all", &"magic"]:
			menu.select_ability_node(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
			await process_frame

		var expected_controls: Array[Control] = []
		expected_controls.append(menu.abilities_button)
		for tab: Button in [menu.ability_tab_all, menu.ability_tab_magic, menu.ability_tab_field, menu.ability_tab_social]:
			if tab != null and tab.visible:
				expected_controls.append(tab)
		for child in menu.ability_tree_canvas.get_children():
			if child is Button and child.visible:
				expected_controls.append(child as Control)
		if menu.ability_equip_button != null and menu.ability_equip_button.visible and not menu.ability_equip_button.disabled:
			expected_controls.append(menu.ability_equip_button)
		if menu.ability_unlock_button != null and menu.ability_unlock_button.visible and not menu.ability_unlock_button.disabled:
			expected_controls.append(menu.ability_unlock_button)
		if menu.ability_loadout_bar != null and menu.ability_loadout_bar.visible:
			for btn: Button in [
				menu.loadout_slot_button_1,
				menu.loadout_slot_button_2,
				menu.loadout_slot_button_3,
				menu.loadout_slot_button_4,
				menu.loadout_tier_button_1,
				menu.loadout_tier_button_2,
				menu.loadout_tier_button_3,
				menu.loadout_clear_button,
			]:
				if btn != null and btn.visible and not btn.disabled:
					expected_controls.append(btn)

		var visited: Dictionary = {}
		var queue: Array[Control] = [menu.abilities_button]
		visited[menu.abilities_button.get_instance_id()] = true
		while not queue.is_empty():
			var cur: Control = queue.pop_front()
			for neighbor_path: NodePath in [
				cur.focus_neighbor_left,
				cur.focus_neighbor_right,
				cur.focus_neighbor_top,
				cur.focus_neighbor_bottom,
			]:
				if neighbor_path.is_empty():
					continue
				var nxt := cur.get_node_or_null(neighbor_path) as Control
				if nxt == null or not nxt.visible:
					continue
				if nxt is BaseButton and (nxt as BaseButton).disabled:
					continue
				var nid := nxt.get_instance_id()
				if not visited.has(nid):
					visited[nid] = true
					queue.append(nxt)

		var unreachable_names: Array[String] = []
		for ctrl in expected_controls:
			if not visited.has(ctrl.get_instance_id()):
				unreachable_names.append(ctrl.name)
		_expect(
			unreachable_names.is_empty(),
			"Realm '%s': 100%% of Abilities controls reachable with arrows alone (unreachable: %s)" % [String(realm), ", ".join(unreachable_names)]
		)

		# Also verify we can navigate from the bottom Loadout Bar back to AbilitiesButton!
		var bar_btn := menu.loadout_slot_button_1
		if bar_btn != null and bar_btn.visible:
			var back_from_bar := bar_btn.get_node_or_null(bar_btn.focus_neighbor_left)
			_expect(back_from_bar == menu.abilities_button, "Realm '%s': Left from Loadout [1] returns to AbilitiesButton" % String(realm))

	# Verify moving RIGHT from Fire III goes straight to Inspector (never jumps 3 rows up to Mana Efficiency!).
	menu.select_ability_realm(&"magic")
	menu.select_ability_node(ProgressionIds.ABILITY_SPELL_FIRE_3)
	await process_frame
	var fire3_btn := menu.get_ability_node_button(ProgressionIds.ABILITY_SPELL_FIRE_3)
	_expect(
		fire3_btn != null and fire3_btn.get_node_or_null(fire3_btn.focus_neighbor_right) == menu.ability_equip_button,
		"Right arrow from Fire III steps cleanly into Inspector Equip button (never jumps up to Mana Control)"
	)

	menu.queue_free()
	await process_frame


func _test_save_load_round_trip_and_legacy_backfill(
	progression: GameProgressionSystem,
	saves: GameSaveSystem
) -> void:
	# Active slot = 2 (Hybrid: Fire I + Earth II).
	progression.set_active_magic_loadout(2)
	var saved_data := progression.get_save_data()
	_expect(int(saved_data.get("active_magic_loadout_index", -1)) == 2, "get_save_data persists active_magic_loadout_index")
	_expect((saved_data.get("magic_loadouts", []) as Array).size() == 4, "get_save_data persists all 4 magic_loadouts")

	# Reset and restore via apply_save_data.
	progression.reset_progression(false)
	_expect(progression.get_active_magic_loadout_index() == 0, "reset clears active loadout back to Slot 1")
	progression.apply_save_data(saved_data)
	_expect(progression.get_active_magic_loadout_index() == 2, "apply_save_data restores active Slot 3 (Hybrid)")
	var restored_slot3 := progression.get_active_magic_loadout()
	var tiers: Dictionary = restored_slot3.get("tiers", {})
	_expect(StringName(tiers.get(1, &"")) == ProgressionIds.ABILITY_SPELL_FIRE_1, "Slot 3 Tier 1 Fire I restored")
	_expect(StringName(tiers.get(2, &"")) == ProgressionIds.ABILITY_SPELL_EARTH_WALL, "Slot 3 Tier 2 Earth II restored")

	# Verify backwards compatibility with legacy v2 save lacking magic_loadouts.
	var legacy_v2 := saved_data.duplicate(true)
	legacy_v2["version"] = 2
	legacy_v2.erase("magic_loadouts")
	legacy_v2.erase("active_magic_loadout_index")
	progression.apply_save_data(legacy_v2)
	_expect(StringName(progression.get_magic_loadout(0).get("element_id", &"")) == ProgressionIds.MAGIC_ELEMENT_EARTH, "legacy v2 save backfills Earth spells into Slot 1")
	_expect(StringName(progression.get_magic_loadout(1).get("element_id", &"")) == ProgressionIds.MAGIC_ELEMENT_FIRE, "legacy v2 save backfills Fire spells into Slot 2")


func _find_child_of_type(parent: Node, script_type: Variant) -> Node:
	for child in parent.get_children():
		if not child.is_queued_for_deletion() and is_instance_of(child, script_type):
			return child
	return null


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("MAGIC_LOADOUT_SWITCHING_RUNTIME_OK")
		quit(0)
		return
	for f in _failures:
		push_error("FAIL: %s" % f)
	quit(1)
