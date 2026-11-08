extends SceneTree

# Authoring tool: builds player_wall.png (400x200, 4x2 grid of 100x100 frames).
# Row 0: wall slide loop (frames 0..3). Row 1: ledge grab (4,5) + ledge hold (6,7).
# Head/torso/shorts pixels are blitted from the authored idle sheet so the new
# frames keep the established character exactly; limbs are drawn procedurally
# with the same 1px black outline + 2-tone shading language.
# Blit coordinates are ABSOLUTE frame coordinates (idle-sheet space).

const OUTLINE := Color8(0x00, 0x00, 0x00)
const SKIN := Color8(0xFF, 0xDB, 0xA2)
const SKIN_SHADOW := Color8(0xD6, 0xAC, 0x69)

var sheet: Image
var idle: Image
var head_block: Image      # 23x21 from idle (40,30): hair + face + neck
var torso_top: Image       # 17x7 from idle (43,51): collar + upper shirt
var torso_row: Image       # 17x1 from idle (43,55): plain shirt row
var shorts_row: Image      # 17x1 from idle (43,73): plain shorts row
var shorts_block: Image    # 17x5 from idle (43,73..77): lower shorts + hem


func _initialize() -> void:
	idle = (load("res://images/sprites/characters/player/player_idle.png") as Texture2D).get_image()
	head_block = idle.get_region(Rect2i(40, 30, 23, 21))
	torso_top = idle.get_region(Rect2i(43, 51, 17, 7))
	torso_row = idle.get_region(Rect2i(43, 55, 17, 1))
	shorts_row = idle.get_region(Rect2i(43, 73, 17, 1))
	shorts_block = idle.get_region(Rect2i(43, 73, 17, 5))

	sheet = Image.create(400, 200, false, Image.FORMAT_RGBA8)
	for frame in range(4):
		_draw_wall_slide(frame)
	for frame in range(4, 6):
		_draw_ledge_grab(frame)
	for frame in range(6, 8):
		_draw_ledge_hold(frame)

	sheet.save_png("res://images/sprites/characters/player/player_wall.png")
	_save_preview()
	print("WALL_SHEET_OK")
	quit(0)


