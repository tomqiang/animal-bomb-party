class_name PartyPickup
extends Node2D

var cell := Vector2i.ZERO
var kind := "range"
var net_id := 0

func setup(new_cell: Vector2i, world_position: Vector2, new_kind: String) -> void:
	cell = new_cell
	position = world_position
	kind = new_kind
	z_index = 3

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var time := Time.get_ticks_msec() / 1000.0
	var bob := sin(time * 7.0) * 3.0
	var pulse := 1.0 + sin(time * 5.0) * 0.12
	var accent := pickup_accent_color()
	draw_rect(Rect2(Vector2(-4, -34 + bob), Vector2(8, 37)), Color(accent, .13), true)
	draw_circle(Vector2(0, bob), 29 * pulse, Color(accent, .15))
	for index in 4:
		var angle := time * 2.5 + TAU * float(index) / 4.0
		var sparkle := Vector2(cos(angle), sin(angle)) * 24.0
		draw_circle(sparkle + Vector2(0, bob), 2.0, accent.lightened(0.38))
	draw_ellipse(Vector2(8, 13), 26.0, 7.0, Color(0, 0, 0, .18))
	draw_circle(Vector2(0, bob), 20, accent.darkened(0.18))
	draw_arc(Vector2(0, bob), 20.0, 0.0, TAU, 24, accent.lightened(0.30), 2.5)
	draw_circle(Vector2(-5, bob - 6), 6, Color(1.0, 1.0, 1.0, 0.42))
	var icon_color := Color("fffbe8")
	if kind == "range":
		draw_line(Vector2(-10, bob), Vector2(10, bob), icon_color, 5)
		draw_line(Vector2(0, bob - 10), Vector2(0, bob + 10), icon_color, 5)
	elif kind == "speed":
		draw_line(Vector2(-10, bob + 8), Vector2(3, bob - 8), icon_color, 5)
		draw_line(Vector2(3, bob - 8), Vector2(11, bob + 2), icon_color, 5)
	elif kind == "kick":
		draw_line(Vector2(-11, bob + 7), Vector2(11, bob - 7), icon_color, 5)
		draw_circle(Vector2(11, bob - 7), 5, icon_color)
	elif kind == "shield":
		draw_arc(Vector2(0, bob), 12, 0.0, TAU, 20, icon_color, 5)
	elif kind == "remote":
		draw_rect(Rect2(-9, bob - 7, 18, 14), icon_color, true)
		draw_circle(Vector2(0, bob), 3, accent.darkened(0.35))
	elif kind == "curse":
		draw_arc(Vector2(0, bob), 12, 0.2, TAU + 0.2, 20, icon_color, 5)
		draw_circle(Vector2(-5, bob - 4), 2.5, accent.darkened(0.45))
		draw_circle(Vector2(5, bob - 4), 2.5, accent.darkened(0.45))
	else:
		draw_circle(Vector2(0, bob), 10, icon_color)

func pickup_accent_color() -> Color:
	return {
		"range": Color("ef6f61"),
		"bomb": Color("4eb9dc"),
		"speed": Color("8277e8"),
		"shield": Color("4ccfd8"),
		"kick": Color("ee9257"),
		"remote": Color("a77ae3"),
		"curse": Color("ca64c9")
	}.get(kind, Color("e1bd55"))
