class_name MushroomKingBoss
extends BossBase
## The boss owns movement and attack timing. BossArenaController decides whether
## the big jump landed on a BounceMushroom and owns minions / arena hazards.

signal jump_landed(impact_cell: Vector2i, impact_radius: int, is_big_jump: bool)
signal target_locked(player_id: int)
signal mucus_sprayed(cells: Array[Vector2i])
signal stunned_by_mushroom

enum AttackPhase { IDLE, JUMP_WARNING, LANDING_RECOVERY, ROLL_WARNING, ROLLING, MUCUS_WARNING, MUCUS_RECOVERY }

const SMALL_JUMP_WARNING := 1.05
const BIG_JUMP_WARNING := 1.65
const BOUNCE_STUN_DURATION := 0.92

var arena: Arena
var players: Array[AnimalPlayer] = []
var attack_phase: int = AttackPhase.IDLE
var attack_cooldown: float = 3.1
var jump_warning_left: float = 0.0
var landing_recovery_left: float = 0.0
var hurt_time_left: float = 0.0
var intro_time_left: float = 1.1
var jump_target: Vector2i = Vector2i.ZERO
var combo_jump_index: int = 0
var locked_player: AnimalPlayer
var locked_player_id: int = 0
var target_index: int = 0
var landing_locked: bool = false
var animation_time: float = 0.0
var attack_serial: int = 0
var roll_start: Vector2i = Vector2i.ZERO
var roll_end: Vector2i = Vector2i.ZERO
var roll_elapsed: float = 0.0
var roll_duration: float = 1.22
var mucus_warning_left: float = 0.0
var bounce_stun_left: float = 0.0
var landing_effect: BossLandingEffect
## Two devices: shown here, played on the host.
var puppet := false

func setup(new_arena: Arena, new_players: Array[AnimalPlayer]) -> void:
	arena = new_arena
	players = new_players
	configure(BossCatalog.MUSHROOM_KING_HEALTH, BossCatalog.boss_cell())
	position = arena.cell_to_world(core_cell)
	z_index = 2
	landing_effect = BossLandingEffect.new()
	add_child(landing_effect)
	set_state(State.INTRO)

func _process(delta: float) -> void:
	animation_time += delta
	if puppet:
		puppet_process(delta)
		return
	if bounce_stun_left > 0.0:
		bounce_stun_left = maxf(0.0, bounce_stun_left - delta)
		if bounce_stun_left <= 0.0:
			var window: float = BossCatalog.ENRAGED_CORE_WINDOW_SECONDS if health == 1 else BossCatalog.CORE_WINDOW_SECONDS
			expose_core(window)
			stunned_by_mushroom.emit()
		queue_redraw()
		return
	match state:
		State.INTRO:
			intro_time_left -= delta
			if intro_time_left <= 0.0:
				set_state(State.SHIELDED)
		State.SHIELDED, State.ENRAGED:
			process_attack(delta)
		State.CORE_EXPOSED:
			core_window_left = maxf(0.0, core_window_left - delta)
			if core_window_left <= 0.0:
				close_core()
		State.HURT:
			hurt_time_left -= delta
			if hurt_time_left <= 0.0:
				close_core()
	queue_redraw()

## Keeps the warnings and the roll moving between two snapshots.
func puppet_process(delta: float) -> void:
	bounce_stun_left = maxf(0.0, bounce_stun_left - delta)
	core_window_left = maxf(0.0, core_window_left - delta)
	landing_recovery_left = maxf(0.0, landing_recovery_left - delta)
	mucus_warning_left = maxf(0.0, mucus_warning_left - delta)
	if attack_phase == AttackPhase.JUMP_WARNING or attack_phase == AttackPhase.ROLL_WARNING:
		jump_warning_left = maxf(0.0, jump_warning_left - delta)
		if attack_phase == AttackPhase.JUMP_WARNING and jump_warning_left > 0.5 and locked_player != null and locked_player.is_active():
			jump_target = locked_player.cell
	elif attack_phase == AttackPhase.ROLLING:
		roll_elapsed = minf(roll_duration, roll_elapsed + delta)
		position = arena.cell_to_world(roll_start).lerp(arena.cell_to_world(roll_end), roll_elapsed / roll_duration)
	queue_redraw()

