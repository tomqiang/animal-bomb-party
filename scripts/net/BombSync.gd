class_name BombSync
extends Node
## Two devices, one party.
##
## The device that opened the room is the host and runs every rule.  The other
## one is a replica: it builds the same arena and shows what the host reports.
## Each device moves its own player, so walking never waits for the network, and
## the host takes the partner's word for where they stand.  What both people
## should see or hear goes through GameController.ui(), sound() and status().

const SNAPSHOT_INTERVAL := 0.05
const IDLE_INTERVAL := 0.5
const REPORT_INTERVAL := 0.05
const OWN_ACTION_TIME := 0.5
const MAX_HOLD := 0.25
const NOBODY := -1
const ENEMY_OWNER := 10

const SCREENS: Array[String] = ["show_main_menu", "show_versus_config", "show_pause", "show_round_end", "show_versus_match_end", "hide_overlay"]
const MIRRORED: Dictionary = {
	"game": ["show_toast", "request_camera_shake", "start_hit_stop", "reset_versus_arena"],
	"hud": ["show_main_menu", "show_versus_config", "show_pause", "show_round_end", "show_versus_match_end", "hide_overlay", "show_boss_status", "hide_boss_status", "show_versus_status", "hide_versus_status", "show_versus_round_result", "hide_versus_round_result", "show_level_instruction", "trigger_explosion_flash", "trigger_finish_flash", "trigger_bubble_flash", "trigger_guard_flash", "update_status", "update_boss_status", "update_versus_status"],
	"audio": ["play_place_bomb", "play_explosion", "play_pickup", "play_defeat", "play_victory", "play_round_win", "play_bubble_trap", "play_shield_block", "play_sudden_death"],
}
const PRESSES: Array[String] = ["_on_primary_requested", "_on_level_next_requested", "_on_p1_style_next_requested", "_on_p2_style_next_requested", "_on_boss_requested", "_on_versus_requested", "_on_menu_requested", "_on_versus_rule_requested", "_on_versus_map_requested", "_on_versus_config_requested", "_on_versus_lives_next_requested", "_on_versus_rounds_next_requested", "_on_versus_time_next_requested", "_on_versus_items_next_requested", "_on_versus_config_done_requested", "_on_versus_config_reset_requested", "_on_versus_opponent_next_requested", "toggle_pause"]

const SETTING_VARS: Array[String] = ["current_level", "p1_style", "p2_style", "versus_ruleset", "versus_map_index", "versus_lives_per_player", "versus_rounds_to_win", "versus_time_option_index", "versus_item_amount_index"]
const RULE_VARS: Array[String] = ["score", "rescue_tokens", "round_time_left", "exit_hint_shown", "flower_supply_time_left", "flower_supply_cycle_duration"]
const VERSUS_VARS: Array[String] = ["p1_wins", "p2_wins", "p1_lives", "p2_lives", "round_number", "time_left", "round_state", "result_time_left", "bubble_time_left", "pressure_time_left", "pressure_ring", "last_draw_by_timeout"]
const BOSS_ARENA_VARS: Array[String] = ["active_mushroom_index", "elapsed_time", "forest_spirit_rescues", "team_wipe_latched", "win_delay_left", "is_finished", "boss_hint", "boss_hint_time_left"]
const BOSS_VARS: Array[String] = ["state", "health", "core_cell", "core_window_left", "is_shielded", "attack_phase", "attack_cooldown", "jump_warning_left", "landing_recovery_left", "hurt_time_left", "intro_time_left", "jump_target", "combo_jump_index", "locked_player_id", "target_index", "landing_locked", "attack_serial", "roll_start", "roll_end", "roll_elapsed", "mucus_warning_left", "bounce_stun_left"]
const PLAYER_VARS: Array[String] = ["alive", "downed", "downed_time_left", "rescue_progress", "invincibility_time", "hit_animation_time_left", "versus_result_locked", "versus_draw_result", "celebration_time_left", "bubble_time_left", "party_bubbled", "controls_reversed_time_left", "moonlight_boost_time_left", "moonlight_boost_cooldown_left", "moon_bomb_charges", "bomb_capacity", "active_bombs", "blast_range", "speed_bonus", "shield_charges", "can_kick", "remote_enabled"]
## Shown at once on the device whose player does it, so that device ignores what
## the host says about these for a moment.
const PLAYER_ACTION_VARS: Array[String] = ["action_time_left", "skill_cooldown_left", "dash_time_left", "skill_shield_time_left", "skill_animation_time_left"]

