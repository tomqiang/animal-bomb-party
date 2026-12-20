extends SceneTree
## Headless integration smoke test for map data, mode setup and core lifecycle.

var failures := 0

func _init() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("SMOKE TEST: %s" % message)

func run() -> void:
	var scene := load("res://scenes/Main.tscn") as PackedScene
	check(scene != null, "主场景无法载入")
	if scene == null:
		quit(1)
		return
	var game := scene.instantiate()
	root.add_child(game)
	await process_frame

	for level_index in LevelCatalog.LEVEL_COUNT:
		game.current_level = level_index
		game.start_round()
		await process_frame
		check(game.players.size() == 2, "第 %d 关玩家数量错误" % (level_index + 1))
		check(game.enemies.size() == LevelCatalog.enemy_cells(level_index).size(), "第 %d 关敌人数量错误" % (level_index + 1))
		for player in game.players:
			check(game.arena.is_walkable(player.cell), "第 %d 关玩家出生格不可行走：%s" % [level_index + 1, player.cell])
		for enemy in game.enemies:
			check(game.arena.is_walkable(enemy.cell), "第 %d 关敌人出生格不可行走：%s" % [level_index + 1, enemy.cell])
		check(game.arena.crates.has(LevelCatalog.exit_cell(level_index)), "第 %d 关出口没有藏在木箱下" % (level_index + 1))

	# Pausing must stop every gameplay root while leaving the controller/HUD alive.
	var escape_event := InputEventKey.new()
	escape_event.keycode = KEY_ESCAPE
	escape_event.pressed = true
	game._input(escape_event)
	check(game.phase == game.Phase.PAUSED, "Esc 没有进入暂停状态")
	check(game.actors_root.process_mode == Node.PROCESS_MODE_DISABLED, "暂停后角色仍在处理")
	check(game.bombs_root.process_mode == Node.PROCESS_MODE_DISABLED, "暂停后炸弹仍在处理")
	game._input(escape_event)
	check(game.phase == game.Phase.PLAYING, "第二次 Esc 没有恢复游戏")

	# Remote bombs should remain armed until explicitly triggered.
	var remote_owner = game.players[0]
	remote_owner.remote_enabled = true
	game.place_bomb(remote_owner)
	var remote_bomb = game.bombs_root.get_child(0)
	var remote_fuse: float = remote_bomb.fuse
	await create_timer(0.08).timeout
	check(is_equal_approx(remote_bomb.fuse, remote_fuse), "遥控炸弹仍在自动倒计时")
	game.detonate_remote_bombs(remote_owner)
	await process_frame
	check(game.arena.bombs.is_empty(), "遥控引爆后地图仍登记炸弹")

	# A rolling bomb must not overwrite a bomb placed in its target mid-travel.
	game.start_round()
	await process_frame
	var roller_owner = game.players[0]
	var blocker_owner = game.players[1]
	var roller_origin: Vector2i = roller_owner.cell
	var blocked_target := roller_origin + Vector2i.RIGHT
	game.place_bomb(roller_owner)
	var rolling_bomb = game.bombs_root.get_child(0)
	check(rolling_bomb.begin_rolling(game.arena, Vector2i.RIGHT), "滚动炸弹没有开始移动")
	blocker_owner.cell = blocked_target
	blocker_owner.target_cell = blocked_target
	blocker_owner.position = game.arena.cell_to_world(blocked_target)
	game.place_bomb(blocker_owner)
	await create_timer(0.22).timeout
	check(game.arena.bombs.size() == 2, "滚动炸弹覆盖了目标格中的另一枚炸弹")
	check(game.arena.bombs.get(roller_origin) == rolling_bomb, "受阻的滚动炸弹没有回到原格")

	game.start_boss_round()
	await process_frame
	check(game.boss_controller != null and game.boss_controller.boss != null, "Boss 战没有完成初始化")
	for safe_cell in BossCatalog.spirit_safe_cells():
		check(game.arena.is_walkable(safe_cell), "Boss 精灵救援点不可行走：%s" % safe_cell)
	var jump_target = game.players[0]
	game.boss_controller._on_boss_jump_landed(jump_target.cell, 1, true)
	check(jump_target.downed, "Boss 大跳命中没有造成伤害")
	game.players[1].alive = false
	game.players[1].downed = false
	var rescues_before: int = game.boss_controller.forest_spirit_rescues
	game.boss_controller.process_team_wipe()
	check(game.players.all(func(player): return player.is_active()), "一人淘汰、一人倒地时精灵没有恢复整队")
	check(game.boss_controller.forest_spirit_rescues == rescues_before - 1, "Boss 团灭救援次数没有正确扣除")

	for ruleset in 3:
		for map_index in VersusCatalog.MAP_COUNT:
			game.versus_ruleset = ruleset
			game.versus_map_index = map_index
			game.start_versus_match()
			await process_frame
			check(game.players.size() == 2, "对战规则 %d / 地图 %d 玩家数量错误" % [ruleset, map_index])
			check(absf(game.versus_controller.time_left - VersusCatalog.round_time_limit(ruleset)) < 0.1, "对战规则 %d 的回合时长错误" % ruleset)
			for player in game.players:
				check(game.arena.is_walkable(player.cell), "对战规则 %d / 地图 %d 出生格不可行走：%s" % [ruleset, map_index, player.cell])
			check(game.arena.flower_supply_cells == VersusCatalog.flower_supply_cells(map_index), "地图 %d 花坛机制没有正确载入" % map_index)
			check(game.arena.party_bounce_cells == VersusCatalog.bounce_cells(map_index), "地图 %d 蘑菇机制没有正确载入" % map_index)
			check(game.arena.moonlight_cells == VersusCatalog.moonlight_cells(map_index), "地图 %d 月光机制没有正确载入" % map_index)
			var theme_background: Texture2D = game.get_node("BackgroundLayer").background_for_theme(VersusCatalog.theme_id(map_index))
			check(theme_background != null and theme_background.get_size() == Vector2(1920, 1080), "地图 %d 的高清背景缺失或尺寸错误" % map_index)

			if ruleset == VersusCatalog.Ruleset.CLASSIC and map_index == 0:
				check_directional_art(game.players[0], "一二")
				check_directional_art(game.players[1], "布布")
				game.flower_supply_time_left = BattleBalance.FLOWER_SUPPLY_FIRST_DELAY_SECONDS
				game.flower_supply_cycle_duration = BattleBalance.FLOWER_SUPPLY_FIRST_DELAY_SECONDS
				game.process_versus_flower_supply(BattleBalance.FLOWER_SUPPLY_FIRST_DELAY_SECONDS * 0.5)
				check(game.arena.flower_supply_progress > 0.49 and game.arena.flower_supply_progress < 0.51, "花坛补给进度环没有反映倒计时")
				game.flower_supply_time_left = 0.0
				game.process_versus_flower_supply(0.0)
				check(game.has_pickup_at(VersusCatalog.flower_supply_cells(0)[0]), "花田中央没有按倒计时刷新补给")

				# Resolve a real round from inside PartyBomb.detonated. This covers
				# signal-safe cleanup of the bomb that is currently emitting.
				var decisive_owner = game.players[0]
				var decisive_victim = game.players[1]
				var decisive_bomb_cell := Vector2i(6, 5)
				var decisive_victim_cell := Vector2i(7, 5)
				decisive_owner.cell = decisive_bomb_cell
				decisive_owner.target_cell = decisive_bomb_cell
				decisive_owner.position = game.arena.cell_to_world(decisive_bomb_cell)
				game.place_bomb(decisive_owner)
				var decisive_bomb = game.bombs_root.get_child(game.bombs_root.get_child_count() - 1)
				decisive_owner.cell = Vector2i(1, 1)
				decisive_owner.target_cell = decisive_owner.cell
				decisive_owner.position = game.arena.cell_to_world(decisive_owner.cell)
				decisive_victim.cell = decisive_victim_cell
				decisive_victim.target_cell = decisive_victim_cell
				decisive_victim.position = game.arena.cell_to_world(decisive_victim_cell)
				decisive_bomb.detonate()
				check(game.versus_controller.round_state == game.versus_controller.RoundState.RESULT and game.versus_controller.p1_wins == 1, "真实炸弹决胜没有正确结束回合")
				check(decisive_bomb.is_queued_for_deletion(), "正在发射信号的决胜炸弹没有安全排队释放")
				await process_frame
				check(game.bombs_root.get_child_count() == 0 and game.effects_root.get_child_count() == 0, "决胜后仍残留炸弹或火焰")

			if ruleset == VersusCatalog.Ruleset.PARTY and map_index == 0:
				var finisher = game.players[0]
				var trapped = game.players[1]
				trapped.take_hit()
				game.versus_controller.trap_player(trapped)
				check(game.hit_stop_time_left >= BattleBalance.PARTY_BUBBLE_HIT_STOP_SECONDS, "泡泡命中没有触发短暂停顿")
				check(game.actors_root.process_mode == Node.PROCESS_MODE_DISABLED and game.bombs_root.process_mode == Node.PROCESS_MODE_DISABLED, "命中停顿没有冻结战斗节点")
				finisher.position = trapped.position + Vector2(BattleBalance.PARTY_BUBBLE_TOUCH_DISTANCE + 10.0, 0.0)
				game.versus_controller.tick(0.5)
				check(trapped.rescue_progress < 1.0 and trapped.rescue_progress > 0.0, "泡泡倒计时圆环没有递减")
				check(game.versus_controller.round_state == game.versus_controller.RoundState.BUBBLE, "尚未碰到泡泡就提前结束回合")
				finisher.position = trapped.position + Vector2(BattleBalance.PARTY_BUBBLE_TOUCH_DISTANCE - 2.0, 0.0)
				check(finisher.cell != trapped.cell, "泡泡接触测试没有覆盖不同格子的情况")
				game.versus_controller.tick(0.0)
				check(game.versus_controller.round_state == game.versus_controller.RoundState.RESULT and game.versus_controller.p1_wins == 1, "角色实际碰到泡泡后没有完成补刀")
				check(game.hit_stop_time_left >= BattleBalance.PARTY_FINISH_HIT_STOP_SECONDS, "回合决胜没有触发强调停顿")
				game.hit_stop_time_left = 0.001
				game._process(0.01)
				check(game.actors_root.process_mode == Node.PROCESS_MODE_INHERIT, "命中停顿结束后没有恢复战斗处理")

				# Custom party stocks keep the round alive until a player's configured
				# lives are exhausted, while the other pre-match options reach runtime.
				game.versus_lives_per_player = 2
				game.versus_rounds_to_win = 3
				game.versus_time_option_index = 1
				game.versus_item_amount_index = 2
				game.start_versus_match()
				await process_frame
				check(game.versus_controller.p1_lives == 2 and game.versus_controller.p2_lives == 2, "自定义派对生命没有载入")
				check(absf(game.versus_controller.time_left - 60.0) < 0.1, "自定义回合时间没有载入")
				check(game.versus_controller.configured_rounds_to_win == 3, "自定义获胜局数没有载入")
				var stock_finisher = game.players[0]
				var stock_victim = game.players[1]
				stock_victim.take_hit()
				game.versus_controller.trap_player(stock_victim)
				stock_finisher.position = stock_victim.position + Vector2(BattleBalance.PARTY_BUBBLE_TOUCH_DISTANCE - 2.0, 0.0)
				game.versus_controller.tick(0.0)
				check(game.versus_controller.round_state == game.versus_controller.RoundState.ACTIVE and game.versus_controller.p2_lives == 1, "仍有生命时派对回合没有继续")
				check(game.players.all(func(player): return player.is_active()), "失去生命后双方没有安全重生")
				stock_victim.invincibility_time = 0.0
				stock_victim.take_hit()
				game.versus_controller.trap_player(stock_victim)
				stock_finisher.position = stock_victim.position + Vector2(BattleBalance.PARTY_BUBBLE_TOUCH_DISTANCE - 2.0, 0.0)
				game.versus_controller.tick(0.0)
				check(game.versus_controller.round_state == game.versus_controller.RoundState.RESULT and game.versus_controller.p1_wins == 1, "生命耗尽后派对回合没有结算")
				game.versus_lives_per_player = 1
				game.versus_rounds_to_win = 2
				game.versus_time_option_index = 0
				game.versus_item_amount_index = 1

			if ruleset == VersusCatalog.Ruleset.PARTY and map_index == 1:
				var guarded = game.players[0]
				guarded.shield_charges = 1
				game.versus_controller.queue_flame_hit(guarded)
				game.versus_controller.resolve_queued_flame_hits()
				check(guarded.is_active() and guarded.shield_charges == 0, "派对护盾没有正确吸收火焰")
				check(game.hit_stop_time_left >= BattleBalance.PARTY_GUARD_HIT_STOP_SECONDS, "护盾挡火没有触发反馈停顿")
				check(game.hud_instance.flash_tint.is_equal_approx(Color("baf7ff")), "护盾挡火没有使用青色闪光")
				game.hit_stop_time_left = 0.001
				game._process(0.01)

			if ruleset == VersusCatalog.Ruleset.CLASSIC and map_index == 1:
				var bounce_cells: Array[Vector2i] = VersusCatalog.bounce_cells(1)
				game.arena.destroy_crate(bounce_cells[0])
				game.arena.destroy_crate(bounce_cells[1])
				var mushroom_owner = game.players[0]
				mushroom_owner.cell = bounce_cells[0]
				mushroom_owner.target_cell = bounce_cells[0]
				mushroom_owner.position = game.arena.cell_to_world(bounce_cells[0])
				game.process_versus_bounce_mushrooms()
				check(mushroom_owner.cell == bounce_cells[1], "玩家没有通过弹弹菇传送")
				mushroom_owner.bounce_cooldown_left = 0.0
				game.process_versus_bounce_mushrooms()
				check(mushroom_owner.cell == bounce_cells[1], "玩家未离开蘑菇就被反复传送")
				var bounce_exit := bounce_cells[1] + Vector2i.LEFT
				mushroom_owner.cell = bounce_exit
				mushroom_owner.target_cell = bounce_exit
				game.process_versus_bounce_mushrooms()
				check(not mushroom_owner.bounce_requires_exit, "玩家离开蘑菇后没有重新激活传送")
				mushroom_owner.cell = bounce_cells[0]
				mushroom_owner.target_cell = bounce_cells[0]
				mushroom_owner.position = game.arena.cell_to_world(bounce_cells[0])
				game.place_bomb(mushroom_owner)
				var mushroom_bomb = game.bombs_root.get_child(0)
				mushroom_bomb.rolling_direction = Vector2i.RIGHT
				game.teleport_rolling_bomb_if_needed(mushroom_bomb, bounce_cells[0])
				check(mushroom_bomb.cell == bounce_cells[1], "滚动炸弹没有通过弹弹菇传送")
				check(game.arena.bombs.get(bounce_cells[1]) == mushroom_bomb, "传送后的炸弹没有登记到出口蘑菇")

			if ruleset == VersusCatalog.Ruleset.CLASSIC and map_index == 2:
				var moon_owner = game.players[0]
				var original_range: int = moon_owner.blast_range
				check(moon_owner.trigger_moonlight_boost(), "月光踏板没有给玩家充能")
				game.place_bomb(moon_owner)
				var moon_bomb = game.bombs_root.get_child(0)
				check(moon_bomb.is_moon_empowered, "月光充能没有应用到下一枚炸弹")
				check(moon_bomb.blast_range == mini(original_range + BattleBalance.MOON_BOMB_RANGE_BONUS, BattleBalance.CLASSIC_MAX_BLAST_RANGE), "月光炸弹火力加成错误")
				check(is_equal_approx(moon_bomb.fuse, BattleBalance.MOON_BOMB_FUSE_SECONDS), "月光炸弹引信没有缩短")
				check(moon_owner.moon_bomb_charges == 0, "放置月光炸弹后充能没有消耗")

	game.free()
	# Give the audio/render backends enough frames to retire freed scene objects.
	for _frame in 5:
		await process_frame
	if failures == 0:
		print("SMOKE TEST PASSED: campaign=3, boss=1, versus=9, map_mechanics=3, backgrounds=3, directional_sets=2, round_end_signal=1, versus_config=1, party_lives=2")
	quit(1 if failures > 0 else 0)

func check_directional_art(player: Node2D, character_name: String) -> void:
	var resource_paths: Array[String] = []
	for direction in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		player.face = direction
		player.refresh_character_visual()
		check(player.character_sprite.texture != null, "%s 的 %s 方向贴图缺失" % [character_name, direction])
		if player.character_sprite.texture != null:
			resource_paths.append(player.character_sprite.texture.resource_path)
	check(resource_paths.size() == 4 and resource_paths.duplicate().all(func(path: String) -> bool: return resource_paths.count(path) == 1), "%s 的四方向贴图没有全部区分" % character_name)
