class_name BossSlime
extends GridActor
## A light blocker for the Boss encounter. It never places bombs and dies to
## ordinary flame, so bombs retain their usual route-clearing value.

var targets: Array[AnimalPlayer] = []
var think_left: float = 0.0
var move_direction: Vector2i = Vector2i.LEFT

func configure() -> void:
	speed = 168.0
	tint = Color("85d77f")

func set_targets(new_targets: Array[AnimalPlayer]) -> void:
	targets = new_targets

func _process(delta: float) -> void:
	if not alive:
		queue_redraw()
		return
	if puppet:
		puppet_move(delta)
		queue_redraw()
		return
	think_left -= delta
	if think_left <= 0.0:
		think_left = 0.48
		move_direction = choose_direction()
	try_move(move_direction, delta)
	queue_redraw()

func choose_direction() -> Vector2i:
	var nearest: AnimalPlayer
	var nearest_distance := INF
	for target in targets:
		if target.is_active():
			var distance := cell.distance_to(target.cell)
			if distance < nearest_distance:
				nearest = target
				nearest_distance = distance
	if nearest != null:
		var difference := nearest.cell - cell
		var toward := Vector2i.RIGHT if absi(difference.x) >= absi(difference.y) and difference.x >= 0 else Vector2i.LEFT
		if absi(difference.y) > absi(difference.x):
			toward = Vector2i.DOWN if difference.y >= 0 else Vector2i.UP
		if arena.is_walkable(cell + toward, cell + toward == can_leave_bomb_cell):
			return toward
	var directions: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	for offset in directions.size():
		var candidate: Vector2i = directions[(cell.x * 3 + cell.y * 5 + offset) % directions.size()]
		if arena.is_walkable(cell + candidate, cell + candidate == can_leave_bomb_cell):
			return candidate
	return Vector2i.ZERO

func _draw() -> void:
	if not alive:
		draw_circle(Vector2.ZERO, 22, Color(0.20, 0.16, 0.22, 0.65))
		return
	draw_circle(Vector2(3, 17), 25, Color(0, 0, 0, 0.28))
	draw_circle(Vector2.ZERO, 28, Color("2d6e50"))
	draw_circle(Vector2(0, -3), 24, tint)
	draw_circle(Vector2(-8, -7), 4, Color("163e39"))
	draw_circle(Vector2(8, -7), 4, Color("163e39"))
	draw_circle(Vector2(-9, -8), 1.2, Color.WHITE)
	draw_circle(Vector2(7, -8), 1.2, Color.WHITE)
	draw_arc(Vector2(0, 5), 8, 0.2, PI - 0.2, 12, Color("225442"), 2.2)