var controller: GameController
var link: DuoLink
## True once this device holds the party both people are in.
var known := false
var serial := 0
## Goes up whenever the host puts a player somewhere; older reports are stale.
var epoch := 0
var next_net_id := 1
## The full-screen panel on show, so it can be redrawn after joining.
var screen: Array = ["hide_overlay", []]
var last_status: Dictionary = {}
var quiet := false
var building := false
var clock := 0.0
var sent_phase := -1
var new_flames: Array = []
# Host only.
var held_hits: Array[Dictionary] = []
var releasing := false
var mate_rescuing := false
# Replica only.
var own_action_left := 0.0
var kick_cooldown := 0.0
var ghost_bomb: PartyBomb
var ghost_left := 0.0
var last_report: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if link == null:
		link = DuoLink.new()
		link.name = "DuoLink"
	if link.get_parent() == null:
		add_child(link)
	link.started.connect(_on_started)
	link.left.connect(_on_left)
	link.mate_joined.connect(_on_mate_joined)
	link.mate_away.connect(_on_mate_away)
	link.lobby_toggled.connect(_on_lobby_toggled)
	link.received.connect(_on_received)

func is_online() -> bool:
	return link != null and link.active

func is_replica() -> bool:
	return is_online() and not link.is_host

func is_hosting() -> bool:
	return is_online() and link.is_host

func new_id() -> int:
	next_net_id += 1
	return next_net_id

func new_epoch() -> int:
	return epoch + 1

func own_player() -> AnimalPlayer:
	return controller.players[link.role] if link.role < controller.players.size() else null

func mate_player() -> AnimalPlayer:
	return controller.players[1 - link.role] if controller.players.size() > 1 else null

## The replica never changes the party itself, it asks the host.  True when the
## caller should stop because the request is on its way.
func ask(action: String, value: Variant = null) -> bool:
	if not is_replica():
		return false
	if not link.mate_here:
		link.open_lobby()
	elif known:
		link.send("do", [action, value])
	return true

## Nothing goes on while the partner is missing.
func must_wait() -> bool:
	if not is_online() or link.mate_here:
		return false
	link.open_lobby()
	return true

func _process(delta: float) -> void:
	if not is_hosting() or not known:
		return
	if not new_flames.is_empty():
		link.send("flames", [serial, new_flames])
		new_flames = []
	clock -= delta
	if controller.phase != sent_phase:
		sent_phase = controller.phase
		clock = 0.0
	if clock <= 0.0 and link.mate_here:
		clock = SNAPSHOT_INTERVAL if controller.phase == GameController.Phase.PLAYING else IDLE_INTERVAL
		link.send_fast("s", make_snapshot())

# --- What both people see and hear ---------------------------------------------

func mirror(target: String, method: StringName, args: Array) -> void:
	if target == "hud" and String(method) in SCREENS:
		screen = [String(method), args]
	if is_hosting() and known and not quiet:
		link.send("fx", [target, String(method), args])

## Status lines are written every frame; only changes travel.
func mirror_status(method: StringName, args: Array) -> void:
	if not is_hosting() or not known or last_status.get(method) == args:
		return
	last_status[method] = args
	link.send("fx", ["hud", String(method), args])

func redraw_screen() -> void:
	controller.hud_instance.callv(screen[0], screen[1])

func flame_shown(cell: Vector2i, distance: int, direction: Vector2i) -> void:
	if is_hosting() and known:
		new_flames.append([cell, distance, direction])

func _apply_fx(data: Variant) -> void:
	if not data is Array or (data as Array).size() != 3 or not data[2] is Array:
		return
	var target := str(data[0])
	var method := str(data[1])
	if not MIRRORED.has(target) or not method in MIRRORED[target]:
		return
	match target:
		"game": controller.callv(method, data[2])
		"audio": controller.audio.callv(method, data[2])
		"hud":
			if method in SCREENS:
				screen = [method, data[2]]
				if method != "hide_overlay" and controller.hud_instance.is_guide_open():
					return
			controller.hud_instance.callv(method, data[2])

