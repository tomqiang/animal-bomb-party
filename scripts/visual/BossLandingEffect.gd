class_name BossLandingEffect
extends Node2D
## Visual-only shockwave, owned by the boss so gameplay remains independent.

var time_left: float = 0.0
var duration: float = 0.0
var is_big: bool = false

func _ready() -> void:
	z_index = -1

func trigger(big_jump: bool) -> void:
	is_big = big_jump
	duration = 0.52 if big_jump else 0.30
	time_left = duration
	queue_redraw()

func _process(delta: float) -> void:
	if time_left <= 0.0:
		return
	time_left = maxf(0.0, time_left - delta)
	queue_redraw()

func _draw() -> void:
	if time_left <= 0.0 or duration <= 0.0:
		return
	var life: float = time_left / duration
	var progress: float = 1.0 - life
	var radius: float = lerpf(44.0, 166.0 if is_big else 94.0, progress)
	draw_arc(Vector2(0, 76), radius, 0.0, TAU, 42, Color(0.96, 0.80, 0.44, life * 0.56), 5.0 * life + 1.0)
	for index in 8:
		var angle: float = TAU * float(index) / 8.0
		var dust := Vector2(cos(angle) * radius * 0.72, 75.0 + sin(angle) * radius * 0.26 - progress * 24.0)
		draw_circle(dust, (5.0 - progress * 2.0) * life, Color(0.76, 0.62, 0.36, life * 0.48))
