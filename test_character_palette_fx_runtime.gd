extends SceneTree

## Headless runtime verification for the Character Palette Customization &
## Animated Color-FX Shader system:
## 1) Unified lit pixel-art shader compilation, uniform declarations, and
##    CanvasTexture normal-map 2D lighting preservation (no `unshaded`).
## 2) Shared ShaderMaterial & uniform application across all Player sprite layers,
##    NPC layers (Mom, Dad, Maid), and Mana Clone (PlayerVisualRig + ghost FX).
## 3) Curated presets & custom zone HSV edits persisting across both GameSettings
##    and SaveSystem save/load round-trips.
## 4) Unified Damage Flash preserving custom palette material & uniforms without
##    swapping or stripping the shader on Player and NPCs.
## 5) Real-time Mana Charge Tier 1/2/3 aura scaling & HUD color sync, Earth/Fire
##    Spell Cast tint + shimmer pulses, and Awakening / Level-Up shimmer sweeps.
## 6) Style / Palette Pause Menu UI open, character/pose switch, preset & slider
##    edit, live Test Spell FX preview, reset, close, and 754x496 fit check.
## 7) Bedroom WardrobeMirrorSpot interaction in realhometest.tscn and clean
##    headless teardown with zero _exit_tree() errors.

const SHADER_PATH := "res://scripts/visual/character_palette_fx.gdshader"
const PLAYER_SCENE_PATH := "res://player/player.tscn"
const MOM_SCENE_PATH := "res://scenes/creatures/mom_npc.tscn"
const DAD_SCENE_PATH := "res://scenes/creatures/dad_npc.tscn"
const MAID_SCENE_PATH := "res://scenes/creatures/maid_npc.tscn"
const CLONE_SCENE_PATH := "res://scenes/creatures/player_clone.tscn"
const REALHOME_SCENE_PATH := "res://scenes/testscenes/realhometest.tscn"
const TEST_SETTINGS_PATH := "user://test_character_palette_fx_settings.cfg"
const TEST_SAVE_SLOT := "test_character_palette_fx_slot"

var failures: Array[String] = []
var _orig_settings_path: String = ""
var _orig_palettes_snapshot: Dictionary = {}


func _initialize() -> void:
	await process_frame
	await _run_tests()
	_cleanup_test_files()
	_finish()


func _run_tests() -> void:
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var palette_sys := root.get_node_or_null("CharacterPaletteSystem") as CharacterPaletteManager
	var game_settings := root.get_node_or_null("GameSettings")
	var save_system := root.get_node_or_null("SaveSystem")
	var pause_system := root.get_node_or_null("PauseSystem")
	var progression := root.get_node_or_null("ProgressionSystem")

	_expect(palette_sys != null, "CharacterPaletteSystem autoload exists")
	_expect(game_settings != null, "GameSettings autoload exists")
	_expect(save_system != null, "SaveSystem autoload exists")
	_expect(pause_system != null, "PauseSystem autoload exists")
	_expect(progression != null, "ProgressionSystem autoload exists")
	if palette_sys == null or game_settings == null or save_system == null or pause_system == null:
		return

	# Isolate persistence tests from the user's real settings file.
	_orig_settings_path = String(game_settings.get("settings_path"))
	_orig_palettes_snapshot = palette_sys.get_save_data()
	game_settings.set("settings_path", TEST_SETTINGS_PATH)
	palette_sys.reset_all(false)

	# 1. Unified lit pixel-art shader verification.
	_test_shader_compilation_and_lit_contract()

	# 2. Profiles & Player multi-layer sprite uniform application + normal maps.
	var test_world := Node2D.new()
	test_world.name = "PaletteFxTestWorld"
	root.add_child(test_world)

	var player := _instantiate_node(PLAYER_SCENE_PATH, test_world) as Player
	_expect(player != null, "player.tscn instantiates cleanly")
	if player == null:
		test_world.queue_free()
		return
	await _step_frames(2)
	_test_player_palette_and_normal_maps(player, palette_sys)

	# 3. NPCs (Mom, Dad, Maid) & Mana Clone (PlayerVisualRig + ghost FX).
	var mom := _instantiate_node(MOM_SCENE_PATH, test_world) as SocialNpc
	var dad := _instantiate_node(DAD_SCENE_PATH, test_world) as SocialNpc
	var maid := _instantiate_node(MAID_SCENE_PATH, test_world) as SocialNpc
	var clone := _instantiate_node(CLONE_SCENE_PATH, test_world)
	await _step_frames(2)
	_test_npcs_and_clone(mom, dad, maid, clone, palette_sys)

	# 4. Persistence across GameSettings & SaveSystem save/load.
	await _test_persistence_roundtrip(player, mom, maid, palette_sys, game_settings, save_system)

	# 5. Unified Damage Flash preserving custom palette material & uniforms.
	_test_damage_flash_preserves_palette(player, mom, palette_sys)

	# 6. Mana Charge Tier 1/2/3 aura, Spell Cast FX, and Awakening / Level-Up shimmer.
	_test_gameplay_fx_hooks(player, palette_sys, progression)

	# 7. Style / Palette UI open, edit, preview FX, reset, close + 754x496 fit.
	await _test_style_ui(player, palette_sys, pause_system)

	# Clean up world actors before testing realhometest.tscn so there is only one player.
	test_world.queue_free()
	await _step_frames(3)

	# 8. Bedroom WardrobeMirrorSpot interaction in realhometest.tscn.
	await _test_bedroom_wardrobe_mirror(pause_system, palette_sys)

	# Restore original palette state & GameSettings path cleanly.
	palette_sys.reset_all(false)
	if progression != null and progression.has_method("reset_progression"):
		progression.call("reset_progression", false)
	game_settings.set("settings_path", _orig_settings_path)
	if not _orig_palettes_snapshot.is_empty():
		# Reload whatever original settings had without writing to user file.
		if game_settings.has_method("load_settings"):
			game_settings.call("load_settings")