func process_attack(delta: float) -> void:
	if attack_phase == AttackPhase.JUMP_WARNING:
		process_jump_warning(delta)
		return
	if attack_phase == AttackPhase.LANDING_RECOVERY:
		landing_recovery_left -= delta
		if landing_recovery_left <= 0.0:
			if combo_jump_index < 3:
				combo_jump_index += 1
				begin_jump_warning()
			else:
				attack_phase = AttackPhase.IDLE
				attack_cooldown = 2.8 if state == State.SHIELDED else 1.8
		return
	if attack_phase == AttackPhase.ROLL_WARNING:
		jump_warning_left -= delta
		if jump_warning_left <= 0.0:
			attack_phase = AttackPhase.ROLLING
			roll_elapsed = 0.0
		return
	if attack_phase == AttackPhase.ROLLING:
		process_roll(delta)
		return
	if attack_phase == AttackPhase.MUCUS_WARNING:
		mucus_warning_left -= delta
		if mucus_warning_left <= 0.0:
			mucus_sprayed.emit(mucus_cells_for_spray())
			attack_phase = AttackPhase.MUCUS_RECOVERY
			landing_recovery_left = 0.65
		return
	if attack_phase == AttackPhase.MUCUS_RECOVERY:
		landing_recovery_left -= delta
		if landing_recovery_left <= 0.0:
			attack_phase = AttackPhase.IDLE
			attack_cooldown = 1.8
		return
	attack_cooldown -= delta
	if attack_cooldown <= 0.0:
		choose_next_attack()

func choose_next_attack() -> void:
	attack_serial += 1
	if state == State.ENRAGED and attack_serial % 3 == 0:
		begin_mucus_warning()
	elif health <= 2 and attack_serial % 2 == 0:
		begin_roll_warning()
	else:
		begin_jump_combo()

func begin_jump_combo() -> void:
	lock_next_player()
	combo_jump_index = 1
	begin_jump_warning()

func begin_jump_warning() -> void:
	landing_locked = false
	jump_warning_left = BIG_JUMP_WARNING if combo_jump_index == 3 else SMALL_JUMP_WARNING
	jump_target = locked_player.cell if locked_player != null and locked_player.is_active() else core_cell
	attack_phase = AttackPhase.JUMP_WARNING
	attack_telegraphed.emit("锁定大跳" if combo_jump_index == 3 else "小跳震地")

func process_jump_warning(delta: float) -> void:
	# The target ring follows the player until the final moment, giving the
	# locked player time to run toward the glowing BounceMushroom.
	if not landing_locked and jump_warning_left > 0.5 and locked_player != null and locked_player.is_active():
		jump_target = locked_player.cell
	if not landing_locked and jump_warning_left <= 0.5:
		landing_locked = true
	jump_warning_left -= delta
	if jump_warning_left <= 0.0:
		resolve_jump()

func resolve_jump() -> void:
	core_cell = jump_target
	position = arena.cell_to_world(core_cell)
	var is_big_jump := combo_jump_index == 3
	landing_effect.trigger(is_big_jump)
	jump_landed.emit(core_cell, 1 if is_big_jump else 0, is_big_jump)
	if bounce_stun_left > 0.0:
		attack_phase = AttackPhase.IDLE
		return
	if state == State.CORE_EXPOSED:
		attack_phase = AttackPhase.IDLE
		return
	attack_phase = AttackPhase.LANDING_RECOVERY
	landing_recovery_left = 1.0 if is_big_jump else 0.68
	if is_big_jump:
		combo_jump_index = 3

func lock_next_player() -> void:
	locked_player = null
	locked_player_id = 0
	if players.is_empty():
		return
	for offset in range(players.size()):
		var candidate_index: int = (target_index + offset) % players.size()
		var candidate: AnimalPlayer = players[candidate_index]
		if candidate.is_active():
			locked_player = candidate
			locked_player_id = candidate.player_id
			target_index = (candidate_index + 1) % players.size()
			target_locked.emit(locked_player_id)
			return

func begin_roll_warning() -> void:
	lock_next_player()
	roll_start = core_cell
	roll_end = find_roll_end()
	jump_warning_left = 1.3
	attack_phase = AttackPhase.ROLL_WARNING
	attack_telegraphed.emit("蘑菇滚球")

