class_name BlastFlame
extends Node2D
## Damage resolves immediately, while the flame art travels one cell at a time.

const LIFETIME := 0.52
const STEP_DELAY := 0.055

var lifetime := LIFETIME
var elapsed := 0.0
var propagation_delay := 0.0
var direction := Vector2i.ZERO
var is_center := false
var cell := Vector2i.ZERO
var hit_actor_ids: Dictionary = {}

func setup(world_position: Vector2, new_cell: Vector2i, distance_from_origin := 0, travel_direction := Vector2i.ZERO, center := false) -> void:
	position = world_position
	cell = new_cell
	propagation_delay = float(distance_from_origin) * STEP_DELAY
	direction = travel_direction
	is_center = center
	z_index = 3

func is_hazard_active() -> bool:
	return elapsed >= propagation_delay and lifetime > 0.0

func claim_actor(actor: GridActor) -> bool:
	if not is_hazard_active() or actor == null or not is_instance_valid(actor) or actor.cell != cell:
		return false
	var actor_id := actor.get_instance_id()
	if hit_actor_ids.has(actor_id):
		return false
	hit_actor_ids[actor_id] = true
	return true

func mark_actor_hit(actor: GridActor) -> void:
	if actor != null and is_instance_valid(actor):
		hit_actor_ids[actor.get_instance_id()] = true

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < propagation_delay:
		queue_redraw()
		return
	lifetime -= delta
	queue_redraw()
	if lifetime <= 0.0:
		queue_free()

func _draw() -> void:
	if elapsed < propagation_delay:
		return
	var active_time := elapsed - propagation_delay
	var life := clampf(lifetime / LIFETIME, 0.0, 1.0)
	var appear := clampf(active_time / 0.07, 0.0, 1.0)
	var pulse := 1.0 + sin(active_time * 28.0) * 0.08
	if is_center:
		var flash := clampf(1.0 - active_time / 0.14, 0.0, 1.0)
		draw_circle(Vector2.ZERO, 47 * appear, Color(1.0, 0.94, 0.68, flash * 0.92))
		draw_circle(Vector2.ZERO, 37 * pulse * appear, Color(1.0, 0.24, 0.06, life * 0.88))
		draw_circle(Vector2.ZERO, 24 * appear, Color("fff3a7"))
		draw_circle(Vector2(0, 7), 11, Color("fffbe2"))
		return
	var direction_vector := Vector2(direction)
	draw_line(-direction_vector * 31.0, Vector2.ZERO, Color(1.0, 0.16, 0.05, life * 0.75), 36.0 * appear)
	draw_circle(Vector2.ZERO, 29 * pulse * appear, Color(1.0, 0.26, 0.08, life * 0.9))
	draw_circle(Vector2(0, 2), 20 * appear, Color("ff9c35"))
	draw_circle(Vector2(0, 7), 10 * appear, Color("fff0a2"))