func _apply_flames(data: Variant) -> void:
	if not data is Array or (data as Array).size() != 2 or int(data[0]) != serial or not known:
		return
	for entry: Array in data[1]:
		var cell: Vector2i = entry[0]
		controller.show_flame(cell, int(entry[1]), entry[2])
		if int(entry[1]) == 0 and controller.arena.bombs.has(cell):
			var bomb := controller.arena.bombs[cell] as PartyBomb
			controller.arena.remove_bomb(cell)
			if bomb != null:
				bomb.hide()
		if controller.arena.crates.has(cell):
			controller.arena.destroy_crate(cell)

# --- Rounds --------------------------------------------------------------------

func round_starting() -> void:
	quiet = true

func round_started() -> void:
	quiet = false
	if building:
		return
	serial += 1
	epoch += 1
	take_places()
	if is_hosting() and known:
		send_full()

## Decide who is moved from here and who only follows the other device.
func take_places() -> void:
	mate_rescuing = false
	last_report = []
	for player in controller.players:
		player.puppet = is_online() and player.player_id - 1 != link.role
		player.net_position = player.position
		player.hit_judge = hold_hit if is_hosting() and controller.game_mode != GameController.GameMode.VERSUS else Callable()
	for enemy in controller.enemies:
		enemy.puppet = is_replica()
		enemy.net_position = enemy.position
	if controller.boss_controller != null:
		controller.boss_controller.boss.puppet = is_replica()
	name_role()

func name_role() -> void:
	if not is_online():
		controller.hud_instance.set_duo_role("")
		return
	var style: int = controller.p1_style if link.role == 0 else controller.p2_style
	controller.hud_instance.set_duo_role("P%d %s" % [link.role + 1, controller.animal_names[style]])

func forget_transients() -> void:
	held_hits.clear()
	new_flames = []
	ghost_bomb = null
	ghost_left = 0.0

func has_round() -> bool:
	return controller.phase != GameController.Phase.MENU and controller.players.size() == 2

func export_state() -> Dictionary:
	var settings: Dictionary = {}
	for key in SETTING_VARS:
		settings[key] = controller.get(key)
	return {
		"serial": serial, "epoch": epoch, "next_id": next_net_id, "settings": settings,
		"mode": int(controller.game_mode), "phase": int(controller.phase), "screen": screen,
		"round": make_snapshot() if has_round() else null,
	}

func send_full() -> void:
	if not is_hosting() or not known:
		return
	last_status.clear()
	new_flames = []
	link.send("full", export_state())

func import_state(data: Dictionary) -> void:
	building = true
	for key in SETTING_VARS:
		controller.set(key, data["settings"][key])
	serial = int(data["serial"])
	epoch = int(data["epoch"])
	next_net_id = maxi(next_net_id, int(data["next_id"]))
	var snapshot: Variant = data["round"]
	if snapshot is Array:
		match int(data["mode"]):
			GameController.GameMode.BOSS: controller.start_boss_round()
			GameController.GameMode.VERSUS: controller.start_versus_match()
			_: controller.start_round()
		take_places()
		apply_state(snapshot, true)
		if controller.versus_controller != null and controller.versus_controller.round_number > 1:
			controller.hud_instance.dismiss_instruction()
	else:
		controller.clear_active_round()
		controller.phase = GameController.Phase.MENU
		controller.hud_instance.hide_boss_status()
		controller.hud_instance.hide_versus_status()
		name_role()
	building = false
	known = true
	screen = data["screen"]
	if str(screen[0]) in SCREENS and not (controller.hud_instance.is_guide_open() and str(screen[0]) != "hide_overlay"):
		redraw_screen()
	set_phase(int(data["phase"]))

