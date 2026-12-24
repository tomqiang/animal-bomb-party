class_name ForestEnemy
extends GridActor
## Enemies use the same three-stage decision loop as polished Bomberman bots:
## survive current danger, choose a reachable objective, then commit to an action.

var think_time := 0.0
var bomb_time := 1.5
var enemy_kind := "sprout"
var targets: Array[AnimalPlayer] = []
var directions: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
var planned_path: Array[Vector2i] = []
var patrol_target := Vector2i.ZERO

func _ready() -> void:
	configure(enemy_kind)

func configure(kind: String) -> void:
	enemy_kind = kind
	match enemy_kind:
		"runner":
			speed = 296.0
			tint = Color("d77bc6")
		"brute":
			speed = 195.0
			bomb_capacity = 1
			blast_range = 2
			tint = Color("df8154")
		_:
			speed = 228.0
			tint = Color("77c17e")

func set_targets(new_targets: Array[AnimalPlayer]) -> void:
	targets = new_targets

func _process(delta: float) -> void:
	if not alive:
		return
	queue_redraw()
	if puppet:
		puppet_move(delta)
		return
	think_time -= delta
	bomb_time -= delta
	if think_time <= 0.0:
		think_time = .22 if enemy_kind == "runner" else .34
		replan()
	move_along_plan(delta)

func _draw() -> void:
	super._draw()
	if not alive:
		return
	var pulse := 0.45 + sin(Time.get_ticks_msec() / 180.0 + position.x) * 0.22
	draw_arc(Vector2(0, -3), 34, 0.0, TAU, 28, Color(1.0, 0.94, 0.45, pulse), 2.6)
	draw_circle(Vector2(0, -34), 4.2 + pulse * 2.0, Color("fff0a1"))

func replan() -> void:
	var danger := arena.danger_cells(true)
	# Survival comes first. An enemy in a predicted blast path abandons every
	# other objective and heads to the closest reachable safe tile.
	if danger.has(cell):
		planned_path = path_to_safe_tile(danger)
		return
	if active_bombs > 0:
		planned_path = path_to_safe_tile(danger)
		return
	if enemy_kind == "brute" and bomb_time <= 0.0 and should_place_bomb(danger):
		var simulated_danger: Dictionary = danger.duplicate()
		for blast_cell: Vector2i in arena.blast_cells(cell, blast_range):
			simulated_danger[blast_cell] = 2.4
		var escape_path := path_to_safe_tile(simulated_danger)
		if escape_path.size() > 1:
			planned_path = escape_path
			bomb_time = 4.2
			request_bomb()
			return
	if enemy_kind == "sprout":
		planned_path = patrol_path(danger)
	else:
		planned_path = chase_path(danger)

func should_place_bomb(danger: Dictionary) -> bool:
	if danger.has(cell):
		return false
	var blast := arena.blast_cells(cell, blast_range)
	for target in targets:
		if target.is_active() and blast.has(target.cell):
			return true
	for direction in directions:
		if arena.crates.has(cell + direction):
			return true
	return false

func move_along_plan(delta: float) -> void:
	var direction := Vector2i.ZERO
	while planned_path.size() > 1 and planned_path[0] != cell:
		planned_path.pop_front()
	if planned_path.size() > 1:
		var next_cell: Vector2i = planned_path[1]
		direction = next_cell - cell
	try_move(direction, delta)

func chase_path(danger: Dictionary) -> Array[Vector2i]:
	var nearest: AnimalPlayer
	var nearest_distance := INF
	for target in targets:
		if target.is_active():
			var distance_to_target: float = cell.distance_to(target.cell)
			if distance_to_target < nearest_distance:
				nearest = target
				nearest_distance = distance_to_target
	if nearest == null:
		return patrol_path(danger)
	return path_to_cell(nearest.cell, danger)

func patrol_path(danger: Dictionary) -> Array[Vector2i]:
	if patrol_target == Vector2i.ZERO or cell == patrol_target or not arena.is_walkable(patrol_target):
		patrol_target = random_safe_cell(danger)
	return path_to_cell(patrol_target, danger)

func random_safe_cell(danger: Dictionary) -> Vector2i:
	var candidates: Array[Vector2i] = []
	for y in arena.size.y:
		for x in arena.size.x:
			var candidate := Vector2i(x, y)
			if arena.is_walkable(candidate) and not danger.has(candidate):
				candidates.append(candidate)
	return candidates.pick_random() if not candidates.is_empty() else cell

func path_to_safe_tile(danger: Dictionary) -> Array[Vector2i]:
	return breadth_first_path(Vector2i(-1, -1), danger, true)

func path_to_cell(goal: Vector2i, danger: Dictionary) -> Array[Vector2i]:
	return breadth_first_path(goal, danger, false)

func breadth_first_path(goal: Vector2i, danger: Dictionary, seek_safe: bool) -> Array[Vector2i]:
	var frontier: Array[Vector2i] = [cell]
	var parent: Dictionary = {cell: cell}
	var found := Vector2i(-1, -1)
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		if seek_safe and current != cell and not danger.has(current):
			found = current
			break
		if not seek_safe and current == goal:
			found = current
			break
		for direction in directions:
			var next: Vector2i = current + direction
			var can_step := arena.is_walkable(next, next == can_leave_bomb_cell)
			if can_step and not parent.has(next) and (seek_safe or not danger.has(next)):
				parent[next] = current
				frontier.append(next)
	if found == Vector2i(-1, -1):
		return [cell]
	var path: Array[Vector2i] = [found]
	while path[0] != cell:
		path.push_front(parent[path[0]] as Vector2i)
	return path
