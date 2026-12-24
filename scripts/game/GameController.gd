class_name GameController
extends Node2D
## Composition root: round flow, scene composition, scoring, and screen effects.
## Arena/actors/items remain independent and can be reused by future modes.

const PlayerScript = preload("res://scripts/game/Player.gd")
const EnemyScript = preload("res://scripts/game/Enemy.gd")
const BombScript = preload("res://scripts/game/Bomb.gd")
const FlameScript = preload("res://scripts/game/Flame.gd")
const PickupScript = preload("res://scripts/game/Pickup.gd")
const HudScript = preload("res://scripts/ui/GameHud.gd")
const BossArenaControllerScript = preload("res://scripts/game/boss/BossArenaController.gd")
const VersusMatchControllerScript = preload("res://scripts/game/versus/VersusMatchController.gd")
const VersusBotScript = preload("res://scripts/game/versus/VersusBot.gd")

enum Phase { MENU, PLAYING, PAUSED, ROUND_OVER }
enum GameMode { CAMPAIGN, BOSS, VERSUS }

const MAX_RESCUE_TOKENS := 3
const RESCUE_DURATION := 1.0
const ROUND_TIME_LIMIT := 180.0
const VERSUS_TIME_OPTIONS: Array[int] = [-1, 60, 75, 90]
const VERSUS_ITEM_LABELS: Array[String] = ["少", "标准", "多"]
const VERSUS_ITEM_MULTIPLIERS: Array[float] = [0.65, 1.0, 1.35]

@onready var arena: Arena = $Arena
@onready var actors_root: Node2D = $Actors
@onready var bombs_root: Node2D = $Bombs
@onready var effects_root: Node2D = $Effects
@onready var pickups_root: Node2D = $Pickups
@onready var camera: Camera2D = $Camera2D
@onready var audio: AudioDirector = $AudioDirector
@onready var hud_layer: CanvasLayer = $HUD

var hud_instance: GameHud
## Two devices, one game. Does nothing while only one device plays.
var sync: BombSync
var players: Array[AnimalPlayer] = []
var enemies: Array[ForestEnemy] = []
var phase := Phase.MENU
var current_level := 0
var p1_style := 0
var p2_style := 1
var score := 0
var shake_strength := 0.0
var toast_time := 0.0
var base_camera_position := Vector2(960, 540)
var exit_hint_shown := false
var rescue_tokens := MAX_RESCUE_TOKENS
var round_time_left := ROUND_TIME_LIMIT
var boss_controller: BossArenaController
var versus_controller: VersusMatchController
var game_mode: GameMode = GameMode.CAMPAIGN
var versus_explosion_depth: int = 0
var versus_ruleset: int = VersusCatalog.Ruleset.CLASSIC
var versus_map_index: int = 0
var versus_lives_per_player: int = 1
var versus_rounds_to_win: int = 2
var versus_time_option_index: int = 0
var versus_item_amount_index: int = 1
var versus_vs_bot: bool = false
var flower_supply_time_left: float = 0.0
var flower_supply_cycle_duration: float = 0.0
var hit_stop_time_left: float = 0.0
var animal_names: Array[String] = ["一二", "布布"]
var animal_kinds: Array[String] = ["yier", "bubu"]
var animal_colors: Array[Color] = [Color("f8f4e7"), Color("b97a52")]

func _ready() -> void:
	arena.actor_blocks_cell = actor_blocks_cell
	hud_instance = HudScript.new()
	hud_layer.add_child(hud_instance)
	hud_instance.primary_requested.connect(press.bind(&"_on_primary_requested"))
	hud_instance.level_next_requested.connect(press.bind(&"_on_level_next_requested"))
	hud_instance.p1_style_next_requested.connect(press.bind(&"_on_p1_style_next_requested"))
	hud_instance.p2_style_next_requested.connect(press.bind(&"_on_p2_style_next_requested"))
	hud_instance.boss_requested.connect(press.bind(&"_on_boss_requested"))
	hud_instance.versus_requested.connect(press.bind(&"_on_versus_requested"))
	hud_instance.guide_requested.connect(_on_guide_requested)
	hud_instance.menu_requested.connect(press.bind(&"_on_menu_requested"))
	hud_instance.versus_rule_requested.connect(press.bind(&"_on_versus_rule_requested"))
	hud_instance.versus_map_requested.connect(press.bind(&"_on_versus_map_requested"))
	hud_instance.versus_config_requested.connect(press.bind(&"_on_versus_config_requested"))
	hud_instance.versus_lives_next_requested.connect(press.bind(&"_on_versus_lives_next_requested"))
	hud_instance.versus_rounds_next_requested.connect(press.bind(&"_on_versus_rounds_next_requested"))
	hud_instance.versus_time_next_requested.connect(press.bind(&"_on_versus_time_next_requested"))
	hud_instance.versus_items_next_requested.connect(press.bind(&"_on_versus_items_next_requested"))
	hud_instance.versus_config_done_requested.connect(press.bind(&"_on_versus_config_done_requested"))
	hud_instance.versus_config_reset_requested.connect(press.bind(&"_on_versus_config_reset_requested"))
	hud_instance.versus_opponent_next_requested.connect(press.bind(&"_on_versus_opponent_next_requested"))
	hud_instance.fullscreen_requested.connect(toggle_fullscreen)
	hud_instance.duo_requested.connect(func() -> void: sync.link.open_lobby())
	GameSession.account_stats_changed.connect(_on_account_stats_changed)
	if sync == null:
		sync = BombSync.new()
	sync.name = "BombSync"
	sync.controller = self
	add_child(sync)
	hud_instance.duo_available = sync.link.is_available()
	show_main_menu()

## Everything both people should see or hear goes through these three, so the
## other device gets it too.
func ui(method: StringName, args: Array = []) -> void:
	sync.mirror("hud", method, args)
	hud_instance.callv(method, args)

func sound(method: StringName, args: Array = []) -> void:
	sync.mirror("audio", method, args)
	audio.callv(method, args)

func status(method: StringName, args: Array) -> void:
	sync.mirror_status(method, args)
	hud_instance.callv(method, args)

## A menu button. On the partner's device the host does it.
func press(handler: StringName) -> void:
	if handler == &"_on_primary_requested" and hud_instance.is_guide_open() and sync.is_online():
		sync.redraw_screen()
		return
	if sync.ask("press", [handler, phase]) or sync.must_wait():
		return
	call(handler)

