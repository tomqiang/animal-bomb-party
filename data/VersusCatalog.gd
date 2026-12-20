class_name VersusCatalog
## Static data for local-versus maps and rulesets. This keeps match rules,
## map geometry and item pools outside the campaign and boss systems.

enum Ruleset { CLASSIC, PARTY, SKILL }

const ROUNDS_TO_WIN: int = BattleBalance.ROUNDS_TO_WIN
const ROUND_TIME_LIMIT: float = BattleBalance.ROUND_TIME_SECONDS
const MAP_COUNT: int = 3

static func ruleset_name(ruleset: int) -> String:
	match ruleset:
		Ruleset.PARTY: return "派对乱斗"
		Ruleset.SKILL: return "技能乱斗"
		_: return "经典对战"

static func ruleset_detail(ruleset: int) -> String:
	match ruleset:
		Ruleset.PARTY: return "75 秒决战 · 1.8 秒短引信 · 泡泡补刀"
		Ruleset.SKILL: return "75 秒派对 · 短引信 · 一二冲刺／布布护盾"
		_: return "公平规则 · 90 秒平局 · 基础成长"

static func is_party_ruleset(ruleset: int) -> bool:
	return ruleset == Ruleset.PARTY or ruleset == Ruleset.SKILL

static func uses_skills(ruleset: int) -> bool:
	return ruleset == Ruleset.SKILL

static func round_time_limit(ruleset: int) -> float:
	return BattleBalance.round_time_seconds(ruleset)

static func map_name(index: int) -> String:
	return ["花田竞技场", "蘑菇迷林", "月光城堡"][clampi(index, 0, MAP_COUNT - 1)]

static func theme_id(index: int) -> String:
	return ["flower_meadow", "mushroom_grove", "moon_castle"][clampi(index, 0, MAP_COUNT - 1)]

static func map_rule_hint(index: int) -> String:
	match clampi(index, 0, MAP_COUNT - 1):
		1: return "蘑菇传送：玩家和滚动炸弹都会从一朵弹弹菇传送到另一朵。用滚动炸弹绕后，也要小心它突然回场。"
		2: return "月光强化：踩中央踏板可短暂疾跑，并为下一枚炸弹充能：火力 +2、引信更短。抢到月光就主动进攻。"
		_: return "花田补给：中央花坛每 7 秒刷新一件道具。守住中心能稳定成长，但也会成为对手的爆破目标。"

static func map_layout(index: int, ruleset: int = Ruleset.CLASSIC) -> PackedStringArray:
	var base_layout: PackedStringArray
	var map_id: int = clampi(index, 0, MAP_COUNT - 1)
	match map_id:
		1:
			base_layout = PackedStringArray([
				"###############",
				"#..C...C...C..#",
				"#.###...###.#.#",
				"#C...C...C...C#",
				"#.#.###.###.#.#",
				"#...C.....C...#",
				"#.#.###.###.#.#",
				"#C...C...C...C#",
				"#.###...###.#.#",
				"#..C...C...C..#",
				"###############"
			])
		2:
			base_layout = PackedStringArray([
				"###############",
				"#..C..#.#..C..#",
				"#.##..#.#..##.#",
				"#C....C.C....C#",
				"#.#.##...##.#.#",
				"#...C..C..C...#",
				"#.#.##...##.#.#",
				"#C....C.C....C#",
				"#.##..#.#..##.#",
				"#..C..#.#..C..#",
				"###############"
			])
		_:
			base_layout = PackedStringArray([
				"###############",
				"#..C...C...C..#",
				"#.###.#.#.###.#",
				"#C....C.C....C#",
				"#.#.###.###.#.#",
				"#...C.....C...#",
				"#.#.###.###.#.#",
				"#C....C.C....C#",
				"#.###.#.#.###.#",
				"#..C...C...C..#",
				"###############"
			])
	return add_symmetric_crates(base_layout, map_id, BattleBalance.crate_target(ruleset))

static func add_symmetric_crates(base_layout: PackedStringArray, map_id: int, target_crates: int) -> PackedStringArray:
	var rows: Array[String] = []
	var existing_crates: int = 0
	for source_row: String in base_layout:
		rows.append(source_row)
		for character_index: int in source_row.length():
			if source_row[character_index] == "C":
				existing_crates += 1
	for first_cell: Vector2i in extra_crate_pair_starts(map_id):
		if existing_crates >= target_crates:
			break
		var mirrored_cell := Vector2i(base_layout[0].length() - 1 - first_cell.x, base_layout.size() - 1 - first_cell.y)
		if layout_cell(rows, first_cell) != "." or layout_cell(rows, mirrored_cell) != ".":
			continue
		set_layout_cell(rows, first_cell, "C")
		set_layout_cell(rows, mirrored_cell, "C")
		existing_crates += 2
	return PackedStringArray(rows)

static func extra_crate_pair_starts(map_id: int) -> Array[Vector2i]:
	# Each entry is paired with its 180-degree counterpart.  The spawn corners
	# and their first two exits are intentionally absent from these lists.
	match map_id:
		1:
			return [Vector2i(5, 1), Vector2i(9, 1), Vector2i(3, 3), Vector2i(11, 3), Vector2i(2, 5), Vector2i(3, 5)]
		2:
			return [Vector2i(4, 1), Vector2i(10, 1), Vector2i(3, 3), Vector2i(11, 3), Vector2i(2, 5), Vector2i(3, 5), Vector2i(5, 5)]
		_:
			return [Vector2i(5, 1), Vector2i(9, 1), Vector2i(4, 3), Vector2i(10, 3), Vector2i(3, 5), Vector2i(7, 3)]

static func layout_cell(rows: Array[String], cell: Vector2i) -> String:
	return rows[cell.y].substr(cell.x, 1)

static func set_layout_cell(rows: Array[String], cell: Vector2i, value: String) -> void:
	var row: String = rows[cell.y]
	rows[cell.y] = row.left(cell.x) + value + row.substr(cell.x + 1)

static func player_spawns() -> Array[Vector2i]:
	return [Vector2i(1, 1), Vector2i(13, 9)]

static func bounce_cells(index: int) -> Array[Vector2i]:
	if clampi(index, 0, MAP_COUNT - 1) == 1:
		return [Vector2i(4, 5), Vector2i(10, 5)]
	return []

static func flower_supply_cells(index: int) -> Array[Vector2i]:
	if clampi(index, 0, MAP_COUNT - 1) == 0:
		return [Vector2i(7, 5)]
	return []

static func moonlight_cells(index: int) -> Array[Vector2i]:
	if clampi(index, 0, MAP_COUNT - 1) == 2:
		return [Vector2i(5, 5), Vector2i(9, 5)]
	return []

static func pickup_kinds(ruleset: int) -> Array[String]:
	if is_party_ruleset(ruleset):
		return ["range", "bomb", "speed", "shield", "kick", "remote", "curse"]
	return ["range", "bomb", "speed"]
