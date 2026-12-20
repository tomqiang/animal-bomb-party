class_name BounceMushroom
extends Node2D
## A non-interactive arena object. The locked player lures the boss close to
## the currently glowing mushroom; the boss landing is what triggers it.

var cell := Vector2i.ZERO
var is_active := false
var is_spent := false
var pulse_time := 0.0
var collapse_time_left := 0.0
var bounce_time_left := 0.0
const COLLAPSE_DURATION := 1.30
const BOUNCE_DURATION := 0.62
var sign_panel := Panel.new()
var sign_title := Label.new()
var sign_hint := Label.new()

func configure(new_cell: Vector2i, world_position: Vector2) -> void:
	cell = new_cell
	position = world_position
	z_index = 1
	build_sign()

func build_sign() -> void:
	sign_panel.position = Vector2(-112, -132)
	sign_panel.size = Vector2(224, 54)
	sign_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.11, 0.08, 0.88)
	style.border_color = Color("f2ae45")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.shadow_color = Color(0, 0, 0, 0.28)
	style.shadow_size = 4
	sign_panel.add_theme_stylebox_override("panel", style)
	add_child(sign_panel)
	sign_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_title.position = Vector2(8, 4)
	sign_title.size = Vector2(208, 24)
	sign_title.add_theme_font_size_override("font_size", 18)
	sign_panel.add_child(sign_title)
	sign_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_hint.position = Vector2(8, 28)
	sign_hint.size = Vector2(208, 20)
	sign_hint.add_theme_font_size_override("font_size", 13)
	sign_hint.add_theme_color_override("font_color", Color("fff4c9"))
	sign_panel.add_child(sign_hint)
	refresh_sign()

func activate() -> void:
	is_spent = false
	is_active = true
	refresh_sign()
	queue_redraw()

func collapse() -> void:
	is_active = false
	is_spent = true
	bounce_time_left = BOUNCE_DURATION
	collapse_time_left = COLLAPSE_DURATION
	refresh_sign()
	queue_redraw()

func refresh_sign() -> void:
	sign_panel.visible = is_active or collapse_time_left > 0.0
	if is_active:
		sign_title.text = "发光弹弹菇！"
		sign_title.add_theme_color_override("font_color", Color("fff4ad"))
		sign_hint.text = "把团团引到这里！"
	elif collapse_time_left > 0.0:
		sign_title.text = "弹弹菇缩回地下"
		sign_title.add_theme_color_override("font_color", Color("b5a496"))
		sign_hint.text = "另一朵正在发光"

func _process(delta: float) -> void:
	pulse_time += delta
	bounce_time_left = maxf(0.0, bounce_time_left - delta)
	if collapse_time_left > 0.0:
		collapse_time_left = maxf(0.0, collapse_time_left - delta)
		refresh_sign()
	queue_redraw()

func _draw() -> void:
	if is_spent and collapse_time_left <= 0.0:
		return
	var rise := 1.0
	if collapse_time_left > 0.0:
		rise = clampf(collapse_time_left / COLLAPSE_DURATION, 0.0, 1.0)
	var squash := 1.0
	if bounce_time_left > 0.0:
		var bounce_phase := 1.0 - bounce_time_left / BOUNCE_DURATION
		squash = 1.0 - sin(bounce_phase * PI) * 0.46
	var glow := 0.42 + sin(pulse_time * 7.0) * 0.15
	if is_active:
		draw_circle(Vector2(0, 8), 73, Color(1.0, 0.75, 0.18, glow))
		draw_arc(Vector2(0, 8), 70, 0.0, TAU, 36, Color("fff1a0"), 4.0)
	draw_set_transform(Vector2(0, (1.0 - rise) * 36.0), 0.0, Vector2(1.0 + (1.0 - squash) * 0.24, (0.58 + rise * 0.42) * squash))
	draw_circle(Vector2(0, 30), 42, Color(0.14, 0.12, 0.10, 0.34))
	draw_rect(Rect2(-25, -2, 50, 47), Color("ffe7a2"), true)
	draw_circle(Vector2(0, -10), 57, Color("7e3f25"))
	draw_circle(Vector2(0, -15), 52, Color("f19a32"))
	draw_circle(Vector2(-21, -28), 12, Color("fff2ae"))
	draw_circle(Vector2(17, -4), 9, Color("fff2ae"))
	draw_circle(Vector2(0, -39), 8, Color("fff2ae"))
	draw_arc(Vector2(0, -15), 53, 0.0, TAU, 32, Color("ffd465"), 4.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if is_active:
		var arrow_y := -91.0 + sin(pulse_time * 7.0) * 5.0
		draw_colored_polygon(PackedVector2Array([Vector2(0, arrow_y), Vector2(-14, arrow_y - 19), Vector2(14, arrow_y - 19)]), Color("fff3a3"))