func find_roll_end() -> Vector2i:
	var direction := Vector2i.RIGHT
	if locked_player != null and locked_player.is_active():
		var difference := locked_player.cell - core_cell
		if absi(difference.x) >= absi(difference.y) and difference.x != 0:
			direction = Vector2i.RIGHT if difference.x > 0 else Vector2i.LEFT
		elif difference.y != 0:
			direction = Vector2i.DOWN if difference.y > 0 else Vector2i.UP
	var result := core_cell
	for step in range(1, 6):
		var candidate := core_cell + direction * step
		if not arena.is_inside(candidate) or arena.walls.has(candidate) or arena.crates.has(candidate):
			break
		result = candidate
	return result

func process_roll(delta: float) -> void:
	roll_elapsed += delta
	var ratio := clampf(roll_elapsed / roll_duration, 0.0, 1.0)
	position = arena.cell_to_world(roll_start).lerp(arena.cell_to_world(roll_end), ratio)
	for player in players:
		if player.is_active() and player.position.distance_to(position) < 58.0:
			player.take_hit()
	if ratio >= 1.0:
		core_cell = roll_end
		attack_phase = AttackPhase.IDLE
		attack_cooldown = 2.6 if state == State.SHIELDED else 1.7

func begin_mucus_warning() -> void:
	mucus_warning_left = 1.2
	attack_phase = AttackPhase.MUCUS_WARNING
	attack_telegraphed.emit("黏液喷射")

func mucus_cells_for_spray() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		for step in range(1, 4):
			var candidate: Vector2i = core_cell + direction * step
			if not arena.is_inside(candidate) or arena.walls.has(candidate):
				break
			if not arena.crates.has(candidate):
				result.append(candidate)
	return result

func stun_from_bounce() -> void:
	if attack_phase != AttackPhase.LANDING_RECOVERY and attack_phase != AttackPhase.JUMP_WARNING:
		return
	attack_phase = AttackPhase.IDLE
	locked_player = null
	locked_player_id = 0
	bounce_stun_left = BOUNCE_STUN_DURATION

func receive_core_flame(cell: Vector2i) -> bool:
	var was_hit := super.receive_core_flame(cell)
	if was_hit and state == State.HURT:
		hurt_time_left = 0.62
		attack_phase = AttackPhase.IDLE
		locked_player = null
		locked_player_id = 0
	return was_hit

func is_big_jump_warning() -> bool:
	return attack_phase == AttackPhase.JUMP_WARNING and combo_jump_index == 3

func is_locked() -> bool:
	return locked_player_id > 0 and bounce_stun_left <= 0.0 and state != State.CORE_EXPOSED and state != State.HURT

