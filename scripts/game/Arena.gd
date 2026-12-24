class_name Arena
extends Node2D
## Owns map geometry, visual dressing and grid queries.
## All decorative marks sit away from cell centers so the board remains readable.

const TILE_SIZE := 80
const ORIGIN := Vector2(360, 138)
const WALL := "#"
const CRATE := "C"
const VINE := "V"
const CRATE_BURST_DURATION := 0.46

const REMOTE_BOMB_DANGER_FUSE := 0.6
var size := Vector2i.ZERO
var walls: Dictionary = {}
var crates: Dictionary = {}
var vine_cells: Dictionary = {}
var bombs: Dictionary = {}
var crate_bursts: Dictionary = {}
var mucus_cells: Dictionary = {}
var pressure_cells: Dictionary = {}
var party_bounce_cells: Array[Vector2i] = []
var moonlight_cells: Array[Vector2i] = []
var flower_supply_cells: Array[Vector2i] = []
var flower_supply_progress: float = 0.0
var exit_cell := Vector2i(-1, -1)
var exit_revealed := false
var exit_active := false
var search_hint_active := false
var wind_time := 0.0
var boss_spawn_markers: Array[Vector2i] = []
var theme_id: String = "flower_meadow"

func set_theme(new_theme_id: String) -> void:
	theme_id = new_theme_id
	queue_redraw()

func _process(delta: float) -> void:
	wind_time += delta
	var expired: Array[Vector2i] = []
	for cell_variant in crate_bursts.keys():
		var cell := cell_variant as Vector2i
		crate_bursts[cell] = float(crate_bursts[cell]) - delta
		if float(crate_bursts[cell]) <= 0.0:
			expired.append(cell)
	for cell in expired:
		crate_bursts.erase(cell)
	var expired_mucus: Array[Vector2i] = []
	for cell_variant in mucus_cells.keys():
		var mucus_cell := cell_variant as Vector2i
		mucus_cells[mucus_cell] = float(mucus_cells[mucus_cell]) - delta
		if float(mucus_cells[mucus_cell]) <= 0.0:
			expired_mucus.append(mucus_cell)
	for mucus_cell in expired_mucus:
		mucus_cells.erase(mucus_cell)
	queue_redraw()

func load_layout(rows: PackedStringArray) -> void:
	if rows.is_empty():
		push_error("无法载入空地图。")
		return
	var layout_width := rows[0].length()
	if layout_width <= 0:
		push_error("地图行不能为空。")
		return
	for row_index in rows.size():
		if rows[row_index].length() != layout_width:
			push_error("地图第 %d 行宽度不一致。" % (row_index + 1))
			return
		for column_index in layout_width:
			var tile: String = rows[row_index][column_index]
			if not [WALL, CRATE, VINE, "."].has(tile):
				push_error("地图第 %d 行、第 %d 列包含未知格子“%s”。" % [row_index + 1, column_index + 1, tile])
				return
	walls.clear()
	crates.clear()
	vine_cells.clear()
	boss_spawn_markers.clear()
	bombs.clear()
	crate_bursts.clear()
	mucus_cells.clear()
	pressure_cells.clear()
	party_bounce_cells.clear()
	moonlight_cells.clear()
	flower_supply_cells.clear()
	flower_supply_progress = 0.0
	exit_cell = Vector2i(-1, -1)
	exit_revealed = false
	exit_active = false
	search_hint_active = false
	size = Vector2i(layout_width, rows.size())
	for y in rows.size():
		for x in rows[y].length():
			var cell := Vector2i(x, y)
			match rows[y][x]:
				WALL: walls[cell] = true
				CRATE: crates[cell] = true
				VINE:
					crates[cell] = true
					vine_cells[cell] = true
	queue_redraw()

## Set by the game so a kicked bomb can stop in front of a player or enemy.
var actor_blocks_cell: Callable = func(_cell: Vector2i) -> bool: return false

func cell_to_world(cell: Vector2i) -> Vector2:
	return ORIGIN + Vector2(cell) * TILE_SIZE + Vector2.ONE * TILE_SIZE * 0.5

func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y

func is_walkable(cell: Vector2i, ignore_bomb := false) -> bool:
	return is_inside(cell) and not walls.has(cell) and not crates.has(cell) and not pressure_cells.has(cell) and (ignore_bomb or not bombs.has(cell))

func add_bomb(cell: Vector2i, bomb: Node) -> void:
	bombs[cell] = bomb

func remove_bomb(cell: Vector2i) -> void:
	bombs.erase(cell)

func set_exit(cell: Vector2i) -> void:
	exit_cell = cell
	queue_redraw()

func set_search_hint(is_active: bool) -> void:
	search_hint_active = is_active
	queue_redraw()

func set_boss_spawn_markers(cells: Array[Vector2i]) -> void:
	boss_spawn_markers = cells
	queue_redraw()

func set_party_bounce_cells(cells: Array[Vector2i]) -> void:
	party_bounce_cells = cells
	queue_redraw()

func set_moonlight_cells(cells: Array[Vector2i]) -> void:
	moonlight_cells = cells
	queue_redraw()

func set_flower_supply_cells(cells: Array[Vector2i]) -> void:
	flower_supply_cells = cells
	queue_redraw()

func set_flower_supply_progress(progress: float) -> void:
	flower_supply_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()

func add_pressure_ring(ring: int) -> Array[Vector2i]:
	var added: Array[Vector2i] = []
	for y in range(1, size.y - 1):
		for x in range(1, size.x - 1):
			if x != ring and x != size.x - 1 - ring and y != ring and y != size.y - 1 - ring:
				continue
			var cell := Vector2i(x, y)
			if pressure_cells.has(cell):
				continue
			pressure_cells[cell] = true
			crates.erase(cell)
			vine_cells.erase(cell)
			added.append(cell)
	queue_redraw()
	return added

func is_pressure(cell: Vector2i) -> bool:
	return pressure_cells.has(cell)

func add_mucus(cell: Vector2i, duration: float = 5.0) -> void:
	if not is_inside(cell) or walls.has(cell) or crates.has(cell):
		return
	mucus_cells[cell] = maxf(float(mucus_cells.get(cell, 0.0)), duration)
	queue_redraw()

func clear_mucus(cell: Vector2i) -> bool:
	if not mucus_cells.has(cell):
		return false
	mucus_cells.erase(cell)
	queue_redraw()
	return true

func is_mucus(cell: Vector2i) -> bool:
	return mucus_cells.has(cell)

