class_name PartyBomb
extends Node2D

signal detonated(bomb: PartyBomb)
signal rolled(bomb: PartyBomb, previous_cell: Vector2i, new_cell: Vector2i)

var cell := Vector2i.ZERO
var placed_by: GridActor
var fuse := 2.4
var initial_fuse: float = 2.4
var exploded := false
var is_remote := false
var blast_range := 2
var arena: Arena
var rolling_direction := Vector2i.ZERO
var rolling_target := Vector2.ZERO
var is_rolling := false
var is_moon_empowered := false
const ROLL_SPEED: float = 540.0
## Two devices: the same number on both. A puppet only counts down and rolls for
## show; the host decides when it goes off.
var net_id := 0
var puppet := false
var net_position := Vector2.ZERO

func setup(new_owner: GridActor, new_cell: Vector2i, world_position: Vector2, remote: bool = false, fuse_seconds: float = 2.4) -> void:
	placed_by = new_owner
	cell = new_cell
	position = world_position
	z_index = 1
	is_remote = remote
	blast_range = new_owner.blast_range
	fuse = fuse_seconds
	initial_fuse = fuse_seconds

func stop_rolling_at(new_cell: Vector2i, world_position: Vector2) -> void:
	cell = new_cell
	position = world_position
	rolling_direction = Vector2i.ZERO
	rolling_target = world_position
	is_rolling = false

func teleport_while_rolling(new_cell: Vector2i, world_position: Vector2) -> void:
	# Keep the kick direction so the bomb exits the paired mushroom and carries
	# on rolling. The controller updates the arena occupancy around this call.
	cell = new_cell
	position = world_position
	rolling_target = world_position
	is_rolling = rolling_direction != Vector2i.ZERO

func empower_with_moonlight(range_bonus: int, maximum_range: int, empowered_fuse: float) -> void:
	is_moon_empowered = true
	blast_range = mini(blast_range + range_bonus, maximum_range)
	if not is_remote:
		fuse = minf(fuse, empowered_fuse)
		initial_fuse = fuse
	queue_redraw()

func begin_rolling(new_arena: Arena, direction: Vector2i) -> bool:
	if exploded or direction == Vector2i.ZERO:
		return false
	arena = new_arena
	rolling_direction = direction
	return begin_next_roll_step()

func begin_next_roll_step() -> bool:
	if arena == null or rolling_direction == Vector2i.ZERO:
		is_rolling = false
		return false
	var next_cell: Vector2i = cell + rolling_direction
	if not arena.is_walkable(next_cell) or arena.actor_blocks_cell.call(next_cell):
		is_rolling = false
		return false
	rolling_target = arena.cell_to_world(next_cell)
	is_rolling = true
	return true

func _process(delta: float) -> void:
	if exploded:
		return
	if puppet:
		puppet_process(delta)
		return
	if is_rolling:
		position = position.move_toward(rolling_target, ROLL_SPEED * delta)
		if position.distance_to(rolling_target) < 1.0:
			position = rolling_target
			var previous_cell: Vector2i = cell
			cell += rolling_direction
			rolled.emit(self, previous_cell, cell)
			begin_next_roll_step()
	if not is_remote:
		fuse -= delta
	queue_redraw()
	if not is_remote and fuse <= 0.0:
		detonate()

func puppet_process(delta: float) -> void:
	if not is_remote:
		fuse = maxf(0.0, fuse - delta)
	if is_rolling:
		net_position += Vector2(rolling_direction) * ROLL_SPEED * delta
	if position.distance_to(net_position) > Arena.TILE_SIZE * 1.6:
		position = net_position
	else:
		position = position.lerp(net_position, 1.0 - exp(-24.0 * delta))
	queue_redraw()

func detonate() -> void:
	if exploded:
		return
	exploded = true
	detonated.emit(self)

func _draw() -> void:
	var urgency := 0.0 if is_remote else clampf((initial_fuse - fuse) / initial_fuse, 0.0, 1.0)
	var beat_speed := lerpf(7.0, 28.0, urgency)
	var beat_strength := lerpf(0.035, 0.16, urgency)
	var beat := sin(Time.get_ticks_msec() / 1000.0 * beat_speed)
	var pulse := 1.0 + beat * beat_strength
	var flash := clampf((beat + 0.35) * urgency, 0.0, 1.0)
	var owner_accent := owner_accent_color()
	if is_rolling:
		var trail_direction := -Vector2(rolling_direction)
		var trail_side := Vector2(-trail_direction.y, trail_direction.x)
		for trail_index in 3:
			var trail_start := trail_direction * (22.0 + float(trail_index) * 8.0) + trail_side * (float(trail_index) - 1.0) * 5.0
			draw_line(trail_start, trail_start + trail_direction * 13.0, Color(owner_accent, 0.72 - float(trail_index) * 0.16), 3.5)
	draw_ellipse(Vector2(7, 13), 21.0 * pulse, 6.5 * pulse, Color(0, 0, 0, .23))
	draw_ellipse(Vector2(9, 14), 13.0 * pulse, 3.5 * pulse, Color(0, 0, 0, .13))
	draw_circle(Vector2.ZERO, 16 * pulse, Color("22354f"))
	draw_circle(Vector2(-2, -2), 13.5 * pulse, Color("395d80"))
	if flash > 0.0:
		draw_circle(Vector2(-2, -2), 13.8 * pulse, Color(1.0, 1.0, 1.0, flash * 0.48))
	draw_arc(Vector2.ZERO, 20.5, 0.0, TAU, 24, Color(owner_accent, 0.92), 3.0)
	if is_remote:
		draw_arc(Vector2.ZERO, 25.0, 0.0, TAU, 24, Color("d9a3ff"), 2.5)
	if is_moon_empowered:
		var moon_pulse := 28.0 + sin(Time.get_ticks_msec() / 90.0) * 2.0
		draw_arc(Vector2.ZERO, moon_pulse, -PI * 0.80, PI * 0.82, 22, Color("c7efff", 0.92), 3.0)
		draw_circle(Vector2(13, -15), 3.0, Color("f5fdff"))
	draw_circle(Vector2(-5, -6), 5.5, Color("a8d9e8"))
	draw_circle(Vector2(-7, -8), 2.1, Color("e7fbff"))
	draw_line(Vector2(3, -14), Vector2(10, -24), Color("f3d76b"), 3.5)
	draw_circle(Vector2(11, -25), 3.5 + flash * 2.0, Color("fff0a7"))

func owner_accent_color() -> Color:
	if placed_by == null or not is_instance_valid(placed_by):
		return Color("bde9ff")
	# P1's very light character tint maps to cyan; Bubu/P2 maps to orange.
	# Enemy bombs also receive a readable warm accent without adding labels.
	return Color("69e5ff") if placed_by.tint.get_luminance() > 0.78 else Color("ffad6e")
