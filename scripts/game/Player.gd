class_name AnimalPlayer
extends GridActor
## Local-player rules plus presentation state.
## Artwork is selected by character + state so new skins/actions stay data-driven.

signal downed_state_changed(player: AnimalPlayer)
signal revived(player: AnimalPlayer)
signal skill_activated(player: AnimalPlayer)

const DOWNED_DURATION := 8.0
const REVIVE_INVINCIBILITY := 2.0
const BOMB_ACTION_DURATION := 0.38
const ACTION_CHARACTER_SCALE := 0.078
const BUBU_DIRECTIONAL_SCALE := 0.15
const YIER_DIRECTIONAL_SCALE := 0.17
const HIT_ANIMATION_DURATION := 0.28
const ACTION_SOURCE_WIDTH := 1254.0
const DIRECTIONAL_SOURCE_WIDTH := 627.0
const SKILL_ANIMATION_DURATION := 0.42
const VICTORY_DIRECTIONS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT]

const YIER_PLACE_BOMB: Texture2D = preload("res://assets/characters/yier_place_bomb_v2.png")
const YIER_DOWNED: Texture2D = preload("res://assets/characters/yier_downed.png")
const BUBU_PLACE_BOMB: Texture2D = preload("res://assets/characters/bubu_place_bomb_v2.png")
const BUBU_DOWNED: Texture2D = preload("res://assets/characters/bubu_downed.png")
const YIER_FRONT: Texture2D = preload("res://assets/characters/directional/yier_front.png")
const YIER_BACK: Texture2D = preload("res://assets/characters/directional/yier_back.png")
const YIER_LEFT: Texture2D = preload("res://assets/characters/directional/yier_left.png")
const YIER_RIGHT: Texture2D = preload("res://assets/characters/directional/yier_right.png")
const BUBU_FRONT: Texture2D = preload("res://assets/characters/directional/bubu_front.png")
const BUBU_BACK: Texture2D = preload("res://assets/characters/directional/bubu_back.png")
const BUBU_LEFT: Texture2D = preload("res://assets/characters/directional/bubu_left.png")
const BUBU_RIGHT: Texture2D = preload("res://assets/characters/directional/bubu_right.png")

var player_id := 1
var display_name := ""
var animal_kind := "yier"
var special_was_pressed := false
var downed := false
var downed_time_left := 0.0
var rescue_progress := 0.0
var invincibility_time := 0.0
var visual_state := "idle"
var action_time_left := 0.0
var character_sprite: Sprite2D
var versus_result_locked := false
var celebration_time_left := 0.0
var bubble_time_left := 0.0
var versus_draw_result := false
var party_bubbled := false
var versus_skill_enabled := false
var skill_cooldown_left := 0.0
var dash_time_left := 0.0
var skill_shield_time_left := 0.0
var controls_reversed_time_left := 0.0
var bounce_cooldown_left := 0.0
var bounce_requires_exit := false
var skill_was_pressed := false
var bomb_was_pressed := false
var moonlight_boost_time_left := 0.0
var moonlight_boost_cooldown_left := 0.0
var moon_bomb_charges := 0
var character_animation_time := 0.0
var hit_animation_time_left := 0.0
var skill_animation_time_left := 0.0
var is_walking := false
var last_render_direction := Vector2i.DOWN
## Set when the computer plays this character in versus. Null for people.
var bot: VersusBot
## Two devices: may hold a hit back until the other device has had its say.
var hit_judge: Callable

func _ready() -> void:
	character_sprite = Sprite2D.new()
	character_sprite.name = "CharacterArt"
	character_sprite.position = Vector2(0, -4)
	character_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(character_sprite)
	refresh_character_visual()

