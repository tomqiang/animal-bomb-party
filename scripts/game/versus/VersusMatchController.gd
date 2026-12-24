class_name VersusMatchController
extends Node
## Match-only state: classic duels stay concise; party rules add bubbles and
## a clearly telegraphed outer-to-centre sudden-death phase.

signal round_resolved(winner_id: int, is_draw: bool, p1_wins: int, p2_wins: int)
signal next_round_requested
signal match_finished(winner_id: int, p1_wins: int, p2_wins: int)
signal pressure_ring_requested(ring: int)
signal player_bubbled(player: AnimalPlayer, seconds: float)
signal player_guarded_hit(player: AnimalPlayer)
signal sudden_death_started
signal party_lives_changed(loser_id: int, p1_lives: int, p2_lives: int)

enum RoundState { ACTIVE, BUBBLE, SUDDEN_DEATH, RESULT }

const RESULT_SHOW_TIME: float = 2.65
const BUBBLE_DURATION: float = BattleBalance.PARTY_BUBBLE_SECONDS
const PRESSURE_INTERVAL: float = BattleBalance.SUDDEN_DEATH_RING_SECONDS

var players: Array[AnimalPlayer] = []
var p1_wins: int = 0
var p2_wins: int = 0
var p1_lives: int = 1
var p2_lives: int = 1
var round_number: int = 0
var time_left: float = VersusCatalog.ROUND_TIME_LIMIT
var ruleset: int = VersusCatalog.Ruleset.CLASSIC
var map_index: int = 0
var round_state: int = RoundState.ACTIVE
var result_time_left: float = 0.0
var bubble_time_left: float = 0.0
var pressure_time_left: float = PRESSURE_INTERVAL
var pressure_ring: int = 0
var trapped_player: AnimalPlayer
var queued_flame_hits: Array[AnimalPlayer] = []
var configured_lives_per_player: int = 1
var configured_rounds_to_win: int = VersusCatalog.ROUNDS_TO_WIN
var configured_round_time_seconds: float = -1.0
var last_draw_by_timeout: bool = false

func configure(new_ruleset: int, new_map_index: int, lives_per_player: int = 1, rounds_to_win: int = VersusCatalog.ROUNDS_TO_WIN, round_time_seconds: float = -1.0) -> void:
	ruleset = new_ruleset
	map_index = new_map_index
	configured_lives_per_player = clampi(lives_per_player, 1, 3)
	configured_rounds_to_win = clampi(rounds_to_win, 1, 3)
	configured_round_time_seconds = round_time_seconds

func begin_match() -> void:
	p1_wins = 0
	p2_wins = 0
	round_number = 0
	queued_flame_hits.clear()

func begin_round(round_players: Array[AnimalPlayer]) -> void:
	players = round_players
	round_number += 1
	time_left = round_duration_seconds()
	var starting_lives := configured_lives_per_player if VersusCatalog.is_party_ruleset(ruleset) else 1
	p1_lives = starting_lives
	p2_lives = starting_lives
	round_state = RoundState.ACTIVE
	last_draw_by_timeout = false
	result_time_left = 0.0
	bubble_time_left = 0.0
	pressure_time_left = PRESSURE_INTERVAL
	pressure_ring = 0
	trapped_player = null
	queued_flame_hits.clear()

func tick(delta: float) -> void:
	match round_state:
		RoundState.ACTIVE:
			time_left = maxf(0.0, time_left - delta)
			if time_left <= 0.0:
				if VersusCatalog.is_party_ruleset(ruleset):
					begin_sudden_death()
				else:
					last_draw_by_timeout = true
					resolve_round(0, true)
		RoundState.BUBBLE:
			tick_bubble(delta)
		RoundState.SUDDEN_DEATH:
			tick_sudden_death(delta)
		RoundState.RESULT:
			tick_result(delta)

func tick_bubble(delta: float) -> void:
	if trapped_player == null or not is_instance_valid(trapped_player):
		resolve_round(0, true)
		return
	var finisher := other_player(trapped_player)
	if finisher != null and finisher.is_active() and finisher.position.distance_to(trapped_player.position) <= BattleBalance.PARTY_BUBBLE_TOUCH_DISTANCE:
		resolve_party_life(finisher.player_id, trapped_player.player_id)
		return
	bubble_time_left = maxf(0.0, bubble_time_left - delta)
	trapped_player.set_rescue_progress(bubble_time_left / BUBBLE_DURATION)
	if bubble_time_left <= 0.0:
		# The remaining active opponent wins when the bubble times out.  This is
		# not a draw; the old boolean argument accidentally displayed it as one.
		if finisher != null and finisher.is_active():
			resolve_party_life(finisher.player_id, trapped_player.player_id)
		else:
			resolve_round(0, true)

func tick_sudden_death(delta: float) -> void:
	pressure_time_left = maxf(0.0, pressure_time_left - delta)
	if pressure_time_left > 0.0:
		return
	pressure_ring += 1
	pressure_time_left = PRESSURE_INTERVAL
	pressure_ring_requested.emit(pressure_ring)

func tick_result(delta: float) -> void:
	result_time_left = maxf(0.0, result_time_left - delta)
	if result_time_left > 0.0:
		return
	if p1_wins >= configured_rounds_to_win:
		match_finished.emit(1, p1_wins, p2_wins)
	elif p2_wins >= configured_rounds_to_win:
		match_finished.emit(2, p1_wins, p2_wins)
	else:
		next_round_requested.emit()

