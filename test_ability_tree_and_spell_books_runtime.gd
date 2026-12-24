extends SceneTree

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://ui/pause/pause_menu.tscn")
const PICKUP_SCENE: PackedScene = preload("res://scenes/instances/spell_book_pickup.tscn")
const INVENTORY_SCREEN_SCENE: PackedScene = preload("res://ui/inventory/player_inventory_screen.tscn")
const TOME_PROJECTILE: ItemDefinition = preload("res://data/items/books/tome_earth_projectile.tres")
const TOME_WALL: ItemDefinition = preload("res://data/items/books/tome_earth_wall.tres")
const TOME_BURST: ItemDefinition = preload("res://data/items/books/tome_earth_burst.tres")
const TEST_SAVE_SLOT := "ability_tree_runtime_test"

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	await process_frame
	var progression := root.get_node("ProgressionSystem") as GameProgressionSystem
	var hud := root.get_node("PlayerHud")
	var saves := root.get_node("SaveSystem") as GameSaveSystem
	saves.delete_save(TEST_SAVE_SLOT)

	await _test_blocked_mana_default_state(progression, hud)
	await _test_magic_class_unlocks_mana_and_unseals_hud(progression, hud)
	await _test_book_discovery_shrouding_and_ui(progression, hud)
	await _test_ability_points_prerequisites_passives_and_spell_gating(progression, hud)
	await _test_expanded_skill_tree_icons_mana_vessels_field_and_trade(progression, hud)
	await _test_save_and_load_persistence(progression, hud, saves)

	saves.delete_save(TEST_SAVE_SLOT)
	progression.reset_progression(false)
	await process_frame

	if failures.is_empty():
		print("ABILITY_TREE_AND_SPELL_BOOKS_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error("FAIL: %s" % failure)
		quit(1)


func _test_blocked_mana_default_state(progression: GameProgressionSystem, hud: Node) -> void:
	progression.reset_progression(false)
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player := PLAYER_SCENE.instantiate() as Player
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	_expect(not progression.is_mana_awakened(), "fresh game starts with mana sealed")
	_expect(progression.get_ability_points() == 0, "fresh game starts with 0 Ability Points")
	_expect(progression.get_max_unlocked_spell_tier() == 0, "fresh game has no unlocked spell tiers")
	_expect(hud.is_mana_locked(), "HUD mana bar starts locked")
	_expect(is_zero_approx(hud.get_mana_unlocked_ratio()), "fresh HUD mana bar starts at 0% unlocked width")
	_expect(hud.mana_bar.has_locked_portion(), "fresh HUD mana bar displays locked region and padlock")
	_expect(is_zero_approx(hud.mana_bar.get_unlocked_track_rect().size.x) and hud.mana_bar.get_locked_track_rect().size.x > 0.0, "fresh HUD mana bar has zero unlocked width and full locked width")
	_expect(hud.mana_bar.locked and hud.mana_bar.value_label.text == "SEALED", "HUD mana bar displays SEALED indicator")
	_expect(not hud.mana_bar.reserve_label.visible, "HUD hides reserve readout while sealed")
	_expect(is_zero_approx(hud.mana_bar.get_fill_ratio()) and is_zero_approx(hud.mana_bar.get_reserve_ratio()), "locked HUD mana bar reports 0 usable fill")
	_expect(is_zero_approx(player.mana_amount) and is_zero_approx(player.mana_2_amount), "sealed player starts with 0 active and reserve mana")

	player.update_mana_2_charge(2.0)
	_expect(is_zero_approx(player.mana_2_amount), "sealed player blocks reserve mana regen")

	Input.action_press("attack")
	player.update_mana_charge(2.0)
	Input.action_release("attack")
	_expect(is_zero_approx(player.mana_amount), "sealed player blocks mana charging via update_mana_charge")

	player.charge_mana(150.0)
	_expect(is_zero_approx(player.mana_amount), "sealed player blocks direct charge_mana")

	player.mana_amount = 300.0
	var idle := player.get_node("States/Idle") as PlayerState
	_expect(idle.get_special_attack_release_state() == null, "sealed player blocks special attack release")
	_expect(is_zero_approx(player.mana_amount), "blocked special attack release clears transient charge")

	world.queue_free()
	await process_frame


func _test_magic_class_unlocks_mana_and_unseals_hud(progression: GameProgressionSystem, hud: Node) -> void:
	# Path A: 1 minute of Magic Class time XP unlocks basic_magic and unseals HUD.
	progression.reset_progression(false)
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player := PLAYER_SCENE.instantiate() as Player
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	var awakened_count := [0]
	var on_awakened := func() -> void: awakened_count[0] = int(awakened_count[0]) + 1
	progression.mana_awakened.connect(on_awakened)

	_expect(progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0, {"tags": ["class"]}), "Magic Class time reward applies")
	_expect(progression.is_mana_awakened(), "Magic Class XP milestone auto-unlocks basic_magic")
	_expect(int(awakened_count[0]) == 1, "mana_awakened signal emits once on awakening")
	_expect(progression.get_ability_points() == 1, "Mana Awakening awards +1 Ability Point")
	_expect(not hud.is_mana_locked(), "HUD mana bar unseals on Mana Awakening")
	_expect(is_equal_approx(hud.get_mana_unlocked_ratio(), 0.28), "Mana Awakening expands HUD bar to raw awakened cap (28%)")
	_expect(hud.mana_bar.has_locked_portion() and hud.mana_bar.get_unlocked_track_rect().size.x > 0.0 and hud.mana_bar.get_locked_track_rect().size.x > 0.0, "awakened bar shows both open mana section and locked remainder with padlock")
	_expect(hud.mana_bar.reserve_label.visible, "HUD shows reserve label after unsealing")
	_expect(String(hud.get_last_progression_notice().get("heading", "")) == "MANA AWAKENED", "HUD displays awakening feedback banner")
	_expect(is_zero_approx(player.mana_2_amount), "player starts with 0 mana upon awakening and builds reserve naturally")

	# Reserve fills naturally from 0 once awakened.
	player.update_mana_2_charge(2.0)
	_expect(is_equal_approx(player.mana_2_amount, 100.0), "awakened reserve regenerates from 0 via update_mana_2_charge")

	# Raw awakened mana charges when holding Z, but stays capped below Tier 1 until a spell is unlocked.
	Input.action_press("attack")
	player.update_mana_charge(3.0)
	Input.action_release("attack")
	_expect(player.mana_amount > 0.0 and player.mana_amount < player.max_mana / 3.0, "awakened player without spells charges raw mana capped below Tier 1")
	var idle := player.get_node("States/Idle") as PlayerState
	_expect(idle.get_special_attack_release_state() == null, "awakened player without unlocked spells cannot release Tier 1")

	# Path B: Completing a MagicLessonSpot session with mana_balance results also unlocks Mana Awakening and grants bonus mana XP.
	progression.reset_progression(false)
	_expect(not progression.is_mana_awakened(), "reset re-seals mana before lesson completion check")
	var lesson_spot := MagicLessonSpot.new()
	world.add_child(lesson_spot)
	var mom_stub := Node2D.new()
	world.add_child(mom_stub)
	lesson_spot._finalize_destination_result(mom_stub, player, {
		"activity_id": "mana_balance",
		"status": "completed",
		"successes": 2,
		"score": 250.0,
	})
	_expect(progression.is_mana_awakened(), "completing MagicLessonSpot + mana_balance awakens mana")
	_expect(progression.get_skill_xp(ProgressionIds.DOMAIN_MANA) == 20, "mana_balance successes add bonus mana XP alongside lesson completion (10 + 10)")
	_expect(not hud.is_mana_locked(), "HUD mana bar unseals after MagicLessonSpot completion")

	progression.mana_awakened.disconnect(on_awakened)
	world.queue_free()
	await process_frame