func _process(delta: float) -> void:
	update_screen_shake(delta)
	if hit_stop_time_left > 0.0:
		hit_stop_time_left = maxf(0.0, hit_stop_time_left - delta)
		if hit_stop_time_left <= 0.0 and phase == Phase.PLAYING:
			set_gameplay_processing(true)
		return
	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0:
			hud_instance.show_toast("")
	if sync.is_replica():
		sync.replica_process(delta)
		if phase == Phase.PLAYING:
			process_versus_bounce_mushrooms()
		return
	if phase != Phase.PLAYING:
		return
	sync.judge_hits(delta)
	if phase != Phase.PLAYING:
		return
	if versus_controller != null:
		versus_controller.tick(delta)
		if phase != Phase.PLAYING:
			return
		check_active_flame_hazards()
		# Versus has no enemies, but it still uses the shared crate-drop pickups.
		process_versus_flower_supply(delta)
		check_pickups()
		process_versus_bounce_mushrooms()
		process_versus_moonlight_pads()
		status(&"update_versus_status", [animal_names[p1_style], animal_names[p2_style], versus_controller.p1_wins, versus_controller.p2_wins, versus_controller.round_number, ceili(versus_controller.time_left), VersusCatalog.map_name(versus_map_index), versus_status_text(), players[0].versus_stats_text() if players.size() > 0 else "", players[1].versus_stats_text() if players.size() > 1 else "", versus_controller.p1_lives, versus_controller.p2_lives, VersusCatalog.is_party_ruleset(versus_ruleset), versus_rounds_to_win])
		return
	round_time_left = maxf(0.0, round_time_left - delta)
	if round_time_left <= 0.0:
		show_toast("时间到了，森林小队需要重新集结！")
		finish_round(false)
		return
	check_active_flame_hazards()
	for enemy in enemies:
		enemy.set_targets(players)
	process_rescues(delta)
	check_enemy_contacts()
	check_pickups()
	if boss_controller != null:
		boss_controller.tick(delta)
		if phase != Phase.PLAYING:
			return
		var boss_p1_status := player_status(players[0]) if players.size() > 0 else "未加入"
		var boss_p2_status := player_status(players[1]) if players.size() > 1 else "未加入"
		status(&"update_status", [animal_names[p1_style], boss_p1_status, animal_names[p2_style], boss_p2_status, 1, score, BossCatalog.MUSHROOM_KING_NAME, boss_controller.objective_text(), rescue_tokens, ceili(round_time_left)])
		status(&"update_boss_status", [BossCatalog.MUSHROOM_KING_NAME, boss_controller.boss.health, boss_controller.boss_hud_phase_text(), boss_controller.locked_player_name(), boss_controller.mushroom_ready(), boss_controller.boss.core_window_left, boss_controller.forest_spirit_rescues])
		return
	var living_enemies: int = enemies.filter(func(enemy: ForestEnemy) -> bool: return enemy.alive).size()
	var p1_active: bool = players.size() > 0 and players[0].is_active()
	var p2_active: bool = players.size() > 1 and players[1].is_active()
	var p1_status := player_status(players[0]) if players.size() > 0 else "未加入"
	var p2_status := player_status(players[1]) if players.size() > 1 else "未加入"
	status(&"update_status", [animal_names[p1_style], p1_status, animal_names[p2_style], p2_status, living_enemies, score, LevelCatalog.level_name(current_level), objective_text(living_enemies), rescue_tokens, ceili(round_time_left)])
	if not p1_active and not p2_active:
		finish_round(false)
	elif living_enemies == 0:
		update_exit_objective()

func set_gameplay_processing(is_enabled: bool) -> void:
	var next_mode := Node.PROCESS_MODE_INHERIT if is_enabled else Node.PROCESS_MODE_DISABLED
	for gameplay_node: Node in [arena, actors_root, bombs_root, effects_root, pickups_root]:
		gameplay_node.process_mode = next_mode

func process_rescues(delta: float) -> void:
	for target in players:
		if not target.downed:
			continue
		var is_being_rescued := false
		if rescue_tokens > 0:
			for rescuer in players:
				if rescuer == target or not rescuer.is_active():
					continue
				var cell_distance: int = absi(rescuer.cell.x - target.cell.x) + absi(rescuer.cell.y - target.cell.y)
				if cell_distance <= 1 and sync.rescue_held(rescuer):
					is_being_rescued = true
					target.set_rescue_progress(target.rescue_progress + delta / RESCUE_DURATION)
					if target.rescue_progress >= 1.0:
						rescue_tokens -= 1
						target.revive()
						sound(&"play_pickup")
						show_toast("救援成功！剩余救援叶 %d" % rescue_tokens)
					break
		if target.downed and not is_being_rescued:
			target.set_rescue_progress(maxf(0.0, target.rescue_progress - delta * 1.5))
		if target.downed:
			target.tick_downed(delta)

func player_status(player: AnimalPlayer) -> String:
	if not player.alive:
		return "淘汰"
	if player.downed:
		return "待救 %ds" % ceili(player.downed_time_left)
	return "在线"

func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_F11:
		toggle_fullscreen()
	elif key_event.keycode == KEY_ESCAPE:
		press(&"toggle_pause")

func toggle_pause() -> void:
	if phase == Phase.PLAYING:
		pause_game()
	elif phase == Phase.PAUSED:
		phase = Phase.PLAYING
		set_gameplay_processing(hit_stop_time_left <= 0.0)
		ui(&"hide_overlay")

func pause_game() -> void:
	phase = Phase.PAUSED
	set_gameplay_processing(false)
	ui(&"show_pause")

func show_main_menu() -> void:
	phase = Phase.MENU
	game_mode = GameMode.CAMPAIGN
	set_gameplay_processing(false)
	ui(&"hide_boss_status")
	ui(&"hide_versus_status")
	ui(&"show_main_menu", [LevelCatalog.level_name(current_level), animal_names[p1_style], animal_names[p2_style], VersusCatalog.ruleset_name(versus_ruleset), VersusCatalog.map_name(versus_map_index), versus_lives_per_player, versus_rounds_to_win, versus_round_time_label(), versus_vs_bot and not sync.is_online()])