func _draw() -> void:
	var body_color := Color("67c889")
	if state == State.ENRAGED:
		body_color = Color("b86f69")
	elif state == State.HURT:
		body_color = Color("d8ffca")
	elif state == State.DEFEATED:
		body_color = Color(0.45, 0.85, 0.54, 0.45)
	if attack_phase == AttackPhase.ROLL_WARNING or attack_phase == AttackPhase.ROLLING:
		var start_local := arena.cell_to_world(roll_start) - position
		var end_local := arena.cell_to_world(roll_end) - position
		draw_line(start_local, end_local, Color(0.20, 0.88, 0.42, 0.25), 52.0)
		draw_line(start_local, end_local, Color("9aff77"), 5.0)
	var hop := 0.0
	var travel_offset := Vector2.ZERO
	if bounce_stun_left > 0.0:
		var bounce_phase := 1.0 - bounce_stun_left / BOUNCE_STUN_DURATION
		hop = sin(bounce_phase * PI) * 158.0
	elif attack_phase == AttackPhase.JUMP_WARNING:
		var jump_duration := BIG_JUMP_WARNING if combo_jump_index == 3 else SMALL_JUMP_WARNING
		var jump_phase := clampf(1.0 - jump_warning_left / jump_duration, 0.0, 1.0)
		hop = sin(jump_phase * PI) * (76.0 if combo_jump_index == 3 else 30.0)
		# This offsets only the drawing until the landing resolves, so collision
		# still occurs exactly at the announced red circle.
		travel_offset = (arena.cell_to_world(jump_target) - position) * ease(jump_phase, 0.72)
	elif attack_phase == AttackPhase.LANDING_RECOVERY:
		hop = sin(landing_recovery_left * 18.0) * 13.0
	var squash := 1.0 + sin(animation_time * 3.0) * 0.04
	var shadow_scale: float = 1.0 - clampf(hop / 210.0, 0.0, 0.60)
	var shadow_alpha: float = 0.30 + clampf(1.0 - hop / 150.0, 0.0, 1.0) * 0.16
	var air_scale: float = 1.0 - clampf(hop / 980.0, 0.0, 0.15)
	draw_ellipse(travel_offset + Vector2(12, 88), 116.0 * shadow_scale, 34.0 * shadow_scale, Color(0.0, 0.02, 0.04, shadow_alpha))
	draw_ellipse(travel_offset + Vector2(18, 92), 88.0 * shadow_scale, 23.0 * shadow_scale, Color(0.0, 0.0, 0.0, shadow_alpha * 0.45))
	draw_set_transform(travel_offset + Vector2(0, -hop), 0.0, Vector2(1.0 + (1.0 - squash) * 0.8, squash) * air_scale)
	draw_circle(Vector2.ZERO, 108, Color("235b4a"))
	draw_circle(Vector2(0, -4), 99, body_color)
	draw_circle(Vector2(-35, -42), 41, body_color.lightened(0.12))
	draw_circle(Vector2(38, -28), 31, body_color.lightened(0.09))
	draw_circle(Vector2(0, -103), 55, Color("e78769"))
	draw_circle(Vector2(-23, -112), 14, Color("fff0c6"))
	draw_circle(Vector2(21, -99), 11, Color("fff0c6"))
	draw_colored_polygon(PackedVector2Array([Vector2(8, -136), Vector2(54, -166), Vector2(42, -107)]), Color("5b9c55"))
	draw_circle(Vector2(-33, -4), 14, Color("203f3c"))
	draw_circle(Vector2(33, -4), 14, Color("203f3c"))
	draw_circle(Vector2(-37, -8), 4.0, Color("ffffff"))
	draw_circle(Vector2(29, -8), 4.0, Color("ffffff"))
	draw_circle(Vector2(-61, 32), 20, Color("f6a7ae"))
	draw_circle(Vector2(61, 32), 20, Color("f6a7ae"))
	draw_arc(Vector2(0, 24), 23, 0.15, PI - 0.15, 20, Color("295244"), 5.0)
	if is_shielded:
		draw_arc(Vector2.ZERO, 125 + sin(animation_time * 4.0) * 4.0, 0.0, TAU, 44, Color(0.55, 0.95, 0.88, 0.72), 6.0)
	else:
		var core_flash := 22.0 + sin(animation_time * 12.0) * 5.0
		draw_circle(Vector2(0, 48), core_flash + 13.0, Color(1.0, 0.32, 0.22, 0.22))
		draw_circle(Vector2(0, 48), core_flash, Color("fff3a6"))
		draw_circle(Vector2(0, 48), 13, Color("f0475a"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if is_locked() and locked_player != null and locked_player.is_active():
		var target_local := locked_player.position - position
		var marker_color := Color("ff7a62") if is_big_jump_warning() else Color("91ed8f")
		draw_arc(target_local, 42 + sin(animation_time * 8.0) * 3.0, 0.0, TAU, 30, marker_color, 4.0)
		draw_colored_polygon(PackedVector2Array([target_local + Vector2(0, -62), target_local + Vector2(-13, -83), target_local + Vector2(13, -83)]), marker_color)
	if attack_phase == AttackPhase.JUMP_WARNING:
		var target_local := arena.cell_to_world(jump_target) - position
		var warning_alpha := 0.24 + sin(animation_time * 14.0) * 0.10
		var full_duration := BIG_JUMP_WARNING if combo_jump_index == 3 else SMALL_JUMP_WARNING
		var countdown := clampf(jump_warning_left / full_duration, 0.0, 1.0)
		var radius := 120.0 if combo_jump_index == 3 else 70.0
		draw_circle(target_local, radius, Color(1.0, 0.14, 0.12, warning_alpha))
		draw_arc(target_local, radius + 3.0, 0.0, TAU, 40, Color(1.0, 0.42, 0.25, 0.65 + sin(animation_time * 15.0) * 0.28), 5.0)
		draw_arc(target_local, 24.0 + (radius - 28.0) * countdown, -PI * 0.5, TAU * countdown - PI * 0.5, 32, Color("fff0af"), 4.0)
	if attack_phase == AttackPhase.MUCUS_WARNING:
		for mucus_cell in mucus_cells_for_spray():
			var mucus_local := arena.cell_to_world(mucus_cell) - position
			draw_circle(mucus_local, 29, Color(0.32, 0.94, 0.39, 0.28))
