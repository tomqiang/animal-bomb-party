class_name BossArenaController
extends Node
## Encounter coordinator: environmental mushrooms, minions and failure flow.
## The boss itself remains reusable because it only emits attack signals.

signal boss_defeated
signal battle_failed
signal toast_requested(message: String)
signal pickup_requested(cell: Vector2i, kind: String)
signal camera_shake_requested(strength: float)
signal player_moved(player: AnimalPlayer)

var arena: Arena
var actors_root: Node2D
var players: Array[AnimalPlayer] = []
var boss: MushroomKingBoss
var bounce_mushrooms: Array[BounceMushroom] = []
var active_mushroom_index: int = 0
var minions: Array[BossSlime] = []
var elapsed_time: float = 0.0
var forest_spirit_rescues: int = 1
var team_wipe_latched: bool = false
var win_delay_left: float = -1.0
var is_finished: bool = false
var boss_hint: String = ""
var boss_hint_time_left: float = 0.0

func setup(new_arena: Arena, new_actors_root: Node2D, new_players: Array[AnimalPlayer]) -> void:
	arena = new_arena
	actors_root = new_actors_root
	players = new_players
	arena.set_boss_spawn_markers(BossCatalog.slime_spawn_cells())
	var mushroom_cells: Array[Vector2i] = BossCatalog.bounce_mushroom_cells()
	for mushroom_index in mushroom_cells.size():
		var mushroom_cell: Vector2i = mushroom_cells[mushroom_index]
		var mushroom := BounceMushroom.new()
		actors_root.add_child(mushroom)
		mushroom.configure(mushroom_cell, arena.cell_to_world(mushroom_cell))
		if mushroom_index >= 2:
			mushroom.is_spent = true
			mushroom.queue_redraw()
		bounce_mushrooms.append(mushroom)
	activate_mushroom(0)
	boss = MushroomKingBoss.new()
	actors_root.add_child(boss)
	boss.setup(arena, players)
	boss.jump_landed.connect(_on_boss_jump_landed)
	boss.mucus_sprayed.connect(_on_mucus_sprayed)
	boss.target_locked.connect(_on_target_locked)
	boss.attack_telegraphed.connect(_on_boss_attack_telegraphed)
	boss.stunned_by_mushroom.connect(_on_boss_stunned)
	boss.defeated.connect(_on_boss_defeated)
	toast_requested.emit("团团会锁定一人。把它引到标着“发光弹弹菇”的大蘑菇旁！")

func tick(delta: float) -> void:
	if is_finished:
		return
	elapsed_time += delta
	boss_hint_time_left = maxf(0.0, boss_hint_time_left - delta)
	for minion in minions:
		if minion.alive:
			minion.set_targets(players)
			for player in players:
				if player.is_active() and player.position.distance_to(minion.position) < 45.0:
					player.take_hit()
	process_team_wipe()
	if win_delay_left >= 0.0:
		win_delay_left -= delta
		if win_delay_left <= 0.0:
			is_finished = true
			boss_defeated.emit()

func active_mushroom() -> BounceMushroom:
	if active_mushroom_index < 0 or active_mushroom_index >= bounce_mushrooms.size():
		return null
	return bounce_mushrooms[active_mushroom_index]

func activate_mushroom(index: int) -> void:
	if bounce_mushrooms.is_empty():
		return
	active_mushroom_index = posmod(index, bounce_mushrooms.size())
	for mushroom in bounce_mushrooms:
		mushroom.is_active = false
		mushroom.refresh_sign()
	var selected := active_mushroom()
	selected.activate()

func rotate_mushroom() -> void:
	var current := active_mushroom()
	if current != null:
		current.collapse()
	activate_mushroom(active_mushroom_index + 1)

func handle_flame(cell: Vector2i) -> bool:
	if is_finished:
		return false
	arena.clear_mucus(cell)
	for minion in minions:
		if minion.alive and minion.cell == cell:
			minion.take_hit()
	var damaged := boss.receive_core_flame(cell)
	if damaged:
		if boss.health > 0:
			spawn_minions(1 if boss.health == 2 else 2)
			if boss.health == 1:
				pickup_requested.emit(boss.core_cell, "bomb")
				toast_requested.emit("团团暴走了！掉落一枚额外泡泡强化。")
			toast_requested.emit("命中粉红核心！团团还剩 %d 格生命。" % boss.health)
		else:
			toast_requested.emit("团团分裂成小史莱姆逃跑了！")
	return damaged

