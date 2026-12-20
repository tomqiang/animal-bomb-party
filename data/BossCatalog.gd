class_name BossCatalog
## Data-only definitions for boss encounters. Add future bosses here rather than
## spreading encounter values through GameController.

const MUSHROOM_KING_NAME := "菇菇王·团团"
const MUSHROOM_KING_HEALTH := 3
const CORE_WINDOW_SECONDS := 5.0
const ENRAGED_CORE_WINDOW_SECONDS := 4.0
const THEME_ID := "moon_mushroom_boss"

static func mushroom_king_layout() -> PackedStringArray:
	return PackedStringArray([
		"###############",
		"#.....C.......#",
		"#.##.......##.#",
		"#....V...V....#",
		"#..C.........C#",
		"#.............#",
		"#..C.........C#",
		"#....V...V....#",
		"#.##.......##.#",
		"#.......C.....#",
		"###############"
	])

static func player_spawns() -> Array[Vector2i]:
	return [Vector2i(1, 1), Vector2i(13, 9)]

static func boss_cell() -> Vector2i:
	return Vector2i(7, 5)

static func slime_spawn_cells() -> Array[Vector2i]:
	return [Vector2i(4, 3), Vector2i(10, 3), Vector2i(4, 7), Vector2i(10, 7)]

static func bounce_mushroom_cells() -> Array[Vector2i]:
	# The first two are the visible teaching mushrooms; the other two regrow
	# after both have been used so the encounter can continue for three hits.
	return [Vector2i(3, 3), Vector2i(11, 7), Vector2i(11, 3), Vector2i(3, 7)]

static func spirit_safe_cells() -> Array[Vector2i]:
	# These must remain walkable in mushroom_king_layout. The previous cells
	# (2, 2) and (12, 8) were stone walls and could trap revived players.
	return [Vector2i(2, 1), Vector2i(12, 9)]
