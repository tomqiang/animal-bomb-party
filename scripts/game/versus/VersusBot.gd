class_name VersusBot
extends RefCounted
## Computer opponent for versus. It "presses" the same buttons a person would,
## so every rule (fuses, pickups, bubbles, skills) applies to it unchanged.
## Each think step: get out of danger first, then bomb if that is safe and
## useful, then go for a nearby item, the opponent or the nearest crate.

const THINK_SECONDS := 0.18
const BOMB_COOLDOWN_SECONDS := 0.7
const PICKUP_SEARCH_STEPS := 6
const FLAME_DANGER_FUSE := 0.0

var controller: Node
var me: AnimalPlayer
var move_direction := Vector2i.ZERO
var bomb_pressed := false
var remote_pressed := false
var skill_pressed := false
var think_left := 0.0
var bomb_cooldown_left := 0.0
var remote_hold_left := 0.0
var planned_path: Array[Vector2i] = []
const DIRECTIONS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

func setup(game_controller: Node, player: AnimalPlayer) -> void:
	controller = game_controller
	me = player

func think(delta: float) -> void:
	# Button presses last one frame so the player's own edge detection sees
	# a fresh press each time the bot decides to act.
	bomb_pressed = false
	remote_pressed = false
	skill_pressed = false
	bomb_cooldown_left = maxf(0.0, bomb_cooldown_left - delta)
	think_left -= delta
	if think_left <= 0.0:
		think_left = THINK_SECONDS
		decide()
	follow_plan()

func arena() -> Arena:
	return me.arena

func opponent() -> AnimalPlayer:
	for player: AnimalPlayer in controller.players:
		if player != me and is_instance_valid(player):
			return player
	return null

func danger_map() -> Dictionary:
	var danger: Dictionary = arena().danger_cells(true)
	for effect_node in controller.effects_root.get_children():
		var flame := effect_node as BlastFlame
		if flame != null and not flame.is_queued_for_deletion() and flame.lifetime > 0.0:
			danger[flame.cell] = FLAME_DANGER_FUSE
	for cell in arena().pressure_cells.keys():
		danger[cell] = FLAME_DANGER_FUSE
	return danger

func decide() -> void:
	var danger := danger_map()
	var here := me.cell
	if danger.has(here):
		planned_path = path_to_safe(danger, here)
		if me.versus_skill_enabled and me.skill_cooldown_left <= 0.0 and planned_path.size() <= 1:
			skill_pressed = true
		return
	var rival := opponent()
	if me.remote_enabled and me.active_bombs > 0:
		remote_hold_left -= THINK_SECONDS
		if remote_hold_left <= 0.0 and rival != null and remote_bombs_threaten(rival.cell):
			remote_pressed = true
			remote_hold_left = 1.0
	if should_bomb_here(rival):
		var simulated := danger.duplicate()
		for cell in arena().blast_cells(here, me.blast_range):
			simulated[cell] = 2.0
		var escape := path_to_safe(simulated, here)
		if escape.size() > 1 and escape.size() - 1 <= escape_step_limit():
			bomb_pressed = true
			bomb_cooldown_left = BOMB_COOLDOWN_SECONDS
			remote_hold_left = 1.2
			planned_path = escape
			return
	var pickup_path := path_to_nearest_pickup(danger, here)
	if pickup_path.size() > 1:
		planned_path = pickup_path
		return
	if rival != null:
		var chase := path_to(rival.cell, danger, here)
		if chase.size() > 1:
			planned_path = chase
			return
	planned_path = path_to_crate_spot(danger, here)

func should_bomb_here(rival: AnimalPlayer) -> bool:
	if bomb_cooldown_left > 0.0 or me.active_bombs >= me.bomb_capacity or arena().bombs.has(me.cell):
		return false
	var blast := arena().blast_cells(me.cell, me.blast_range)
	if rival != null and (rival.is_active() or rival.party_bubbled) and blast.has(rival.cell):
		return true
	for direction in DIRECTIONS:
		if arena().crates.has(me.cell + direction):
			return true
	return false