func _on_primary_requested() -> void:
	if hud_instance.is_guide_open():
		show_main_menu()
		return
	match phase:
		Phase.MENU:
			start_round()
		Phase.PAUSED:
			phase = Phase.PLAYING
			set_gameplay_processing(hit_stop_time_left <= 0.0)
			ui(&"hide_overlay")
		Phase.ROUND_OVER:
			if game_mode == GameMode.VERSUS:
				start_versus_match()
			else:
				clear_active_round()
				show_main_menu()

func _on_level_next_requested() -> void:
	current_level = (current_level + 1) % LevelCatalog.LEVEL_COUNT
	show_main_menu()

func _on_p1_style_next_requested() -> void:
	p1_style = (p1_style + 1) % animal_names.size()
	show_main_menu()

func _on_p2_style_next_requested() -> void:
	p2_style = (p2_style + 1) % animal_names.size()
	show_main_menu()

func _on_boss_requested() -> void:
	start_boss_round()

func _on_versus_requested() -> void:
	start_versus_match()

func _on_guide_requested() -> void:
	hud_instance.show_guide()

func _on_menu_requested() -> void:
	clear_active_round()
	phase = Phase.MENU
	show_main_menu()

func _on_versus_rule_requested() -> void:
	versus_ruleset = (versus_ruleset + 1) % 3
	show_main_menu()

func _on_versus_map_requested() -> void:
	versus_map_index = (versus_map_index + 1) % VersusCatalog.MAP_COUNT
	show_main_menu()

func _on_versus_config_requested() -> void:
	refresh_versus_config_menu()

func _on_versus_lives_next_requested() -> void:
	versus_lives_per_player = versus_lives_per_player % 3 + 1
	refresh_versus_config_menu()

func _on_versus_rounds_next_requested() -> void:
	versus_rounds_to_win = versus_rounds_to_win % 3 + 1
	refresh_versus_config_menu()

func _on_versus_time_next_requested() -> void:
	versus_time_option_index = (versus_time_option_index + 1) % VERSUS_TIME_OPTIONS.size()
	refresh_versus_config_menu()

func _on_versus_items_next_requested() -> void:
	versus_item_amount_index = (versus_item_amount_index + 1) % VERSUS_ITEM_LABELS.size()
	refresh_versus_config_menu()

func _on_versus_config_done_requested() -> void:
	show_main_menu()

func _on_versus_config_reset_requested() -> void:
	versus_lives_per_player = 1
	versus_rounds_to_win = 2
	versus_time_option_index = 0
	versus_item_amount_index = 1
	versus_vs_bot = false
	refresh_versus_config_menu()

func _on_versus_opponent_next_requested() -> void:
	if sync.is_online():
		show_toast("双设备一起玩时，对手就是另一个人")
		return
	versus_vs_bot = not versus_vs_bot
	refresh_versus_config_menu()

func refresh_versus_config_menu() -> void:
	ui(&"show_versus_config", [VersusCatalog.is_party_ruleset(versus_ruleset), versus_lives_per_player, versus_rounds_to_win, versus_round_time_label(), VERSUS_ITEM_LABELS[versus_item_amount_index], versus_vs_bot and not sync.is_online()])

func versus_round_time_seconds() -> float:
	var configured_seconds: int = VERSUS_TIME_OPTIONS[versus_time_option_index]
	return VersusCatalog.round_time_limit(versus_ruleset) if configured_seconds < 0 else float(configured_seconds)

func versus_round_time_label() -> String:
	var configured_seconds: int = VERSUS_TIME_OPTIONS[versus_time_option_index]
	if configured_seconds < 0:
		return "规则默认（%d 秒）" % int(VersusCatalog.round_time_limit(versus_ruleset))
	return "%d 秒" % configured_seconds

func start_round() -> void:
	sync.round_starting()
	clear_active_round()
	game_mode = GameMode.CAMPAIGN
	ui(&"hide_boss_status")
	ui(&"hide_versus_status")
	score = 0
	exit_hint_shown = false
	rescue_tokens = MAX_RESCUE_TOKENS
	round_time_left = ROUND_TIME_LIMIT
	arena.set_theme(LevelCatalog.theme_id(current_level))
	arena.load_layout(LevelCatalog.level_layout(current_level))
	arena.set_exit(LevelCatalog.exit_cell(current_level))
	var player_spawns: Array[Vector2i] = LevelCatalog.player_spawns()
	var enemy_cells: Array[Vector2i] = LevelCatalog.enemy_cells(current_level)
	var enemy_kinds: PackedStringArray = LevelCatalog.enemy_kinds(current_level)
	spawn_player(1, player_spawns[0], p1_style)
	spawn_player(2, player_spawns[1], p2_style)
	for index in enemy_cells.size():
		spawn_enemy(enemy_cells[index], enemy_kinds[index])
	set_gameplay_processing(true)
	phase = Phase.PLAYING
	ui(&"hide_overlay")
	show_toast("第 %d 关 · %s" % [current_level + 1, LevelCatalog.level_name(current_level)])
	ui(&"show_level_instruction", ["第 %d 关 · %s" % [current_level + 1, LevelCatalog.instruction_title(current_level)], LevelCatalog.instruction_body(current_level)])
	sync.round_started()

func start_boss_round() -> void:
	sync.round_starting()
	clear_active_round()
	game_mode = GameMode.BOSS
	ui(&"hide_versus_status")
	score = 0
	exit_hint_shown = false
	rescue_tokens = MAX_RESCUE_TOKENS
	round_time_left = ROUND_TIME_LIMIT
	arena.set_theme(BossCatalog.THEME_ID)
	arena.load_layout(BossCatalog.mushroom_king_layout())
	arena.set_exit(Vector2i(-1, -1))
	var player_spawns: Array[Vector2i] = BossCatalog.player_spawns()
	spawn_player(1, player_spawns[0], p1_style)
	spawn_player(2, player_spawns[1], p2_style)
	boss_controller = BossArenaControllerScript.new()
	add_child(boss_controller)
	boss_controller.setup(arena, actors_root, players)
	boss_controller.boss_defeated.connect(_on_boss_defeated)
	boss_controller.battle_failed.connect(_on_boss_battle_failed)
	boss_controller.toast_requested.connect(show_toast)
	boss_controller.pickup_requested.connect(spawn_pickup)
	boss_controller.camera_shake_requested.connect(request_camera_shake)
	boss_controller.player_moved.connect(sync.player_moved)
	set_gameplay_processing(true)
	phase = Phase.PLAYING
	ui(&"hide_overlay")
	ui(&"show_boss_status")
	ui(&"show_level_instruction", ["Boss 合作教学", "团团锁定一人后会连跳三次：被锁定的人最后跑到发光弹弹菇旁，让它砸晕自己；两人再用炸弹火焰攻击粉红核心。"])
	sync.round_started()

