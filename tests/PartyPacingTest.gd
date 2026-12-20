extends SceneTree

var failures := 0

func _init() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("PARTY PACING TEST: %s" % message)

func run() -> void:
	var scene := load("res://scenes/Main.tscn") as PackedScene
	var game = scene.instantiate()
	root.add_child(game)
	await process_frame
	game.versus_ruleset = VersusCatalog.Ruleset.PARTY
	game.versus_map_index = 0
	game.versus_lives_per_player = 2
	game.versus_time_option_index = 1
	game.start_versus_match()
	await process_frame

	check(BattleBalance.SUDDEN_DEATH_RING_SECONDS >= 4.0, "缩圈间隔仍然过短")
	check(BattleBalance.SUDDEN_DEATH_WARNING_SECONDS >= 2.5, "首次缩圈预警仍然过短")
	game.place_bomb(game.players[0])
	var party_bomb = game.bombs_root.get_child(0)
	check(is_equal_approx(party_bomb.initial_fuse, 1.8), "派对引信不是 1.8 秒")

	game.versus_controller.time_left = 0.0
	game.versus_controller.tick(0.0)
	game.versus_controller.pressure_ring = 1
	game.arena.add_pressure_ring(1)
	var finisher = game.players[0]
	var victim = game.players[1]
	victim.take_hit()
	game.versus_controller.trap_player(victim)
	finisher.position = victim.position
	game.versus_controller.tick(0.0)
	check(game.versus_controller.round_state == game.versus_controller.RoundState.ACTIVE, "失去一条生命后没有恢复战斗")
	check(absf(game.versus_controller.time_left - 60.0) < 0.1, "新生命没有恢复 60 秒")
	check(game.versus_controller.pressure_ring == 0 and game.arena.pressure_cells.is_empty(), "新生命继承缩圈")
	game.versus_controller.tick(0.1)
	check(game.versus_controller.round_state == game.versus_controller.RoundState.ACTIVE, "新生命第一帧立即缩圈")

	var flame = load("res://scripts/game/Flame.gd").new()
	game.effects_root.add_child(flame)
	var flame_cell: Vector2i = victim.cell + Vector2i.LEFT
	flame.setup(game.arena.cell_to_world(flame_cell), flame_cell, 0, Vector2i.LEFT, false)
	flame.elapsed = 0.08
	victim.invincibility_time = 0.0
	victim.cell = flame_cell
	victim.target_cell = flame_cell
	victim.position = game.arena.cell_to_world(flame_cell)
	game.check_active_flame_hazards()
	check(game.versus_controller.round_state == game.versus_controller.RoundState.BUBBLE, "进入可见火焰没有被困住")

	game.free()
	await process_frame
	if failures == 0:
		print("PARTY PACING TEST PASSED: slower_pressure=1, stock_reset=1, short_fuse=1, lingering_flame=1")
	quit(1 if failures > 0 else 0)