func _test_book_discovery_shrouding_and_ui(progression: GameProgressionSystem, hud: Node) -> void:
	progression.reset_progression(false)
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0) # Unlocks basic_magic + 1 AP

	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player := PLAYER_SCENE.instantiate() as Player
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	var menu := PAUSE_MENU_SCENE.instantiate() as PauseMenu
	world.add_child(menu)
	await process_frame

	# Verify shrouded spell node before book discovery.
	_expect(not progression.has_discovered_book(ProgressionIds.BOOK_EARTH_PROJECTILE), "Tier 1 tome starts undiscovered")
	_expect(progression.get_ability_node_state(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE) == &"shrouded", "Tier 1 spell node starts shrouded")
	_expect(not progression.unlock_ability(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE), "shrouded spell cannot be unlocked even with AP")

	menu.show_menu()
	menu.abilities_button.pressed.emit()
	await process_frame
	_expect(menu.get_current_page() == PauseMenu.PAGE_ABILITIES, "Abilities nav button switches to Ability Tree page")
	_expect(menu.ability_tree_canvas.get_node_count() == 30, "Ability Tree renders all 30 compact icon skill nodes (got %d)" % menu.ability_tree_canvas.get_node_count())
	_expect(menu.ability_tree_canvas.get_connector_count() >= 21, "Ability Tree builds prerequisite connectors across all branches")
	_expect(menu.ability_tree_canvas.get_max_scroll_y() > 0.0, "Full ALL tree view scrolls vertically inside compact Pause Menu")

	var shell := menu.get_node("PauseRoot/Center/MenuShell") as Control
	_expect(shell.size.x <= 754.0 and shell.size.y <= 496.0, "Ability Tree pause menu fits within 754x496 viewport")

	# Verify realm filter tabs cleanly partition the icon tree.
	menu.select_ability_realm(&"magic")
	_expect(menu.ability_tree_canvas.get_node_count() == 15, "MAGIC realm tab shows 15 arcane/mana/earth/fire/clone icon nodes")
	menu.select_ability_realm(&"field")
	_expect(menu.ability_tree_canvas.get_node_count() == 10, "FIELD realm tab shows 10 agility/stealth/rope icon nodes")
	menu.select_ability_realm(&"social")
	_expect(menu.ability_tree_canvas.get_node_count() == 5, "SOCIAL realm tab shows 5 trade/social/work icon nodes")
	menu.select_ability_realm(&"all")
	_expect(menu.ability_tree_canvas.get_node_count() == 30, "ALL realm tab restores all 30 icon nodes")

	menu.select_ability_node(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
	var shrouded_snapshot := menu.get_ability_inspector_snapshot()
	_expect(String(shrouded_snapshot["title"]) == "???", "shrouded node hides its title in inspector")
	_expect("Find the tome to reveal" in String(shrouded_snapshot["description"]), "shrouded node instructs player to find the tome")
	_expect(bool(shrouded_snapshot["unlock_disabled"]), "Unlock button is disabled for shrouded node")
	var shrouded_btn := menu.get_ability_node_button(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
	var shrouded_icon := shrouded_btn.get_node("IconRect") as TextureRect
	var shrouded_glyph := shrouded_btn.get_node("ShroudLabel") as Label
	_expect(not shrouded_icon.visible and shrouded_glyph.visible and shrouded_glyph.text == "?", "shrouded small-icon socket conceals spell icon with '?' seal")
	_expect(shrouded_btn.size == Vector2(38.0, 38.0), "ability tree uses compact 38x38 icon sockets")

	# Discover Book 1 through reusable SpellBookPickup world interactable.
	var discovered_events: Array[StringName] = []
	var on_book := func(book_id: StringName) -> void: discovered_events.append(book_id)
	progression.book_discovered.connect(on_book)

	var pickup := PICKUP_SCENE.instantiate() as SpellBookPickup
	pickup.item_definition = TOME_PROJECTILE
	pickup.book_id = ProgressionIds.BOOK_EARTH_PROJECTILE
	world.add_child(pickup)
	await process_frame

	_expect(pickup.can_interact(player), "SpellBookPickup can be interacted with")
	_expect(pickup.interact(player), "interacting with SpellBookPickup discovers tome")
	_expect(pickup.is_collected() and not pickup.visible, "consumable SpellBookPickup marks itself collected")
	_expect(player.get_inventory().get_quantity(TOME_PROJECTILE.id) == 1, "SpellBookPickup collects tome item into player inventory")
	_expect(discovered_events == [ProgressionIds.BOOK_EARTH_PROJECTILE], "book_discovered signal fired once for Tier 1 tome")
	_expect("Stonecast Primer" in String(hud.get_last_progression_notice().get("detail", "")), "HUD shows tome discovery banner")
	_expect(not progression.discover_book(ProgressionIds.BOOK_EARTH_PROJECTILE), "rediscovering the same book is idempotent")

	# Refresh Ability Tree UI: Tier 1 spell is now unsealed & available!
	menu.show_abilities_page()
	menu.select_ability_node(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
	var revealed_snapshot := menu.get_ability_inspector_snapshot()
	_expect(String(revealed_snapshot["title"]) == "EARTH I: PROJECTILE", "discovered tome reveals spell title")
	_expect("Discovered" in String(revealed_snapshot["book_status"]), "inspector shows discovered book status")
	_expect(not bool(revealed_snapshot["unlock_disabled"]), "Unlock button enables once tome is discovered and requirements are met")
	var revealed_btn := menu.get_ability_node_button(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
	var revealed_icon := revealed_btn.get_node("IconRect") as TextureRect
	_expect(revealed_icon.visible and revealed_icon.texture != null, "discovered tome reveals crisp pixel icon in socket")
	_expect(menu.ability_inspector_icon.visible and menu.ability_inspector_icon.texture != null, "inspector panel displays revealed skill icon")

	# Keyboard navigation on Ability Tree canvas -> Mana Clone -> Earth Projectile -> Unlock.
	var root_btn := menu.get_ability_node_button(ProgressionIds.ABILITY_BASIC_MAGIC)
	var clone_btn := menu.get_ability_node_button(ProgressionIds.ABILITY_MANA_CLONE)
	var t1_btn := menu.get_ability_node_button(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
	root_btn.grab_focus()
	var nav_down := InputEventAction.new()
	nav_down.action = &"ui_down"
	nav_down.pressed = true
	menu._unhandled_input(nav_down)
	_expect(menu.get_viewport().gui_get_focus_owner() == clone_btn, "down navigation moves focus from Mana Unlock I to Mana Clone")
	var nav_right := InputEventAction.new()
	nav_right.action = &"ui_right"
	nav_right.pressed = true
	menu._unhandled_input(nav_right)
	_expect(menu.get_viewport().gui_get_focus_owner() == t1_btn, "right navigation moves focus from Mana Clone to Earth Projectile")
	menu.ability_unlock_button.pressed.emit()
	_expect(progression.is_ability_unlocked(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE), "Unlock button unlocks Earth Projectile")
	_expect(progression.get_ability_points() == 0, "Unlocking Earth Projectile spends 1 Ability Point")

	# Discover Book 2 via PlayerInventoryScreen "Read Tome" button.
	player.get_inventory().add(TOME_WALL.id, 1)
	var inv_screen := INVENTORY_SCREEN_SCENE.instantiate() as PlayerInventoryScreen
	world.add_child(inv_screen)
	inv_screen.bind_inventory(player.get_inventory(), player)
	inv_screen.open_screen()
	await process_frame
	var wall_slot: InventoryItemSlot = null
	for child in inv_screen.items_grid.get_children():
		if child is InventoryItemSlot and child.item_id == TOME_WALL.id:
			wall_slot = child
			break
	_expect(wall_slot != null, "Bulwark Codex tome appears in player inventory")
	if wall_slot != null:
		inv_screen.call("_on_slot_inspected", wall_slot)
		_expect(inv_screen.read_book_button != null and inv_screen.read_book_button.visible, "Read Tome button appears for spell book items")
		inv_screen.read_book_button.pressed.emit()
	_expect(progression.has_discovered_book(ProgressionIds.BOOK_EARTH_WALL), "reading tome from inventory discovers Bulwark Codex")
	inv_screen.close_screen()

	# Discover Book 3 via non-consuming bookshelf SpellBookPickup.
	var bookshelf := PICKUP_SCENE.instantiate() as SpellBookPickup
	bookshelf.book_id = ProgressionIds.BOOK_EARTH_BURST
	bookshelf.item_definition = TOME_BURST
	bookshelf.consume_on_interact = false
	bookshelf.collect_into_inventory = false
	bookshelf.show_floating_tome = false
	world.add_child(bookshelf)
	await process_frame
	_expect(bookshelf.interact(player), "bookshelf inspect discovers Tectonic Grimoire")
	_expect(not bookshelf.is_collected() and bookshelf.visible, "bookshelf remains inspectable after reading")
	_expect(progression.has_discovered_book(ProgressionIds.BOOK_EARTH_BURST), "bookshelf inspect registers Tier 3 tome")

	progression.book_discovered.disconnect(on_book)
	world.queue_free()
	await process_frame


func _test_ability_points_prerequisites_passives_and_spell_gating(progression: GameProgressionSystem, _hud: Node) -> void:
	progression.reset_progression(false)
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player := PLAYER_SCENE.instantiate() as Player
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	# Awaken mana (+1 AP) and verify level-up AP awards.
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0)
	_expect(progression.get_ability_points() == 1, "awakening grants 1 AP")
	progression.add_global_xp(60, &"test.lvl2") # Level 2 -> +1 AP
	_expect(progression.get_global_level() == 2 and progression.get_ability_points() == 2, "level 2 awards +1 AP")
	progression.add_global_xp(290, &"test.lvl4") # Level 4 -> +2 AP (total 4 AP)
	_expect(progression.get_global_level() == 4 and progression.get_ability_points() == 4, "jumping to level 4 awards +1 AP per level")

	# Discover all 3 books so we can verify prerequisite & skill XP validation cleanly.
	progression.discover_book(ProgressionIds.BOOK_EARTH_PROJECTILE)
	progression.discover_book(ProgressionIds.BOOK_EARTH_WALL)
	progression.discover_book(ProgressionIds.BOOK_EARTH_BURST)

	# Prerequisite validation: Tier 2 requires Tier 1; mana_reservoir requires mana_focus.
	progression.add_skill_xp(ProgressionIds.DOMAIN_MAGIC, 120)
	_expect(not progression.unlock_ability(ProgressionIds.ABILITY_SPELL_EARTH_WALL), "cannot unlock Earth Wall before Earth Projectile")
	_expect(not progression.unlock_ability(ProgressionIds.ABILITY_MANA_FOCUS), "cannot unlock Mana Focus without 75 Mana XP")

	# Unlock Tier 1 Earth Projectile (costs 1 AP -> 3 AP left).
	var awakened_open_w: float = _hud.mana_bar.get_unlocked_track_rect().size.x
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE), "Earth Projectile unlocks with book + AP")
	_expect(player.get_max_unlocked_spell_tier() == 1, "max unlocked spell tier is 1")
	_expect(is_equal_approx(_hud.get_mana_unlocked_ratio(), 1.0 / 3.0), "Tier 1 expands HUD mana bar to 1/3")
	var tier1_open_w: float = _hud.mana_bar.get_unlocked_track_rect().size.x
	_expect(tier1_open_w > awakened_open_w and _hud.mana_bar.has_locked_portion(), "Tier 1 visibly expands open bar while keeping higher tiers locked")

	# Holding Z with only Tier 1 unlocked caps charge at 1/3 (100.0) and casts SpecialAttack1.
	player.mana_2_amount = player.get_effective_max_mana()
	player.clear_mana_charge()
	Input.action_press("attack")
	player.update_mana_charge(5.0)
	Input.action_release("attack")
	_expect(is_equal_approx(player.mana_amount, player.max_mana / 3.0), "holding Z caps charge at Tier 1 (100) when only Tier 1 is unlocked")
	var idle := player.get_node("States/Idle") as PlayerState
	var reserve_before := player.mana_2_amount
	_expect(idle.get_special_attack_release_state() == player.get_node("States/SpecialAttack1"), "releasing capped charge casts SpecialAttack1")
	_expect(is_equal_approx(reserve_before - player.mana_2_amount, 100.0), "Tier 1 costs 100 reserve without efficiency bonus")

	# Even with forced full mana_amount, Tier 2/3 remain blocked until unlocked.
	player.mana_2_amount = player.get_effective_max_mana()
	player.mana_amount = player.max_mana
	_expect(idle.get_special_attack_release_state() == player.get_node("States/SpecialAttack1"), "forced full mana still caps release at highest unlocked Tier 1")

	# Unlock Tier 2 Earth Wall (costs 1 AP -> 2 AP left).
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_EARTH_WALL), "Earth Wall unlocks once prerequisite + magic XP + book + AP are met")
	_expect(is_equal_approx(_hud.get_mana_unlocked_ratio(), 2.0 / 3.0), "Tier 2 expands HUD mana bar to 2/3")
	var tier2_open_w: float = _hud.mana_bar.get_unlocked_track_rect().size.x
	_expect(tier2_open_w > tier1_open_w and _hud.mana_bar.has_locked_portion(), "Tier 2 expands open bar further while keeping Tier 3 locked")
	player.mana_2_amount = player.get_effective_max_mana()
	player.clear_mana_charge()
	Input.action_press("attack")
	player.update_mana_charge(5.0)
	Input.action_release("attack")
	_expect(is_equal_approx(player.mana_amount, player.max_mana * 2.0 / 3.0), "holding Z caps charge at Tier 2 (200) when Tier 2 is unlocked")
	_expect(idle.get_special_attack_release_state() == player.get_node("States/SpecialAttack2"), "releasing Tier 2 charge casts SpecialAttack2")

	# Unlock Tier 3 Earth Burst (costs 2 AP -> 0 AP left).
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_EARTH_BURST), "Earth Burst unlocks with 2 AP")
	_expect(is_equal_approx(_hud.get_mana_unlocked_ratio(), 1.0), "Tier 3 expands HUD mana bar to 100%")
	_expect(not _hud.mana_bar.has_locked_portion() and is_zero_approx(_hud.mana_bar.get_locked_track_rect().size.x), "Tier 3 removes locked region and padlock completely")
	_expect(progression.get_ability_points() == 0, "all 4 AP spent across the 3 spell tiers")
	_expect(not progression.unlock_ability(ProgressionIds.ABILITY_MANA_FOCUS), "cannot unlock passive node with 0 AP")

	player.mana_2_amount = player.get_effective_max_mana()
	player.clear_mana_charge()
	Input.action_press("attack")
	player.update_mana_charge(5.0)
	Input.action_release("attack")
	_expect(is_equal_approx(player.mana_amount, player.max_mana), "holding Z reaches full Tier 3 (300) when Tier 3 is unlocked")
	_expect(idle.get_special_attack_release_state() == player.get_node("States/SpecialAttack3"), "releasing Tier 3 charge casts SpecialAttack3")

	# Now test Mana Control passive bonuses stacking with level & equipment!
	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 200)
	progression.add_ability_points(4, &"test.passives")
	var base_max_mana := player.get_effective_max_mana() # 300 + level 4 bonus (45) = 345
	var base_charge := player.get_effective_mana_charge_rate() # 100
	var base_regen := player.get_effective_mana_regen_rate() # 50

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_FOCUS), "Mana Focus unlocks")
	_expect(is_equal_approx(player.get_effective_mana_charge_rate(), base_charge * 1.25), "Mana Focus increases charge speed by +25%")

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_FLOW), "Rapid Channeling unlocks")
	_expect(is_equal_approx(player.get_effective_mana_charge_rate(), base_charge * 1.55), "Rapid Channeling stacks charge speed to +55%")
	_expect(is_equal_approx(player.get_effective_mana_regen_rate(), base_regen * 1.15), "Rapid Channeling increases reserve regen by +15%")

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_RESERVOIR), "Deep Reservoir unlocks")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_max_mana + 90.0), "Deep Reservoir adds +90 max mana reserve")
	_expect(is_equal_approx(player.get_effective_mana_regen_rate(), base_regen * 1.40), "Deep Reservoir stacks reserve regen to +40%")

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_EFFICIENCY), "Aether Efficiency unlocks")
	_expect(is_equal_approx(player.get_effective_mana_regen_rate(), base_regen * 1.60), "Aether Efficiency stacks reserve regen to +60%")
	_expect(is_equal_approx(player.get_spell_cost_multiplier(), 0.80), "Aether Efficiency reduces spell mana cost by 20%")

	# Verify reserve regen uses boosted rate and spell cast uses reduced cost.
	player.mana_2_amount = 100.0
	player.update_mana_2_charge(1.0)
	_expect(is_equal_approx(player.mana_2_amount, 180.0), "update_mana_2_charge applies boosted 80/s reserve regen")

	player.mana_2_amount = 300.0
	player.mana_amount = 100.0
	_expect(idle.get_special_attack_release_state() == player.get_node("States/SpecialAttack1"), "Tier 1 casts with efficiency bonus")
	_expect(is_equal_approx(player.mana_2_amount, 220.0), "Aether Efficiency reduces Tier 1 cost from 100 to 80")

	# Verify equipment Focus Charm stacks cleanly with ability tree passives.
	player.get_inventory().add(&"focus_charm", 1)
	player.player_equipment.equip(&"focus_charm")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_max_mana + 90.0 + 50.0), "equipment max mana stacks with ability tree and level bonus")
	_expect(is_equal_approx(player.get_effective_mana_charge_rate(), (100.0 + 15.0) * 1.55), "equipment charge bonus multiplies cleanly with ability tree charge rate")

	world.queue_free()
	await process_frame