func start_versus_match() -> void:
	clear_active_round()
	toast_time = 0.0
	hud_instance.show_toast("")
	game_mode = GameMode.VERSUS
	score = 0
	rescue_tokens = 0
	exit_hint_shown = false
	versus_controller = VersusMatchControllerScript.new()
	add_child(versus_controller)
	versus_controller.round_resolved.connect(_on_versus_round_resolved)
	versus_controller.next_round_requested.connect(_on_versus_next_round_requested)
	versus_controller.match_finished.connect(_on_versus_match_finished)
	versus_controller.pressure_ring_requested.connect(_on_versus_pressure_ring_requested)
	versus_controller.player_bubbled.connect(_on_versus_player_bubbled)
	versus_controller.player_guarded_hit.connect(_on_versus_player_guarded_hit)
	versus_controller.sudden_death_started.connect(_on_versus_sudden_death_started)
	versus_controller.party_lives_changed.connect(_on_versus_party_lives_changed)
	versus_controller.configure(versus_ruleset, versus_map_index, versus_lives_per_player, versus_rounds_to_win, versus_round_time_seconds())
	versus_controller.begin_match()
	start_versus_round()

func start_versus_round() -> void:
	if versus_controller == null:
		return
	sync.round_starting()
	clear_active_round(true)
	game_mode = GameMode.VERSUS
	arena.set_theme(VersusCatalog.theme_id(versus_map_index))
	arena.load_layout(VersusCatalog.map_layout(versus_map_index, versus_ruleset))
	arena.set_party_bounce_cells(VersusCatalog.bounce_cells(versus_map_index))
	arena.set_moonlight_cells(VersusCatalog.moonlight_cells(versus_map_index))
	arena.set_flower_supply_cells(VersusCatalog.flower_supply_cells(versus_map_index))
	flower_supply_time_left = BattleBalance.FLOWER_SUPPLY_FIRST_DELAY_SECONDS
	flower_supply_cycle_duration = BattleBalance.FLOWER_SUPPLY_FIRST_DELAY_SECONDS
	arena.set_exit(Vector2i(-1, -1))
	var player_spawns: Array[Vector2i] = VersusCatalog.player_spawns()
	spawn_player(1, player_spawns[0], p1_style)
	spawn_player(2, player_spawns[1], p2_style)
	for player in players:
		player.versus_skill_enabled = VersusCatalog.uses_skills(versus_ruleset)
	if versus_vs_bot and not sync.is_online() and players.size() > 1:
		var bot: VersusBot = VersusBotScript.new()
		bot.setup(self, players[1])
		players[1].bot = bot
		players[1].display_name = "%s（电脑）" % animal_names[p2_style]
	versus_controller.begin_round(players)
	set_gameplay_processing(true)
	phase = Phase.PLAYING
	ui(&"hide_overlay")
	ui(&"show_versus_status")
	ui(&"hide_versus_round_result")
	if versus_controller.round_number == 1:
		ui(&"show_level_instruction", ["%s · %s" % [VersusCatalog.ruleset_name(versus_ruleset), VersusCatalog.map_name(versus_map_index)], VersusCatalog.map_rule_hint(versus_map_index)])
	sync.round_started()

func clear_active_round(keep_versus_controller: bool = false) -> void:
	if boss_controller != null:
		boss_controller.queue_free()
		boss_controller = null
	if versus_controller != null and not keep_versus_controller:
		versus_controller.queue_free()
		versus_controller = null
	clear_round_transients()
	for group in [actors_root]:
		for child in group.get_children():
			child.free()
	players.clear()
	enemies.clear()
	versus_explosion_depth = 0
	flower_supply_time_left = 0.0
	flower_supply_cycle_duration = 0.0
	hit_stop_time_left = 0.0

func clear_round_transients() -> void:
	# Bombs and flames have independent process callbacks.  Clear them as soon
	# as a round ends so a result/menu screen cannot be affected by late blasts.
	arena.bombs.clear()
	sync.forget_transients()
	for actor in players:
		actor.active_bombs = 0
	for enemy in enemies:
		enemy.active_bombs = 0
	for group in [bombs_root, effects_root, pickups_root]:
		for child in group.get_children():
			# A round can finish from inside a bomb/flame signal callback. Immediate
			# free() is illegal while that object is emitting, so stop it now and
			# defer destruction until the end of the frame.
			child.process_mode = Node.PROCESS_MODE_DISABLED
			if not child.is_queued_for_deletion():
				child.queue_free()

func spawn_player(id: int, cell: Vector2i, style: int) -> void:
	var player: AnimalPlayer = PlayerScript.new()
	actors_root.add_child(player)
	player.player_id = id
	player.display_name = animal_names[style]
	player.animal_kind = animal_kinds[style]
	player.tint = animal_colors[style]
	player.refresh_character_visual()
	player.setup(arena, cell)
	if game_mode == GameMode.VERSUS:
		player.apply_versus_balance()
	player.bomb_requested.connect(place_bomb)
	player.kick_requested.connect(kick_bomb)
	player.remote_requested.connect(detonate_remote_bombs)
	player.skill_activated.connect(sync.skill_used)
	player.defeated.connect(_on_actor_defeated)
	player.downed_state_changed.connect(_on_player_downed)
	player.revived.connect(_on_player_revived)
	players.append(player)

func spawn_enemy(cell: Vector2i, kind: String) -> void:
	var enemy: ForestEnemy = EnemyScript.new()
	actors_root.add_child(enemy)
	enemy.setup(arena, cell)
	enemy.configure(kind)
	enemy.bomb_requested.connect(place_bomb)
	enemy.kick_requested.connect(kick_bomb)
	enemy.defeated.connect(_on_actor_defeated)
	enemies.append(enemy)

