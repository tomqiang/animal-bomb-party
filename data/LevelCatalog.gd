class_name LevelCatalog
## Pure level data. Adding a campaign level does not change the game loop.

const LEVEL_COUNT := 3

static func level_name(index: int) -> String:
	return ["青青草地", "蘑菇迷林", "月光城堡"][clampi(index, 0, LEVEL_COUNT - 1)]

static func theme_id(index: int) -> String:
	return ["flower_meadow", "mushroom_grove", "moon_castle"][clampi(index, 0, LEVEL_COUNT - 1)]

static func instruction_title(index: int) -> String:
	return ["花田初训", "迷林救援", "月光突围"][clampi(index, 0, LEVEL_COUNT - 1)]

static func instruction_body(index: int) -> String:
	match index:
		1:
			return "目标：清除 3 只敌人。追击怪速度很快，先炸开木箱，别在窄路放炸弹。\n完成后，炸开藏有出口的木箱，和队友进入发光传送门。"
		2:
			return "目标：清除 4 只敌人，其中有会放炸弹的重装怪。优先留出撤退路线。\n完成后，找到月光出口；队友倒地时可在相邻格长按救援键。"
		_:
			return "目标：清除 2 只敌人，学习炸木箱、捡道具与躲火焰。\n完成后，炸开藏有出口的木箱，和队友进入发光传送门。"

static func active_objective(index: int, remaining_enemies: int) -> String:
	match index:
		1:
			return "主要目标：清除迷林追击怪（剩余 %d）" % remaining_enemies
		2:
			return "主要目标：清除月光守卫（剩余 %d）" % remaining_enemies
		_:
			return "主要目标：清除花田敌人（剩余 %d）" % remaining_enemies

static func level_layout(index: int) -> PackedStringArray:
	match index:
		1:
			return PackedStringArray([
				"###############",
				"#..C.C...C.C..#",
				"#.###C#C#.###.#",
				"#C...C.C.C...C#",
				"#.#.###.###.#.#",
				"#...C.C.C.C...#",
				"#.###.#.#.###.#",
				"#C...C.C.C...C#",
				"#.###C#C#.###.#",
				"#..C.C...C.C..#",
				"###############"
			])
		2:
			return PackedStringArray([
				"###############",
				"#..C.C...C.C..#",
				"#.###.#.#.###.#",
				"#...C.C.C.C...#",
				"#C#.###C###.#C#",
				"#...C.....C...#",
				"#C#.###C###.#C#",
				"#...C.C.C.C...#",
				"#.###.#.#.###.#",
				"#..C.C...C.C..#",
				"###############"
			])
		_:
			return PackedStringArray([
				"###############",
				"#..C...C...C..#",
				"#.###.#.#.###.#",
				"#C....C.C....C#",
				"#.#.###.###.#.#",
				"#...C.....C...#",
				"#.###.#.#.###.#",
				"#C....C.C....C#",
				"#.###.#.#.###.#",
				"#..C...C...C..#",
				"###############"
			])

static func player_spawns() -> Array[Vector2i]:
	return [Vector2i(1, 1), Vector2i(13, 9)]

static func exit_cell(index: int) -> Vector2i:
	match index:
		1: return Vector2i(5, 3)
		2: return Vector2i(7, 4)
		_: return Vector2i(4, 5)

static func enemy_cells(index: int) -> Array[Vector2i]:
	match index:
		1: return [Vector2i(13, 1), Vector2i(1, 9), Vector2i(7, 5)]
		2: return [Vector2i(13, 1), Vector2i(1, 9), Vector2i(7, 1), Vector2i(7, 9)]
		_: return [Vector2i(13, 1), Vector2i(1, 9)]

static func enemy_kinds(index: int) -> PackedStringArray:
	match index:
		1: return PackedStringArray(["runner", "sprout", "runner"])
		2: return PackedStringArray(["brute", "runner", "sprout", "brute"])
		_: return PackedStringArray(["sprout", "runner"])