func _process(delta: float) -> void:
	character_animation_time += delta
	var timed_visual_was_active := skill_shield_time_left > 0.0 or moonlight_boost_time_left > 0.0 or hit_animation_time_left > 0.0 or skill_animation_time_left > 0.0
	skill_cooldown_left = maxf(0.0, skill_cooldown_left - delta)
	dash_time_left = maxf(0.0, dash_time_left - delta)
	skill_shield_time_left = maxf(0.0, skill_shield_time_left - delta)
	hit_animation_time_left = maxf(0.0, hit_animation_time_left - delta)
	skill_animation_time_left = maxf(0.0, skill_animation_time_left - delta)
	controls_reversed_time_left = maxf(0.0, controls_reversed_time_left - delta)
	bounce_cooldown_left = maxf(0.0, bounce_cooldown_left - delta)
	moonlight_boost_time_left = maxf(0.0, moonlight_boost_time_left - delta)
	moonlight_boost_cooldown_left = maxf(0.0, moonlight_boost_cooldown_left - delta)
	if timed_visual_was_active or (party_bubbled and downed):
		queue_redraw()
	if celebration_time_left > 0.0:
		celebration_time_left = maxf(0.0, celebration_time_left - delta)
		queue_redraw()
	if bubble_time_left > 0.0:
		bubble_time_left = maxf(0.0, bubble_time_left - delta)
		queue_redraw()
	if invincibility_time > 0.0:
		invincibility_time = maxf(0.0, invincibility_time - delta)
		queue_redraw()
	if action_time_left > 0.0:
		action_time_left = maxf(0.0, action_time_left - delta)
		if action_time_left <= 0.0 and alive and not downed:
			set_visual_state("idle")
	if not alive or downed or versus_result_locked:
		is_walking = false
		update_character_animation()
		return
	if puppet:
		var shown_at := position
		puppet_move(delta)
		is_walking = position.distance_to(shown_at) > 0.2
		update_character_animation()
		return
	if bot != null:
		bot.think(delta)
	var move_direction: Vector2i = bot.move_direction if bot != null else InputAdapter.movement_for(player_id)
	if controls_reversed_time_left > 0.0:
		move_direction = -move_direction
	var skill_pressed: bool = bot.skill_pressed if bot != null else InputAdapter.rescue_pressed(player_id)
	if versus_skill_enabled and skill_pressed and not skill_was_pressed and skill_cooldown_left <= 0.0:
		activate_versus_skill()
	skill_was_pressed = skill_pressed
	var move_multiplier := speed_multiplier()
	var previous_position := position
	var previous_face := face
	try_move(move_direction, delta * move_multiplier)
	is_walking = position.distance_to(previous_position) > 0.01
	if face != previous_face:
		refresh_character_visual()
	var bomb_pressed: bool = bot.bomb_pressed if bot != null else InputAdapter.bomb_pressed(player_id)
	if bomb_pressed and not bomb_was_pressed:
		request_bomb()
	bomb_was_pressed = bomb_pressed
	var special_pressed: bool = bot.remote_pressed if bot != null else InputAdapter.special_pressed(player_id)
	if remote_enabled and special_pressed and not special_was_pressed:
		remote_requested.emit(self)
	special_was_pressed = special_pressed
	update_character_animation()

func speed_multiplier() -> float:
	var multiplier := 2.15 if dash_time_left > 0.0 else 1.0
	if moonlight_boost_time_left > 0.0:
		multiplier *= BattleBalance.MOONLIGHT_SPEED_MULTIPLIER
	return multiplier

func current_speed() -> float:
	return super.current_speed() * speed_multiplier()

func is_active() -> bool:
	return alive and not downed

func show_bomb_action() -> void:
	if not alive or downed or versus_result_locked:
		return
	action_time_left = BOMB_ACTION_DURATION
	set_visual_state("place_bomb")

func take_hit() -> void:
	if not alive or downed or invincibility_time > 0.0:
		return
	if hit_judge.is_valid() and hit_judge.call(self):
		return
	if shield_charges > 0:
		shield_charges -= 1
		hit_animation_time_left = HIT_ANIMATION_DURATION
		queue_redraw()
		return
	if skill_shield_time_left > 0.0:
		skill_shield_time_left = 0.0
		hit_animation_time_left = HIT_ANIMATION_DURATION
		queue_redraw()
		return
	hit_animation_time_left = HIT_ANIMATION_DURATION
	downed = true
	downed_time_left = DOWNED_DURATION
	rescue_progress = 0.0
	action_time_left = 0.0
	set_visual_state("downed")
	downed_state_changed.emit(self)
	queue_redraw()

func tick_downed(delta: float) -> bool:
	if not downed:
		return false
	downed_time_left = maxf(0.0, downed_time_left - delta)
	queue_redraw()
	if downed_time_left > 0.0:
		return false
	downed = false
	alive = false
	character_sprite.visible = false
	defeated.emit(self)
	queue_redraw()
	return true

func set_rescue_progress(progress: float) -> void:
	rescue_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()

func revive() -> void:
	if alive and not downed:
		return
	alive = true
	downed = false
	downed_time_left = 0.0
	rescue_progress = 0.0
	invincibility_time = REVIVE_INVINCIBILITY
	party_bubbled = false
	hit_animation_time_left = 0.0
	set_visual_state("idle")
	revived.emit(self)
	queue_redraw()

func set_party_bubbled(is_bubbled: bool) -> void:
	party_bubbled = is_bubbled
	queue_redraw()