## at_cell: where the partner's device says its player was standing.
func place_bomb(owner: GridActor, at_cell := GridActor.INVALID_CELL) -> void:
	if owner == null or not is_instance_valid(owner) or phase != Phase.PLAYING:
		return
	var cell := owner.cell if at_cell == GridActor.INVALID_CELL else at_cell
	if not owner.alive or owner.active_bombs >= owner.bomb_capacity or arena.bombs.has(cell) or arena.walls.has(cell) or arena.crates.has(cell):
		return
	if owner is AnimalPlayer and not (owner as AnimalPlayer).is_active():
		return
	if sync.is_replica():
		sync.ask_bomb(owner as AnimalPlayer)
		return
	var bomb: PartyBomb = BombScript.new()
	bomb.net_id = sync.new_id()
	bombs_root.add_child(bomb)
	var fuse_seconds: float = BattleBalance.bomb_fuse_seconds(versus_ruleset) if game_mode == GameMode.VERSUS else BattleBalance.CLASSIC_BOMB_FUSE_SECONDS
	bomb.setup(owner, cell, arena.cell_to_world(cell), owner.remote_enabled, fuse_seconds)
	if game_mode == GameMode.VERSUS and versus_map_index == 2 and owner is AnimalPlayer:
		var animal_owner := owner as AnimalPlayer
		if animal_owner.consume_moon_bomb_charge():
			bomb.empower_with_moonlight(BattleBalance.MOON_BOMB_RANGE_BONUS, maximum_blast_range(), BattleBalance.MOON_BOMB_FUSE_SECONDS)
			show_toast("月光炸弹！火力 +%d，引信缩短" % BattleBalance.MOON_BOMB_RANGE_BONUS)
	run_bomb(bomb)
	arena.add_bomb(cell, bomb)
	owner.active_bombs += 1
	owner.can_leave_bomb_cell = cell
	if owner is AnimalPlayer:
		(owner as AnimalPlayer).show_bomb_action()
	if owner.puppet:
		# The partner heard it when they pressed the key.
		audio.play_place_bomb()
	else:
		sound(&"play_place_bomb")

func run_bomb(bomb: PartyBomb) -> void:
	bomb.detonated.connect(explode_bomb)
	bomb.rolled.connect(_on_bomb_rolled)

func explode_bomb(bomb: PartyBomb) -> void:
	if not is_instance_valid(bomb):
		return
	if game_mode == GameMode.VERSUS:
		versus_explosion_depth += 1
	var origin: Vector2i = bomb.cell
	var blast_range: int = bomb.blast_range
	var empowered_explosion: bool = bomb.is_moon_empowered
	var owner := bomb.placed_by
	arena.remove_bomb(origin)
	if owner != null and is_instance_valid(owner):
		owner.active_bombs = maxi(0, owner.active_bombs - 1)
	bomb.queue_free()
	for cell: Vector2i in arena.blast_cells(origin, blast_range):
		var distance_from_origin := absi(cell.x - origin.x) + absi(cell.y - origin.y)
		apply_flame(cell, distance_from_origin, blast_direction(origin, cell))
		# A boss core can finish the round immediately.  Do not spawn late crates
		# or trigger further chain reactions after its result screen has opened.
		if phase != Phase.PLAYING:
			break
		if arena.crates.has(cell) and arena.destroy_crate(cell) and should_spawn_pickup():
			var item_kind: String = next_pickup_kind()
			spawn_pickup(cell, item_kind)
	if game_mode == GameMode.VERSUS:
		versus_explosion_depth = maxi(0, versus_explosion_depth - 1)
		if versus_explosion_depth == 0 and versus_controller != null:
			versus_controller.resolve_queued_flame_hits()
	request_camera_shake(12.0)
	ui(&"trigger_explosion_flash")
	sound(&"play_explosion", [empowered_explosion])

## A kicked bomb stops in front of anyone standing in, or stepping into, the cell.
func actor_blocks_cell(cell: Vector2i) -> bool:
	for player in players:
		if is_instance_valid(player) and player.alive and (player.cell == cell or player.target_cell == cell):
			return true
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.alive and (enemy.cell == cell or enemy.target_cell == cell):
			return true
	return false

func blast_direction(origin: Vector2i, cell: Vector2i) -> Vector2i:
	if cell.x > origin.x:
		return Vector2i.RIGHT
	if cell.x < origin.x:
		return Vector2i.LEFT
	if cell.y > origin.y:
		return Vector2i.DOWN
	if cell.y < origin.y:
		return Vector2i.UP
	return Vector2i.ZERO

func kick_bomb(_actor: GridActor, bomb: PartyBomb, direction: Vector2i) -> void:
	if sync.is_replica():
		sync.ask_kick(bomb.cell, direction)
		return
	if not bomb.begin_rolling(arena, direction):
		return
	request_camera_shake(2.5)

func _on_bomb_rolled(bomb: PartyBomb, previous_cell: Vector2i, new_cell: Vector2i) -> void:
	if not is_instance_valid(bomb):
		return
	var target_is_blocked := not arena.is_walkable(new_cell) or actor_blocks_cell(new_cell)
	arena.remove_bomb(previous_cell)
	if target_is_blocked:
		# The target can become occupied while the bomb is travelling. Do not
		# overwrite another bomb or enter a newly closed sudden-death cell.
		bomb.stop_rolling_at(previous_cell, arena.cell_to_world(previous_cell))
		arena.add_bomb(previous_cell, bomb)
		return
	arena.add_bomb(new_cell, bomb)
	teleport_rolling_bomb_if_needed(bomb, new_cell)

func teleport_rolling_bomb_if_needed(bomb: PartyBomb, source_cell: Vector2i) -> void:
	if game_mode != GameMode.VERSUS or arena.party_bounce_cells.size() != 2 or not arena.party_bounce_cells.has(source_cell):
		return
	var target: Vector2i = arena.party_bounce_cells[1] if source_cell == arena.party_bounce_cells[0] else arena.party_bounce_cells[0]
	if not arena.is_walkable(target):
		return
	arena.remove_bomb(source_cell)
	bomb.teleport_while_rolling(target, arena.cell_to_world(target))
	arena.add_bomb(target, bomb)
	show_toast("弹弹菇把滚动炸弹传送到了另一侧！")

func detonate_remote_bombs(owner: GridActor) -> void:
	if sync.ask("remote"):
		return
	for bomb_node in bombs_root.get_children():
		var bomb := bomb_node as PartyBomb
		if bomb != null and bomb.placed_by == owner and bomb.is_remote:
			bomb.detonate()

func show_flame(cell: Vector2i, distance_from_origin: int, direction: Vector2i) -> BlastFlame:
	var flame: BlastFlame = FlameScript.new()
	effects_root.add_child(flame)
	flame.setup(arena.cell_to_world(cell), cell, distance_from_origin, direction, distance_from_origin == 0)
	return flame

