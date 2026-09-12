extends Node

# A single additive impulse per camera. Repeated quakes refresh it without
# competing tweens or capturing an already displaced offset as the new baseline.
const NODE_NAME := &"EarthSpellCameraShake"
const STEPS := [Vector2(0, -1), Vector2(0.5, 0.7), Vector2(-0.5, -0.5), Vector2(0.25, 0.4)]
var camera: Camera2D
var applied_offset := Vector2.ZERO
var strength: float = 0.0
var duration: float = 0.0
var elapsed: float = 0.0


static func play(target: Camera2D, amount: float, seconds: float) -> void:
	if not is_instance_valid(target) or amount <= 0.0 or seconds <= 0.0:
		return
	var impulse := target.get_node_or_null(NodePath(NODE_NAME))
	if impulse == null:
		impulse = new()
		impulse.name = NODE_NAME
		impulse.camera = target
		target.add_child(impulse)
	impulse.strength = maxf(impulse.strength, minf(amount, 12.0))
	impulse.duration = maxf(impulse.duration - impulse.elapsed, minf(seconds, 0.4))
	impulse.elapsed = 0.0
	impulse.set_process(true)


func _process(delta: float) -> void:
	if not is_instance_valid(camera):
		queue_free()
		return
	camera.offset -= applied_offset
	applied_offset = Vector2.ZERO
	elapsed += delta
	if elapsed >= duration:
		strength = 0.0
		duration = 0.0
		elapsed = 0.0
		set_process(false)
		return
	var step := int(elapsed / 0.035) % STEPS.size()
	applied_offset = (STEPS[step] * strength * (1.0 - elapsed / duration)).round()
	camera.offset += applied_offset


func _exit_tree() -> void:
	if is_instance_valid(camera):
		camera.offset -= applied_offset
