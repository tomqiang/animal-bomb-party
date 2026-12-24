extends Node
## Two copies of the game wired together, as if on two devices. Started by
## DuoTest.gd, which says how to run it.

const P := GameController.Phase
var failures := 0
var a: GameController
var b: GameController

func _ready() -> void:
	run()

func check(is_true: bool, what: String) -> void:
	if not is_true:
		failures += 1
		print("FAILED: ", what)

func make_device() -> GameController:
	var game := (load("res://scenes/Main.tscn") as PackedScene).instantiate() as GameController
	game.sync = BombSync.new()
	game.sync.link = DuoLink.new()
	return game

func say(game: GameController, message: Dictionary) -> void:
	game.sync.link.test_inbox.append(message)

func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func settle() -> void:
	await frames(8 + a.sync.link.test_delay * 3)

## Walks a player by hand, the way the keyboard would.
func walk(player: AnimalPlayer, direction: Vector2i, cells: int = 1) -> void:
	for step in cells:
		var goal := player.cell + direction
		for i in 60:
			player.try_move(direction if player.cell != goal else Vector2i.ZERO, 1.0 / 60.0)
			await get_tree().process_frame
			if player.cell == goal:
				break

func same(what: String) -> void:
	check(a.phase == b.phase, what + ": phase %d %d" % [a.phase, b.phase])
	check(a.sync.serial == b.sync.serial, what + ": serial")
	check(a.arena.crates.keys().size() == b.arena.crates.keys().size(), what + ": crates %d %d" % [a.arena.crates.size(), b.arena.crates.size()])
	check(a.players.size() == b.players.size(), what + ": players")
	for index in a.players.size():
		var one := a.players[index]
		var two := b.players[index]
		check(one.cell == two.cell and one.position.distance_to(two.position) < 6.0, what + ": player %d at %s / %s" % [index + 1, one.position, two.position])
		check(one.alive == two.alive and one.downed == two.downed, what + ": player %d alive" % (index + 1))
		check(one.bomb_capacity == two.bomb_capacity and one.blast_range == two.blast_range and one.shield_charges == two.shield_charges, what + ": player %d upgrades" % (index + 1))
	check(a.bombs_root.get_child_count() == b.bombs_root.get_child_count(), what + ": bombs %d %d" % [a.bombs_root.get_child_count(), b.bombs_root.get_child_count()])
	check(a.pickups_root.get_child_count() == b.pickups_root.get_child_count(), what + ": pickups")
	check(a.hud_instance.overlay.visible == b.hud_instance.overlay.visible, what + ": overlay")
	check(a.hud_instance.menu_title.text == b.hud_instance.menu_title.text or not a.hud_instance.overlay.visible, what + ": panel '%s' '%s'" % [a.hud_instance.menu_title.text, b.hud_instance.menu_title.text])

func run() -> void:
	a = make_device()
	b = make_device()
	a.sync.link.test_peer = b.sync.link
	b.sync.link.test_peer = a.sync.link
	if "slow" in OS.get_cmdline_user_args():
		a.sync.link.test_delay = 3
		b.sync.link.test_delay = 3
	add_child(a)
	add_child(b)
	await frames(3)
	seed(7)
	a.versus_vs_bot = true
	say(a, {"k": "@start", "role": 0, "fresh": true, "host": true})
	say(b, {"k": "@start", "role": 1, "fresh": true, "host": false})
	await settle()
	check(b.sync.is_replica() and b.sync.known, "replica knows the party")
	same("menu")

	# The partner may use the menu; the guide stays on their own screen.
	b.hud_instance.guide_requested.emit()
	check(b.hud_instance.is_guide_open() and not a.hud_instance.is_guide_open(), "guide is private")
	b.hud_instance.primary_requested.emit()
	await settle()
	check(a.phase == P.MENU and not b.hud_instance.is_guide_open(), "closing the guide does not start a game")
	b.hud_instance.level_next_requested.emit()
	await settle()
	check(a.current_level == 1 and a.hud_instance.level_button.text == b.hud_instance.level_button.text, "partner picks the level")
	b.hud_instance.level_next_requested.emit()
	b.hud_instance.level_next_requested.emit()
	await settle()

	var parts := {"campaign": campaign, "moves": moves, "versus": versus, "reloads": reloads, "boss": boss, "leave": leave}
	var wanted := OS.get_cmdline_user_args()
	for part: String in parts:
		if part in wanted or not parts.keys().any(func(name: String) -> bool: return name in wanted):
			await parts[part].call()
	if failures == 0:
		print("DUO TEST PASSED")
	get_tree().quit(failures)