func burn_player(player: AnimalPlayer) -> void:
	if game_mode == GameMode.VERSUS and versus_controller != null:
		if not sync.hold_hit(player):
			versus_controller.queue_flame_hit(player)
	else:
		player.take_hit()

func apply_flame(cell: Vector2i, distance_from_origin: int = 0, direction := Vector2i.ZERO) -> void:
	var flame := show_flame(cell, distance_from_origin, direction)
	sync.flame_shown(cell, distance_from_origin, direction)
	for actor in players:
		if actor.is_active() and actor.cell == cell:
			flame.mark_actor_hit(actor)
			burn_player(actor)
	for actor in enemies:
		if actor.alive and actor.cell == cell:
			flame.mark_actor_hit(actor)
			actor.take_hit()
	if boss_controller != null:
		boss_controller.handle_flame(cell)
	if arena.bombs.has(cell):
		var chained: PartyBomb = arena.bombs[cell] as PartyBomb
		if chained != null:
			chained.detonate()

func check_active_flame_hazards() -> void:
	# Fire remains dangerous for the same half-second that it remains visible.
	# Previously only the detonation frame dealt damage, so players could walk
	# straight through an active flame and escape otherwise valid traps.
	for effect_node in effects_root.get_children():
		var flame := effect_node as BlastFlame
		# Round cleanup is deferred because it can happen inside a detonation
		# signal. Ignore those disabled/queued flames immediately so they cannot
		# damage freshly spawned players on the following frame.
		if flame == null or flame.is_queued_for_deletion() or flame.process_mode == Node.PROCESS_MODE_DISABLED or not flame.is_hazard_active():
			continue
		for player in players:
			if player.is_active() and flame.claim_actor(player):
				burn_player(player)
		for enemy in enemies:
			if enemy.alive and flame.claim_actor(enemy):
				enemy.take_hit()
	if game_mode == GameMode.VERSUS and versus_controller != null:
		versus_controller.resolve_queued_flame_hits()

func spawn_pickup(cell: Vector2i, kind: String) -> void:
	var pickup: PartyPickup = PickupScript.new()
	pickup.net_id = sync.new_id()
	pickups_root.add_child(pickup)
	pickup.setup(cell, arena.cell_to_world(cell), kind)

func should_spawn_pickup() -> bool:
	if game_mode == GameMode.VERSUS:
		var configured_chance := BattleBalance.pickup_drop_chance(versus_ruleset) * VERSUS_ITEM_MULTIPLIERS[versus_item_amount_index]
		return randf() < clampf(configured_chance, 0.0, 0.90)
	return randf() < BattleBalance.CAMPAIGN_PICKUP_DROP_CHANCE

func next_pickup_kind() -> String:
	if game_mode == GameMode.VERSUS:
		return BattleBalance.roll_versus_pickup(versus_ruleset, randf())
	var campaign_pickups: Array[String] = ["range", "bomb", "speed", "shield", "kick", "remote"]
	return campaign_pickups.pick_random()

func check_pickups() -> void:
	for pickup_node in pickups_root.get_children():
		var pickup := pickup_node as PartyPickup
		for player in players:
			if player.is_active() and player.cell == pickup.cell:
				match pickup.kind:
					"range": player.blast_range = min(player.blast_range + 1, maximum_blast_range())
					"bomb": player.bomb_capacity = min(player.bomb_capacity + 1, maximum_bombs())
					"speed": player.speed_bonus = min(player.speed_bonus + BattleBalance.SPEED_PICKUP_STEP, maximum_speed_bonus())
					"shield": player.shield_charges = min(player.shield_charges + 1, 2)
					"kick": player.can_kick = true
					"remote": player.remote_enabled = true
					"curse": apply_versus_curse(player)
				GameEvents.pickup_collected.emit(player, pickup.kind)
				pickup.queue_free()
				sound(&"play_pickup")
				show_toast("%s 获得 %s" % [player.display_name, pickup_name(pickup.kind)])
				break

func maximum_blast_range() -> int:
	return BattleBalance.maximum_blast_range(versus_ruleset) if game_mode == GameMode.VERSUS else BattleBalance.PARTY_MAX_BLAST_RANGE

func maximum_bombs() -> int:
	return BattleBalance.maximum_bombs(versus_ruleset) if game_mode == GameMode.VERSUS else BattleBalance.PARTY_MAX_BOMBS

func maximum_speed_bonus() -> float:
	return BattleBalance.maximum_speed_bonus(versus_ruleset) if game_mode == GameMode.VERSUS else BattleBalance.PARTY_MAX_SPEED_BONUS

func check_enemy_contacts() -> void:
	for enemy in enemies:
		if not enemy.alive:
			continue
		for player in players:
			if player.is_active() and enemy.position.distance_to(player.position) < 46.0:
				player.take_hit()

func _on_player_downed(player: AnimalPlayer) -> void:
	if game_mode == GameMode.VERSUS:
		return
	request_camera_shake(6.0)
	sound(&"play_defeat")
	show_toast("%s 倒地！队友在相邻格长按救援键。" % player.display_name)

func _on_player_revived(player: AnimalPlayer) -> void:
	show_toast("%s 回到队伍，获得 2 秒无敌。" % player.display_name)

func pickup_name(kind: String) -> String:
	return {"range": "火焰延伸", "bomb": "额外炸弹", "speed": "疾跑", "shield": "护盾", "kick": "踢炸弹", "remote": "遥控引爆", "curse": "调皮乌云"}.get(kind, "神秘道具")

func _on_actor_defeated(actor: GridActor) -> void:
	GameEvents.actor_defeated.emit(actor)
	request_camera_shake(5.0)
	if actor is ForestEnemy:
		var enemy := actor as ForestEnemy
		score += {"sprout": 150, "runner": 250, "brute": 450}.get(enemy.enemy_kind, 100)
	else:
		sound(&"play_defeat")

func finish_round(players_win: bool) -> void:
	if phase != Phase.PLAYING:
		return
	phase = Phase.ROUND_OVER
	set_gameplay_processing(false)
	clear_round_transients()
	ui(&"hide_boss_status")
	GameSession.register_score(score)
	GameEvents.round_finished.emit(players_win)
	if players_win:
		sound(&"play_victory")
		show_toast("森林恢复了宁静！")
	ui(&"show_round_end", [players_win, score])