func activate_versus_skill() -> void:
	skill_cooldown_left = 5.0
	skill_animation_time_left = SKILL_ANIMATION_DURATION
	if player_id == 1:
		dash_time_left = 0.30
	else:
		skill_shield_time_left = 1.55
	skill_activated.emit(self)
	queue_redraw()

func apply_mischief_curse() -> void:
	controls_reversed_time_left = 4.0
	queue_redraw()

func trigger_moonlight_boost() -> bool:
	if moonlight_boost_cooldown_left > 0.0 or not is_active():
		return false
	moonlight_boost_time_left = BattleBalance.MOONLIGHT_BOOST_SECONDS
	moonlight_boost_cooldown_left = BattleBalance.MOONLIGHT_BOOST_COOLDOWN_SECONDS
	moon_bomb_charges = 1
	queue_redraw()
	return true

func consume_moon_bomb_charge() -> bool:
	if moon_bomb_charges <= 0:
		return false
	moon_bomb_charges -= 1
	queue_redraw()
	return true

func versus_stats_text() -> String:
	var speed_upgrades := int(speed_bonus / BattleBalance.SPEED_PICKUP_STEP)
	var text := "💣%d 🔥%d 👟%d" % [bomb_capacity, blast_range, speed_upgrades]
	if shield_charges > 0 or skill_shield_time_left > 0.0:
		text += " 🛡"
	if can_kick:
		text += " 🥊"
	if remote_enabled:
		text += " 📡"
	if controls_reversed_time_left > 0.0:
		text += " 🌀"
	if moonlight_boost_time_left > 0.0:
		text += " ✦"
	if moon_bomb_charges > 0:
		text += " 🌙"
	if versus_skill_enabled:
		text += "\n%s %d" % ["冲刺" if player_id == 1 else "护盾", ceili(skill_cooldown_left)]
	return text

func play_versus_result(won: bool, is_draw: bool) -> void:
	# A versus result deliberately freezes the round instead of using co-op rescue.
	versus_result_locked = true
	versus_draw_result = is_draw
	if won:
		celebration_time_left = 2.5
		character_animation_time = 0.0
		bubble_time_left = 0.0
		set_visual_state("idle")
	else:
		bubble_time_left = 2.5
		if is_draw:
			celebration_time_left = 0.0
	queue_redraw()

func refresh_character_visual() -> void:
	if character_sprite == null:
		return
	last_render_direction = visual_direction()
	character_sprite.texture = texture_for_current_state()
	character_sprite.visible = alive
	character_sprite.position = Vector2(0, -4)
	character_sprite.scale = Vector2.ONE * character_scale_for_current_texture()
	character_sprite.rotation = 0.0
	character_sprite.modulate = Color.WHITE

func set_visual_state(next_state: String) -> void:
	visual_state = next_state
	refresh_character_visual()

func visual_direction() -> Vector2i:
	if celebration_time_left > 0.0:
		var direction_index := int(character_animation_time * 6.0) % VICTORY_DIRECTIONS.size()
		return VICTORY_DIRECTIONS[direction_index]
	return face

func uses_action_texture() -> bool:
	return visual_state == "downed" or (visual_state == "place_bomb" and visual_direction() == Vector2i.DOWN)

func character_scale_for_current_texture() -> float:
	# The scales were tuned for the original art sizes (1254 px action art,
	# 627 px directional art). Keep the same on-screen size whatever size the
	# texture is imported at, so the art can be shrunk to save download size.
	var texture := character_sprite.texture if character_sprite != null else null
	var texture_width := float(texture.get_width()) if texture != null else 0.0
	if uses_action_texture():
		return ACTION_CHARACTER_SCALE * (ACTION_SOURCE_WIDTH / texture_width if texture_width > 0.0 else 1.0)
	var directional_scale := BUBU_DIRECTIONAL_SCALE if animal_kind == "bubu" else YIER_DIRECTIONAL_SCALE
	return directional_scale * (DIRECTIONAL_SOURCE_WIDTH / texture_width if texture_width > 0.0 else 1.0)

func texture_for_current_state() -> Texture2D:
	if animal_kind == "bubu":
		if visual_state == "downed":
			return BUBU_DOWNED
		if visual_state == "place_bomb" and visual_direction() == Vector2i.DOWN:
			return BUBU_PLACE_BOMB
		match visual_direction():
			Vector2i.UP: return BUBU_BACK
			Vector2i.LEFT: return BUBU_LEFT
			Vector2i.RIGHT: return BUBU_RIGHT
			_: return BUBU_FRONT
	if visual_state == "downed":
		return YIER_DOWNED
	if visual_state == "place_bomb" and visual_direction() == Vector2i.DOWN:
		return YIER_PLACE_BOMB
	match visual_direction():
		Vector2i.UP: return YIER_BACK
		Vector2i.LEFT: return YIER_LEFT
		Vector2i.RIGHT: return YIER_RIGHT
		_: return YIER_FRONT