func set_phase(new_phase: int) -> void:
	if new_phase == GameController.Phase.MENU and controller.phase != GameController.Phase.MENU:
		controller.clear_active_round()
	if is_replica() and new_phase == GameController.Phase.ROUND_OVER and controller.phase != new_phase and controller.game_mode != GameController.GameMode.VERSUS:
		# Each account keeps its own best score.
		GameSession.register_score(controller.score)
	controller.phase = new_phase as GameController.Phase
	controller.set_gameplay_processing(new_phase == GameController.Phase.PLAYING and controller.hit_stop_time_left <= 0.0)

# --- Snapshots -----------------------------------------------------------------

func pack(object: Object, names: Array[String]) -> Array:
	var values: Array = []
	for key in names:
		var value: Variant = object.get(key)
		values.append(snappedf(value, 0.001) if value is float else value)
	return values

func unpack(object: Object, names: Array[String], values: Array) -> void:
	for index in names.size():
		object.set(names[index], values[index])

func pack_place(actor: GridActor) -> Array:
	return [actor.position.round(), actor.cell, actor.target_cell, actor.face]

func make_snapshot() -> Array:
	if not has_round():
		return [serial, int(controller.phase)]
	var players: Array = []
	for player in controller.players:
		players.append([pack_place(player), pack(player, PLAYER_VARS), pack(player, PLAYER_ACTION_VARS), player.visual_state])
	var bombs: Array = []
	for node in controller.bombs_root.get_children():
		var bomb := node as PartyBomb
		if bomb != null and bomb.net_id > 0 and not bomb.exploded and not bomb.is_queued_for_deletion():
			bombs.append([bomb.net_id, bomb.cell, bomb.position.round(), snappedf(bomb.fuse, 0.01), bomb.initial_fuse, bomb.is_remote, bomb.blast_range, owner_number(bomb.placed_by), bomb.rolling_direction, bomb.is_rolling, bomb.is_moon_empowered])
	var pickups: Array = []
	for node in controller.pickups_root.get_children():
		var pickup := node as PartyPickup
		if pickup != null and not pickup.is_queued_for_deletion():
			pickups.append([pickup.net_id, pickup.cell, pickup.kind])
	var enemies: Array = []
	for enemy in controller.enemies:
		enemies.append([pack_place(enemy), enemy.alive, enemy.active_bombs])
	var arena := controller.arena
	var mucus: Array = []
	for cell: Vector2i in arena.mucus_cells:
		mucus.append([cell, snappedf(arena.mucus_cells[cell], 0.01)])
	var land := [pack_tiles(), mucus, arena.exit_revealed, arena.exit_active, arena.search_hint_active, snappedf(arena.flower_supply_progress, 0.01)]
	var versus: Variant = null
	if controller.versus_controller != null:
		var trapped := controller.versus_controller.trapped_player
		versus = [pack(controller.versus_controller, VERSUS_VARS), trapped.player_id if trapped != null and is_instance_valid(trapped) else 0]
	var boss: Variant = null
	if controller.boss_controller != null:
		var fight := controller.boss_controller
		var mushrooms: Array = []
		for mushroom in fight.bounce_mushrooms:
			mushrooms.append([mushroom.is_active, mushroom.is_spent, snappedf(mushroom.collapse_time_left, 0.01), snappedf(mushroom.bounce_time_left, 0.01)])
		var minions: Array = []
		for minion in fight.minions:
			minions.append([pack_place(minion), minion.alive])
		boss = [pack(fight, BOSS_ARENA_VARS), pack(fight.boss, BOSS_VARS), fight.boss.position.round(), mushrooms, minions]
	return [serial, int(controller.phase), players, bombs, pickups, enemies, land, pack(controller, RULE_VARS), versus, boss]

func owner_number(actor: GridActor) -> int:
	if actor == null or not is_instance_valid(actor):
		return NOBODY
	if actor is AnimalPlayer:
		return (actor as AnimalPlayer).player_id - 1
	return ENEMY_OWNER + controller.enemies.find(actor)

func owner_from(number: int) -> GridActor:
	if number >= ENEMY_OWNER and number - ENEMY_OWNER < controller.enemies.size():
		return controller.enemies[number - ENEMY_OWNER]
	if number >= 0 and number < controller.players.size():
		return controller.players[number]
	return null