func _on_versus_round_resolved(winner_id: int, is_draw: bool, p1_wins: int, p2_wins: int) -> void:
	start_hit_stop(BattleBalance.PARTY_FINISH_HIT_STOP_SECONDS)
	request_camera_shake(8.0)
	ui(&"trigger_finish_flash")
	clear_round_transients()
	if is_draw:
		var draw_reason := "时间到，双方都还站着" if versus_controller != null and versus_controller.last_draw_by_timeout else "双方同时被火焰命中"
		ui(&"show_versus_round_result", ["本局平局！", "%s · 比分 %d : %d" % [draw_reason, p1_wins, p2_wins]])
		show_toast("本局平局！")
		return
	var winner_name: String = animal_names[p1_style] if winner_id == 1 else animal_names[p2_style]
	ui(&"show_versus_round_result", ["%s 获胜！" % winner_name, "可爱泡泡出局 · 当前比分 %d : %d" % [p1_wins, p2_wins]])
	show_toast("%s 拿下这一局！" % winner_name)
	sound(&"play_round_win")

func _on_versus_next_round_requested() -> void:
	start_versus_round()

func _on_account_stats_changed() -> void:
	if phase == Phase.MENU and not hud_instance.is_guide_open():
		if sync.is_online():
			sync.redraw_screen()
		else:
			show_main_menu()

func _on_versus_match_finished(winner_id: int, p1_wins: int, p2_wins: int) -> void:
	var winner_kind: String = animal_kinds[p1_style if winner_id == 1 else p2_style]
	GameSession.register_versus_match(winner_kind, versus_vs_bot, versus_vs_bot and winner_id == 2)
	phase = Phase.ROUND_OVER
	set_gameplay_processing(false)
	clear_round_transients()
	var winner_name: String = animal_names[p1_style] if winner_id == 1 else animal_names[p2_style]
	ui(&"show_versus_match_end", [winner_name, p1_wins, p2_wins])

func _on_versus_pressure_ring_requested(ring: int) -> void:
	var cells: Array[Vector2i] = arena.add_pressure_ring(ring)
	# Closing walls crush bombs instead of leaving invisible, owner-counted
	# hazards inside blocked cells.
	for cell in cells:
		var bomb := arena.bombs.get(cell) as PartyBomb
		if bomb != null and is_instance_valid(bomb):
			bomb.detonate()
	if versus_controller != null:
		versus_controller.handle_pressure_cells(cells)
	request_camera_shake(4.0)
	sound(&"play_sudden_death")

func _on_versus_player_bubbled(player: AnimalPlayer, _seconds: float) -> void:
	# The live countdown stays in the HUD and bubble ring; keeping a captured
	# number in the toast made the two displays disagree one second later.
	show_toast("%s 被困在泡泡里！快碰到泡泡补刀！" % player.display_name)
	start_hit_stop(BattleBalance.PARTY_BUBBLE_HIT_STOP_SECONDS)
	request_camera_shake(6.0)
	ui(&"trigger_bubble_flash")
	sound(&"play_bubble_trap")

func _on_versus_player_guarded_hit(_player: AnimalPlayer) -> void:
	start_hit_stop(BattleBalance.PARTY_GUARD_HIT_STOP_SECONDS)
	request_camera_shake(3.5)
	ui(&"trigger_guard_flash")
	sound(&"play_shield_block")

func _on_versus_party_lives_changed(loser_id: int, p1_lives: int, p2_lives: int) -> void:
	start_hit_stop(BattleBalance.PARTY_FINISH_HIT_STOP_SECONDS)
	reset_versus_arena(sync.new_epoch())
	var life_message := "双方各失一条命" if loser_id == 0 else "%s 失去一条命" % animal_names[p1_style if loser_id == 1 else p2_style]
	show_toast("%s · 剩余生命 %d : %d" % [life_message, p1_lives, p2_lives])
	sound(&"play_pickup")

## A new life starts on a fresh arena, on both devices.
func reset_versus_arena(epoch: int) -> void:
	sync.mirror("game", &"reset_versus_arena", [epoch])
	sync.epoch = epoch
	clear_round_transients()
	arena.load_layout(VersusCatalog.map_layout(versus_map_index, versus_ruleset))
	arena.set_party_bounce_cells(VersusCatalog.bounce_cells(versus_map_index))
	arena.set_moonlight_cells(VersusCatalog.moonlight_cells(versus_map_index))
	arena.set_flower_supply_cells(VersusCatalog.flower_supply_cells(versus_map_index))
	flower_supply_time_left = BattleBalance.FLOWER_SUPPLY_FIRST_DELAY_SECONDS
	flower_supply_cycle_duration = BattleBalance.FLOWER_SUPPLY_FIRST_DELAY_SECONDS
	var player_spawns: Array[Vector2i] = VersusCatalog.player_spawns()
	for index in mini(players.size(), player_spawns.size()):
		var player: AnimalPlayer = players[index]
		player.revive()
		player.versus_result_locked = false
		player.set_party_bubbled(false)
		player.invincibility_time = maxf(player.invincibility_time, 1.0)
		player.cell = player_spawns[index]
		player.target_cell = player_spawns[index]
		player.position = arena.cell_to_world(player_spawns[index])
		player.can_leave_bomb_cell = GridActor.INVALID_CELL
		player.bounce_requires_exit = false
		player.bounce_cooldown_left = 0.0
	hud_instance.hide_versus_round_result()

func _on_versus_sudden_death_started() -> void:
	show_toast("缩圈预警！%d 秒后从外圈开始" % ceili(BattleBalance.SUDDEN_DEATH_WARNING_SECONDS))
	sound(&"play_sudden_death")

func process_versus_bounce_mushrooms() -> void:
	if versus_controller == null or arena.party_bounce_cells.size() != 2:
		return
	for player in players:
		# Whoever moves a player also sends them through the mushroom.
		if player.puppet:
			continue
		if not arena.party_bounce_cells.has(player.cell):
			# Re-arm only after leaving the destination mushroom. This prevents a
			# stationary player being bounced back and forth every cooldown cycle.
			player.bounce_requires_exit = false
			continue
		if not player.is_active() or player.bounce_cooldown_left > 0.0 or player.bounce_requires_exit:
			continue
		var target: Vector2i = arena.party_bounce_cells[1] if player.cell == arena.party_bounce_cells[0] else arena.party_bounce_cells[0]
		if arena.is_walkable(target):
			player.cell = target
			player.target_cell = target
			player.position = arena.cell_to_world(target)
			player.can_leave_bomb_cell = GridActor.INVALID_CELL
			player.bounce_cooldown_left = 0.8
			player.bounce_requires_exit = true
			if not sync.ask("bounced"):
				bounce_toast(player)