func activate_exit() -> void:
	if exit_revealed:
		exit_active = true
		search_hint_active = false
		queue_redraw()

func blast_cells(origin: Vector2i, blast_range: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = [origin]
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		for step: int in range(1, blast_range + 1):
			var cell: Vector2i = origin + direction * step
			if not is_inside(cell) or walls.has(cell) or pressure_cells.has(cell):
				break
			result.append(cell)
			# Fire stops at a crate, and at another bomb, which it sets off.
			if crates.has(cell) or bombs.has(cell):
				break
	return result

func danger_cells(include_remote := false) -> Dictionary:
	var danger: Dictionary = {}
	for bomb_node in bombs.values():
		var bomb := bomb_node as PartyBomb
		if bomb == null or (bomb.is_remote and not include_remote):
			continue
		# A remote bomb can go off at any moment, so it counts as about to blow.
		var fuse_left: float = REMOTE_BOMB_DANGER_FUSE if bomb.is_remote else bomb.fuse
		for cell: Vector2i in blast_cells(bomb.cell, bomb.blast_range):
			var previous_fuse: float = float(danger.get(cell, 999.0))
			danger[cell] = min(previous_fuse, fuse_left)
	return danger

func destroy_crate(cell: Vector2i) -> bool:
	if not crates.has(cell):
		return false
	crates.erase(cell)
	vine_cells.erase(cell)
	crate_bursts[cell] = CRATE_BURST_DURATION
	if cell == exit_cell:
		exit_revealed = true
		search_hint_active = false
	GameEvents.crate_destroyed.emit(cell)
	queue_redraw()
	return true

func _draw() -> void:
	# The dedicated ForestParallax node provides the distant forest. This tint
	# keeps the arena legible without flattening that background to one color.
	draw_rect(Rect2(Vector2.ZERO, Vector2(1920, 1080)), Color(0.02, 0.09, 0.12, 0.32), true)
	var board_rect := Rect2(ORIGIN, Vector2(size) * TILE_SIZE)
	draw_forest_surround(board_rect)
	draw_floating_island_base(board_rect)
	var danger := danger_cells()
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			var rect := Rect2(ORIGIN + Vector2(cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
			draw_grass_tile(rect, x, y)
	draw_boss_clearing()
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			var rect := Rect2(ORIGIN + Vector2(cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
			if walls.has(cell):
				draw_stone_wall(rect, x, y)
			elif crates.has(cell):
				var fuse: float = float(danger.get(cell, 9.0))
				var tension := clampf((0.92 - fuse) / 0.92, 0.0, 1.0)
				if vine_cells.has(cell):
					draw_vine_block(rect, tension)
				else:
					draw_crate(rect, tension)
			elif cell == exit_cell and exit_revealed:
				draw_exit_gate(rect)
	for spawn_cell in boss_spawn_markers:
		if is_inside(spawn_cell) and not walls.has(spawn_cell) and not crates.has(spawn_cell):
			draw_slime_spawn_marker(Rect2(ORIGIN + Vector2(spawn_cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE))
	for cell_variant in mucus_cells.keys():
		var mucus_cell := cell_variant as Vector2i
		draw_mucus_patch(Rect2(ORIGIN + Vector2(mucus_cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE), float(mucus_cells[mucus_cell]))
	draw_bounce_connection()
	for bounce_cell in party_bounce_cells:
		if is_inside(bounce_cell) and not crates.has(bounce_cell) and not walls.has(bounce_cell):
			draw_party_bounce_mushroom(Rect2(ORIGIN + Vector2(bounce_cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE))
	for moonlight_cell in moonlight_cells:
		if is_inside(moonlight_cell) and not crates.has(moonlight_cell) and not walls.has(moonlight_cell):
			draw_moonlight_pad(Rect2(ORIGIN + Vector2(moonlight_cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE))
	for supply_cell in flower_supply_cells:
		if is_inside(supply_cell) and not crates.has(supply_cell) and not walls.has(supply_cell):
			draw_flower_supply_pad(Rect2(ORIGIN + Vector2(supply_cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE))
	for pressure_variant in pressure_cells.keys():
		var pressure_cell := pressure_variant as Vector2i
		draw_pressure_block(Rect2(ORIGIN + Vector2(pressure_cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE))
	for cell_variant in danger.keys():
		var danger_cell := cell_variant as Vector2i
		draw_danger_preview(danger_cell, float(danger[danger_cell]))
	draw_crate_bursts()
	if search_hint_active and not exit_revealed:
		draw_search_hint(board_rect)

func draw_party_bounce_mushroom(rect: Rect2) -> void:
	var center := rect.get_center()
	var pulse: float = 1.0 + sin(wind_time * 6.0 + center.x) * 0.07
	draw_ellipse(center + Vector2(5, 25), 28.0, 8.0, Color(0, 0, 0, 0.24))
	draw_circle(center + Vector2(0, -7), 30.0 * pulse, Color("ef9b32"))
	draw_circle(center + Vector2(0, -11), 24.0 * pulse, Color("ffc655"))
	draw_rect(Rect2(center + Vector2(-14, 8), Vector2(28, 22)), Color("fff1b5"), true)
	draw_arc(center + Vector2(0, -7), 30.0 * pulse, 0.0, TAU, 20, Color("fff1a2"), 3.0)
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -53), center + Vector2(-9, -40), center + Vector2(9, -40)]), Color("fff4a5"))

func draw_bounce_connection() -> void:
	if party_bounce_cells.size() != 2:
		return
	for bounce_cell in party_bounce_cells:
		if not is_inside(bounce_cell) or crates.has(bounce_cell) or walls.has(bounce_cell):
			return
	var start := cell_to_world(party_bounce_cells[0]) + Vector2(0, -7)
	var finish := cell_to_world(party_bounce_cells[1]) + Vector2(0, -7)
	draw_line(start, finish, Color("ffc968", 0.16), 7.0)
	draw_line(start, finish, Color("fff0a0", 0.42), 2.0)
	var travel := fmod(wind_time * 0.62, 1.0)
	for spark_index in 7:
		var ratio := fmod(travel + float(spark_index) / 7.0, 1.0)
		var point := start.lerp(finish, ratio)
		var sparkle_size := 3.0 + sin(wind_time * 7.0 + float(spark_index)) * 0.8
		draw_circle(point, sparkle_size, Color("fff5bd", 0.84))

func draw_moonlight_pad(rect: Rect2) -> void:
	var center: Vector2 = rect.get_center()
	var pulse: float = 0.64 + sin(wind_time * 5.0 + center.x) * 0.18
	draw_circle(center + Vector2(5, 17), 27.0, Color(0.0, 0.05, 0.13, 0.26))
	draw_circle(center, 29.0, Color(0.34, 0.70, 1.0, 0.10 + pulse * 0.10))
	draw_arc(center, 27.0 + pulse * 3.0, -PI * 0.85, PI * 0.85, 22, Color(0.61, 0.90, 1.0, 0.75), 3.0)
	draw_arc(center + Vector2(-5, -2), 16.0, -PI * 0.65, PI * 0.7, 18, Color("e6f7ff"), 3.0)
	draw_circle(center + Vector2(10, -7), 4.0, Color("d7f5ff"))

func draw_flower_supply_pad(rect: Rect2) -> void:
	var center: Vector2 = rect.get_center()
	var pulse: float = 1.0 + sin(wind_time * 4.5) * 0.08
	draw_circle(center + Vector2(5, 19), 28.0, Color(0.05, 0.16, 0.08, 0.27))
	draw_circle(center, 30.0 * pulse, Color("ffe78a", 0.16))
	for petal_index in 6:
		var angle: float = TAU * float(petal_index) / 6.0 + wind_time * 0.15
		var petal_center := center + Vector2(cos(angle), sin(angle)) * 17.0
		draw_circle(petal_center, 9.0, Color("ffb7c9", 0.88))
	draw_circle(center, 12.0, Color("ffe477"))
	draw_circle(center - Vector2(3, 3), 4.0, Color("fff7bb"))
	draw_arc(center, 34.0 * pulse, 0.0, TAU, 28, Color("7d6f55", 0.34), 3.0)
	if flower_supply_progress > 0.01:
		draw_arc(center, 34.0 * pulse, -PI * 0.5, -PI * 0.5 + TAU * flower_supply_progress, 28, Color("fff3ab", 0.94), 4.0)
	if flower_supply_progress > 0.88:
		var ready_alpha := 0.55 + sin(wind_time * 9.0) * 0.25
		draw_circle(center + Vector2(0, -43), 4.5, Color(1.0, 0.98, 0.68, ready_alpha))

func draw_pressure_block(rect: Rect2) -> void:
	var pulse: float = 0.68 + sin(wind_time * 8.0 + rect.position.x) * 0.15
	draw_rect(rect.grow(-2), Color(0.38, 0.08, 0.20, 0.88), true)
	draw_rect(Rect2(rect.position + Vector2(7, 6), rect.size - Vector2(14, 15)), Color("772347"), true)
	draw_line(rect.position + Vector2(9, 10), rect.end - Vector2(12, 14), Color(1.0, 0.46, 0.58, pulse), 3.0)
	draw_line(Vector2(rect.end.x - 10, rect.position.y + 10), Vector2(rect.position.x + 13, rect.end.y - 13), Color(1.0, 0.46, 0.58, pulse), 3.0)

func draw_floating_island_base(board_rect: Rect2) -> void:
	# The platform silhouette is part of each arena's identity, not a shared frame.
	match theme_id:
		"flower_meadow":
			draw_flower_island_base(board_rect)
		"mushroom_grove", "moon_mushroom_boss":
			draw_mushroom_island_base(board_rect)
		"moon_castle":
			draw_moon_castle_base(board_rect)
		_:
			draw_flower_island_base(board_rect)

func draw_flower_island_base(board_rect: Rect2) -> void:
	var side := Rect2(board_rect.position + Vector2(-18, 13), board_rect.size + Vector2(36, 48))
	draw_rect(side, Color("31523b"), true)
	draw_rect(Rect2(side.position + Vector2(7, 10), side.size - Vector2(14, 10)), Color("805738"), true)
	draw_rect(Rect2(side.position + Vector2(11, 25), side.size - Vector2(22, 25)), Color("3c2a25"), true)
	var bottom_y: float = board_rect.end.y + 17.0
	for x in range(int(board_rect.position.x) + 18, int(board_rect.end.x) - 12, 72):
		var root_x := float(x)
		draw_line(Vector2(root_x, bottom_y), Vector2(root_x + 12.0, bottom_y + 20.0), Color("8b5c38"), 4.0)
		draw_circle(Vector2(root_x + 14.0, bottom_y + 20.0), 4.0, Color("b27a48"))
	for x in range(int(board_rect.position.x) + 28, int(board_rect.end.x) - 20, 126):
		var flower := Vector2(float(x), board_rect.position.y - 7.0)
		draw_circle(flower + Vector2(-4, 0), 3.0, Color("ffb0c9"))
		draw_circle(flower + Vector2(4, 0), 3.0, Color("fff0a6"))
		draw_circle(flower, 2.0, Color("fff7d1"))
	draw_rect(board_rect.grow(7), Color("a8dd75"), false, 4.0)
	draw_line(board_rect.position + Vector2(4, 3), Vector2(board_rect.end.x - 4, board_rect.position.y + 3), Color("e9ffb4", 0.52), 2.0)

func draw_mushroom_island_base(board_rect: Rect2) -> void:
	var side := Rect2(board_rect.position + Vector2(-20, 14), board_rect.size + Vector2(40, 52))
	draw_rect(side, Color("152a2e"), true)
	draw_rect(Rect2(side.position + Vector2(7, 9), side.size - Vector2(14, 9)), Color("33423c"), true)
	draw_rect(Rect2(side.position + Vector2(12, 25), side.size - Vector2(24, 25)), Color("1c1827"), true)
	var bottom_y: float = board_rect.end.y + 16.0
	for x in range(int(board_rect.position.x) + 24, int(board_rect.end.x) - 16, 88):
		var vine_x := float(x)
		var length := 13.0 + float(posmod(x, 3)) * 5.0
		draw_line(Vector2(vine_x, bottom_y), Vector2(vine_x - 7.0, bottom_y + length), Color("466f56"), 4.0)
		draw_circle(Vector2(vine_x - 8.0, bottom_y + length + 3.0), 6.0, Color("72519a"))
		draw_circle(Vector2(vine_x - 10.0, bottom_y + length + 1.0), 2.0, Color("c69aff"))
	for x in range(int(board_rect.position.x) + 18, int(board_rect.end.x), 54):
		draw_circle(Vector2(float(x), board_rect.end.y + 23.0), 3.0, Color("6ce1c4", 0.52))
	draw_rect(board_rect.grow(8), Color("487a69"), false, 5.0)
	draw_rect(board_rect.grow(4), Color("b083d1", 0.46), false, 2.0)

func draw_moon_castle_base(board_rect: Rect2) -> void:
	var outer := Rect2(board_rect.position + Vector2(-20, 12), board_rect.size + Vector2(40, 56))
	draw_rect(outer, Color("182337"), true)
	draw_colored_polygon(PackedVector2Array([
		outer.position + Vector2(6, 11), outer.end - Vector2(6, outer.size.y - 11),
		outer.end - Vector2(14, 0), Vector2(outer.position.x + 14, outer.end.y)
	]), Color("293a55"))
	draw_rect(Rect2(outer.position + Vector2(12, 25), outer.size - Vector2(24, 25)), Color("172238"), true)
	for x in range(int(board_rect.position.x) + 10, int(board_rect.end.x) - 20, 80):
		var support := Rect2(Vector2(float(x), board_rect.end.y + 12.0), Vector2(50, 31))
		draw_rect(support, Color("314a68"), true)
		draw_rect(support.grow(-5), Color("1e304b"), true)
		draw_circle(support.get_center(), 3.5, Color("9ee8ff", 0.74))
	draw_rect(board_rect.grow(8), Color("9fc5ed"), false, 5.0)
	draw_rect(board_rect.grow(4), Color("d6b760", 0.72), false, 2.0)
	draw_line(board_rect.position + Vector2(4, 3), Vector2(board_rect.end.x - 4, board_rect.position.y + 3), Color("e8f4ff", 0.58), 2.0)

func draw_boss_clearing() -> void:
	if boss_spawn_markers.is_empty():
		return
	var center := cell_to_world(BossCatalog.boss_cell())
	draw_circle(center + Vector2(12, 14), 249, Color(0.22, 0.16, 0.10, 0.17))
	draw_circle(center, 230, Color(0.46, 0.36, 0.20, 0.24))
	draw_arc(center + Vector2(-18, 8), 210, -2.6, 1.5, 40, Color(0.78, 0.62, 0.32, 0.18), 3.0)
	for index in 5:
		var angle: float = TAU * float(index) / 5.0 + 0.32
		var root_start := center + Vector2(cos(angle) * 96.0, sin(angle) * 67.0)
		var root_end := center + Vector2(cos(angle) * 188.0, sin(angle) * 119.0)
		draw_line(root_start, root_end, Color("765136", 0.52), 7.0)
		draw_line(root_start + Vector2(2, -2), root_end, Color("a77a4a", 0.30), 2.0)
	for index in 7:
		var leaf_angle: float = TAU * float(index) / 7.0 + 0.14
		var leaf := center + Vector2(cos(leaf_angle) * 177.0, sin(leaf_angle) * 106.0)
		draw_colored_polygon(PackedVector2Array([leaf, leaf + Vector2(15, -7), leaf + Vector2(21, 8), leaf + Vector2(5, 13)]), Color("9e7041", 0.60))

func draw_mucus_patch(rect: Rect2, time_left: float) -> void:
	var pulse := 0.54 + sin(wind_time * 7.0 + rect.position.x) * 0.10
	draw_circle(rect.get_center() + Vector2(-8, 8), 25, Color(0.32, 0.78, 0.45, 0.42 * pulse))
	draw_circle(rect.get_center() + Vector2(16, 14), 19, Color(0.22, 0.66, 0.35, 0.52 * pulse))
	draw_arc(rect.get_center(), 31, 0.0, TAU, 20, Color(0.68, 1.0, 0.48, minf(0.9, time_left / 2.0)), 2.0)

func draw_grass_tile(rect: Rect2, x: int, y: int) -> void:
	if theme_id == "moon_castle":
		draw_castle_floor(rect, x, y)
		return
	if theme_id == "mushroom_grove" or theme_id == "moon_mushroom_boss":
		draw_mushroom_moss(rect, x, y)
		return
	var tones: Array[Color] = [Color("62a85e"), Color("69b261"), Color("70b866"), Color("5ca057")]
	var seed: int = posmod(x * 47 + y * 71 + x * y * 13, 97)
	var tone: Color = tones[seed % tones.size()]
	if seed % 19 == 3:
		tone = Color("76bd6a")
	elif seed % 23 == 5:
		tone = Color("82ad5d")
	draw_rect(rect, tone, true)
	# Broad soft patches disguise the logical grid and make the meadow lush.
	if seed % 4 == 0:
		draw_circle(rect.position + Vector2(12, 14), 18.0, Color("8dca6e", 0.18))
	if seed % 7 == 2:
		draw_circle(rect.position + Vector2(70, 68), 22.0, Color("3e884f", 0.14))
	draw_ground_decoration(rect, x, y)

func draw_mushroom_moss(rect: Rect2, x: int, y: int) -> void:
	var tones: Array[Color] = [Color("203f43"), Color("26494a"), Color("294f4b"), Color("1d393f")]
	var seed: int = posmod(x * 31 + y * 67 + x * y * 7, 83)
	draw_rect(rect, tones[seed % tones.size()], true)
	if seed % 4 == 1:
		draw_circle(rect.position + Vector2(10, 16), 18.0, Color("466b55", 0.25))
	# Thin glowing mycelium replaces the meadow's flowers and blades.
	if seed % 3 == 0:
		var glow := Color("72e4c8", 0.38)
		draw_line(rect.position + Vector2(5, 69), rect.position + Vector2(19, 58), glow, 1.6)
		draw_line(rect.position + Vector2(19, 58), rect.position + Vector2(29, 64), glow, 1.2)
		draw_circle(rect.position + Vector2(20, 58), 2.0, Color("b3ffe9", 0.64))
	if seed % 9 == 2:
		draw_circle(rect.position + Vector2(67, 16), 7, Color("684b8c", 0.70))
		draw_circle(rect.position + Vector2(70, 13), 2, Color("e8b8ff", 0.92))
	if seed % 13 == 4:
		draw_rect(Rect2(rect.position + Vector2(12, 58), Vector2(3, 8)), Color("b8d7bd"), true)
		draw_ellipse(rect.position + Vector2(14, 58), 9.0, 4.0, Color("a56ac4"))
		draw_circle(rect.position + Vector2(11, 56), 1.2, Color("f3d5ff"))

func draw_castle_floor(rect: Rect2, x: int, y: int) -> void:
	var tones: Array[Color] = [Color("40566f"), Color("465e79"), Color("394f69"), Color("4c6480")]
	var seed: int = posmod(x * 23 + y * 41, tones.size())
	draw_rect(rect, tones[seed], true)
	var mortar := Color("182b45", 0.78)
	# Offset seams create long royal flagstones instead of square grass cells.
	draw_line(rect.position + Vector2(0, 5), rect.position + Vector2(80, 5), mortar, 3.0)
	if y % 2 == 0:
		draw_line(rect.position + Vector2(11, 5), rect.position + Vector2(11, 80), mortar, 2.0)
	else:
		draw_line(rect.position + Vector2(68, 5), rect.position + Vector2(68, 80), mortar, 2.0)
	draw_line(rect.position + Vector2(2, 9), rect.position + Vector2(77, 9), Color("8cadd2", 0.16), 1.2)
	if (x + y) % 3 == 0:
		draw_line(rect.position + Vector2(46, 18), rect.position + Vector2(40, 34), Color("92a8ad", 0.36), 1.4)
		draw_line(rect.position + Vector2(40, 34), rect.position + Vector2(47, 45), Color("92a8ad", 0.32), 1.2)
	if (x * 5 + y) % 11 == 0:
		var rune_center := rect.position + Vector2(64, 62)
		draw_circle(rune_center, 7, Color("e6ce73", 0.30))
		draw_circle(rune_center + Vector2(3, -2), 6, Color(tones[seed], 0.96))

func draw_ground_decoration(rect: Rect2, x: int, y: int) -> void:
	var seed := posmod(x * 137 + y * 59 + x * y * 17, 97)
	var base := rect.position
	var wind := sin(wind_time * 2.2 + float(seed)) * 2.0
	# Every detail deliberately hugs a corner or border, leaving a clean center lane.
	if seed % 3 == 0:
		for blade in 3:
			var blade_x := 10.0 + blade * 5.0
			draw_line(base + Vector2(blade_x, 68), base + Vector2(blade_x + wind, 56 - blade * 2), Color("31794d"), 2.0)
	if seed % 5 == 1:
		draw_colored_polygon(PackedVector2Array([base + Vector2(52, 67), base + Vector2(77, 63), base + Vector2(77, 76), base + Vector2(57, 77)]), Color("aa8052", 0.35))
	if seed == 7 or seed == 38 or seed == 73:
		draw_circle(base + Vector2(65, 15), 3.2, Color("fff1a6"))
		draw_circle(base + Vector2(69, 17), 2.4, Color("f4a9c5"))
		draw_circle(base + Vector2(66, 20), 2.2, Color("fff4c8"))
	if seed == 12 or seed == 60:
		draw_rect(Rect2(base + Vector2(12, 63), Vector2(3, 8)), Color("e9dfbc"), true)
		draw_circle(base + Vector2(13.5, 61), 6, Color("d76e62"))
		draw_circle(base + Vector2(11, 60), 1.1, Color("fff1d0"))
		draw_circle(base + Vector2(16, 62), 1.0, Color("fff1d0"))
	if seed == 22 or seed == 81:
		draw_circle(base + Vector2(15, 17), 5, Color("9ca78b"))
		draw_circle(base + Vector2(12, 14), 2.2, Color("c6d1b2"))
	if seed % 11 == 4:
		draw_line(base + Vector2(56, 14), base + Vector2(69, 20), Color("b87a4e", 0.75), 2.0)
		draw_line(base + Vector2(60, 12), base + Vector2(67, 24), Color("d3945b", 0.7), 1.5)

func draw_danger_preview(cell: Vector2i, fuse: float) -> void:
	if not is_inside(cell):
		return
	var rect := Rect2(ORIGIN + Vector2(cell) * TILE_SIZE, Vector2.ONE * TILE_SIZE).grow(-6)
	var urgency := clampf((2.4 - fuse) / 2.4, 0.08, 0.92)
	var pulse := 0.55 + sin(wind_time * (9.0 + urgency * 14.0)) * 0.25
	draw_rect(rect, Color(1.0, 0.18, 0.1, urgency * 0.12), true)
	draw_rect(rect, Color(1.0, 0.38, 0.22, (urgency * 0.32 + pulse * 0.12)), false, 2.0 + urgency * 2.0)

func draw_crate_bursts() -> void:
	for cell_variant in crate_bursts.keys():
		var cell := cell_variant as Vector2i
		var life: float = float(crate_bursts[cell]) / CRATE_BURST_DURATION
		var center := cell_to_world(cell)
		var spread := (1.0 - life) * 24.0
		draw_circle(center, 22 + spread, Color(1.0, 0.77, 0.28, life * 0.28))
		for index in 6:
			var angle := TAU * float(index) / 6.0 + wind_time * 3.0
			var piece := center + Vector2(cos(angle), sin(angle)) * spread
			draw_rect(Rect2(piece - Vector2(3, 2), Vector2(6, 4)), Color("e5a45a", life), true)
		for index in 3:
			var star_angle := TAU * float(index) / 3.0 - wind_time * 2.0
			draw_circle(center + Vector2(cos(star_angle), sin(star_angle)) * (15 + spread), 2.5 * life, Color("fff3a0", life))

func draw_crate(rect: Rect2, tension: float) -> void:
	var shake := sin(wind_time * 34.0) * tension * 3.0
	var offset := Vector2(shake, abs(sin(wind_time * 48.0)) * tension * 2.0)
	match theme_id:
		"flower_meadow":
			draw_flower_supply_basket(rect, offset)
		"mushroom_grove", "moon_mushroom_boss":
			draw_mushroom_spore_pod(rect, offset)
		"moon_castle":
			draw_moon_treasure_chest(rect, offset)
		_:
			draw_flower_supply_basket(rect, offset)
	if tension > 0.18:
		draw_crate_damage(rect, offset, tension)

func draw_flower_supply_basket(rect: Rect2, offset: Vector2) -> void:
	# A warm picnic basket with horizontal wicker slats and a flower cloth.
	draw_ellipse(rect.get_center() + Vector2(8, 29) + offset, 32.0, 9.0, Color(0, 0, 0, 0.28))
	draw_arc(rect.get_center() + Vector2(-2, 10) + offset, 25.0, PI, TAU, 20, Color("744326"), 6.0)
	draw_arc(rect.get_center() + Vector2(-2, 10) + offset, 20.0, PI, TAU, 20, Color("efb75f"), 3.0)
	draw_colored_polygon(PackedVector2Array([
		rect.position + Vector2(10, 27) + offset, rect.position + Vector2(66, 27) + offset,
		rect.position + Vector2(60, 69) + offset, rect.position + Vector2(16, 69) + offset
	]), Color("b77738"))
	draw_rect(Rect2(rect.position + Vector2(14, 32) + offset, Vector2(48, 8)), Color("e3a952"), true)
	draw_rect(Rect2(rect.position + Vector2(15, 45) + offset, Vector2(46, 6)), Color("8e532e"), true)
	draw_rect(Rect2(rect.position + Vector2(17, 56) + offset, Vector2(42, 7)), Color("dda04c"), true)
	for x in [21.0, 36.0, 51.0]:
		draw_line(rect.position + Vector2(x, 29) + offset, rect.position + Vector2(x + 2.0, 67) + offset, Color("f2c675", 0.72), 2.0)
	# Green cloth tag makes meadow supplies readable even at a glance.
	draw_colored_polygon(PackedVector2Array([
		rect.position + Vector2(25, 26) + offset, rect.position + Vector2(49, 26) + offset,
		rect.position + Vector2(46, 44) + offset, rect.position + Vector2(28, 44) + offset
	]), Color("4f965b"))
	var flower := rect.position + Vector2(37, 35) + offset
	for petal in [Vector2(-4, 0), Vector2(4, 0), Vector2(0, -4), Vector2(0, 4)]:
		draw_circle(flower + petal, 2.5, Color("fff1c2"))
	draw_circle(flower, 2.3, Color("ffd65c"))

func draw_mushroom_spore_pod(rect: Rect2, offset: Vector2) -> void:
	# The grove's breakable object is a bulbous root-bound fungal pod, not timber.
	var center := rect.get_center() + Vector2(0, 6) + offset
	draw_ellipse(center + Vector2(7, 26), 33.0, 9.0, Color(0, 0, 0, 0.34))
	draw_circle(center + Vector2(0, 5), 28.0, Color("362b3c"))
	draw_circle(center + Vector2(-3, 1), 24.0, Color("68485d"))
	draw_ellipse(center + Vector2(0, -18), 31.0, 13.0, Color("875a9d"))
	draw_ellipse(center + Vector2(-3, -21), 24.0, 8.0, Color("b77bc7"))
	for spot in [Vector2(-14, -24), Vector2(2, -19), Vector2(14, -25)]:
		draw_circle(center + spot, 3.2, Color("e9caf4", 0.86))
	draw_arc(center + Vector2(-5, 5), 25.0, -2.3, 0.8, 20, Color("528260"), 5.0)
	draw_arc(center + Vector2(8, 8), 20.0, 0.2, 3.6, 20, Color("85aa68"), 4.0)
	draw_line(center + Vector2(-18, 16), center + Vector2(-25, 30), Color("59754f"), 4.0)
	draw_line(center + Vector2(16, 18), center + Vector2(24, 29), Color("59754f"), 4.0)
	draw_circle(center + Vector2(-9, 3), 2.5, Color("8df0cf", 0.76))
	draw_circle(center + Vector2(12, 10), 2.0, Color("c89dff", 0.82))

func draw_moon_treasure_chest(rect: Rect2, offset: Vector2) -> void:
	# A compact royal coffer: steel corners, gold bands and a moon seal.
	draw_ellipse(rect.get_center() + Vector2(7, 29) + offset, 33.0, 9.0, Color(0, 0, 0, 0.34))
	draw_rect(Rect2(rect.position + Vector2(9, 25) + offset, Vector2(62, 44)), Color("172641"), true)
	draw_colored_polygon(PackedVector2Array([
		rect.position + Vector2(10, 25) + offset, rect.position + Vector2(17, 14) + offset,
		rect.position + Vector2(63, 14) + offset, rect.position + Vector2(70, 25) + offset
	]), Color("405b80"))
	draw_line(rect.position + Vector2(15, 22) + offset, rect.position + Vector2(65, 22) + offset, Color("9fc6e7"), 4.0)
	draw_rect(Rect2(rect.position + Vector2(13, 30) + offset, Vector2(54, 34)), Color("243b60"), true)
	draw_rect(Rect2(rect.position + Vector2(36, 26) + offset, Vector2(8, 41)), Color("c4a455"), true)
	for plate in [Rect2(13, 30, 8, 8), Rect2(59, 30, 8, 8), Rect2(13, 56, 8, 8), Rect2(59, 56, 8, 8)]:
		draw_rect(Rect2(rect.position + plate.position + offset, plate.size), Color("a9bfd4"), true)
	var seal := rect.position + Vector2(40, 47) + offset
	draw_circle(seal, 8.0, Color("f2d576"))
	draw_circle(seal + Vector2(3, -2), 7.0, Color("243b60"))
	draw_circle(rect.position + Vector2(64, 19) + offset, 2.0, Color("c9f5ff"))

func draw_crate_damage(rect: Rect2, offset: Vector2, tension: float) -> void:
	var crack := Color(0.20, 0.08, 0.10, tension)
	draw_line(rect.position + Vector2(41, 26) + offset, rect.position + Vector2(36, 39) + offset, crack, 2.4)
	draw_line(rect.position + Vector2(36, 39) + offset, rect.position + Vector2(45, 50) + offset, crack, 2.2)
	draw_line(rect.position + Vector2(36, 39) + offset, rect.position + Vector2(29, 49) + offset, crack, 1.8)

func draw_vine_block(rect: Rect2, tension: float) -> void:
	var wobble := sin(wind_time * 11.0 + rect.position.x) * (1.0 + tension * 3.0)
	var center := rect.get_center() + Vector2(wobble, 0)
	draw_circle(center + Vector2(3, 10), 27, Color(0, 0, 0, 0.22))
	draw_circle(center, 28, Color("244f3f"))
	draw_circle(center + Vector2(-3, -3), 24, Color("4f9c61"))
	draw_arc(center, 19, -2.6, 1.1, 16, Color("a9dc76"), 4.0)
	draw_arc(center + Vector2(7, 6), 15, 0.2, 3.2, 16, Color("2f6d45"), 4.0)
	for thorn in [Vector2(-17, -17), Vector2(15, -12), Vector2(-4, 20)]:
		draw_colored_polygon(PackedVector2Array([center + thorn, center + thorn + Vector2(7, -5), center + thorn + Vector2(4, 5)]), Color("d9ef9b"))
	if tension > 0.2:
		draw_arc(center, 31, 0.0, TAU * tension, 20, Color("fff2a1"), 2.0)

func draw_slime_spawn_marker(rect: Rect2) -> void:
	var center := rect.get_center()
	var pulse := 1.0 + sin(wind_time * 3.0 + center.x) * 0.08
	draw_circle(center + Vector2(0, 18), 18 * pulse, Color(0.12, 0.42, 0.33, 0.28))
	draw_arc(center + Vector2(0, 18), 13, 0.0, TAU, 16, Color("86d879"), 2.0)
	draw_circle(center + Vector2(0, 18), 4, Color("d8ffad"))

func draw_stone_wall(rect: Rect2, x: int, y: int) -> void:
	match theme_id:
		"flower_meadow":
			draw_flower_garden_wall(rect, x, y)
		"mushroom_grove", "moon_mushroom_boss":
			draw_mushroom_root_wall(rect, x, y)
		"moon_castle":
			draw_moon_castle_wall(rect, x, y)
		_:
			draw_flower_garden_wall(rect, x, y)

func draw_flower_garden_wall(rect: Rect2, x: int, y: int) -> void:
	# Rounded ivory garden stones with grass and tiny blossoms along the crown.
	var warm := Color("c9c9aa") if (x + y) % 2 == 0 else Color("bfc3a2")
	draw_ellipse(rect.get_center() + Vector2(8, 30), 37.0, 10.0, Color(0, 0, 0, 0.30))
	draw_ellipse(rect.get_center() + Vector2(1, 7), 32.0, 29.0, Color("6f7965"))
	draw_ellipse(rect.get_center() + Vector2(-2, 2), 30.0, 27.0, warm)
	draw_ellipse(rect.get_center() + Vector2(-7, -5), 22.0, 17.0, warm.lightened(0.16))
	draw_arc(rect.get_center() + Vector2(-2, 3), 20.0, 0.2, 2.7, 16, Color("8b917b", 0.58), 2.0)
	draw_arc(rect.position + Vector2(31, 17), 17.0, -2.9, -0.2, 18, Color("68a957"), 5.0)
	for blade in [Vector2(22, 18), Vector2(34, 14), Vector2(45, 18)]:
		draw_line(rect.position + blade, rect.position + blade + Vector2(-2, -8), Color("4f984e"), 2.0)
	if posmod(x * 3 + y, 4) == 0:
		var flower := rect.position + Vector2(48, 15)
		draw_circle(flower + Vector2(-3, 0), 2.7, Color("ffb5c8"))
		draw_circle(flower + Vector2(3, 0), 2.7, Color("fff0aa"))
		draw_circle(flower, 1.8, Color("fff8d3"))

func draw_mushroom_root_wall(rect: Rect2, x: int, y: int) -> void:
	# An irregular ancient root-stone with luminous fungi; no rectangular masonry.
	var center := rect.get_center() + Vector2(0, 4)
	var stone := Color("345a57") if (x + y) % 2 == 0 else Color("3c605b")
	draw_ellipse(center + Vector2(7, 27), 35.0, 10.0, Color(0, 0, 0, 0.34))
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-32, 21), center + Vector2(-29, -13), center + Vector2(-18, -30),
		center + Vector2(9, -34), center + Vector2(29, -18), center + Vector2(32, 18),
		center + Vector2(18, 31), center + Vector2(-19, 30)
	]), Color("203d3e"))
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-27, 17), center + Vector2(-24, -11), center + Vector2(-13, -25),
		center + Vector2(8, -28), center + Vector2(24, -14), center + Vector2(26, 16),
		center + Vector2(14, 25), center + Vector2(-16, 24)
	]), stone)
	draw_line(center + Vector2(-16, -20), center + Vector2(-4, 20), Color("76906b", 0.70), 5.0)
	draw_line(center + Vector2(-4, 20), center + Vector2(12, 28), Color("76906b", 0.70), 4.0)
	draw_line(center + Vector2(-5, 2), center + Vector2(18, -10), Color("65c7aa", 0.46), 2.0)
	draw_circle(center + Vector2(18, -8), 3.0, Color("a8ffe7", 0.76))
	# A purple shelf mushroom produces a very different top silhouette.
	draw_rect(Rect2(center + Vector2(9, -31), Vector2(4, 12)), Color("c9d6bc"), true)
	draw_ellipse(center + Vector2(11, -32), 15.0, 7.0, Color("9b68b7"))
	draw_ellipse(center + Vector2(8, -34), 9.0, 3.5, Color("d49be4"))

