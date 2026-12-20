class_name ForestParallax
extends Node2D
## Background-only moonlit forest. It never touches the gameplay grid.

const FLOWER_MEADOW_BACKGROUND: Texture2D = preload("res://assets/art/arenas/flower_meadow_background_v2.png")
const MUSHROOM_GROVE_BACKGROUND: Texture2D = preload("res://assets/art/arenas/mushroom_grove_background_v2.png")
const MOON_CASTLE_BACKGROUND: Texture2D = preload("res://assets/art/arenas/moon_castle_background_v2.png")

@export var low_effects: bool = false
var time_passed: float = 0.0

func _ready() -> void:
	z_index = -5

func _process(delta: float) -> void:
	time_passed += delta
	queue_redraw()

func current_theme() -> String:
	var arena := get_parent().get_node_or_null("Arena") as Arena
	return arena.theme_id if arena != null else "flower_meadow"

func _draw() -> void:
	var theme := current_theme()
	var background := background_for_theme(theme)
	if background != null:
		draw_texture_rect(background, Rect2(Vector2.ZERO, Vector2(1920, 1080)), false)
	else:
		draw_procedural_fallback()
	if low_effects:
		return
	for index in 14:
		var phase: float = time_passed * (0.40 + float(index % 3) * 0.09) + float(index) * 1.7
		var firefly := Vector2(70.0 + float(posmod(index * 137, 1780)), 180.0 + float(posmod(index * 83, 760)))
		firefly += Vector2(sin(phase) * 14.0, cos(phase * 1.3) * 10.0)
		var glow: float = 0.35 + sin(phase * 2.0) * 0.16
		var spark_color := Color("e9ff9a") if theme != "moon_castle" else Color("c7dcff")
		draw_circle(firefly, 8, Color(spark_color, glow * 0.14))
		draw_circle(firefly, 2.0, spark_color)

func background_for_theme(theme: String) -> Texture2D:
	match theme:
		"flower_meadow":
			return FLOWER_MEADOW_BACKGROUND
		"mushroom_grove", "moon_mushroom_boss":
			return MUSHROOM_GROVE_BACKGROUND
		"moon_castle":
			return MOON_CASTLE_BACKGROUND
	return null

func draw_procedural_fallback() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(1920, 1080)), Color("081723"), true)
	for tree_x in range(-40, 2020, 118):
		var sway: float = sin(time_passed * 0.45 + float(tree_x) * 0.07) * 9.0
		var base := Vector2(float(tree_x), 164.0 + float(posmod(tree_x * 13, 170)))
		draw_rect(Rect2(base + Vector2(10, 78), Vector2(26, 430)), Color("102b35"), true)
		draw_circle(base + Vector2(sway, 20), 112, Color("0d3940"))
		draw_circle(base + Vector2(70 + sway, 72), 95, Color("103f46"))
