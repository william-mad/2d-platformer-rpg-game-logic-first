extends Sprite2D

const TEXTURE := preload("res://images/sprites/characters/player/punch_impact.png")
const FRAME_SECONDS := 0.04

var elapsed: float = 0.0


func _ready() -> void:
	texture = TEXTURE
	hframes = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 20
	# This brief local sprite never pauses the world or moves the camera.
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _process(delta: float) -> void:
	elapsed += delta
	var next_frame := int(elapsed / FRAME_SECONDS)
	if next_frame >= hframes:
		queue_free()
	else:
		frame = next_frame