func remote_bombs_threaten(target: Vector2i) -> bool:
	var danger_to_me := false
	var hits_target := false
	for bomb_node in arena().bombs.values():
		var bomb := bomb_node as PartyBomb
		if bomb == null or bomb.placed_by != me or not bomb.is_remote:
			continue
		var cells := arena().blast_cells(bomb.cell, bomb.blast_range)
		if cells.has(me.cell) or cells.has(me.target_cell):
			danger_to_me = true
		if cells.has(target):
			hits_target = true
		for cell in cells:
			if arena().crates.has(cell):
				hits_target = true
	return hits_target and not danger_to_me

func follow_plan() -> void:
	move_direction = Vector2i.ZERO
	while planned_path.size() > 1 and planned_path[0] != me.cell:
		planned_path.pop_front()
	if planned_path.size() > 1 and planned_path[0] == me.cell:
		move_direction = planned_path[1] - me.cell

func can_step(cell: Vector2i) -> bool:
	return arena().is_walkable(cell, cell == me.can_leave_bomb_cell)

## Breadth-first search over walkable cells. Cells whose blast comes sooner
## than danger_threshold seconds are treated as blocked.
func search(start: Vector2i, danger: Dictionary, is_goal: Callable, danger_threshold: float, max_steps: int = 999) -> Array[Vector2i]:
	var frontier: Array[Vector2i] = [start]
	var parent: Dictionary = {start: start}
	var depth: Dictionary = {start: 0}
	var found := Vector2i(-99, -99)
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		if current != start and is_goal.call(current):
			found = current
			break
		if int(depth[current]) >= max_steps:
			continue
		for direction in DIRECTIONS:
			var next: Vector2i = current + direction
			if parent.has(next) or not can_step(next):
				continue
			# Skip cells that will be burning by the time the bot gets there.
			if danger.has(next) and float(danger[next]) < danger_threshold:
				continue
			parent[next] = current
			depth[next] = int(depth[current]) + 1
			frontier.append(next)
	if found == Vector2i(-99, -99):
		return [start]
	var path: Array[Vector2i] = [found]
	while path[0] != start:
		path.push_front(parent[path[0]] as Vector2i)
	return path

func path_to_safe(danger: Dictionary, start: Vector2i) -> Array[Vector2i]:
	# Escaping may cross cells that burn later, but never cells burning now.
	return search(start, danger, func(cell: Vector2i) -> bool: return not danger.has(cell), 0.45, 8)

## How many cells the bot can run before a fresh bomb of its own goes off.
func escape_step_limit() -> int:
	var fuse: float = BattleBalance.bomb_fuse_seconds(controller.versus_ruleset)
	var cell_seconds: float = float(Arena.TILE_SIZE) / maxf(1.0, me.speed + me.speed_bonus)
	return maxi(1, int(floor((fuse - 0.35) / cell_seconds)))

func path_to(goal: Vector2i, danger: Dictionary, start: Vector2i) -> Array[Vector2i]:
	return search(start, danger, func(cell: Vector2i) -> bool: return cell == goal, 999.0)

func path_to_nearest_pickup(danger: Dictionary, start: Vector2i) -> Array[Vector2i]:
	var pickup_cells: Dictionary = {}
	for pickup_node in controller.pickups_root.get_children():
		var pickup := pickup_node as PartyPickup
		if pickup != null and not pickup.is_queued_for_deletion() and pickup.kind != "curse":
			pickup_cells[pickup.cell] = true
	if pickup_cells.is_empty():
		return [start]
	return search(start, danger, func(cell: Vector2i) -> bool: return pickup_cells.has(cell), 999.0, PICKUP_SEARCH_STEPS)

func path_to_crate_spot(danger: Dictionary, start: Vector2i) -> Array[Vector2i]:
	var next_to_crate := func(cell: Vector2i) -> bool:
		for direction in DIRECTIONS:
			if arena().crates.has(cell + direction):
				return true
		return false
	return search(start, danger, next_to_crate, 999.0)