func update_character_animation() -> void:
	if character_sprite == null:
		return
	var render_direction := visual_direction()
	if render_direction != last_render_direction:
		refresh_character_visual()
	var base_scale := character_scale_for_current_texture()
	var animated_scale := Vector2.ONE * base_scale
	var animated_position := Vector2(0, -4)
	var animated_rotation := 0.0
	var animated_modulate := Color.WHITE
	if celebration_time_left > 0.0:
		var victory_step := sin(character_animation_time * 12.0)
		animated_position.y -= absf(victory_step) * 13.0
		animated_rotation = victory_step * 0.10
		animated_scale *= 1.0 + absf(victory_step) * 0.08
	elif hit_animation_time_left > 0.0:
		var hit_ratio := hit_animation_time_left / HIT_ANIMATION_DURATION
		animated_position.x += sin(hit_ratio * PI * 7.0) * 7.0
		animated_rotation = sin(hit_ratio * PI * 5.0) * 0.10
		animated_modulate = Color(1.0, 0.56 + (1.0 - hit_ratio) * 0.44, 0.56 + (1.0 - hit_ratio) * 0.44)
	elif skill_animation_time_left > 0.0:
		var skill_ratio := skill_animation_time_left / SKILL_ANIMATION_DURATION
		var skill_pulse := sin((1.0 - skill_ratio) * PI)
		if player_id == 1:
			if face.x != 0:
				animated_scale *= Vector2(1.28, 0.84)
			else:
				animated_scale *= Vector2(0.88, 1.18)
			animated_rotation = float(face.x) * -0.08
		else:
			animated_scale *= 1.0 + skill_pulse * 0.16
	elif downed:
		var breath := sin(character_animation_time * 5.0) * 0.012
		animated_scale *= Vector2(1.0 + breath, 1.0 - breath)
	elif action_time_left > 0.0:
		var action_ratio := action_time_left / BOMB_ACTION_DURATION
		var action_squash := sin((1.0 - action_ratio) * PI)
		animated_position.y += action_squash * 5.0
		animated_scale *= Vector2(1.0 + action_squash * 0.10, 1.0 - action_squash * 0.10)
	elif is_walking:
		var walk_step := sin(character_animation_time * 13.0)
		animated_position.y -= absf(walk_step) * 4.0
		animated_scale *= Vector2(1.0 - walk_step * 0.035, 1.0 + walk_step * 0.035)
		animated_rotation = walk_step * 0.025 * (-1.0 if face == Vector2i.LEFT else 1.0)
	character_sprite.position = animated_position
	character_sprite.scale = animated_scale
	character_sprite.rotation = animated_rotation
	character_sprite.modulate = animated_modulate
	if is_walking or celebration_time_left > 0.0 or hit_animation_time_left > 0.0 or skill_animation_time_left > 0.0 or action_time_left > 0.0:
		queue_redraw()

func _draw() -> void:
	if not alive:
		draw_circle(Vector2.ZERO, 24, Color("4b3344"))
		return
	if downed:
		if party_bubbled:
			draw_party_bubble()
		draw_versus_bubble_effect()
		if hit_animation_time_left > 0.0:
			draw_hit_sparks()
		var pulse := 1.0 + sin(Time.get_ticks_msec() / 170.0) * 0.035
		draw_arc(Vector2.ZERO, 47 * pulse, -PI * 0.5, -PI * 0.5 + TAU * rescue_progress, 32, Color("fff29a"), 3.5)
		return
	draw_ellipse(Vector2(7, 30), 34.0, 10.0, Color(0, 0, 0, 0.16))
	draw_ellipse(Vector2(10, 31), 24.0, 6.0, Color(0, 0, 0, 0.14))
	if shield_charges > 0:
		draw_arc(Vector2(0, -2), 43, 0.0, TAU, 32, Color("a8f4ff"), 3.0)
	if invincibility_time > 0.0:
		draw_arc(Vector2(0, -2), 43, 0.0, TAU, 32, Color(1.0, 0.96, 0.56, 0.55 + sin(Time.get_ticks_msec() / 80.0) * 0.25), 4.0)
	if skill_shield_time_left > 0.0:
		draw_arc(Vector2(0, -2), 45, 0.0, TAU, 32, Color("abf5ff", 0.72), 4.0)
	if moonlight_boost_time_left > 0.0:
		draw_arc(Vector2(0, -3), 49, -PI * 0.8, PI * 0.8, 22, Color("b9ecff", 0.86), 3.0)
	if skill_animation_time_left > 0.0:
		draw_skill_animation_effect()
	if hit_animation_time_left > 0.0:
		draw_hit_sparks()
	if celebration_time_left > 0.0:
		draw_celebration_effect()
	elif bubble_time_left > 0.0:
		draw_versus_bubble_effect()

