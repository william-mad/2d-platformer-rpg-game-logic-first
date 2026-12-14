extends Sprite2D

const TEXTURE_PATH := "res://images/sprites/characters/player/punch_impact.png"
const FRAME_END_TIMES := [0.03, 0.07, 0.11, 0.14]

var elapsed: float = 0.0


func configure(facing_x: float) -> void:
	# Use the strike's captured direction, never the player's current facing
	# or the target's feet/root position. Mirroring keeps the pixel edges crisp.
	flip_h = facing_x < 0.0


func _ready() -> void:
	texture = load(TEXTURE_PATH) as Texture2D
	hframes = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 20
	# The first contact frame holds with the world during shared hit-stop.
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= FRAME_END_TIMES[-1]:
		queue_free()
		return
	while frame < hframes - 1 and elapsed >= FRAME_END_TIMES[frame]:
		frame += 1