func campaign() -> void:
	b.hud_instance.primary_requested.emit()
	await settle()
	check(a.phase == P.PLAYING and a.game_mode == GameController.GameMode.CAMPAIGN, "partner starts the adventure")
	same("campaign start")
	check(a.players[1].puppet and not a.players[0].puppet and b.players[0].puppet and not b.players[1].puppet, "each device moves its own player")
	check(b.enemies.size() == a.enemies.size() and b.enemies[0].puppet, "enemies are shown, not run")
	for enemy in a.enemies:
		enemy.speed = 0.0
	var mate_b := b.players[1]
	var start := mate_b.cell
	var step := Vector2i.ZERO
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]:
		if b.arena.is_walkable(start + direction):
			step = direction
			break
	await walk(mate_b, step)
	check(mate_b.cell == start + step, "own player walks at once")
	await settle()
	check(a.players[1].cell == mate_b.cell, "host sees the partner walk")
	# Partner's bomb: on their own screen at once, one real one on both.
	mate_b.request_bomb()
	check(b.sync.ghost_bomb != null and b.arena.bombs.has(mate_b.cell), "bomb shows at once")
	mate_b.request_bomb()
	await settle()
	check(b.sync.ghost_bomb == null and a.bombs_root.get_child_count() == 1 and b.bombs_root.get_child_count() == 1, "one bomb on both")
	check(a.players[1].active_bombs == 1 and mate_b.active_bombs == 1, "bomb is counted")
	var crates := a.arena.crates.size()
	a.players[1].invincibility_time = 9.0
	await frames(170)
	await settle()
	check(a.arena.crates.size() < crates, "partner's bomb opened a crate")
	check(a.bombs_root.get_child_count() == 0, "bomb is gone")
	same("after the bomb")
	# Down, and rescued by the host.
	a.players[1].invincibility_time = 0.0
	a.players[1].take_hit()
	await settle()
	await settle()
	check(b.players[1].downed and a.players[1].downed, "partner is down on both")
	a.players[1].revive()
	await settle()
	check(not b.players[1].downed and b.players[1].alive and b.players[1].character_sprite.visible, "partner is back on both")
	# The host is down, the partner holds the rescue key.
	a.players[1].cell = a.players[0].cell
	b.players[1].cell = a.players[0].cell
	b.players[1].target_cell = a.players[0].cell
	b.players[1].position = a.players[0].position
	await settle()
	a.players[0].take_hit()
	Input.parse_input_event(key(KEY_SHIFT, true))
	await frames(int(60 * 1.2))
	await settle()
	Input.parse_input_event(key(KEY_SHIFT, false))
	check(not a.players[0].downed and a.players[0].alive, "partner rescued the host")
	check(a.rescue_tokens < a.MAX_RESCUE_TOKENS, "rescue used a leaf")
	# Pause and resume from either side.
	b.press(&"toggle_pause")
	await settle()
	same("paused by partner")
	check(a.phase == P.PAUSED and b.hud_instance.overlay.visible, "pause panel on both")
	a.press(&"toggle_pause")
	await settle()
	same("resumed by host")
	a.press(&"toggle_pause")
	await settle()
	b.hud_instance.menu_requested.emit()
	await settle()
	check(a.phase == P.MENU and b.phase == P.MENU and b.players.is_empty(), "back to the menu together")
	same("menu again")