func draw_moon_castle_wall(rect: Rect2, x: int, y: int) -> void:
	# Tall crenellated blue masonry reads as castle architecture at game scale.
	var center := rect.get_center()
	var body := Color("506a8b") if (x + y) % 2 == 0 else Color("48617f")
	draw_ellipse(center + Vector2(7, 29), 36.0, 10.0, Color(0, 0, 0, 0.36))
	draw_rect(Rect2(rect.position + Vector2(8, 20), Vector2(64, 52)), Color("1c2d48"), true)
	draw_rect(Rect2(rect.position + Vector2(12, 18), Vector2(56, 48)), body, true)
	for battlement_x in [12.0, 30.0, 50.0]:
		draw_rect(Rect2(rect.position + Vector2(battlement_x, 8), Vector2(14, 16)), body.lightened(0.08), true)
	draw_line(rect.position + Vector2(12, 27), rect.position + Vector2(68, 27), Color("a8c7e7"), 3.0)
	draw_line(rect.position + Vector2(16, 31), rect.position + Vector2(16, 62), Color("7f9dbd", 0.62), 2.0)
	draw_line(rect.position + Vector2(64, 31), rect.position + Vector2(64, 62), Color("253b5c"), 3.0)
	var rune := center + Vector2(0, 10)
	draw_circle(rune, 9.0, Color("e0c86f", 0.88))
	draw_circle(rune + Vector2(4, -3), 8.0, body)
	draw_circle(rect.position + Vector2(19, 16), 2.2, Color("d9f6ff"))