func pack_tiles() -> String:
	var arena := controller.arena
	var tiles := ""
	for y in arena.size.y:
		for x in arena.size.x:
			var cell := Vector2i(x, y)
			tiles += "P" if arena.pressure_cells.has(cell) else "V" if arena.vine_cells.has(cell) else "C" if arena.crates.has(cell) else "."
	return tiles

func _apply_snapshot(data: Variant) -> void:
	if not known or not data is Array or (data as Array).size() < 2 or int(data[0]) != serial:
		return
	if (data as Array).size() == 10 and has_round():
		apply_state(data, false)
	set_phase(int(data[1]))

## exact: take it all as it is (joining, reloading). Otherwise this is a round
## already on show, and the snapshot is a little old.
func apply_state(data: Array, exact: bool) -> void:
	var age := 0.0 if exact else link.lag_seconds()
	unpack(controller, RULE_VARS, data[7])
	apply_land(data[6], exact)
	for index in controller.players.size():
		apply_player(controller.players[index], data[2][index], exact, age)
	for index in mini(controller.enemies.size(), (data[5] as Array).size()):
		var enemy := controller.enemies[index]
		apply_place(enemy, data[5][index][0], exact, age)
		enemy.alive = bool(data[5][index][1])
		enemy.active_bombs = int(data[5][index][2])
		enemy.queue_redraw()
	apply_bombs(data[3], exact)
	apply_pickups(data[4])
	if data[8] is Array and controller.versus_controller != null:
		unpack(controller.versus_controller, VERSUS_VARS, data[8][0])
		var trapped := int(data[8][1])
		controller.versus_controller.trapped_player = controller.players[trapped - 1] if trapped > 0 else null
	if data[9] is Array and controller.boss_controller != null:
		apply_boss(data[9], exact, age)

func apply_place(actor: GridActor, place: Array, exact: bool, age: float) -> void:
	actor.take_report(place[0], place[1], place[2], place[3], age)
	if exact:
		actor.position = place[0]
		actor.net_position = place[0]

func apply_player(player: AnimalPlayer, packed: Array, exact: bool, age: float) -> void:
	var is_own := player.player_id - 1 == link.role
	var had_control := player.is_active() and not player.versus_result_locked
	unpack(player, PLAYER_VARS, packed[1])
	var has_control := player.is_active() and not player.versus_result_locked
	if not is_own or exact or own_action_left <= 0.0:
		unpack(player, PLAYER_ACTION_VARS, packed[2])
	if not is_own or exact:
		apply_place(player, packed[0], exact, age)
	elif not (had_control and has_control):
		# Out of our hands: stand where the host saw it happen.
		apply_place(player, packed[0], true, 0.0)
	var shown := str(packed[3])
	if player.visual_state != shown and (not is_own or exact or own_action_left <= 0.0 or not (had_control and has_control)):
		player.set_visual_state(shown)
	player.character_sprite.visible = player.alive
	player.queue_redraw()

func apply_land(packed: Array, exact: bool) -> void:
	var arena := controller.arena
	var tiles := str(packed[0])
	for y in arena.size.y:
		for x in arena.size.x:
			var cell := Vector2i(x, y)
			var tile := tiles[y * arena.size.x + x]
			if tile == "P" and not arena.pressure_cells.has(cell):
				arena.pressure_cells[cell] = true
				arena.crates.erase(cell)
				arena.vine_cells.erase(cell)
			elif tile == "." and arena.crates.has(cell):
				if exact:
					arena.crates.erase(cell)
					arena.vine_cells.erase(cell)
				else:
					arena.destroy_crate(cell)
	arena.mucus_cells.clear()
	for entry: Array in packed[1]:
		arena.mucus_cells[entry[0]] = float(entry[1])
	arena.exit_revealed = bool(packed[2])
	arena.exit_active = bool(packed[3])
	arena.search_hint_active = bool(packed[4])
	arena.set_flower_supply_progress(float(packed[5]))