func bounce_toast(player: AnimalPlayer) -> void:
	show_toast("弹弹菇！%s 绕到了另一侧" % player.display_name)

func process_versus_flower_supply(delta: float) -> void:
	if versus_controller == null or arena.flower_supply_cells.is_empty() or not versus_controller.allows_map_mechanics():
		return
	flower_supply_time_left = maxf(0.0, flower_supply_time_left - delta)
	var cycle_duration := maxf(0.01, flower_supply_cycle_duration)
	arena.set_flower_supply_progress(1.0 - flower_supply_time_left / cycle_duration)
	if flower_supply_time_left > 0.0:
		return
	var supply_cell: Vector2i = arena.flower_supply_cells[0]
	if not arena.is_walkable(supply_cell) or has_pickup_at(supply_cell):
		# Keep retrying promptly once a bomb or unclaimed supply clears the altar.
		flower_supply_time_left = 1.0
		flower_supply_cycle_duration = 1.0
		return
	spawn_pickup(supply_cell, BattleBalance.roll_versus_pickup(versus_ruleset, randf()))
	var configured_interval := BattleBalance.FLOWER_SUPPLY_INTERVAL_SECONDS / VERSUS_ITEM_MULTIPLIERS[versus_item_amount_index]
	flower_supply_time_left = configured_interval
	flower_supply_cycle_duration = configured_interval
	arena.set_flower_supply_progress(0.0)
	show_toast("中央花坛补给开放！")

func has_pickup_at(cell: Vector2i) -> bool:
	for pickup_node in pickups_root.get_children():
		var pickup := pickup_node as PartyPickup
		if pickup != null and not pickup.is_queued_for_deletion() and pickup.cell == cell:
			return true
	return false

func process_versus_moonlight_pads() -> void:
	if versus_controller == null or arena.moonlight_cells.is_empty():
		return
	for player in players:
		if player.is_active() and arena.moonlight_cells.has(player.cell) and player.trigger_moonlight_boost():
			show_toast("月光充能！%s 短暂加速，下一枚炸弹火力 +%d" % [player.display_name, BattleBalance.MOON_BOMB_RANGE_BONUS])

func versus_status_text() -> String:
	if versus_controller == null:
		return ""
	var round_status := versus_controller.status_text()
	match clampi(versus_map_index, 0, VersusCatalog.MAP_COUNT - 1):
		1:
			return "%s · 蘑菇传送：玩家 + 滚动炸弹" % round_status
		2:
			return "%s · 月光：加速 + 下一枚炸弹强化" % round_status
		_:
			return "%s · 花坛补给 %d 秒" % [round_status, ceili(flower_supply_time_left)]

func apply_versus_curse(collector: AnimalPlayer) -> void:
	if game_mode != GameMode.VERSUS:
		return
	for player in players:
		if player != collector and player.is_active():
			player.apply_mischief_curse()
			show_toast("调皮乌云！%s 的方向暂时反了" % player.display_name)
			break

func _on_boss_defeated() -> void:
	score += 1500
	finish_round(true)

func _on_boss_battle_failed() -> void:
	finish_round(false)

func objective_text(living_enemies: int) -> String:
	var total_enemies := LevelCatalog.enemy_cells(current_level).size()
	var cleared_enemies := total_enemies - living_enemies
	if living_enemies > 0:
		return "敌人 %d/%d · 出口未找到" % [cleared_enemies, total_enemies]
	if not arena.exit_revealed:
		return "敌人 %d/%d · 寻找出口" % [cleared_enemies, total_enemies]
	return "敌人 %d/%d · 前往发光出口" % [cleared_enemies, total_enemies]

func update_exit_objective() -> void:
	if not arena.exit_revealed:
		arena.set_search_hint(true)
		if not exit_hint_shown:
			exit_hint_shown = true
			show_toast("敌人已清除，出口藏在某个木箱下！")
		return
	if not arena.exit_active:
		arena.activate_exit()
		show_toast("出口已开启，快去发光的传送门！")
	for player in players:
		if player.is_active() and player.cell == arena.exit_cell:
			finish_round(true)
			return

func show_toast(text: String) -> void:
	sync.mirror("game", &"show_toast", [text])
	hud_instance.show_toast(text)
	toast_time = 1.8

func request_camera_shake(strength: float) -> void:
	sync.mirror("game", &"request_camera_shake", [strength])
	shake_strength = maxf(shake_strength, strength)

func start_hit_stop(duration: float) -> void:
	if phase != Phase.PLAYING or duration <= 0.0:
		return
	sync.mirror("game", &"start_hit_stop", [duration])
	hit_stop_time_left = maxf(hit_stop_time_left, duration)
	set_gameplay_processing(false)

func update_screen_shake(delta: float) -> void:
	shake_strength = max(0.0, shake_strength - delta * 34.0)
	if shake_strength <= 0.0:
		camera.position = base_camera_position
		return
	camera.position = base_camera_position + Vector2(randf_range(-shake_strength, shake_strength), randf_range(-shake_strength, shake_strength))

func toggle_fullscreen() -> void:
	var game_window := get_window()
	var is_fullscreen := game_window.mode == Window.MODE_FULLSCREEN or game_window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
	var requested_mode := Window.MODE_WINDOWED if is_fullscreen else Window.MODE_FULLSCREEN
	game_window.mode = requested_mode
	call_deferred("_confirm_window_mode", requested_mode)

func _confirm_window_mode(requested_mode: Window.Mode) -> void:
	var game_window := get_window()
	if game_window.mode != requested_mode and requested_mode == Window.MODE_FULLSCREEN:
		# Some desktop compositors only accept exclusive fullscreen. Use it as a
		# fallback rather than silently leaving the game in a window.
		game_window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		requested_mode = game_window.mode
	if game_window.mode == requested_mode:
		show_toast("已退出全屏" if requested_mode == Window.MODE_WINDOWED else "已切换为全屏")
	else:
		show_toast("浏览器拒绝了全屏，请点一下游戏画面再试" if OS.has_feature("web") else "全屏切换被系统拒绝，请使用外部游戏窗口运行")