func _on_boss_jump_landed(impact_cell: Vector2i, impact_radius: int, is_big_jump: bool) -> void:
	camera_shake_requested.emit(7.0 if is_big_jump else 2.8)
	# Every landing uses the announced impact radius. Previously the big-jump
	# branches returned before applying damage, so standing under the boss was safe.
	for player in players:
		if player.is_active():
			var distance: int = absi(player.cell.x - impact_cell.x) + absi(player.cell.y - impact_cell.y)
			if distance <= impact_radius:
				player.take_hit()
	if is_big_jump:
		var mushroom := active_mushroom()
		if mushroom != null and mushroom.is_active and absi(impact_cell.x - mushroom.cell.x) + absi(impact_cell.y - mushroom.cell.y) <= 1:
			rotate_mushroom()
			boss.stun_from_bounce()
			return
		create_failure_mucus(impact_cell)
		spawn_minions(2)
		toast_requested.emit("团团砸空了！黏液封路，下一次把它带到发光弹弹菇旁。")
		return
	# Small jumps leave only two short-lived patches. They make the combo shape
	# routes without deleting every escape path or turning it into a hard lock.
	arena.add_mucus(impact_cell + Vector2i.LEFT, 2.4)
	arena.add_mucus(impact_cell + Vector2i.RIGHT, 2.4)

func _on_mucus_sprayed(cells: Array[Vector2i]) -> void:
	for mucus_cell in cells:
		arena.add_mucus(mucus_cell, 5.0)
	toast_requested.emit("团团喷出黏液！用火焰烧掉减速区。")

func create_failure_mucus(impact_cell: Vector2i) -> void:
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		arena.add_mucus(impact_cell + direction, 4.2)

func spawn_minions(requested_count: int) -> void:
	var alive_count := 0
	for minion in minions:
		if minion.alive:
			alive_count += 1
	var remaining: int = max(0, 3 - alive_count)
	var spawn_count: int = min(requested_count, remaining)
	var spawn_cells: Array[Vector2i] = BossCatalog.slime_spawn_cells()
	for index in spawn_count:
		var spawn_cell: Vector2i = spawn_cells[(alive_count + index) % spawn_cells.size()]
		if not arena.is_walkable(spawn_cell):
			continue
		add_minion(spawn_cell)

func add_minion(spawn_cell: Vector2i) -> BossSlime:
	var minion: BossSlime = BossSlime.new()
	actors_root.add_child(minion)
	minion.configure()
	minion.setup(arena, spawn_cell)
	minion.set_targets(players)
	minions.append(minion)
	return minion

func _on_target_locked(player_id: int) -> void:
	var name := player_name_for(player_id)
	toast_requested.emit("团团锁定了%s！先躲两次小跳，最后跑向发光弹弹菇。" % name)

func _on_boss_attack_telegraphed(attack_name: String) -> void:
	boss_hint = attack_name
	boss_hint_time_left = 3.2
	toast_requested.emit("团团准备%s！" % attack_name)

func _on_boss_stunned() -> void:
	toast_requested.emit("团团砸中弹弹菇，晕倒了！快用火焰攻击粉红核心！")

func process_team_wipe() -> void:
	if players.is_empty():
		return
	var has_active_player := false
	for player in players:
		if player.is_active():
			has_active_player = true
			break
	if has_active_player:
		team_wipe_latched = false
		return
	if team_wipe_latched:
		return
	team_wipe_latched = true
	if forest_spirit_rescues <= 0:
		boss.fail_battle()
		is_finished = true
		battle_failed.emit()
		return
	forest_spirit_rescues -= 1
	var safe_cells := BossCatalog.spirit_safe_cells()
	for index in players.size():
		revive_at(players[index], safe_cells[index])
	toast_requested.emit("森林精灵救援！队伍被送回安全位置。")

func revive_at(player: AnimalPlayer, safe_cell: Vector2i) -> void:
	player.cell = safe_cell
	player.target_cell = safe_cell
	player.position = arena.cell_to_world(safe_cell)
	player.can_leave_bomb_cell = safe_cell if arena.bombs.has(safe_cell) else GridActor.INVALID_CELL
	player.revive()
	player_moved.emit(player)

func player_name_for(player_id: int) -> String:
	for player in players:
		if player.player_id == player_id:
			return player.display_name
	return "玩家"

func locked_player_name() -> String:
	return player_name_for(boss.locked_player_id) if boss != null and boss.is_locked() else "—"

func mushroom_ready() -> bool:
	var mushroom := active_mushroom()
	return mushroom != null and mushroom.is_active

func boss_hud_phase_text() -> String:
	if boss_hint_time_left > 0.0:
		return boss_hint
	return boss.phase_text() if boss != null else "准备 Boss 战"

func _on_boss_defeated() -> void:
	win_delay_left = 1.1

func objective_text() -> String:
	if boss == null:
		return "准备 Boss 战"
	if boss.state == BossBase.State.CORE_EXPOSED:
		return "团团晕倒了！核心还开着 %d 秒 · 放炸弹用火焰命中粉红核心" % ceili(boss.core_window_left)
	if boss.state == BossBase.State.HURT:
		return "命中成功！下一轮会换一人引 Boss。"
	if boss.is_big_jump_warning():
		return "%s 被锁定：现在跑到发光弹弹菇旁，队友清路并准备炸弹！" % locked_player_name()
	if boss.is_locked():
		return "%s 被锁定：先躲两次小跳，第三跳把团团引向发光弹弹菇。" % locked_player_name()
	if boss.state == BossBase.State.ENRAGED:
		return "团团暴走！核心窗口只剩 4 秒，快利用发光弹弹菇。"
	return "等团团锁定玩家：被锁定的人把它引到发光弹弹菇。"