func apply_bombs(list: Array, exact: bool) -> void:
	var arena := controller.arena
	var existing: Dictionary = {}
	for node in controller.bombs_root.get_children():
		var bomb := node as PartyBomb
		if bomb != null and bomb.net_id > 0 and not bomb.is_queued_for_deletion():
			existing[bomb.net_id] = bomb
	arena.bombs.clear()
	for packed: Array in list:
		var id := int(packed[0])
		var owner := owner_from(int(packed[7]))
		var bomb: PartyBomb = existing.get(id)
		if bomb == null:
			bomb = PartyBomb.new()
			bomb.net_id = id
			controller.bombs_root.add_child(bomb)
			bomb.placed_by = owner
			bomb.arena = arena
			bomb.z_index = 1
			bomb.position = packed[2]
			bomb.net_position = packed[2]
			bomb.puppet = is_replica()
			if not bomb.puppet:
				controller.run_bomb(bomb)
			var own := own_player()
			if own != null and own.cell == packed[1]:
				own.can_leave_bomb_cell = own.cell
			if ghost_bomb != null and owner == own:
				drop_ghost()
		existing.erase(id)
		bomb.cell = packed[1]
		bomb.net_position = packed[2]
		bomb.is_remote = bool(packed[5])
		bomb.fuse = float(packed[3]) - (0.0 if exact else link.lag_seconds())
		bomb.initial_fuse = float(packed[4])
		bomb.blast_range = int(packed[6])
		bomb.rolling_direction = packed[8]
		bomb.is_rolling = bool(packed[9])
		bomb.is_moon_empowered = bool(packed[10])
		if bomb.is_rolling:
			bomb.rolling_target = arena.cell_to_world(bomb.cell + bomb.rolling_direction)
		arena.bombs[bomb.cell] = bomb
	for gone: PartyBomb in existing.values():
		gone.queue_free()
	if ghost_bomb != null:
		arena.bombs[ghost_bomb.cell] = ghost_bomb

func apply_pickups(list: Array) -> void:
	var existing: Dictionary = {}
	for node in controller.pickups_root.get_children():
		var pickup := node as PartyPickup
		if pickup != null and not pickup.is_queued_for_deletion():
			existing[pickup.net_id] = pickup
	for packed: Array in list:
		if not existing.erase(int(packed[0])):
			controller.spawn_pickup(packed[1], str(packed[2]))
			(controller.pickups_root.get_child(-1) as PartyPickup).net_id = int(packed[0])
	for gone: PartyPickup in existing.values():
		gone.queue_free()

func apply_boss(data: Array, exact: bool, age: float) -> void:
	var fight := controller.boss_controller
	var boss := fight.boss
	var was_jumping := boss.attack_phase == MushroomKingBoss.AttackPhase.JUMP_WARNING
	var jump_index := boss.combo_jump_index
	unpack(fight, BOSS_ARENA_VARS, data[0])
	unpack(boss, BOSS_VARS, data[1])
	boss.position = data[2]
	boss.locked_player = controller.players[boss.locked_player_id - 1] if boss.locked_player_id > 0 else null
	if was_jumping and boss.attack_phase != MushroomKingBoss.AttackPhase.JUMP_WARNING and not exact:
		boss.landing_effect.trigger(jump_index == 3)
	for index in fight.bounce_mushrooms.size():
		var mushroom := fight.bounce_mushrooms[index]
		var packed: Array = data[3][index]
		mushroom.is_active = bool(packed[0])
		mushroom.is_spent = bool(packed[1])
		mushroom.collapse_time_left = float(packed[2])
		mushroom.bounce_time_left = float(packed[3])
		mushroom.refresh_sign()
	for index in (data[4] as Array).size():
		var packed: Array = data[4][index]
		if index >= fight.minions.size():
			var minion := fight.add_minion(packed[0][1])
			minion.puppet = is_replica()
			apply_place(minion, packed[0], true, 0.0)
		apply_place(fight.minions[index], packed[0], exact, age)
		fight.minions[index].alive = bool(packed[1])

# --- The replica's own player ----------------------------------------------------