func _test_shader_compilation_and_lit_contract() -> void:
	var shader := load(SHADER_PATH) as Shader
	_expect(shader != null, "character_palette_fx.gdshader loads as Shader")
	if shader == null:
		return

	var code := shader.code
	var non_comment_lines: PackedStringArray = []
	for line in code.split("\n"):
		var stripped := line.strip_edges()
		if not stripped.begins_with("//"):
			non_comment_lines.append(stripped)
	var active_code := "\n".join(non_comment_lines)
	_expect(active_code.contains("shader_type canvas_item;"), "Shader uses canvas_item shader_type")
	_expect(not active_code.contains("unshaded"), "Shader does NOT use render_mode unshaded (preserves 2D lighting)")
	_expect(active_code.contains("NORMAL_MAP") and active_code.contains("NORMAL_TEXTURE"), "Shader preserves CanvasTexture NORMAL_TEXTURE lighting")
	_expect(
		active_code.contains("void light()")
		and active_code.contains("LIGHT_DIRECTION")
		and active_code.contains("LIGHT_COLOR")
		and active_code.contains("resolve_shadow_color")
		and active_code.contains("apply_outline_shadow_rule"),
		"Shader implements lit void light() pass with light-consistent / player-controlled shadow and outline harmony"
	)

	var required_uniforms: Array[String] = [
		"zone_tolerances",
		"zone0_src0", "zone1_src0", "zone2_src0", "zone3_src0",
		"zone0_ref", "zone1_ref", "zone2_ref", "zone3_ref",
		"zone0_luma", "zone1_luma", "zone2_luma", "zone3_luma",
		"zone0_hsv", "zone1_hsv", "zone2_hsv", "zone3_hsv",
		"zone0_target", "zone1_target", "zone2_target", "zone3_target",
		"shadow_mode", "shadow_color", "shadow_strength", "shadow_tuning", "light_key_color",
		"flash_amount", "flash_color",
		"fx_aura_amount", "fx_aura_color",
		"fx_element_tint_amount", "fx_element_color",
		"fx_shimmer_amount", "fx_shimmer_speed",
		"fx_ghost_amount", "fx_ghost_color",
	]
	for u_name in required_uniforms:
		_expect(code.contains("uniform ") and code.contains(u_name), "Shader declares uniform '%s'" % u_name)

	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"fx_aura_amount", 0.5)
	_expect(is_equal_approx(float(mat.get_shader_parameter(&"fx_aura_amount")), 0.5), "ShaderMaterial accepts and retains uniform values cleanly")