func _frame_origin(frame: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i((frame % 4) * 100, (frame / 4) * 100)


func _px(frame: int, x: int, y: int, color: Color) -> void:
	var origin := _frame_origin(frame)
	var tx := origin.x + x
	var ty := origin.y + y
	if tx < 0 or ty < 0 or tx >= 400 or ty >= 200:
		return
	sheet.set_pixel(tx, ty, color)


func _blit(frame: int, block: Image, at: Vector2i) -> void:
	var origin := _frame_origin(frame)
	sheet.blend_rect(block, Rect2i(0, 0, block.get_width(), block.get_height()), origin + at)


# Rasterizes a polyline limb: 1px black outline, main fill, 1px shadow column
# on the limb's left edge (matches the authored leg/arm rendering).
func _limb(frame: int, points: Array, radius: float, main: Color, shade: Color) -> void:
	var cells := {}
	for i in range(points.size() - 1):
		var from := Vector2(points[i][0], points[i][1])
		var to := Vector2(points[i + 1][0], points[i + 1][1])
		var steps := int(ceil(from.distance_to(to) * 4.0)) + 1
		for step in range(steps + 1):
			var t := float(step) / float(steps)
			var center := from.lerp(to, t)
			for dy in range(-int(ceil(radius)), int(ceil(radius)) + 1):
				for dx in range(-int(ceil(radius)), int(ceil(radius)) + 1):
					if Vector2(dx, dy).length() <= radius + 0.25:
						cells[Vector2i(int(center.x) + dx, int(center.y) + dy)] = true
	for cell in cells.keys():
		_px(frame, cell.x, cell.y, main)
	for cell in cells.keys():
		if not cells.has(cell + Vector2i(-1, 0)):
			_px(frame, cell.x, cell.y, shade)
		for n in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			if not cells.has(cell + n):
				_px(frame, cell.x + n.x, cell.y + n.y, OUTLINE)


func _fist(frame: int, center: Vector2, main: Color) -> void:
	var cells := {}
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			if Vector2(dx, dy).length() <= 3.2:
				cells[Vector2i(int(center.x) + dx, int(center.y) + dy)] = true
	for cell in cells.keys():
		_px(frame, cell.x, cell.y, main)
		if main == SKIN and not cells.has(cell + Vector2i(-1, 0)):
			_px(frame, cell.x, cell.y, SKIN_SHADOW)
	for cell in cells.keys():
		for n in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			if not cells.has(cell + n):
				_px(frame, cell.x + n.x, cell.y + n.y, OUTLINE)


func _torso(frame: int, top_y: int, dx: int) -> void:
	_blit(frame, torso_top, Vector2i(43 + dx, top_y))
	for y in range(top_y + 7, top_y + 17):
		_blit(frame, torso_row, Vector2i(43 + dx, y))


func _shorts(frame: int, top_y: int, dx: int) -> void:
	for y in range(top_y, top_y + 4):
		_blit(frame, shorts_row, Vector2i(43 + dx, y))
	_blit(frame, shorts_block, Vector2i(43 + dx, top_y + 4))


# Wall slide: pressed against the wall on the RIGHT (frame x 61 = wall face).
func _draw_wall_slide(frame: int) -> void:
	var bob: int = [0, 1, 0, 1][frame]
	# Far arm reaching to the wall at chest height (behind everything).
	_limb(frame, [[52, 58 + bob], [56, 53 + bob], [58, 48 + bob]], 2.0, SKIN_SHADOW, SKIN_SHADOW)
	_fist(frame, Vector2(59, 44 + bob), SKIN_SHADOW)
	# Far leg: deeply bent, foot planted low on the wall, drawn behind.
	var far_knee: int = [90, 91, 89, 91][frame]
	var far_foot: int = [96, 95, 97, 95][frame]
	_limb(frame, [[46, 80 + bob], [31, far_knee], [58, far_foot]], 2.2, SKIN_SHADOW, SKIN_SHADOW)
	# Torso and shorts (same position as the idle stance).
	_torso(frame, 51 + bob, 0)
	_shorts(frame, 68 + bob, 0)
	# Near leg: knee droops away from the wall, foot planted above it.
	var knee: int = [87, 89, 86, 89][frame]
	var foot_y: int = [89, 91, 88, 92][frame]
	_limb(frame, [[50, 80 + bob], [42, knee], [59, foot_y]], 2.5, SKIN, SKIN_SHADOW)
	# Head: face toward the wall stays visible above the arms.
	_blit(frame, head_block, Vector2i(39, 30 + bob))
	# Near arm: shoulder to the wall, hand flat on it (in front of the chin).
	_limb(frame, [[48, 57 + bob], [53, 53 + bob], [58, 49 + bob]], 2.2, SKIN, SKIN_SHADOW)
	_fist(frame, Vector2(61, 49 + bob), SKIN)


# Ledge grab: hands grip the lip at frame y ~36 (the physics grip bar height),
# body hangs below with dangling legs.
func _draw_ledge_grab(frame: int) -> void:
	var sway: int = [0, 1][frame % 2]
	# Far arm up to the grip bar.
	_limb(frame, [[58 + sway, 62], [64 + sway, 50], [68 + sway, 41]], 2.0, SKIN_SHADOW, SKIN_SHADOW)
	_fist(frame, Vector2(69 + sway, 38), SKIN_SHADOW)
	# Far leg dangling, knee bent.
	_limb(frame, [[50 + sway, 84], [45 + sway, 90], [48 + sway, 95]], 2.6, SKIN_SHADOW, SKIN_SHADOW)
	# Stretched torso and shorts.
	_torso(frame, 58 + sway, 0)
	_shorts(frame, 75 + sway, 0)
	# Near leg dangling with a bend, toes pointed down.
	var foot: Array = [[54, 95], [55, 93]][frame % 2]
	_limb(frame, [[55 + sway, 84], [58 + sway, 90], [foot[0] + sway, foot[1]]], 2.8, SKIN, SKIN_SHADOW)
	# Head just under the grip.
	_blit(frame, head_block, Vector2i(40 + sway, 40))
	# Near arm up to the grip bar.
	_limb(frame, [[54 + sway, 61], [59 + sway, 50], [63 + sway, 41]], 2.2, SKIN, SKIN_SHADOW)
	_fist(frame, Vector2(63 + sway, 37), SKIN)


func _draw_ledge_hold(frame: int) -> void:
	var sway: int = [0, 1][frame % 2]
	var bob: int = [0, 1][frame % 2]
	_limb(frame, [[58 + sway, 62 + bob], [64 + sway, 50 + bob], [68 + sway, 41 + bob]], 2.0, SKIN_SHADOW, SKIN_SHADOW)
	_fist(frame, Vector2(69 + sway, 38 + bob), SKIN_SHADOW)
	_limb(frame, [[50 + sway, 84 + bob], [44 + sway, 91 + bob], [49 + sway, 95 + bob]], 2.6, SKIN_SHADOW, SKIN_SHADOW)
	_torso(frame, 58 + sway + bob, 0)
	_shorts(frame, 75 + sway + bob, 0)
	var foot: Array = [[54, 95], [56, 93]][frame % 2]
	_limb(frame, [[55 + sway, 84 + bob], [58 + sway, 90 + bob], [foot[0] + sway, foot[1] + bob]], 2.8, SKIN, SKIN_SHADOW)
	_blit(frame, head_block, Vector2i(40 + sway, 40 + bob))
	_limb(frame, [[54 + sway, 61 + bob], [59 + sway, 50 + bob], [63 + sway, 41 + bob]], 2.2, SKIN, SKIN_SHADOW)
	_fist(frame, Vector2(63 + sway, 37 + bob), SKIN)


func _save_preview() -> void:
	# Mock wall/ledge overlay so contact alignment is visible (preview only).
	var backdrop := Image.create(400, 200, false, Image.FORMAT_RGBA8)
	backdrop.fill(Color(0.09, 0.1, 0.13))
	for frame in range(4):
		var origin := _frame_origin(frame)
		for y in range(origin.y, origin.y + 100):
			for x in range(origin.x + 61, origin.x + 100):
				var shade := Color(0.42, 0.44, 0.5) if (x + y) % 8 < 4 else Color(0.36, 0.38, 0.44)
				backdrop.set_pixel(x, y, shade)
	for frame in range(4, 8):
		var origin := _frame_origin(frame)
		for x in range(origin.x + 50, origin.x + 100):
			for y in range(origin.y + 36, origin.y + 40):
				backdrop.set_pixel(x, y, Color(0.42, 0.44, 0.5))
			for y in range(origin.y + 40, origin.y + 100):
				backdrop.set_pixel(x, y, Color(0.2, 0.22, 0.27))
	backdrop.blend_rect(sheet, Rect2i(0, 0, 400, 200), Vector2i.ZERO)
	backdrop.resize(1600, 800, Image.INTERPOLATE_NEAREST)
	backdrop.save_png("res://tmp/preview_wall.png")