func replica_process(delta: float) -> void:
	own_action_left = maxf(0.0, own_action_left - delta)
	kick_cooldown = maxf(0.0, kick_cooldown - delta)
	if ghost_bomb != null:
		ghost_left -= delta
		if ghost_left <= 0.0:
			drop_ghost()
	if not known or controller.phase != GameController.Phase.PLAYING or not link.mate_here:
		return
	var own := own_player()
	if own == null:
		return
	clock -= delta
	var rescuing := InputAdapter.rescue_pressed(own.player_id)
	var changes := [own.target_cell, own.face, rescuing]
	if clock <= 0.0 or changes != last_report:
		clock = REPORT_INTERVAL
		last_report = changes
		link.send_fast("s", [serial, epoch, own.position.round(), own.cell, own.target_cell, own.face, rescuing])

## Put the bomb down on this screen at once; the host's own takes its place.
func ask_bomb(own: AnimalPlayer) -> void:
	if own == null or not link.mate_here or ghost_bomb != null:
		return
	link.send("do", ["bomb", [serial, epoch, own.cell]])
	own_action_left = OWN_ACTION_TIME
	own.show_bomb_action()
	controller.audio.play_place_bomb()
	ghost_bomb = PartyBomb.new()
	ghost_bomb.puppet = true
	controller.bombs_root.add_child(ghost_bomb)
	var fuse: float = BattleBalance.bomb_fuse_seconds(controller.versus_ruleset) if controller.game_mode == GameController.GameMode.VERSUS else BattleBalance.CLASSIC_BOMB_FUSE_SECONDS
	ghost_bomb.setup(own, own.cell, controller.arena.cell_to_world(own.cell), own.remote_enabled, fuse)
	ghost_bomb.net_position = ghost_bomb.position
	ghost_left = 0.4 + link.lag_seconds() * 2.0
	controller.arena.add_bomb(own.cell, ghost_bomb)
	own.can_leave_bomb_cell = own.cell

func drop_ghost() -> void:
	if ghost_bomb != null and is_instance_valid(ghost_bomb):
		if controller.arena.bombs.get(ghost_bomb.cell) == ghost_bomb:
			controller.arena.remove_bomb(ghost_bomb.cell)
		ghost_bomb.queue_free()
	ghost_bomb = null

func ask_kick(cell: Vector2i, direction: Vector2i) -> void:
	if kick_cooldown <= 0.0:
		kick_cooldown = 0.15
		ask("kick", [serial, cell, direction])

func skill_used(player: AnimalPlayer) -> void:
	if is_replica() and not player.puppet:
		own_action_left = OWN_ACTION_TIME
		ask("skill")

# --- The host and its partner's player -------------------------------------------

func _take_report(data: Variant) -> void:
	if not known or not data is Array or (data as Array).size() != 7 or int(data[0]) != serial or int(data[1]) != epoch:
		return
	var mate := mate_player()
	if mate == null or controller.phase == GameController.Phase.MENU:
		return
	mate_rescuing = bool(data[6])
	if mate.is_active() and not mate.versus_result_locked:
		mate.take_report(data[2], data[3], data[4], data[5], link.lag_seconds())

func rescue_held(player: AnimalPlayer) -> bool:
	return mate_rescuing if player.puppet else InputAdapter.rescue_pressed(player.player_id)

## The host put a player somewhere itself.
func player_moved(player: AnimalPlayer) -> void:
	player.net_position = player.position
	if is_hosting() and player.puppet:
		epoch += 1
		link.send("place", [serial, epoch, player.cell])

## The partner sees everything a moment late, and we hear a moment late where
## they stand.  So a hit waits that long, and is dropped if they had in fact
## stepped away.  In versus our own hits wait as well, or a double knock-out
## would always go to the partner.
func hold_hit(player: AnimalPlayer) -> bool:
	if releasing or not is_hosting():
		return false
	if controller.game_mode != GameController.GameMode.VERSUS and not player.puppet:
		return false
	var wait := minf(link.lag_seconds() * 2.0, MAX_HOLD)
	if wait < 0.012:
		return false
	for held in held_hits:
		if held["player"] == player and held["cell"] == player.cell:
			return true
	held_hits.append({"player": player, "cell": player.cell, "left": wait})
	return true

