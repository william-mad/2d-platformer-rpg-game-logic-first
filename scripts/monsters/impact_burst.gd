class_name ImpactBurst
extends Node2D

## One-shot impact explosion visual: a bright flash disc and an expanding
## ring that scale out to the blast radius and fade. Frees itself.

@export var burst_radius: float = 130.0
@export_range(0.1, 3.0, 0.05, "suffix:s") var burst_seconds: float = 0.5
@export var burst_color: Color = Color(1.0, 0.62, 0.28, 1.0)


func _ready() -> void:
	add_to_group(&"impact_burst")
	modulate = burst_color
	scale = Vector2.ONE * 0.2
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2.ONE * burst_radius, maxf(burst_seconds, 0.05)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "modulate:a", 0.0, maxf(burst_seconds, 0.05))
	tween.tween_callback(Callable(self, "queue_free"))