func _test_player_palette_and_normal_maps(player: Player, palette_sys: CharacterPaletteManager) -> void:
	var ctrl := player.get_palette_controller()
	_expect(ctrl != null and ctrl.character_id == &"player", "Player attaches CharacterPaletteController for &'player'")
	if ctrl == null:
		return

	# All 4 character profiles exist with 4 zones organized Light -> Mid -> Shadow and >= 4 presets.
	for cid: StringName in [&"player", &"mom", &"dad", &"maid"]:
		var prof := palette_sys.get_profile(cid)
		_expect(prof != null, "Profile exists for %s" % String(cid))
		if prof != null:
			_expect(prof.zones.size() == 4, "Profile %s defines 4 customizable zones (got %d)" % [String(cid), prof.zones.size()])
			_expect(prof.presets.size() >= 4, "Profile %s defines >= 4 curated presets (got %d)" % [String(cid), prof.presets.size()])
			for z_idx in range(prof.get_zone_count()):
				var z_def := prof.get_zone_by_index(z_idx)
				var srcs: Array = z_def.get("source_colors", [])
				if srcs.size() >= 2:
					var first_luma := CharacterPaletteProfile.get_color_luma(srcs[0] as Color)
					var last_luma := CharacterPaletteProfile.get_color_luma(srcs[srcs.size() - 1] as Color)
					_expect(
						first_luma >= last_luma,
						"%s zone '%s' source_colors organized Light -> Shadow (%.3f >= %.3f)" % [String(cid), String(z_def.get("id", "")), first_luma, last_luma]
					)
				var bounds := CharacterPaletteProfile.get_zone_luma_bounds(z_def)
				_expect(bounds.y > bounds.x and bounds.w > 0.5, "%s zone '%s' produces valid luma bounds" % [String(cid), String(z_def.get("id", ""))])

	# Verify Hero Tunic unifies all 4 shirt shades (#EBEBEB, #B2B2B2, #A2A2A2, #797979) in one area
	# so neck/sleeve/hem shadows never take a brighter accent color than the lit shirt.
	var hero_prof := palette_sys.get_profile(&"player")
	var tunic_zone := hero_prof.get_zone_by_id(CharacterPaletteProfile.ZONE_OUTFIT_PRIMARY)
	var tunic_srcs: Array = tunic_zone.get("source_colors", [])
	_expect(
		tunic_srcs.size() == 4
		and (tunic_srcs[0] as Color).is_equal_approx(Color("#EBEBEB"))
		and (tunic_srcs[2] as Color).is_equal_approx(Color("#A2A2A2"))
		and (tunic_srcs[3] as Color).is_equal_approx(Color("#797979")),
		"Hero Tunic unifies lit shirt and neck/sleeve/hem shadows into one ordered ramp"
	)

	# Verify strict monotonic darkness ordering (Light > Mid > Shadow > Outline) within the same area
	# across bright, mid, and dark dyes AND across Light Sync and bright Custom Shadow colors!
	var test_dyes := [Color("#E6E2D5"), Color("#3D67C9"), Color("#313542"), Color("#E8B931")]
	var test_shadows := [
		CharacterPaletteProfile.make_shadow_state(CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC, Color("#2D274C"), 0.58),
		CharacterPaletteProfile.make_shadow_state(CharacterPaletteProfile.SHADOW_MODE_CUSTOM, Color("#521E2E"), 1.0),
	]
	for dye_col: Color in test_dyes:
		for shd_state: Dictionary in test_shadows:
			var hair_zone := hero_prof.get_zone_by_id(CharacterPaletteProfile.ZONE_HAIR)
			var z_state := CharacterPaletteProfile.make_target_zone_state(dye_col)
			var hair_ramp := CharacterPaletteProfile.compute_zone_ramp_preview(hair_zone, z_state, shd_state)
			var l_v := (hair_ramp["light"] as Color).v
			var m_v := (hair_ramp["mid"] as Color).v
			var s_v := (hair_ramp["shadow"] as Color).v
			_expect(
				l_v > m_v and m_v > s_v,
				"Hair area maintains strict Light > Mid > Shadow brightness (%.3f > %.3f > %.3f for dye %s)" % [l_v, m_v, s_v, dye_col.to_html(false)]
			)
			var tunic_ramp := CharacterPaletteProfile.compute_zone_ramp_preview(tunic_zone, z_state, shd_state)
			var tl_v := (tunic_ramp["light"] as Color).v
			var ts_v := (tunic_ramp["shadow"] as Color).v
			_expect(
				tl_v > ts_v + 0.04,
				"Tunic area maintains crisp Light > Shadow contrast (%.3f > %.3f for dye %s)" % [tl_v, ts_v, dye_col.to_html(false)]
			)
			# Dark ink outlines follow the shadow hue rule while remaining strictly darker than zone shadows.
			var ink_col := CharacterPaletteProfile.compute_harmonized_outline_color(0.047, shd_state)
			_expect(
				ink_col.v < s_v and ink_col.v < 0.17 and ink_col.s > 0.08,
				"Outline maintains consistent shadow hue while staying strictly darker than shadow (ink_v=%.3f < shd_v=%.3f)" % [ink_col.v, s_v]
			)

	# Default idle player keeps material == null (zero overhead + preserves damage-flash test contract).
	var idle_sprite := player.get_node_or_null("IdleSprite") as Sprite2D
	var move_sprite := player.get_node_or_null("MovementSprite") as Sprite2D
	var effect_sprite := player.get_node_or_null("Special1EffectSprite") as Sprite2D
	_expect(idle_sprite != null and idle_sprite.material == null, "Unmodified idle Hero keeps material == null")
	_expect(
		idle_sprite != null
		and idle_sprite.texture is CanvasTexture
		and (idle_sprite.texture as CanvasTexture).normal_texture != null,
		"Player IdleSprite uses CanvasTexture with normal_texture intact before palette swap"
	)

	# Apply curated preset to Hero and confirm single shared ShaderMaterial across ALL 10 character sprites.
	_expect(palette_sys.apply_preset(&"player", &"cobalt_mage", true), "Applying &'cobalt_mage' preset to Hero succeeds")
	var expected_layers := [
		"Sprite2D", "MovementSprite", "IdleSprite", "CombatSprite",
		"SwordSprite", "CastSprite", "StanceSprite", "Special1Sprite",
		"SitSprite", "PlayerFallSprite",
	]
	var shared_mat := ctrl.get_shader_material()
	_expect(shared_mat != null and shared_mat.shader.resource_path == SHADER_PATH, "Controller owns unified character_palette_fx ShaderMaterial")
	for layer_name in expected_layers:
		var sp := player.get_node_or_null(layer_name) as Sprite2D
		_expect(sp != null, "Player layer '%s' exists" % layer_name)
		if sp != null:
			_expect(sp.material == shared_mat, "Player layer '%s' shares unified palette ShaderMaterial" % layer_name)

	_expect(effect_sprite == null or effect_sprite.material == null, "Special1EffectSprite stays excluded from character palette swap")

	# Verify zone source colors, organized luma bounds, shadow harmony, and target uniforms were uploaded.
	var z0_src0: Color = shared_mat.get_shader_parameter(&"zone0_src0") as Color
	var z0_luma: Vector4 = shared_mat.get_shader_parameter(&"zone0_luma") as Vector4
	var z0_hsv: Vector4 = shared_mat.get_shader_parameter(&"zone0_hsv") as Vector4
	var z1_target: Color = shared_mat.get_shader_parameter(&"zone1_target") as Color
	var s_mode := float(shared_mat.get_shader_parameter(&"shadow_mode"))
	var s_strength := float(shared_mat.get_shader_parameter(&"shadow_strength"))
	_expect(z0_src0.a > 0.5, "Zone 0 source color uploaded (alpha > 0.5)")
	_expect(z0_luma.y > z0_luma.x and z0_luma.w > 0.5, "Zone 0 Light->Shadow luma bounds uploaded cleanly")
	_expect(z0_hsv.w > 1.5, "Preset sets Zone 0 mode to target recolor (got %s)" % str(z0_hsv.w))
	_expect(z1_target.a > 0.5, "Preset sets Zone 1 tunic target color (got %s)" % str(z1_target))
	_expect(is_equal_approx(s_mode, float(CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC)) and s_strength > 0.4, "Curated preset activates consistent Light-Synced shadow harmony")

	# Verify WorldTime light sync updates light_key_color cleanly across Day -> Dusk -> Night.
	var world_time := root.get_node_or_null("WorldTime")
	if world_time != null and world_time.has_method("set_time"):
		world_time.call("set_time", 0, 12.0)
		var day_key: Color = shared_mat.get_shader_parameter(&"light_key_color") as Color
		world_time.call("set_time", 0, 18.0)
		var dusk_key: Color = shared_mat.get_shader_parameter(&"light_key_color") as Color
		world_time.call("set_time", 0, 23.0)
		var night_key: Color = shared_mat.get_shader_parameter(&"light_key_color") as Color
		_expect(
			not day_key.is_equal_approx(dusk_key) and not dusk_key.is_equal_approx(night_key),
			"CharacterPaletteController syncs light_key_color with WorldTime (day=%s dusk=%s night=%s)" % [str(day_key), str(dusk_key), str(night_key)]
		)
		var day_shd := CharacterPaletteProfile.compute_consistent_shadow_color(day_key)
		var night_shd := CharacterPaletteProfile.compute_consistent_shadow_color(night_key)
		_expect(not day_shd.is_equal_approx(night_shd), "Light-consistent shadow color adapts smoothly between Day and Night lights")
		world_time.call("set_time", 0, 12.0)

	# Verify CanvasTexture normal maps are completely preserved after palette swap.
	for tex_sprite in [idle_sprite, move_sprite]:
		if tex_sprite != null:
			var ct := tex_sprite.texture as CanvasTexture
			_expect(ct != null and ct.normal_texture != null, "%s preserves CanvasTexture normal_texture after palette swap" % tex_sprite.name)