func draw_exit_gate(rect: Rect2) -> void:
	var glow := Color("baf5ca") if exit_active else Color("8cad98")
	var center := rect.get_center()
	if exit_active:
		draw_circle(center, 34 + sin(wind_time * 7.0) * 3.0, Color(0.45, 0.95, 0.65, .18))
	draw_rect(rect.grow(-12), Color("244d4b"), true)
	draw_rect(Rect2(rect.position + Vector2(22, 13), Vector2(36, 58)), glow.darkened(.25), true)
	draw_arc(center + Vector2(0, -5), 18, PI, TAU, 16, glow, 5.0)
	draw_line(center + Vector2(-10, -5), center + Vector2(-10, 27), Color("153f40"), 3.0)
	draw_line(center + Vector2(10, -5), center + Vector2(10, 27), Color("153f40"), 3.0)
	if exit_active:
		draw_circle(center + Vector2(0, 18), 6 + sin(wind_time * 8.0) * 2.0, Color("fff6ac"))

func draw_search_hint(board_rect: Rect2) -> void:
	var pos := board_rect.position + Vector2(board_rect.size.x - 42, 38)
	var pulse := 1.0 + sin(wind_time * 5.0) * 0.08
	draw_circle(pos, 19 * pulse, Color(0.08, 0.2, 0.24, 0.82))
	draw_arc(pos + Vector2(-2, -3), 8, 0.0, TAU, 16, Color("ffe68c"), 2.5)
	draw_line(pos + Vector2(4, 4), pos + Vector2(11, 11), Color("ffe68c"), 3.0)