func begin_sudden_death() -> void:
	round_state = RoundState.SUDDEN_DEATH
	# Give both players a visible beat to read the warning and move inward.
	pressure_time_left = BattleBalance.SUDDEN_DEATH_WARNING_SECONDS
	sudden_death_started.emit()

func queue_flame_hit(player: AnimalPlayer) -> void:
	if (round_state != RoundState.ACTIVE and round_state != RoundState.SUDDEN_DEATH) or not player.is_active() or queued_flame_hits.has(player):
		return
	queued_flame_hits.append(player)

func resolve_queued_flame_hits() -> void:
	if queued_flame_hits.is_empty():
		return
	var actually_downed: Array[AnimalPlayer] = []
	for player in queued_flame_hits:
		if not is_instance_valid(player) or not player.is_active():
			continue
		player.take_hit()
		if player.is_active():
			player_guarded_hit.emit(player)
		elif player.downed:
			actually_downed.append(player)
	queued_flame_hits.clear()
	if actually_downed.is_empty():
		return
	if actually_downed.size() >= 2:
		if VersusCatalog.is_party_ruleset(ruleset):
			resolve_party_double_life_loss()
		else:
			resolve_round(0, true)
		return
	if VersusCatalog.is_party_ruleset(ruleset):
		trap_player(actually_downed[0])
	else:
		resolve_round(2 if actually_downed[0].player_id == 1 else 1, false)

func trap_player(player: AnimalPlayer) -> void:
	trapped_player = player
	player.set_party_bubbled(true)
	bubble_time_left = BUBBLE_DURATION
	player.set_rescue_progress(1.0)
	round_state = RoundState.BUBBLE
	player_bubbled.emit(player, bubble_time_left)

func resolve_party_life(winner_id: int, loser_id: int) -> void:
	if round_state == RoundState.RESULT:
		return
	if loser_id == 1:
		p1_lives = maxi(0, p1_lives - 1)
	else:
		p2_lives = maxi(0, p2_lives - 1)
	var loser_lives := p1_lives if loser_id == 1 else p2_lives
	if loser_lives <= 0:
		resolve_round(winner_id, false)
		return
	prepare_party_stock_reset()
	party_lives_changed.emit(loser_id, p1_lives, p2_lives)

func resolve_party_double_life_loss() -> void:
	p1_lives = maxi(0, p1_lives - 1)
	p2_lives = maxi(0, p2_lives - 1)
	if p1_lives <= 0 and p2_lives <= 0:
		resolve_round(0, true)
	elif p1_lives <= 0:
		resolve_round(2, false)
	elif p2_lives <= 0:
		resolve_round(1, false)
	else:
		prepare_party_stock_reset()
		party_lives_changed.emit(0, p1_lives, p2_lives)

func prepare_party_stock_reset() -> void:
	round_state = RoundState.ACTIVE
	# Every configured life is a fresh bout on a freshly loaded arena. The old
	# timer was left at zero after sudden death, which immediately restarted the
	# pressure walls on the next life.
	time_left = round_duration_seconds()
	bubble_time_left = 0.0
	pressure_time_left = PRESSURE_INTERVAL
	pressure_ring = 0
	queued_flame_hits.clear()
	trapped_player = null
	for player in players:
		if is_instance_valid(player):
			player.set_party_bubbled(false)
			player.revive()

func round_duration_seconds() -> float:
	return configured_round_time_seconds if configured_round_time_seconds > 0.0 else VersusCatalog.round_time_limit(ruleset)

func handle_pressure_cells(pressure_cells: Array[Vector2i]) -> void:
	if round_state != RoundState.SUDDEN_DEATH:
		return
	for player in players:
		if player.is_active() and (pressure_cells.has(player.cell) or pressure_cells.has(player.target_cell)):
			queue_flame_hit(player)
	resolve_queued_flame_hits()

func other_player(player: AnimalPlayer) -> AnimalPlayer:
	for candidate in players:
		if candidate != player and is_instance_valid(candidate):
			return candidate
	return null

func resolve_round(winner_id: int, is_draw: bool) -> void:
	if round_state == RoundState.RESULT:
		return
	round_state = RoundState.RESULT
	queued_flame_hits.clear()
	if winner_id == 1:
		p1_wins += 1
	elif winner_id == 2:
		p2_wins += 1
	for player in players:
		if is_instance_valid(player):
			player.play_versus_result(winner_id != 0 and player.player_id == winner_id, is_draw)
	result_time_left = RESULT_SHOW_TIME
	round_resolved.emit(winner_id, is_draw, p1_wins, p2_wins)

func status_text() -> String:
	if round_state == RoundState.BUBBLE:
		var trapped_name: String = trapped_player.display_name if trapped_player != null and is_instance_valid(trapped_player) else "对手"
		return "%s 被困泡泡 · %d 秒" % [trapped_name, ceili(bubble_time_left)]
	if round_state == RoundState.SUDDEN_DEATH:
		if pressure_ring == 0:
			return "月光即将收缩 · %d 秒后从边缘开始" % ceili(pressure_time_left)
		return "月光收缩 · 第 %d 圈 · %d 秒后继续" % [pressure_ring, ceili(pressure_time_left)]
	return VersusCatalog.ruleset_detail(ruleset)

func allows_map_mechanics() -> bool:
	return round_state == RoundState.ACTIVE or round_state == RoundState.SUDDEN_DEATH