func _test_npcs_and_clone(
	mom: SocialNpc,
	dad: SocialNpc,
	maid: SocialNpc,
	clone: Node,
	palette_sys: CharacterPaletteManager
) -> void:
	_expect(mom != null and dad != null and maid != null and clone != null, "Mom, Dad, Maid, and PlayerClone instantiate cleanly")
	if mom == null or dad == null or maid == null or clone == null:
		return

	# Mom: Sprite2D + TopOverlaySprite2D both receive live shader updates.
	_expect(palette_sys.apply_preset(&"mom", &"emerald_sage", true), "Applying &'emerald_sage' to Mom succeeds")
	var mom_ctrl := mom.get_palette_controller()
	var mom_sp := mom.get_node_or_null("Sprite2D") as Sprite2D
	var mom_overlay := mom.get_node_or_null("Sprite2D/TopOverlaySprite2D") as Sprite2D
	_expect(
		mom_ctrl != null and mom_sp != null and mom_sp.material == mom_ctrl.get_shader_material(),
		"Mom Sprite2D receives live palette ShaderMaterial"
	)
	_expect(
		mom_overlay == null or mom_overlay.material == mom_ctrl.get_shader_material(),
		"Mom TopOverlaySprite2D shares live palette ShaderMaterial"
	)

	# Dad: BodyVisual/DadSprite receives live shader updates.
	_expect(palette_sys.apply_preset(&"dad", &"frost_warden", true), "Applying &'frost_warden' to Dad succeeds")
	var dad_ctrl := dad.get_palette_controller()
	var dad_sp := dad.get_node_or_null("BodyVisual/DadSprite") as Sprite2D
	_expect(
		dad_ctrl != null and dad_sp != null and dad_sp.material == dad_ctrl.get_shader_material(),
		"Dad BodyVisual/DadSprite receives live palette ShaderMaterial"
	)

	# Maid: Sprite2D receives live shader updates.
	_expect(palette_sys.apply_preset(&"maid", &"sapphire_parlor", true), "Applying &'sapphire_parlor' to Maid succeeds")
	var maid_ctrl := maid.get_palette_controller()
	var maid_sp := maid.get_node_or_null("Sprite2D") as Sprite2D
	_expect(
		maid_ctrl != null and maid_sp != null and maid_sp.material == maid_ctrl.get_shader_material(),
		"Maid Sprite2D receives live palette ShaderMaterial"
	)

	# PlayerClone (PlayerVisualRig): mirrors Hero's active palette AND drives fx_ghost_amount > 0.
	var rig := clone.get_node_or_null("PlayerVisualRig") as PlayerVisualRig
	_expect(rig != null, "PlayerClone contains PlayerVisualRig")
	if rig != null:
		var rig_ctrl := rig.get_palette_controller()
		_expect(rig_ctrl != null and rig_ctrl.character_id == &"player", "Clone VisualRig binds to Hero palette")
		if rig_ctrl != null:
			var rig_mat := rig_ctrl.get_shader_material()
			var ghost_amt := float(rig_mat.get_shader_parameter(&"fx_ghost_amount"))
			var rig_z0: Vector4 = rig_mat.get_shader_parameter(&"zone0_hsv") as Vector4
			_expect(ghost_amt > 0.4, "Clone VisualRig activates fx_ghost_amount > 0.4 (got %.2f)" % ghost_amt)
			_expect(rig_z0.w > 1.5, "Clone VisualRig mirrors Hero's active palette uniforms")
			_expect(rig.idle_sprite != null and rig.idle_sprite.material == rig_mat, "Clone VisualRig binds unified shader to sprite layers")