func _test_expanded_skill_tree_icons_mana_vessels_field_and_trade(
	progression: GameProgressionSystem,
	hud: Node
) -> void:
	progression.reset_progression(false)
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player := PLAYER_SCENE.instantiate() as Player
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	# 1. Every tree node has a valid crisp 32x32 pixel icon texture.
	var all_defs := progression.get_ability_tree_definitions()
	_expect(all_defs.size() == 30, "all 30 tree skills are registered")
	for def: AbilityDefinition in all_defs:
		_expect(def.icon != null, "skill '%s' has a valid icon texture" % String(def.id))
		if def.icon != null:
			_expect(
				def.icon.get_width() == 32 and def.icon.get_height() == 32,
				"skill '%s' icon is crisp 32x32 (got %dx%d)" % [String(def.id), def.icon.get_width(), def.icon.get_height()]
			)

	# 2. Mana Unlock I -> II -> III expands HUD mana bar and boosts max mana cleanly.
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0) # Mana Unlock I (+1 AP)
	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 160)
	progression.add_ability_points(3, &"test.mana_vessels")
	_expect(progression.get_mana_vessel_tier() == 1, "Mana Unlock I sets mana vessel tier 1")
	_expect(is_equal_approx(hud.get_mana_unlocked_ratio(), 0.28), "Mana Unlock I starts at awakened bar width")
	var base_mana_after_t1 := player.get_effective_max_mana()

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_UNLOCK_2), "Mana Unlock II unlocks with mana XP + AP")
	_expect(progression.get_mana_vessel_tier() == 2, "Mana Unlock II sets vessel tier 2")
	_expect(is_equal_approx(hud.get_mana_unlocked_ratio(), 2.0 / 3.0), "Mana Unlock II expands HUD mana bar to 2/3")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_mana_after_t1 + 60.0), "Mana Unlock II grants +60 max mana")

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_UNLOCK_3), "Mana Unlock III unlocks after Mana Unlock II")
	_expect(progression.get_mana_vessel_tier() == 3, "Mana Unlock III sets vessel tier 3")
	_expect(is_equal_approx(hud.get_mana_unlocked_ratio(), 1.0), "Mana Unlock III opens 100% of HUD mana bar")
	_expect(not hud.mana_bar.has_locked_portion(), "Mana Unlock III clears the HUD mana padlock")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_mana_after_t1 + 160.0), "Mana Unlock III stacks +100 max mana")

	# 3. Fire I, II, III spells stay shrouded until their tomes are discovered.
	_expect(progression.get_ability_node_state(ProgressionIds.ABILITY_SPELL_FIRE_1) == &"shrouded", "Fire I starts shrouded without Ember Spark Primer")
	_expect(progression.discover_book(ProgressionIds.BOOK_FIRE_1), "discovering Ember Spark Primer registers Fire I tome")
	_expect(progression.discover_book(ProgressionIds.BOOK_FIRE_2), "discovering Cinder Pillar Codex registers Fire II tome")
	_expect(progression.discover_book(ProgressionIds.BOOK_FIRE_3), "discovering Solar Inferno Grimoire registers Fire III tome")
	progression.add_skill_xp(ProgressionIds.DOMAIN_MAGIC, 120)
	progression.add_ability_points(4, &"test.fire")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_1), "Fire I unlocks once tome + AP are met")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_2), "Fire II unlocks after Fire I + magic XP")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_FIRE_3), "Fire III unlocks after Fire II + magic XP")

	# 4. Hide in Bushes, Rope Use, and Rope Toss gate player actions until unlocked.
	var bush := HiddenSpot.new()
	bush.position = player.position
	world.add_child(bush)
	var idle_state := player.get_node("States/Idle") as PlayerState
	_expect(not idle_state.can_hide(), "Hide in Bushes blocks hiding while locked")

	var rope_press := InputEventAction.new()
	rope_press.action = &"attach_rope"
	rope_press.pressed = true
	_expect(not player._handle_rope_input(rope_press), "Rope Use blocks player rope gesture while locked")

	progression.add_global_xp(350, &"test.field_lv4") # Level 4 -> unlocks Dash + awards AP
	progression.add_ability_points(10, &"test.field_ap")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_HIDE_IN_BUSHES), "Hide in Bushes unlocks")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_BUSH_STALKER), "Leaf Camouflage unlocks")
	var speed_before_shadow := player.get_run_speed()
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SHADOW_STEP), "Shadow Step unlocks")
	_expect(is_equal_approx(player.get_run_speed(), speed_before_shadow + 25.0), "Shadow Step boosts player run speed by +25")

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_ROPE_USE), "Rope Use unlocks")
	_expect(player._handle_rope_input(rope_press), "Rope Use enables player rope gesture")
	_expect(player.rope.is_throw_charging() and player.rope._throw_controller.should_quick_attach(), "Without Rope Toss, rope gesture stays quick-attach only")
	player.rope.cancel_pending_throw()

	_expect(progression.unlock_ability(ProgressionIds.ABILITY_ROPE_TOSS), "Rope Toss unlocks after Rope Use")
	var base_throw_speed := player.rope.maximum_throw_speed
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_ROPE_MASTERY), "Snare Mastery unlocks after Rope Toss")
	_expect(player.rope.maximum_throw_speed > base_throw_speed, "Snare Mastery boosts rope throw speed")

	# 5. Trade, Gifting, and Trusted Ally apply merchant & HP bonuses cleanly.
	var npc_root := Node2D.new()
	var merchant := MerchantComponent.new()
	npc_root.add_child(merchant)
	world.add_child(npc_root)
	merchant.bind_trade_player(player)
	var buy_before := merchant.get_price_to_player(&"cooked_slime_meat")
	var favor_before := merchant.get_current_favor()
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_TRADE), "Trade unlocks")
	var buy_after_trade := merchant.get_price_to_player(&"cooked_slime_meat")
	_expect(buy_after_trade <= buy_before, "Trade lowers or improves merchant buy prices")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_GIFTING), "Gifting unlocks after Trade")
	_expect(merchant.get_current_favor() > favor_before, "Gifting raises effective merchant trade favor")

	var hp_before_ally := player.get_effective_max_hp()
	progression.add_skill_xp(ProgressionIds.DOMAIN_WORK, 200)
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_TRUSTED_ALLY), "Trusted Ally unlocks after Work Efficiency")
	_expect(is_equal_approx(player.get_effective_max_hp(), hp_before_ally + 10.0), "Trusted Ally adds +10 Max HP")

	world.queue_free()
	await process_frame