func judge_hits(delta: float) -> void:
	if held_hits.is_empty():
		return
	var due: Array[AnimalPlayer] = []
	var waiting: Array[Dictionary] = []
	for held in held_hits:
		held["left"] = float(held["left"]) - delta
		var player: AnimalPlayer = held["player"]
		if float(held["left"]) > 0.0:
			waiting.append(held)
		elif not player.puppet or player.cell == held["cell"]:
			due.append(player)
	held_hits = waiting
	releasing = true
	for player in due:
		if controller.versus_controller != null:
			controller.versus_controller.queue_flame_hit(player)
		else:
			player.take_hit()
	if controller.versus_controller != null:
		controller.versus_controller.resolve_queued_flame_hits()
	releasing = false

func _do(action: String, value: Variant) -> void:
	if action == "press":
		if value is Array and (value as Array).size() == 2 and str(value[0]) in PRESSES and int(value[1]) == controller.phase:
			controller.hud_instance.guide_open = false
			controller.call(str(value[0]))
		return
	var mate := mate_player()
	if mate == null or controller.phase != GameController.Phase.PLAYING:
		return
	match action:
		"bomb":
			if value is Array and int(value[0]) == serial and int(value[1]) == epoch:
				controller.place_bomb(mate, value[2])
		"kick":
			if value is Array and int(value[0]) == serial and mate.can_kick:
				var bomb := controller.arena.bombs.get(value[1]) as PartyBomb
				if bomb != null and not bomb.is_rolling:
					controller.kick_bomb(mate, bomb, value[2])
		"remote":
			if mate.remote_enabled:
				controller.detonate_remote_bombs(mate)
		"skill":
			if mate.versus_skill_enabled and mate.is_active() and mate.skill_cooldown_left <= 0.5:
				mate.activate_versus_skill()
		"bounced":
			controller.bounce_toast(mate)

# --- Coming and going --------------------------------------------------------------

func _on_started(_role: int, fresh: bool, is_host: bool) -> void:
	known = false
	InputAdapter.one_player = true
	if is_host and fresh:
		controller.clear_active_round()
		controller.show_main_menu()
		known = true
		name_role()
		send_full()
	if fresh:
		controller.toast_time = 0.0
		controller.hud_instance.show_toast("本机是 P%d，另一个人是 P%d" % [link.role + 1, 2 - link.role])
		controller.toast_time = 4.0

func _on_mate_joined(fresh: bool) -> void:
	if link.is_host:
		send_full()
	elif fresh:
		# The host reloaded: hand the party back.
		link.send("back", export_state() if known else null)

func _on_mate_away() -> void:
	mate_rescuing = false
	if controller.phase != GameController.Phase.PLAYING:
		return
	if link.is_host:
		controller.pause_game()
	else:
		controller.phase = GameController.Phase.PAUSED
		controller.set_gameplay_processing(false)

## Nobody can play behind the room panel.
func _on_lobby_toggled(shown: bool) -> void:
	if shown and is_online() and link.mate_here and controller.phase == GameController.Phase.PLAYING:
		controller.press(&"toggle_pause")

func _on_left() -> void:
	known = false
	InputAdapter.one_player = false
	controller.clear_active_round()
	name_role()
	controller.show_main_menu()

func _on_received(kind: String, data: Variant) -> void:
	if link.is_host:
		match kind:
			"s": _take_report(data)
			"do":
				if known and data is Array and (data as Array).size() == 2:
					_do(str(data[0]), data[1])
			"back":
				if not known:
					_take_back(data)
		return
	match kind:
		"s": _apply_snapshot(data)
		"fx": _apply_fx(data)
		"flames": _apply_flames(data)
		"full":
			if data is Dictionary:
				import_state(data)
		"place":
			var own := own_player()
			if known and data is Array and int(data[0]) == serial and own != null:
				epoch = int(data[1])
				var cell: Vector2i = data[2]
				own.cell = cell
				own.target_cell = cell
				own.position = controller.arena.cell_to_world(cell)

func _take_back(data: Variant) -> void:
	if not data is Dictionary:
		known = true
		controller.show_main_menu()
		send_full()
		return
	import_state(data)
	serial += 1
	epoch += 1
	if controller.phase == GameController.Phase.PLAYING or controller.phase == GameController.Phase.PAUSED:
		quiet = true
		controller.pause_game()
		quiet = false
	send_full()