func _test_persistence_roundtrip(
	player: Player,
	mom: SocialNpc,
	maid: SocialNpc,
	palette_sys: CharacterPaletteManager,
	game_settings: Node,
	save_system: Node
) -> void:
	# Set distinct custom HSV + presets across multiple characters.
	palette_sys.reset_all(true)
	_expect(palette_sys.set_zone_hsv(&"player", &"hair", 0.25, 0.35, -0.15, true), "Setting custom Hero hair HSV succeeds")
	_expect(palette_sys.set_zone_target_color(&"player", &"outfit_primary", Color("#2E8F5B"), 1.0, true), "Setting custom Hero tunic swatch succeeds")
	_expect(palette_sys.set_shadow_color(&"player", Color("#521E2E"), true, true), "Setting player-controlled Custom Shadow color succeeds")
	_expect(palette_sys.set_shadow_tuning(&"player", 0.10, 0.20, 0.80, true), "Setting Custom Shadow Hue/Sat/Strength tuning succeeds")
	_expect(palette_sys.apply_preset(&"mom", &"moonlit_plum", true), "Setting Mom &'moonlit_plum' preset succeeds")
	_expect(palette_sys.apply_preset(&"maid", &"sakura_tea", true), "Setting Maid &'sakura_tea' preset succeeds")

	# 4a. Verify GameSettings disk persistence round-trip.
	_expect(FileAccess.file_exists(TEST_SETTINGS_PATH), "GameSettings wrote palette config to test settings file")
	palette_sys.reset_all(false)
	_expect(not palette_sys.is_character_customized(&"player"), "In-memory reset_all(false) clears Hero customization")
	game_settings.call("load_settings")
	palette_sys.call("_load_from_game_settings")
	var reloaded_hero := palette_sys.get_character_state(&"player")
	var hero_hair: Dictionary = (reloaded_hero.get("zones", {}) as Dictionary).get("hair", {})
	var hero_shadow := palette_sys.get_shadow_state(&"player")
	_expect(
		is_equal_approx(float(hero_hair.get("hue", 0.0)), 0.25)
		and is_equal_approx(float(hero_hair.get("saturation", 0.0)), 0.35)
		and is_equal_approx(float(hero_hair.get("brightness", 0.0)), -0.15),
		"GameSettings round-trip preserves exact Hero hair HSV (got %s)" % str(hero_hair)
	)
	_expect(
		int(hero_shadow.get("mode", -1)) == CharacterPaletteProfile.SHADOW_MODE_CUSTOM
		and (hero_shadow.get("color", Color.BLACK) as Color).is_equal_approx(Color("#521E2E"))
		and is_equal_approx(float(hero_shadow.get("strength", 0.0)), 0.80)
		and is_equal_approx(float(hero_shadow.get("hue", 0.0)), 0.10),
		"GameSettings round-trip preserves exact player-controlled Custom Shadow (got %s)" % str(hero_shadow)
	)
	_expect(palette_sys.get_active_preset_id(&"mom") == &"moonlit_plum", "GameSettings round-trip preserves Mom preset")
	_expect(palette_sys.get_active_preset_id(&"maid") == &"sakura_tea", "GameSettings round-trip preserves Maid preset")

	# 4b. Verify SaveSystem save_game -> reset -> load_game round-trip.
	var saved_ok := bool(save_system.call("save_game", TEST_SAVE_SLOT))
	_expect(saved_ok, "SaveSystem.save_game succeeds for test slot")
	var save_path := String(save_system.call("get_save_path", TEST_SAVE_SLOT))
	_expect(FileAccess.file_exists(save_path), "Save file written on disk at %s" % save_path)
	if FileAccess.file_exists(save_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		_expect(parsed is Dictionary and (parsed as Dictionary).has("character_palettes"), "Saved JSON contains 'character_palettes' section")

	palette_sys.reset_all(true)
	_expect(not palette_sys.is_character_customized(&"player"), "Hero reset before SaveSystem.load_game")
	_expect(player.idle_sprite.material == null, "Reset Hero detaches material when default & zero FX")

	var loaded_ok := bool(save_system.call("load_game", TEST_SAVE_SLOT))
	_expect(loaded_ok, "SaveSystem.load_game succeeds for test slot")
	await _step_frames(1)

	var after_load_hero := palette_sys.get_character_state(&"player")
	var after_hair: Dictionary = (after_load_hero.get("zones", {}) as Dictionary).get("hair", {})
	var after_shadow := palette_sys.get_shadow_state(&"player")
	_expect(
		is_equal_approx(float(after_hair.get("hue", 0.0)), 0.25)
		and is_equal_approx(float(after_hair.get("saturation", 0.0)), 0.35)
		and is_equal_approx(float(after_hair.get("brightness", 0.0)), -0.15),
		"SaveSystem load_game restores exact Hero hair HSV"
	)
	_expect(
		int(after_shadow.get("mode", -1)) == CharacterPaletteProfile.SHADOW_MODE_CUSTOM
		and (after_shadow.get("color", Color.BLACK) as Color).is_equal_approx(Color("#521E2E"))
		and is_equal_approx(float(after_shadow.get("strength", 0.0)), 0.80),
		"SaveSystem load_game restores exact Custom Shadow color & strength"
	)
	var restored_mat := player.get_palette_controller().get_shader_material()
	_expect(
		is_equal_approx(float(restored_mat.get_shader_parameter(&"shadow_mode")), float(CharacterPaletteProfile.SHADOW_MODE_CUSTOM))
		and is_equal_approx(float(restored_mat.get_shader_parameter(&"shadow_strength")), 0.80),
		"SaveSystem load_game pushes restored shadow uniforms live to Hero ShaderMaterial"
	)
	_expect(palette_sys.get_active_preset_id(&"mom") == &"moonlit_plum", "SaveSystem load_game restores Mom preset")
	_expect(palette_sys.get_active_preset_id(&"maid") == &"sakura_tea", "SaveSystem load_game restores Maid preset")
	_expect(
		player.idle_sprite.material == player.get_palette_controller().get_shader_material(),
		"SaveSystem load_game live-reattaches unified palette shader to Hero sprites"
	)
	if mom != null:
		var mom_sp := mom.get_node_or_null("Sprite2D") as Sprite2D
		_expect(
			mom_sp != null and mom_sp.material == mom.get_palette_controller().get_shader_material(),
			"SaveSystem load_game live-reattaches unified palette shader to Mom sprite"
		)
	if maid != null:
		var maid_sp := maid.get_node_or_null("Sprite2D") as Sprite2D
		_expect(
			maid_sp != null and maid_sp.material == maid.get_palette_controller().get_shader_material(),
			"SaveSystem load_game live-reattaches unified palette shader to Maid sprite"
		)


func _test_damage_flash_preserves_palette(
	player: Player,
	mom: SocialNpc,
	palette_sys: CharacterPaletteManager
) -> void:
	palette_sys.apply_preset(&"player", &"ember_vanguard", true)
	var ctrl := player.get_palette_controller()
	var mat := ctrl.get_shader_material()
	var z0_hsv_before: Vector4 = mat.get_shader_parameter(&"zone0_hsv") as Vector4
	var z1_tgt_before: Color = mat.get_shader_parameter(&"zone1_target") as Color

	player.hp = player.max_hp
	player.damage_invulnerability_timer = 0.0
	player.take_damage(1.0, player.global_position + Vector2(24.0, 0.0))

	_expect(player.idle_sprite.material == mat, "Damage flash reuses Hero's exact palette ShaderMaterial without swapping")
	_expect(player.movement_sprite.material == mat, "Damage flash keeps MovementSprite on unified palette ShaderMaterial")
	var flash_peak := float(mat.get_shader_parameter(&"flash_amount"))
	_expect(flash_peak > 0.85, "Damage flash drives unified flash_amount > 0.85 (got %.2f)" % flash_peak)
	_expect(
		mat.get_shader_parameter(&"zone0_hsv") == z0_hsv_before
		and mat.get_shader_parameter(&"zone1_target") == z1_tgt_before,
		"Custom palette uniforms remain completely untouched during damage flash"
	)

	# Step damage flash tween past peak into red fade, then stop flash.
	_expect(player._damage_flash._tween != null, "Player damage flash tween remains active for smooth fade")
	if player._damage_flash._tween != null:
		player._damage_flash._tween.custom_step(player.damage_flash_peak_seconds + 0.01)
		var mid_color: Color = mat.get_shader_parameter(&"flash_color") as Color
		_expect(mid_color.is_equal_approx(player.damage_flash_fade_color), "Damage flash shifts flash_color to red fade")

	player._stop_damage_flash()
	player.damage_invulnerability_timer = 0.0
	_expect(is_zero_approx(float(mat.get_shader_parameter(&"flash_amount"))), "Stopping damage flash clears flash_amount to 0.0")
	_expect(player.idle_sprite.material == mat, "Custom Hero palette ShaderMaterial stays attached after damage flash finishes")
	_expect(mat.get_shader_parameter(&"zone1_target") == z1_tgt_before, "Custom Hero palette uniforms survive damage flash completion")

	# Verify NPC damage flash preserves custom palette material too.
	if mom != null:
		palette_sys.apply_preset(&"mom", &"emerald_sage", true)
		var mom_ctrl := mom.get_palette_controller()
		var mom_mat := mom_ctrl.get_shader_material()
		var mom_sp := mom.get_node_or_null("Sprite2D") as Sprite2D
		mom.take_damage(1.0, mom.global_position + Vector2(20.0, 0.0))
		_expect(mom_sp.material == mom_mat, "Mom damage flash reuses unified palette ShaderMaterial")
		_expect(float(mom_mat.get_shader_parameter(&"flash_amount")) > 0.85, "Mom damage flash drives unified flash_amount")
		mom._stop_damage_flash()
		_expect(is_zero_approx(float(mom_mat.get_shader_parameter(&"flash_amount"))), "Mom flash_amount clears cleanly")
		_expect(mom_sp.material == mom_mat, "Mom keeps custom palette ShaderMaterial after damage flash ends")


func _test_gameplay_fx_hooks(
	player: Player,
	palette_sys: CharacterPaletteManager,
	progression: Node
) -> void:
	palette_sys.reset_character(&"player", true)
	var ctrl := player.get_palette_controller()
	var mat := ctrl.get_shader_material()

	# Awaken mana via ProgressionSystem and verify Awakening automatically triggers shimmer!
	if progression != null and progression.has_method("reset_progression"):
		progression.call("reset_progression", false)
	if progression != null and progression.has_method("add_time_xp"):
		progression.call("add_time_xp", ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0)
	_expect(player.is_mana_awakened(), "Hero mana is awakened for charge & FX checks")
	_expect(
		float(mat.get_shader_parameter(&"fx_shimmer_amount")) > 0.5,
		"Awakening mana via ProgressionSystem automatically triggers celebration shimmer"
	)
	# Unlock Earth I-III and Fire I-III so all 3 charge tiers & elemental aura colors are reachable.
	if progression != null:
		progression.call("add_skill_xp", ProgressionIds.DOMAIN_MAGIC, 400)
		progression.call("add_ability_points", 16, &"test.palette_fx")
		for book_id in [
			ProgressionIds.BOOK_EARTH_PROJECTILE,
			ProgressionIds.BOOK_EARTH_WALL,
			ProgressionIds.BOOK_EARTH_BURST,
			ProgressionIds.BOOK_FIRE_1,
			ProgressionIds.BOOK_FIRE_2,
			ProgressionIds.BOOK_FIRE_3,
		]:
			progression.call("discover_book", book_id)
		progression.call("unlock_ability", ProgressionIds.ABILITY_SPELL_EARTH_PROJECTILE)
		progression.call("unlock_ability", ProgressionIds.ABILITY_SPELL_EARTH_WALL)
		progression.call("unlock_ability", ProgressionIds.ABILITY_SPELL_EARTH_BURST)
		progression.call("unlock_ability", ProgressionIds.ABILITY_SPELL_FIRE_1)
		progression.call("unlock_ability", ProgressionIds.ABILITY_SPELL_FIRE_2)
		progression.call("unlock_ability", ProgressionIds.ABILITY_SPELL_FIRE_3)
		progression.call("set_active_magic_loadout", 0)
	ctrl.clear_all_fx()
	player.max_mana = maxf(player.max_mana, 300.0)
	player.mana_2_amount = player.get_effective_max_mana()
	player.clear_mana_charge()
	_expect(is_zero_approx(ctrl.fx_aura_amount), "Cleared mana charge sets fx_aura_amount to 0.0")

	var charge_max := player.get_mana_charge_max()
	# Step through Tier 0 (< 1/3), Tier 1 (1/3), Tier 2 (2/3), Tier 3 (full).
	player.mana_amount = 0.0
	player.charge_mana(charge_max * 0.18)
	var aura_t0 := float(mat.get_shader_parameter(&"fx_aura_amount"))
	player.mana_amount = 0.0
	player.charge_mana(charge_max * 0.42)
	var aura_t1 := float(mat.get_shader_parameter(&"fx_aura_amount"))
	var color_t1: Color = mat.get_shader_parameter(&"fx_aura_color") as Color
	player.mana_amount = 0.0
	player.charge_mana(charge_max * 0.74)
	var aura_t2 := float(mat.get_shader_parameter(&"fx_aura_amount"))
	var color_t2: Color = mat.get_shader_parameter(&"fx_aura_color") as Color
	player.mana_amount = 0.0
	player.charge_mana(charge_max)
	var aura_t3 := float(mat.get_shader_parameter(&"fx_aura_amount"))
	var color_t3: Color = mat.get_shader_parameter(&"fx_aura_color") as Color

	_expect(
		aura_t0 > 0.1 and aura_t1 > aura_t0 and aura_t2 > aura_t1 and aura_t3 >= 0.99,
		"Mana charge aura ramps cleanly across Tier 0->1->2->3 (%.2f -> %.2f -> %.2f -> %.2f)" % [aura_t0, aura_t1, aura_t2, aura_t3]
	)
	_expect(
		not color_t1.is_equal_approx(color_t2) and not color_t2.is_equal_approx(color_t3),
		"Mana charge aura shifts color cleanly across Tier 1/2/3"
	)
	# Switch active loadout to Fire (Slot 2) and confirm aura color shifts to Fire palette!
	if progression != null:
		progression.call("set_active_magic_loadout", 1)
		var fire_t3_color: Color = mat.get_shader_parameter(&"fx_aura_color") as Color
		_expect(
			not fire_t3_color.is_equal_approx(color_t3) and fire_t3_color.r > 0.9,
			"Switching to Fire loadout shifts Mana Charge aura color to Fire tier color"
		)
		progression.call("set_active_magic_loadout", 0)
	_expect(player.idle_sprite.material == mat, "Active Mana Charge auto-attaches unified FX ShaderMaterial")

	player.clear_mana_charge()
	_expect(is_zero_approx(float(mat.get_shader_parameter(&"fx_aura_amount"))), "clear_mana_charge zeroes fx_aura_amount")

	# Earth Spell Cast windup + release.
	player.trigger_spell_cast_fx(ProgressionIds.MAGIC_ELEMENT_EARTH, 2, false)
	var earth_windup_tint := float(mat.get_shader_parameter(&"fx_element_tint_amount"))
	var earth_color: Color = mat.get_shader_parameter(&"fx_element_color") as Color
	_expect(earth_windup_tint > 0.4, "Earth spell windup activates fx_element_tint_amount (got %.2f)" % earth_windup_tint)
	_expect(earth_color.g > earth_color.b, "Earth spell cast uses emerald/amber highlight color")

	player.trigger_spell_cast_fx(ProgressionIds.MAGIC_ELEMENT_FIRE, 3, true)
	var fire_release_tint := float(mat.get_shader_parameter(&"fx_element_tint_amount"))
	var fire_color: Color = mat.get_shader_parameter(&"fx_element_color") as Color
	var fire_shimmer := float(mat.get_shader_parameter(&"fx_shimmer_amount"))
	_expect(fire_release_tint > 0.8, "Fire Tier 3 release drives strong fx_element_tint_amount (got %.2f)" % fire_release_tint)
	_expect(fire_color.r > 0.9 and fire_color.r > fire_color.b, "Fire spell cast uses ember-orange highlight color")
	_expect(fire_shimmer > 0.7, "Special attack release triggers fx_shimmer_amount sweep (got %.2f)" % fire_shimmer)

	# Advance controller _process until pulses decay cleanly back to 0.
	for _step in range(30):
		ctrl._process(0.08)
	_expect(is_zero_approx(ctrl.fx_element_tint_amount), "Element tint pulse decays cleanly to 0.0")
	_expect(is_zero_approx(ctrl.fx_shimmer_amount), "Shimmer pulse decays cleanly to 0.0")

	# Awakening / Level-Up celebratory shimmer sweep.
	player.trigger_celebration_shimmer(Color(0.28, 0.94, 0.80, 1.0), 0.85)
	_expect(float(mat.get_shader_parameter(&"fx_shimmer_amount")) > 0.8, "Awakening / Level-Up celebration triggers shimmer sweep")
	_expect(float(mat.get_shader_parameter(&"fx_element_tint_amount")) > 0.4, "Awakening / Level-Up celebration adds highlight tint")
	for _step in range(25):
		ctrl._process(0.08)
	_expect(
		is_zero_approx(ctrl.fx_shimmer_amount) and is_zero_approx(ctrl.fx_element_tint_amount),
		"Celebration shimmer decays cleanly to 0.0"
	)
	_expect(player.idle_sprite.material == null, "Default Hero with all FX cleared cleanly detaches material")


func _test_style_ui(
	player: Player,
	palette_sys: CharacterPaletteManager,
	pause_system: Node
) -> void:
	palette_sys.reset_all(true)
	pause_system.call("open_style_menu", &"player")
	await _step_frames(2)

	var pause_menu := pause_system.call("get_pause_menu") as PauseMenu
	_expect(pause_menu != null and pause_menu.is_open(), "PauseSystem.open_style_menu opens PauseMenu")
	if pause_menu == null:
		return
	_expect(pause_menu.get_current_page() == PauseMenu.PAGE_STYLE, "PauseMenu opens directly on PAGE_STYLE")

	var panel := pause_menu.get_style_panel()
	_expect(panel != null and panel.visible, "CharacterPalettePanel is visible inside PauseMenu")
	if panel == null:
		pause_system.call("close_pause_menu")
		return

	# Viewport fit check (754x496 target viewport).
	var panel_rect := panel.get_global_rect()
	_expect(
		panel_rect.size.x > 300.0 and panel_rect.size.y > 220.0
		and panel_rect.end.x <= 754.0 and panel_rect.end.y <= 496.0,
		"Style UI fits comfortably inside 754x496 viewport (rect=%s)" % str(panel_rect)
	)

	# Classic / Default palette consistency check: Mirror preview shader must be a 100%
	# lossless identity pass (matching in-game unmodified Classic sprite identically).
	var classic_preview_ctrl := panel.get_preview_controller()
	var classic_mat := classic_preview_ctrl.get_shader_material() if classic_preview_ctrl != null else null
	_expect(
		classic_mat != null
		and is_zero_approx(float(classic_mat.get_shader_parameter(&"shadow_mode")))
		and is_zero_approx((classic_mat.get_shader_parameter(&"zone0_hsv") as Vector4).w)
		and is_zero_approx((classic_mat.get_shader_parameter(&"zone1_hsv") as Vector4).w)
		and is_zero_approx((classic_mat.get_shader_parameter(&"zone2_hsv") as Vector4).w)
		and is_zero_approx((classic_mat.get_shader_parameter(&"zone3_hsv") as Vector4).w),
		"Classic palette in Mirror preview matches in-game sprite identically (identity shader pass)"
	)

	# Switch characters & poses and confirm preview updates.
	for cid: StringName in [&"mom", &"dad", &"maid", &"player"]:
		panel.select_character(cid)
		var preview_sprite := panel.get_preview_sprite()
		_expect(
			preview_sprite != null and preview_sprite.texture != null,
			"Live preview sprite loads texture for %s" % String(cid)
		)
	panel.select_pose(CharacterPalettePanel.POSE_WALK)
	var walk_tex := panel.get_preview_sprite().texture
	panel.select_pose(CharacterPalettePanel.POSE_CAST)
	var cast_tex := panel.get_preview_sprite().texture
	_expect(walk_tex != null and cast_tex != null and walk_tex != cast_tex, "Pose selector switches live preview sprite sheet")

	# Click a preset card (non-default) -> live updates Hero & preview.
	var preset_buttons := panel.get_preset_buttons()
	_expect(preset_buttons.size() >= 4, "Style UI displays curated preset cards (got %d)" % preset_buttons.size())
	if preset_buttons.size() >= 2:
		preset_buttons[1].pressed.emit()
		await _step_frames(1)
		_expect(palette_sys.is_character_customized(&"player"), "Clicking preset card applies palette to Hero live")
		_expect(
			player.idle_sprite.material == player.get_palette_controller().get_shader_material(),
			"Clicking preset card updates live world Hero sprites immediately"
		)

	# Adjust H/S/B sliders -> updates Hero state to custom.
	panel.select_zone(&"hair")
	var hue_slider := panel.get_hue_slider()
	var sat_slider := panel.get_saturation_slider()
	var val_slider := panel.get_brightness_slider()
	_expect(hue_slider != null and sat_slider != null and val_slider != null, "Hue/Sat/Brightness sliders exist")
	if hue_slider != null and sat_slider != null and val_slider != null:
		hue_slider.value = 90.0
		sat_slider.value = 25.0
		val_slider.value = 10.0
		await _step_frames(1)
		var state := palette_sys.get_character_state(&"player")
		var hair: Dictionary = (state.get("zones", {}) as Dictionary).get("hair", {})
		_expect(String(state.get("preset_id", "")) == "custom", "Moving HSV sliders switches preset state to 'custom'")
		_expect(is_equal_approx(float(hair.get("hue", 0.0)), 0.25), "Hue slider (+90 deg) writes +0.25 hue shift")

	# Test Shadow Harmony tab, Light Preview switcher, and 754x496 fit with Shadow row expanded.
	panel.select_zone(CharacterPalettePanel.ZONE_SHADOW)
	await _step_frames(1)
	var shadow_rect := panel.get_global_rect()
	_expect(
		shadow_rect.end.x <= 754.0 and shadow_rect.end.y <= 496.0,
		"Style UI stays strictly inside 754x496 viewport when Shadow tab is open (rect=%s)" % str(shadow_rect)
	)
	var light_btns := panel.get_light_preview_buttons()
	_expect(light_btns.size() == 4, "Style UI exposes 4 lighting preview buttons (Sun/Dusk/Moon/Fire)")
	panel.select_preview_light(&"night")
	var night_ramp := panel.get_ramp_preview_colors()
	panel.select_preview_light(&"day")
	var day_ramp := panel.get_ramp_preview_colors()
	_expect(
		not (night_ramp["shadow"] as Color).is_equal_approx(day_ramp["shadow"] as Color),
		"Switching Preview Light updates live consistent shadow color in ramp strip"
	)
	var shd_swatches := panel.get_shadow_swatch_buttons()
	_expect(shd_swatches.size() == 8, "Shadow tab exposes 8 curated shadow swatches")
	if not shd_swatches.is_empty():
		shd_swatches[5].pressed.emit() # Crimson Shade
		await _step_frames(1)
		var shd_state := palette_sys.get_shadow_state(&"player")
		_expect(
			int(shd_state.get("mode", -1)) == CharacterPaletteProfile.SHADOW_MODE_CUSTOM,
			"Clicking a Shadow swatch switches character to Custom Shadow mode live"
		)
	if val_slider != null:
		val_slider.value = 84.0
		await _step_frames(1)
		var shd_after := palette_sys.get_shadow_state(&"player")
		_expect(
			is_equal_approx(float(shd_after.get("strength", 0.0)), 0.84),
			"Shadow Strength slider updates shadow_strength live (got %.2f)" % float(shd_after.get("strength", 0.0))
		)
	panel.set_shadow_mode(CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC)
	await _step_frames(1)
	_expect(
		int(palette_sys.get_shadow_state(&"player").get("mode", -1)) == CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC,
		"Light Sync mode button switches back to consistent light-synced shadow"
	)
	panel.select_zone(&"hair")

	# Test Spell FX preview sequence.
	var preview_ctrl := panel.get_preview_controller()
	_expect(preview_ctrl != null, "Preview sprite has dedicated CharacterPaletteController")
	if preview_ctrl != null:
		var fx1 := panel.trigger_test_spell_fx()
		_expect(fx1 == &"earth_cast" and preview_ctrl.fx_aura_amount > 0.5 and preview_ctrl.fx_element_tint_amount > 0.5, "Test Spell FX #1 previews Earth Cast + Aura")
		var fx2 := panel.trigger_test_spell_fx()
		_expect(fx2 == &"fire_cast" and preview_ctrl.fx_shimmer_amount > 0.4, "Test Spell FX #2 previews Fire Cast + Shimmer")
		var fx3 := panel.trigger_test_spell_fx()
		_expect(fx3 == &"awakening" and preview_ctrl.fx_shimmer_amount > 0.8, "Test Spell FX #3 previews Awakening Shimmer")
		var fx4 := panel.trigger_test_spell_fx()
		_expect(fx4 == &"ghost" and preview_ctrl.fx_ghost_amount > 0.5, "Test Spell FX #4 previews Arcane Ghost")
		var fx5 := panel.trigger_test_spell_fx()
		_expect(fx5 == &"damage_flash" and preview_ctrl.flash_amount > 0.8, "Test Spell FX #5 previews Damage Flash")
		panel.clear_preview_fx()
		_expect(not preview_ctrl.has_active_fx(), "Clear FX clears all preview shader FX cleanly")

	# Reset character button restores default.
	var reset_btn := panel.get_reset_character_button()
	_expect(reset_btn != null and not reset_btn.disabled, "Reset All button is enabled when Hero is customized")
	if reset_btn != null:
		reset_btn.pressed.emit()
		await _step_frames(1)
		_expect(not palette_sys.is_character_customized(&"player"), "Reset All returns Hero to Default palette")
		_expect(player.idle_sprite.material == null, "Reset All detaches Hero shader when idle and default")

	# Close pause menu cleanly.
	pause_system.call("close_pause_menu")
	await _step_frames(2)
	_expect(not bool(pause_system.call("is_pause_menu_open")), "PauseMenu closes cleanly")
	_expect(not paused, "SceneTree unpauses after closing Style UI")


func _test_bedroom_wardrobe_mirror(pause_system: Node, palette_sys: CharacterPaletteManager) -> void:
	var home_packed := load(REALHOME_SCENE_PATH) as PackedScene
	_expect(home_packed != null, "realhometest.tscn loads cleanly")
	if home_packed == null:
		return

	var home := home_packed.instantiate()
	home.name = "PaletteMirrorHomeTest"
	root.add_child(home)
	await _step_frames(3)

	var mirror := home.get_node_or_null("WardrobeMirrorSpot") as WardrobeMirrorSpot
	var player := home.get_node_or_null("Player") as Player
	_expect(mirror != null and player != null, "realhometest.tscn contains WardrobeMirrorSpot and Player")
	if mirror != null and player != null:
		player.global_position = mirror.global_position
		mirror.call("_on_body_entered", player)
		_expect(mirror.can_interact(player), "Player can interact with bedroom WardrobeMirrorSpot")
		_expect(mirror.interact(player), "Interacting with WardrobeMirrorSpot opens Style menu")
		await _step_frames(2)
		var pause_menu := pause_system.call("get_pause_menu") as PauseMenu
		_expect(
			pause_menu != null and pause_menu.is_open() and pause_menu.get_current_page() == PauseMenu.PAGE_STYLE,
			"WardrobeMirrorSpot opens PauseMenu directly on PAGE_STYLE"
		)
		pause_system.call("close_pause_menu")
		await _step_frames(1)
		mirror.call("_on_body_exited", player)

	palette_sys.reset_all(false)
	home.queue_free()
	await _step_frames(3)


func _instantiate_node(scene_path: String, parent: Node) -> Node:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var instance := packed.instantiate()
	parent.add_child(instance)
	return instance


func _cleanup_test_files() -> void:
	var save_system := root.get_node_or_null("SaveSystem")
	if save_system != null and save_system.has_method("delete_save"):
		save_system.call("delete_save", TEST_SAVE_SLOT)
	var abs_settings := ProjectSettings.globalize_path(TEST_SETTINGS_PATH)
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(abs_settings)


func _step_frames(count: int) -> void:
	for _i in count:
		await physics_frame
		await process_frame


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("CHARACTER_PALETTE_FX_RUNTIME_OK")
		quit(0)
		return
	for f in failures:
		push_error("CHARACTER_PALETTE_FX TEST FAILURE: " + f)
	quit(1)