func key(code: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	return event

## The partner's special moves, and hits judged fairly on a slow line.
func moves() -> void:
	a.versus_ruleset = VersusCatalog.Ruleset.SKILL
	a.versus_map_index = 1
	a.press(&"_on_versus_requested")
	await settle()
	var mine := a.players[0]
	var mate_a := a.players[1]
	var mate_b := b.players[1]
	for player in a.players:
		player.invincibility_time = 60.0
	# Skill: P2 has the shield.
	mate_b.activate_versus_skill()
	check(mate_b.skill_shield_time_left > 0.0, "skill answers at once")
	await settle()
	check(mate_a.skill_shield_time_left > 0.5 and mate_a.skill_cooldown_left > 3.0, "host knows about the skill")
	# Bounce mushroom: the partner's device sends them through.
	var pads := b.arena.party_bounce_cells
	for pad in pads:
		a.arena.destroy_crate(pad)
	await settle()
	check(b.arena.is_walkable(pads[0]), "crate gone on both")
	stand(mate_b, pads[0])
	await frames(2)
	check(mate_b.cell == pads[1], "partner bounces at once")
	await settle()
	await frames(10)
	check(mate_a.cell == mate_b.cell and mate_b.cell == pads[1], "bounce kept on both")
	# Kick.
	mate_a.can_kick = true
	mate_a.blast_range = 1
	stand(mate_b, Vector2i(1, 1))
	await settle()
	check(mate_b.can_kick, "partner has the glove")
	var target := Vector2i.ZERO
	for cell: Vector2i in [Vector2i(2, 1), Vector2i(1, 2)]:
		if a.arena.is_walkable(cell) and a.arena.is_walkable(cell + cell - Vector2i(1, 1)):
			target = cell
	if target != Vector2i.ZERO:
		var bomb_count := a.bombs_root.get_child_count()
		stand(mine, target)
		a.place_bomb(mine)
		stand(mine, pads[1] + Vector2i(0, 0))
		await settle()
		check(b.arena.bombs.has(target) and a.bombs_root.get_child_count() == bomb_count + 1, "bomb to kick is there")
		mate_b.try_move(target - Vector2i(1, 1), 0.016)
		await settle()
		check(not a.arena.bombs.has(target), "partner's kick moves the bomb")
		await frames(20)
		check(a.arena.bombs.keys() == b.arena.bombs.keys(), "kicked bomb stops at the same place")
	await frames(150)
	# Remote bomb.
	mate_a.remote_enabled = true
	await settle()
	stand(mate_b, Vector2i(1, 1))
	mate_b.request_bomb()
	await settle()
	check(a.arena.bombs.has(Vector2i(1, 1)) and (a.arena.bombs[Vector2i(1, 1)] as PartyBomb).is_remote, "remote bomb laid")
	await frames(150)
	check(b.arena.bombs.has(Vector2i(1, 1)), "remote bomb waits")
	mate_b.remote_requested.emit(mate_b)
	await settle()
	check(a.arena.bombs.is_empty() and b.arena.bombs.is_empty(), "remote bomb set off by partner")
	# Fair hits: the partner had already left when the fire showed.
	await frames(60)
	mate_a.invincibility_time = 0.0
	mate_a.skill_shield_time_left = 0.0
	mate_a.shield_charges = 0
	stand(mate_b, Vector2i(1, 1))
	await settle()
	if a.sync.link.test_delay > 0:
		stand(mate_b, Vector2i(3, 1) if b.arena.is_walkable(Vector2i(3, 1)) else Vector2i(1, 3))
		await frames(1)
		a.apply_flame(Vector2i(1, 1))
		await frames(20)
		check(mate_a.is_active(), "a hit the partner had escaped is dropped")
		await frames(40)
	stand(mate_b, Vector2i(1, 1))
	await settle()
	a.apply_flame(Vector2i(1, 1))
	await settle()
	check(not mate_a.is_active() and not mate_b.is_active(), "a real hit counts on both")
	check(mate_b.party_bubbled, "partner sees the bubble")
	a.press(&"_on_menu_requested")
	await settle()

func stand(player: AnimalPlayer, cell: Vector2i) -> void:
	player.cell = cell
	player.target_cell = cell
	player.position = player.arena.cell_to_world(cell)
	player.can_leave_bomb_cell = cell

## Two simple players that wander and bomb, each on its own device.
func versus() -> void:
	var knocks := 0
	var bombs := 0
	for ruleset in 3:
		for map in VersusCatalog.MAP_COUNT:
			a.versus_ruleset = ruleset
			a.versus_map_index = map
			a.versus_lives_per_player = 2
			a.versus_time_option_index = 0
			a.press(&"_on_versus_requested")
			await settle()
			check(a.players[1].bot == null, "no computer opponent")
			same("versus %d %d" % [ruleset, map])
			var pilots: Array[VersusBot] = []
			var devices: Array[GameController] = [a, b]
			var compared := 0
			var apart := 0
			for frame in 60 * 14:
				if a.phase != P.PLAYING or b.phase != P.PLAYING:
					break
				if pilots.size() < 2 or pilots[0].me != a.players[0] or pilots[1].me != b.players[1]:
					pilots.clear()
					for index in 2:
						var pilot := VersusBot.new()
						pilot.setup(devices[index], devices[index].players[index])
						devices[index].players[index].bot = pilot
						pilots.append(pilot)
				await get_tree().process_frame
				bombs = maxi(bombs, a.sync.next_net_id)
				if frame % 30 == 0 and a.sync.serial == b.sync.serial and a.players.size() == 2 and b.players.size() == 2:
					compared += 1
					for index in 2:
						if a.players[index].position.distance_to(b.players[index].position) > 100.0:
							apart += 1
			check(compared > 0 and apart <= compared / 6, "versus %d %d: players far apart %d of %d" % [ruleset, map, apart, compared])
			knocks += a.versus_controller.round_number - 1 + 4 - a.versus_controller.p1_lives - a.versus_controller.p2_lives if ruleset > 0 else a.versus_controller.round_number - 1
			await settle()
			check(a.phase == b.phase, "versus %d %d: phase after play" % [ruleset, map])
			check(a.versus_controller == null or a.versus_controller.p1_wins == b.versus_controller.p1_wins and a.versus_controller.p2_wins == b.versus_controller.p2_wins, "same score")
	print("versus: bombs and pickups ", bombs, ", knock-outs ", knocks)
	check(knocks > 0, "somebody was hit in nine matches")
	# Finish a match.
	a.versus_ruleset = 0
	a.versus_rounds_to_win = 1
	a.press(&"_on_versus_requested")
	await settle()
	b.players[1].invincibility_time = 0.0
	a.versus_controller.queue_flame_hit(a.players[1])
	a.versus_controller.resolve_queued_flame_hits()
	await frames(20)
	await settle()
	check(b.hud_instance.versus_result_panel.visible, "round result on both")
	await frames(60 * 3)
	await settle()
	check(a.phase == P.ROUND_OVER, "match is over")
	same("match end")
	b.hud_instance.primary_requested.emit()
	await settle()
	check(a.phase == P.PLAYING and b.phase == P.PLAYING, "partner asks for a rematch")
	# Both in the same fire: a draw, however slow the line is.
	for game: GameController in [a, b]:
		for player in game.players:
			player.invincibility_time = 0.0
	for player in a.players:
		a.burn_player(player)
	await frames(30)
	check(a.versus_controller.round_state == VersusMatchController.RoundState.RESULT and a.versus_controller.p1_wins == 0 and a.versus_controller.p2_wins == 0, "double knock-out is a draw")
	a.press(&"_on_menu_requested")
	await settle()

func reloads() -> void:
	a.versus_ruleset = 1
	a.versus_rounds_to_win = 3
	a.press(&"_on_versus_requested")
	await settle()
	a.versus_controller.p1_wins = 1
	a.players[0].bomb_capacity = 3
	a.place_bomb(a.players[0])
	await settle()
	same("before reload")
	# The partner's page reloads.
	var link := b.sync.link
	remove_child(b)
	b.free()
	b = make_device()
	b.sync.link.test_peer = a.sync.link
	b.sync.link.test_delay = a.sync.link.test_delay
	a.sync.link.test_peer = b.sync.link
	add_child(b)
	say(a, {"k": "@away"})
	await settle()
	check(a.phase == P.PAUSED, "host waits while the partner is gone")
	a.press(&"toggle_pause")
	check(a.phase == P.PAUSED, "host cannot go on alone")
	say(b, {"k": "@start", "role": 1, "fresh": false, "host": false})
	say(a, {"k": "@mate", "fresh": true})
	await settle()
	same("partner reloaded")
	check(b.versus_controller.p1_wins == 1 and b.players[0].bomb_capacity == 3, "partner has the score")
	b.press(&"toggle_pause")
	await settle()
	same("go on after partner's reload")
	# The host's page reloads; the partner has the party.
	var bombs := b.bombs_root.get_child_count()
	remove_child(a)
	a.free()
	a = make_device()
	a.sync.link.test_peer = b.sync.link
	a.sync.link.test_delay = b.sync.link.test_delay
	b.sync.link.test_peer = a.sync.link
	add_child(a)
	say(b, {"k": "@away"})
	await settle()
	check(b.phase == P.PAUSED, "partner waits for the host")
	say(a, {"k": "@start", "role": 0, "fresh": false, "host": true})
	say(b, {"k": "@mate", "fresh": true})
	await settle()
	await settle()
	check(a.phase == P.PAUSED and a.versus_controller != null and a.versus_controller.p1_wins == 1, "host has the party back")
	check(a.bombs_root.get_child_count() == bombs, "bombs are back")
	same("host reloaded")
	a.press(&"toggle_pause")
	await settle()
	same("go on after host's reload")
	await frames(120)
	await settle()
	check(a.bombs_root.get_child_count() == 0, "restored bomb went off")
	same("later")
	a.press(&"_on_menu_requested")
	await settle()

func boss() -> void:
	a.press(&"_on_boss_requested")
	await settle()
	same("boss start")
	check(b.boss_controller != null and b.boss_controller.boss.puppet, "boss is shown")
	for player in a.players:
		player.invincibility_time = 99.0
	var far := 0
	for frame in 60 * 14:
		await get_tree().process_frame
		if frame % 20 == 0:
			# The boss lands in one frame, so a slow line may show one leap late.
			far += int(a.boss_controller.boss.position.distance_to(b.boss_controller.boss.position) > 60.0)
	await settle()
	check(far <= 3, "boss stays together, apart %d of 42 times" % far)
	check(a.boss_controller.boss.attack_serial > 0 and a.boss_controller.boss.attack_serial == b.boss_controller.boss.attack_serial, "boss attacks on both")
	check(a.boss_controller.minions.size() == b.boss_controller.minions.size(), "minions")
	# Team wipe: the forest spirit puts both back, and the partner's old
	# position does not undo it.
	for player in a.players:
		player.invincibility_time = 0.0
		player.hit_judge = Callable()
		player.take_hit()
	await settle()
	await settle()
	check(b.players[1].cell == a.players[1].cell and a.players[1].cell == BossCatalog.spirit_safe_cells()[1], "partner put back by the spirit")
	print("snapshot size with boss: ", var_to_str(a.sync.make_snapshot()).length())
	# Win.
	a.boss_controller.boss_defeated.emit()
	await settle()
	check(a.phase == P.ROUND_OVER and b.phase == P.ROUND_OVER, "boss beaten on both")
	same("boss end")
	b.hud_instance.primary_requested.emit()
	await settle()
	check(a.phase == P.MENU and b.phase == P.MENU, "menu after the boss")

func leave() -> void:
	a.press(&"_on_versus_requested")
	await settle()
	say(a, {"k": "@leave"})
	say(b, {"k": "@leave"})
	await settle()
	check(a.phase == P.MENU and b.phase == P.MENU and not a.sync.is_online() and not InputAdapter.one_player, "each on their own again")
	b.hud_instance.versus_requested.emit()
	await settle()
	check(b.phase == P.PLAYING and not b.players[0].puppet and not b.players[1].puppet and a.phase == P.MENU, "one device still plays as before")
