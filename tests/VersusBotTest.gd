extends SceneTree
## Plays computer-vs-idle-player matches and checks the bot plays sensibly:
## it places bombs, opens crates and does not keep blowing itself up.

var failures := 0

func _init() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("VERSUS BOT TEST: %s" % message)

func run() -> void:
	var game = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	var bot_bombs := 0
	var bot_self_kills := 0
	var crates_before := 0
	var crates_after := 0
	for map_index in VersusCatalog.MAP_COUNT:
		game.versus_vs_bot = true
		game.versus_map_index = map_index
		game.versus_ruleset = VersusCatalog.Ruleset.CLASSIC
		game.start_versus_match()
		await process_frame
		var bot_player = game.players[1]
		check(bot_player.bot != null, "P2 没有交给电脑")
		# Keep P1 out of reach so only the bot's own bombs can hurt the bot.
		game.players[0].invincibility_time = 999.0
		crates_before += game.arena.crates.size()
		var placed_before: int = 0
		for second in 20:
			for frame in 30:
				await process_frame
			if not bot_player.is_active() and game.versus_controller.round_state == game.versus_controller.RoundState.RESULT:
				bot_self_kills += 1
				break
			placed_before = maxi(placed_before, bot_player.active_bombs)
			bot_bombs += bot_player.active_bombs
		crates_after += game.arena.crates.size()
	print("BOT STATS bombs_seen=%d self_kills=%d crates %d -> %d" % [bot_bombs, bot_self_kills, crates_before, crates_after])
	check(bot_bombs > 0, "电脑一颗炸弹都没放")
	check(crates_after < crates_before, "电脑没有炸开任何木箱")
	check(bot_self_kills <= 1, "电脑经常炸到自己（%d 次）" % bot_self_kills)
	if failures == 0:
		print("VERSUS BOT TEST PASSED")
	quit(failures)
