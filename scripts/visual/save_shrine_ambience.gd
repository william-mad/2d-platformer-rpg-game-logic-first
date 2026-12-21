extends Node2D

## Pixel-snapped ambient animation for the Waystone Shrine:
## - Gentle levitation bob on the faceted crystal
## - Soft breathing luminance on the etched stone rune & crystal aura
## - Crisp 2x2 pixel mana motes rising gently from the stone cradle

const MOTE_COUNT: int = 5
const MOTE_PERIODS: Array[float] = [3.4, 4.1, 3.7, 4.5, 3.9]
const MOTE_OFFSETS_X: Array[float] = [-12.0, -5.0, 2.0, 9.0, 14.0]
const MOTE_PHASES: Array[float] = [0.0, 0.23, 0.48, 0.71, 0.89]

const COLOR_IDLE_AURA := Color(0.38, 0.88, 1.0, 0.22)
const COLOR_HOVER_AURA := Color(0.68, 0.96, 1.0, 0.38)
const COLOR_OK_AURA := Color(0.38, 0.96, 0.62, 0.42)
const COLOR_ERR_AURA := Color(0.98, 0.36, 0.30, 0.42)

const COLOR_RUNE_IDLE := Color(0.62, 0.94, 1.0, 0.72)
const COLOR_RUNE_HOVER := Color(0.88, 0.98, 1.0, 0.98)
const COLOR_RUNE_OK := Color(0.48, 1.0, 0.68, 1.0)
const COLOR_RUNE_ERR := Color(1.0, 0.44, 0.38, 1.0)

const COLOR_CRYSTAL_IDLE := Color(1.0, 1.0, 1.0, 1.0)
const COLOR_CRYSTAL_HOVER := Color(1.14, 1.16, 1.18, 1.0)
const COLOR_CRYSTAL_OK := Color(0.76, 1.18, 0.88, 1.0)
const COLOR_CRYSTAL_ERR := Color(1.18, 0.72, 0.68, 1.0)

@export var crystal_rest_y: float = -82.0
@export var bob_amplitude: float = 3.0
@export var bob_speed: float = 2.1

@onready var orb_sprite: Sprite2D = get_node_or_null("OrbVisual") as Sprite2D
@onready var rune_glow_sprite: Sprite2D = get_node_or_null("RuneGlowSprite") as Sprite2D
@onready var crystal_aura: Sprite2D = get_node_or_null("CrystalAura") as Sprite2D

var _elapsed: float = 0.0
var _highlighted: bool = false
var _feedback_active: bool = false
var _feedback_ok: bool = true


func _ready() -> void:
	_apply_visual_state(0.0)


func set_shrine_state(highlighted: bool, feedback_active: bool, feedback_ok: bool) -> void:
	_highlighted = highlighted
	_feedback_active = feedback_active
	_feedback_ok = feedback_ok
	_apply_visual_state(_elapsed)
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	_apply_visual_state(_elapsed)
	queue_redraw()


func _apply_visual_state(t: float) -> void:
	var wave := sin(t * bob_speed)
	var pulse := 0.5 + 0.5 * sin(t * 2.6 + 0.4)
	# Snap crystal vertical bob to 2px pixel-art steps so pixels never shimmer!
	var bob_offset := roundf((wave * bob_amplitude) * 0.5) * 2.0

	if orb_sprite != null:
		orb_sprite.position.y = crystal_rest_y + bob_offset
		if _feedback_active:
			orb_sprite.modulate = COLOR_CRYSTAL_OK if _feedback_ok else COLOR_CRYSTAL_ERR
		elif _highlighted:
			orb_sprite.modulate = COLOR_CRYSTAL_HOVER
		else:
			orb_sprite.modulate = COLOR_CRYSTAL_IDLE

	if rune_glow_sprite != null:
		var rune_col := COLOR_RUNE_IDLE
		if _feedback_active:
			rune_col = COLOR_RUNE_OK if _feedback_ok else COLOR_RUNE_ERR
		elif _highlighted:
			rune_col = COLOR_RUNE_HOVER
		else:
			rune_col.a = lerpf(0.48, 0.84, pulse)
		rune_glow_sprite.modulate = rune_col

	if crystal_aura != null:
		crystal_aura.position.y = crystal_rest_y + bob_offset
		var aura_col := COLOR_IDLE_AURA
		if _feedback_active:
			aura_col = COLOR_OK_AURA if _feedback_ok else COLOR_ERR_AURA
		elif _highlighted:
			aura_col = COLOR_HOVER_AURA
		else:
			aura_col.a = lerpf(0.16, 0.28, pulse)
		crystal_aura.modulate = aura_col


func _draw() -> void:
	var base_col := Color(0.62, 0.94, 1.0, 1.0)
	if _feedback_active:
		base_col = Color(0.54, 1.0, 0.72, 1.0) if _feedback_ok else Color(1.0, 0.52, 0.46, 1.0)
	elif _highlighted:
		base_col = Color(0.92, 0.98, 1.0, 1.0)

	for i in range(MOTE_COUNT):
		var period := MOTE_PERIODS[i]
		var progress := fmod((_elapsed / period) + MOTE_PHASES[i], 1.0)
		var fade := sin(progress * PI)
		if fade <= 0.08:
			continue
		var drift_x := MOTE_OFFSETS_X[i] + sin((_elapsed * 1.4) + float(i) * 1.7) * 3.0
		var rise_y := lerpf(-58.0, -104.0, progress)
		# Snap motes onto the 2x2 village pixel grid
		var sx := roundf(drift_x * 0.5) * 2.0
		var sy := roundf(rise_y * 0.5) * 2.0
		var col := base_col
		col.a = fade * (0.78 if _highlighted or _feedback_active else 0.52)
		draw_rect(Rect2(Vector2(sx, sy), Vector2(2.0, 2.0)), col, true)