func draw_skill_animation_effect() -> void:
	var progress := 1.0 - skill_animation_time_left / SKILL_ANIMATION_DURATION
	if player_id == 1:
		var direction := Vector2(face)
		if direction == Vector2.ZERO:
			direction = Vector2.DOWN
		var side := Vector2(-direction.y, direction.x)
		for streak_index in 4:
			var offset := (float(streak_index) - 1.5) * 11.0
			var start := -direction * (38.0 + float(streak_index) * 6.0) + side * offset
			draw_line(start, start - direction * (18.0 + progress * 12.0), Color("fff1a3", 0.82 - progress * 0.28), 3.5)
	else:
		var radius := 45.0 + progress * 14.0
		draw_arc(Vector2(0, -3), radius, 0.0, TAU, 32, Color("bff7ff", 0.92 - progress * 0.45), 4.0)
		for spark_index in 4:
			var angle := float(spark_index) * TAU / 4.0 + progress * 2.2
			draw_circle(Vector2(cos(angle), sin(angle)) * radius, 3.5, Color("efffff"))

func draw_hit_sparks() -> void:
	var ratio := hit_animation_time_left / HIT_ANIMATION_DURATION
	for spark_index in 4:
		var angle := float(spark_index) * TAU / 4.0 + ratio * 0.8
		var center := Vector2(cos(angle), sin(angle)) * (39.0 + (1.0 - ratio) * 14.0) + Vector2(0, -5)
		draw_line(center - Vector2(6, 0), center + Vector2(6, 0), Color("fff4a8", ratio), 2.5)
		draw_line(center - Vector2(0, 6), center + Vector2(0, 6), Color("fff4a8", ratio), 2.5)

func draw_celebration_effect() -> void:
	var twinkle: float = 0.65 + sin(Time.get_ticks_msec() / 85.0) * 0.25
	for index in 4:
		var angle: float = float(index) * TAU / 4.0 + celebration_time_left * 2.6
		var point := Vector2(cos(angle) * 38.0, -25.0 + sin(angle) * 23.0)
		draw_circle(point, 5.0 * twinkle, Color("fff19c"))
		draw_line(point - Vector2(7, 0), point + Vector2(7, 0), Color("fff9c9"), 2.0)
		draw_line(point - Vector2(0, 7), point + Vector2(0, 7), Color("fff9c9"), 2.0)

func draw_versus_bubble_effect() -> void:
	if bubble_time_left <= 0.0:
		return
	var pulse: float = 1.0 + sin(Time.get_ticks_msec() / 130.0) * 0.045
	var bubble_color := Color(0.48, 0.86, 1.0, 0.30)
	draw_circle(Vector2(0, -5), 44.0 * pulse, bubble_color)
	draw_arc(Vector2(0, -5), 44.0 * pulse, 0.0, TAU, 28, Color("d9f8ff", 0.86), 2.8)
	draw_circle(Vector2(-16, -22), 8.0, Color(1.0, 1.0, 1.0, 0.62))
	for index in 3:
		var x: float = -35.0 + float(index) * 34.0
		var y: float = -56.0 - absf(sin(Time.get_ticks_msec() / 260.0 + float(index))) * 10.0
		draw_circle(Vector2(x, y), 4.5, Color("fff2a1"))
		draw_line(Vector2(x - 6.0, y), Vector2(x + 6.0, y), Color("fff9c7"), 1.7)
		draw_line(Vector2(x, y - 6.0), Vector2(x, y + 6.0), Color("fff9c7"), 1.7)

func draw_party_bubble() -> void:
	var pulse: float = 1.0 + sin(Time.get_ticks_msec() / 130.0) * 0.045
	draw_circle(Vector2(0, -5), 45.0 * pulse, Color(0.42, 0.84, 1.0, 0.30))
	draw_arc(Vector2(0, -5), 45.0 * pulse, 0.0, TAU, 28, Color("d9f8ff", 0.9), 3.0)
	draw_circle(Vector2(-16, -22), 8.0, Color(1.0, 1.0, 1.0, 0.62))
