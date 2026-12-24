class_name GridActor
extends Node2D
## Shared smooth grid movement. Player and AI only decide their desired direction.

const INVALID_CELL := Vector2i(-99, -99)

signal bomb_requested(actor: GridActor)
signal defeated(actor: GridActor)
signal kick_requested(actor: GridActor, bomb: PartyBomb, direction: Vector2i)
signal remote_requested(actor: GridActor)

var arena: Arena
var cell := Vector2i.ZERO
var target_cell := Vector2i.ZERO
var speed: float = BattleBalance.BASE_MOVE_SPEED
var alive := true
var can_leave_bomb_cell := INVALID_CELL
var bomb_capacity: int = BattleBalance.INITIAL_BOMBS
var active_bombs := 0
var blast_range: int = BattleBalance.INITIAL_BLAST_RANGE
var tint := Color.WHITE
var face := Vector2i.DOWN
var speed_bonus: float = 0.0
var shield_charges := 0
var can_kick := false
var remote_enabled := false
## Two devices: this actor is moved by the other device and only shown here.
var puppet := false
var net_position := Vector2.ZERO

func setup(new_arena: Arena, spawn_cell: Vector2i) -> void:
	arena = new_arena
	cell = spawn_cell
	target_cell = spawn_cell
	position = arena.cell_to_world(cell)
	z_index = 2

func apply_versus_balance() -> void:
	# Fresh players are configured here so a new round can never inherit a
	# previous round's upgrades.
	speed = BattleBalance.BASE_MOVE_SPEED
	speed_bonus = 0.0
	bomb_capacity = BattleBalance.INITIAL_BOMBS
	blast_range = BattleBalance.INITIAL_BLAST_RANGE
	active_bombs = 0
	shield_charges = 0
	can_kick = false
	remote_enabled = false

func try_move(direction: Vector2i, delta: float) -> void:
	if not alive:
		return
	if target_cell != cell and arena.is_pressure(target_cell):
		# A sudden-death wall closed on the cell this actor was walking into.
		# Turn back instead of finishing the step inside the wall.
		target_cell = cell
	if position.distance_to(arena.cell_to_world(target_cell)) < 1.0:
		position = arena.cell_to_world(target_cell)
		cell = target_cell
		if direction != Vector2i.ZERO:
			var next := cell + direction
			var may_step_on_own_bomb := next == can_leave_bomb_cell
			if arena.bombs.has(next) and not may_step_on_own_bomb and can_kick:
				var bomb := arena.bombs[next] as PartyBomb
				if bomb != null:
					kick_requested.emit(self, bomb, direction)
			if arena.is_walkable(next, may_step_on_own_bomb):
				target_cell = next
				face = direction
	var target := arena.cell_to_world(target_cell)
	var move_multiplier := 0.55 if arena.is_mucus(target_cell) else 1.0
	position = position.move_toward(target, (speed + speed_bonus) * move_multiplier * delta)
	if cell != can_leave_bomb_cell and not arena.bombs.has(cell):
		can_leave_bomb_cell = INVALID_CELL

func current_speed() -> float:
	return speed + speed_bonus

## What the other device says about this actor, moved on by its age.
func take_report(new_position: Vector2, new_cell: Vector2i, new_target: Vector2i, new_face: Vector2i, age: float) -> void:
	cell = new_cell
	target_cell = new_target
	face = new_face
	net_position = new_position.move_toward(arena.cell_to_world(target_cell), current_speed() * age)

func puppet_move(delta: float) -> void:
	var move_multiplier := 0.55 if arena.is_mucus(target_cell) else 1.0
	net_position = net_position.move_toward(arena.cell_to_world(target_cell), current_speed() * move_multiplier * delta)
	if position.distance_to(net_position) > Arena.TILE_SIZE * 1.6:
		position = net_position
	else:
		position = position.lerp(net_position, 1.0 - exp(-22.0 * delta))

func request_bomb() -> void:
	if alive and active_bombs < bomb_capacity and not arena.bombs.has(cell):
		bomb_requested.emit(self)

func take_hit() -> void:
	if not alive:
		return
	if shield_charges > 0:
		shield_charges -= 1
		queue_redraw()
		return
	alive = false
	defeated.emit(self)
	queue_redraw()

func _draw() -> void:
	if not alive:
		draw_circle(Vector2.ZERO, 24, Color("4b3344"))
		return
	draw_ellipse(Vector2(7, 24), 31.0, 9.0, Color(0, 0, 0, .18))
	draw_ellipse(Vector2(10, 25), 22.0, 6.0, Color(0, 0, 0, .16))
	draw_circle(Vector2.ZERO, 26, tint.darkened(.38))
	if shield_charges > 0:
		draw_arc(Vector2.ZERO, 34, 0.0, TAU, 28, Color("a8f4ff"), 3.0)
	draw_circle(Vector2(0, -3), 23, tint)
	# Ears + face make placeholders readable until final art assets are added.
	draw_circle(Vector2(-13, -18), 9, tint.lightened(.14))
	draw_circle(Vector2(13, -18), 9, tint.lightened(.14))
	draw_circle(Vector2(-7, -2), 3.4, Color("202735"))
	draw_circle(Vector2(7, -2), 3.4, Color("202735"))
	draw_circle(Vector2(-6, -3), 1.1, Color.WHITE)
	draw_circle(Vector2(6, -3), 1.1, Color.WHITE)
	draw_circle(Vector2(0, 7), 4, Color("f6d6bd"))