func draw_forest_surround(board_rect: Rect2) -> void:
	# The high-resolution theme background supplies the large surrounding
	# scenery. Keep only animated motes and board-edge accents here so vector
	# props do not cover or visually duplicate the painted backdrop.
	for anchor in [Vector2(315, 310), Vector2(205, 530), Vector2(322, 740), Vector2(1602, 335), Vector2(1740, 540), Vector2(1600, 760)]:
		var firefly: Vector2 = anchor + Vector2(sin(wind_time * 0.8 + anchor.y) * 9.0, cos(wind_time * 1.1 + anchor.x) * 6.0)
		var pulse := 1.0 + sin(wind_time * 3.0 + anchor.x) * .2
		var glow_color := Color("e9ff9a") if theme_id != "moon_castle" else Color("c4d9ff")
		draw_circle(firefly, 8 * pulse, Color(glow_color, .10))
		draw_circle(firefly, 2.5, glow_color)
	var rail_color := Color("4b9d78") if theme_id != "moon_castle" else Color("7095bf")
	draw_line(Vector2(board_rect.position.x - 35, board_rect.position.y), Vector2(board_rect.position.x - 35, board_rect.end.y), rail_color, 3.0)
	draw_line(Vector2(board_rect.end.x + 35, board_rect.position.y), Vector2(board_rect.end.x + 35, board_rect.end.y), rail_color, 3.0)

