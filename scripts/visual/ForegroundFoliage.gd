class_name ForegroundFoliage
extends Node2D
## Sparse framing foliage; it stays strictly outside the board's playable area.

@export var low_effects: bool = false
var time_passed: float = 0.0

func _ready() -> void:
	z_index = 5

func _process(delta: float) -> void:
	time_passed += delta
	queue_redraw()

func current_theme() -> String:
	var arena := get_parent().get_node_or_null("Arena") as Arena
	return arena.theme_id if arena != null else "flower_meadow"

func _draw() -> void:
	var theme := current_theme()
	# The generated arena backdrops already include polished foreground framing.
	# Do not layer the old vector bushes/towers over them; their mismatched shapes
	# covered the new pixel art at the lower corners.
	if theme in ["flower_meadow", "mushroom_grove", "moon_mushroom_boss", "moon_castle"]:
		return
	if theme == "moon_castle":
		draw_castle_foreground()
		return
	var left_anchor := Vector2(82, 965)
	var right_anchor := Vector2(1838, 970)
	draw_bush_cluster(left_anchor, -1.0, theme)
	draw_bush_cluster(right_anchor, 1.0, theme)
	if low_effects:
		return
	for index in 5:
		var phase: float = time_passed * 0.55 + float(index) * 1.4
		var leaf := Vector2(95.0 + float(index) * 390.0, 1035.0 + sin(phase) * 14.0)
		draw_colored_polygon(PackedVector2Array([leaf, leaf + Vector2(18, -10), leaf + Vector2(25, 6), leaf + Vector2(8, 14)]), Color(0.31, 0.66, 0.42, 0.52))

func draw_bush_cluster(anchor: Vector2, direction: float, theme: String) -> void:
	var sway: float = sin(time_passed * 1.2 + anchor.x * 0.01) * 5.0
	var dark := Color("164e48") if theme == "flower_meadow" else Color("173a4b")
	var mid := Color("1f6654") if theme == "flower_meadow" else Color("2e5f62")
	var light := Color("4b9866") if theme == "flower_meadow" else Color("5b8179")
	draw_circle(anchor + Vector2(direction * 34 + sway, 28), 66, Color(0.02, 0.12, 0.16, 0.52))
	draw_circle(anchor + Vector2(direction * 10 + sway, -12), 57, dark)
	draw_circle(anchor + Vector2(direction * 68 + sway, 20), 45, mid)
	draw_circle(anchor + Vector2(direction * 20 + sway, -56), 42, Color("36795c"))
	draw_circle(anchor + Vector2(direction * 4 + sway, -73), 23, light)

func draw_castle_foreground() -> void:
	for x in [Vector2(0, 930), Vector2(1760, 930)]:
		draw_rect(Rect2(x, Vector2(160, 150)), Color("14223b"), true)
		draw_colored_polygon(PackedVector2Array([x, x + Vector2(80, -50), x + Vector2(160, 0)]), Color("1d3153"))
		draw_circle(x + Vector2(80, 66), 14, Color("ffeab0", 0.16 + sin(time_passed * 3.0) * 0.06))