func _test_save_and_load_persistence(
	progression: GameProgressionSystem,
	hud: Node,
	saves: GameSaveSystem
) -> void:
	progression.reset_progression(false)
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var player := PLAYER_SCENE.instantiate() as Player
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	# Build rich mid-game progression state.
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0) # +1 AP, basic_magic
	progression.add_global_xp(150, &"test.save_lvl") # Level 3 -> +2 AP (total 3 AP)
	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 130)
	progression.add_skill_xp(ProgressionIds.DOMAIN_MAGIC, 50)
	progression.discover_book(ProgressionIds.BOOK_EARTH_PROJECTILE)
	progression.discover_book(ProgressionIds.BOOK_EARTH_WALL)
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE), "pre-save unlock Tier 1")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_FOCUS), "pre-save unlock Mana Focus")
	_expect(progression.get_ability_points() == 1, "1 unspent AP before save")
	_expect(progression.get_spent_ability_points() == 2, "2 spent AP before save")

	var expected_max_mana := player.get_effective_max_mana()
	var expected_charge_rate := player.get_effective_mana_charge_rate()
	_expect(saves.save_game(TEST_SAVE_SLOT), "SaveSystem saves progression and player state")

	# Reset everything back to fresh sealed defaults.
	progression.reset_progression(false)
	_expect(not progression.is_mana_awakened(), "reset re-seals mana")
	_expect(hud.is_mana_locked(), "reset re-locks HUD mana bar")
	_expect(progression.get_ability_points() == 0, "reset clears AP")
	_expect(not progression.has_discovered_book(ProgressionIds.BOOK_EARTH_PROJECTILE), "reset clears discovered books")

	# Load back from disk.
	_expect(saves.load_game(TEST_SAVE_SLOT), "SaveSystem loads saved slot")
	await process_frame
	await process_frame
	await process_frame

	_expect(progression.is_mana_awakened(), "load restores Mana Awakening")
	_expect(not hud.is_mana_locked(), "load unseals HUD mana bar without replaying notice")
	_expect(is_equal_approx(hud.get_mana_unlocked_ratio(), 1.0 / 3.0), "load restores exact HUD mana bar expansion ratio (Tier 1 = 1/3)")
	_expect(hud.mana_bar.has_locked_portion(), "load preserves locked portion past Tier 1")
	_expect(not hud.progression_notice_panel.visible, "load does not replay awakening/book banners")
	_expect(progression.get_ability_points() == 1, "load restores exact unspent AP without double-awarding level/awakening milestones")
	_expect(progression.get_spent_ability_points() == 2, "load restores spent AP")
	_expect(progression.has_discovered_book(ProgressionIds.BOOK_EARTH_PROJECTILE), "load restores discovered Tier 1 book")
	_expect(progression.has_discovered_book(ProgressionIds.BOOK_EARTH_WALL), "load restores discovered Tier 2 book")
	_expect(not progression.has_discovered_book(ProgressionIds.BOOK_EARTH_BURST), "load preserves undiscovered Tier 3 book")
	_expect(progression.is_ability_unlocked(ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE), "load restores unlocked Earth Projectile")
	_expect(progression.is_ability_unlocked(ProgressionIds.ABILITY_MANA_FOCUS), "load restores unlocked Mana Focus")
	_expect(player.get_max_unlocked_spell_tier() == 1, "load restores exact spell tier gate")
	_expect(is_equal_approx(player.get_effective_max_mana(), expected_max_mana), "load restores effective max mana")
	_expect(is_equal_approx(player.get_effective_mana_charge_rate(), expected_charge_rate), "load restores passive charge speed")

	# Re-adding 0 or loading again never double-awards AP.
	var snap := progression.get_save_data()
	progression.apply_save_data(snap)
	_expect(progression.get_ability_points() == 1, "repeated apply_save_data preserves exact AP")

	world.queue_free()
	await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