func draw_flower_tree(pos: Vector2) -> void:
	var sway: float = sin(wind_time * 1.2 + pos.x * .03) * 4.0
	draw_circle(pos + Vector2(6, 31), 38, Color(0, 0, 0, .22))
	draw_rect(Rect2(pos + Vector2(-7, 18), Vector2(15, 48)), Color("865843"), true)
	draw_circle(pos + Vector2(-20 + sway, -2), 34, Color("5b9b68"))
	draw_circle(pos + Vector2(22 + sway, 2), 36, Color("6cab70"))
	draw_circle(pos + Vector2(sway, -28), 39, Color("80bf78"))
	for petal in [Vector2(-26, -25), Vector2(8, -42), Vector2(31, -18), Vector2(-4, 0)]:
		draw_circle(pos + petal + Vector2(sway, 0), 4.0, Color("ffd8e4"))
		draw_circle(pos + petal + Vector2(sway + 3, 2), 2.0, Color("fff1a8"))

func draw_flower_fence(pos: Vector2) -> void:
	draw_line(pos + Vector2(0, 0), pos + Vector2(42, 12), Color("a5794d"), 4.0)
	draw_line(pos + Vector2(13, -8), pos + Vector2(13, 16), Color("d4ad75"), 5.0)
	draw_line(pos + Vector2(32, -3), pos + Vector2(32, 21), Color("d4ad75"), 5.0)

func draw_giant_mushroom(pos: Vector2, scale_factor: float, cap_color: Color) -> void:
	draw_ellipse(pos + Vector2(8, 78) * scale_factor, 58.0 * scale_factor, 17.0 * scale_factor, Color(0, 0, 0, 0.25))
	draw_rect(Rect2(pos + Vector2(-18, 22) * scale_factor, Vector2(36, 60) * scale_factor), Color("f2d8a0"), true)
	draw_circle(pos, 63.0 * scale_factor, cap_color.darkened(0.35))
	draw_circle(pos + Vector2(0, -5) * scale_factor, 58.0 * scale_factor, cap_color)
	draw_circle(pos + Vector2(-23, -13) * scale_factor, 13.0 * scale_factor, Color("fff0ba"))
	draw_circle(pos + Vector2(22, 8) * scale_factor, 9.0 * scale_factor, Color("fff0ba"))

func draw_castle_tower(pos: Vector2, scale_factor: float) -> void:
	var tower_size := Vector2(94, 188) * scale_factor
	draw_rect(Rect2(pos + Vector2(12, 10), tower_size), Color("18283c"), true)
	draw_rect(Rect2(pos, tower_size), Color("405775"), true)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-12, 0) * scale_factor, pos + Vector2(47, -58) * scale_factor, pos + Vector2(106, 0) * scale_factor]), Color("293a5d"))
	draw_rect(Rect2(pos + Vector2(37, 67) * scale_factor, Vector2(20, 39) * scale_factor), Color("bddbda", 0.48), true)
	draw_circle(pos + Vector2(47, 86) * scale_factor, 10.0 * scale_factor, Color("fff0ad", 0.22 + sin(wind_time * 4.0) * 0.08))

func draw_tree(pos: Vector2) -> void:
	var sway := sin(wind_time * 1.5 + pos.x * .03) * 4.0
	draw_circle(pos + Vector2(4, 28), 36, Color(0, 0, 0, .23))
	draw_rect(Rect2(pos + Vector2(-7, 19), Vector2(15, 44)), Color("704b36"), true)
	draw_circle(pos + Vector2(-18 + sway, 4), 31, Color("1e5c52"))
	draw_circle(pos + Vector2(20 + sway, 0), 34, Color("286b57"))
	draw_circle(pos + Vector2(sway, -24), 35, Color("2f7c5c"))
	draw_circle(pos + Vector2(-8 + sway, -30), 20, Color("4a9a65"))
